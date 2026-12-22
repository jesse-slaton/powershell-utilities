"""Fail when a nav entry points at a page that does not exist, or a root document is not linked.

Zensical 0.1.6 treats a nav entry it cannot resolve as a URL, so `zensical build --strict`
exits 0 and the site ships a dead link. This check closes that gap, and also fails when one of
the repository's root documents is not linked from any site page. Standard library only.

Usage:  python3 Tools/Docs/check_docs_nav.py [path/to/zensical.toml]
Tests:  python3 -m unittest Tools/Docs/check_docs_nav.py
"""

import contextlib
import io
import posixpath
import re
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path


# Repository root documents the site must link from at least one page (the epic's "rendered or
# linked" list). They live outside docs_dir, so a page links them by their GitHub blob URL or a
# relative path, never by a nav entry. The check skips a name that is not present in this repo.
ROOT_DOCUMENTS = (
    "STANDARDS.md",
    "MIGRATION.md",
    "ARCHIVED.md",
    "BASELINE-AUDIT.md",
    "SECURITY.md",
    "EXTERNAL_REPOS.txt",
)


def nav_targets(items):
    """Yield (title, target) for every leaf of a MkDocs-style nav list."""
    for item in items:
        if isinstance(item, str):
            yield item, item
        elif isinstance(item, dict):
            for title, value in item.items():
                if isinstance(value, list):
                    yield from nav_targets(value)
                else:
                    yield title, value


def missing_pages(config_path):
    """Return messages for nav entries whose Markdown page is not in docs_dir."""
    config_path = Path(config_path)
    project = tomllib.loads(config_path.read_text(encoding="utf-8"))["project"]
    docs_dir = config_path.parent / project.get("docs_dir", "docs")
    problems = []
    for title, target in nav_targets(project.get("nav", [])):
        page = target.split("#", 1)[0].split("?", 1)[0]
        if "://" in page or page.startswith(("/", "mailto:")) or not page.endswith(".md"):
            continue
        # Normalize lexically (no symlink resolution, so a symlinked page inside docs_dir still
        # counts); a target that climbs out of docs_dir is never published.
        normalized = posixpath.normpath(page.replace("\\", "/"))
        if normalized == ".." or normalized.startswith("../"):
            problems.append(f"{config_path}: nav entry '{title}' -> {target}: outside {docs_dir}")
        elif not (docs_dir / normalized).is_file():
            problems.append(f"{config_path}: nav entry '{title}' -> {target}: no such page in {docs_dir}")
    return problems


_FENCE_RE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")
_HTML_COMMENT_RE = re.compile(r"<!--.*?-->", re.DOTALL)
_REF_DEF_RE = re.compile(
    r"""^[ ]{0,3}\[([^\]]+)\]:[ \t]*(?:<([^>\n]*)>|(\S+))(?:[ \t]+(?:"[^"\n]*"|'[^'\n]*'|\([^)\n]*\)))?[ \t]*$""",
    re.MULTILINE,
)
_INLINE_LINK_RE = re.compile(
    r"""(?<!!)\[[^\]]*\]\(\s*(?:<([^>\n]*)>|((?:[^()\s\\]|\\.|\([^()]*\))+))(?:[ \t]+(?:"[^"\n]*"|'[^'\n]*'|\([^()\n]*\)))?\s*\)"""
)
_REF_LINK_RE = re.compile(r"(?<!!)\[([^\]]+)\]\[([^\]]*)\]")
_SHORTCUT_REF_RE = re.compile(r"(?<!!)\[([^\]]+)\](?!\s*[\(\[])")
_HTML_LINK_RE = re.compile(r"""<a\b[^>]*\bhref=["']([^"']+)["']""", re.IGNORECASE)


def _strip_inline_code(text):
    """Remove backtick code spans so link-shaped code is not counted."""
    out = []
    index = 0
    length = len(text)
    while index < length:
        if text[index] == "`":
            end = index
            while end < length and text[end] == "`":
                end += 1
            ticks = text[index:end]
            close = text.find(ticks, end)
            if close != -1:
                index = close + len(ticks)
                continue
            out.append(ticks)
            index = end
        else:
            out.append(text[index])
            index += 1
    return "".join(out)


def _rendered_text(text):
    """Return page text with fenced code, HTML comments and inline code removed."""
    lines = []
    fence = None
    for line in text.splitlines(keepends=True):
        if fence:
            closing = re.match(r"^ {0,3}" + re.escape(fence[0]) + "{" + str(len(fence)) + r",}[ \t]*(?:\r?\n)?$", line)
            if closing:
                fence = None
            lines.append("\n" if line.endswith("\n") else "")
            continue
        opening = _FENCE_RE.match(line)
        if opening:
            fence = opening.group(1)
            lines.append("\n" if line.endswith("\n") else "")
            continue
        lines.append(line)
    rendered = _HTML_COMMENT_RE.sub("", "".join(lines))
    return _strip_inline_code(rendered)


def _reference_label(label):
    return " ".join(label.split()).casefold()


def page_link_targets(text):
    """Return the set of rendered link targets in a Markdown page's text."""
    rendered = _rendered_text(text)
    references = {}
    for match in _REF_DEF_RE.finditer(rendered):
        label = _reference_label(match.group(1))
        target = match.group(2) if match.group(2) is not None else match.group(3)
        references.setdefault(label, target)
    rendered = _REF_DEF_RE.sub("", rendered)
    targets = set()
    for match in _INLINE_LINK_RE.finditer(rendered):
        targets.add(match.group(1) if match.group(1) is not None else match.group(2))
    for match in _REF_LINK_RE.finditer(rendered):
        label = _reference_label(match.group(2) or match.group(1))
        if label in references:
            targets.add(references[label])
    for match in _SHORTCUT_REF_RE.finditer(rendered):
        label = _reference_label(match.group(1))
        if label in references:
            targets.add(references[label])
    targets.update(match.group(1) for match in _HTML_LINK_RE.finditer(rendered))
    return targets


def _references_root_document(target, name, repo_url, page_path=None):
    """Return True when a link target names this repository's root document."""
    path = target.split("#", 1)[0].split("?", 1)[0]
    if path == name:
        return True
    if path and "://" not in path and not path.startswith(("/", "mailto:")) and page_path:
        base = posixpath.dirname(page_path)
        if posixpath.normpath(posixpath.join(base, path)) == name:
            return True
    repo = (repo_url or "").rstrip("/")
    return bool(repo) and path.startswith(repo + "/blob/") and path.endswith("/" + name)


def unlinked_root_documents(config_path):
    """Return messages for root documents that no page under docs_dir links to."""
    config_path = Path(config_path)
    project = tomllib.loads(config_path.read_text(encoding="utf-8"))["project"]
    docs_dir = config_path.parent / project.get("docs_dir", "docs")
    repo_url = project.get("repo_url", "")
    root_docs = [name for name in ROOT_DOCUMENTS if (config_path.parent / name).is_file()]
    linked = {name: False for name in root_docs}
    for page in docs_dir.rglob("*.md"):
        page_path = page.relative_to(config_path.parent).as_posix()
        targets = page_link_targets(page.read_text(encoding="utf-8"))
        for name in root_docs:
            if not linked[name] and any(_references_root_document(target, name, repo_url, page_path) for target in targets):
                linked[name] = True
    return [
        f"{config_path}: root document '{name}' is not linked from any page in {docs_dir}"
        for name in root_docs
        if not linked[name]
    ]


def main(argv):
    config_path = argv[0] if argv else "zensical.toml"
    try:
        problems = missing_pages(config_path) + unlinked_root_documents(config_path)
    except (OSError, KeyError, tomllib.TOMLDecodeError) as error:
        print(f"{config_path}: cannot read config: {error!r}", file=sys.stderr)
        return 2
    for problem in problems:
        print(problem, file=sys.stderr)
    return 1 if problems else 0


class CheckDocsNavTests(unittest.TestCase):
    def run_main(self, toml, pages=(), page_text=None, root_files=None):
        with tempfile.TemporaryDirectory() as root:
            page_text = page_text or {}
            for page in pages:
                path = Path(root, "docs", page)
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(page_text.get(page, "# Page\n"), encoding="utf-8")
            for name, text in (root_files or {}).items():
                Path(root, name).parent.mkdir(parents=True, exist_ok=True)
                Path(root, name).write_text(text, encoding="utf-8")
            Path(root, "zensical.toml").write_text(toml, encoding="utf-8")
            stderr = io.StringIO()
            with contextlib.redirect_stderr(stderr):
                code = main([str(Path(root, "zensical.toml"))])
            return code, stderr.getvalue()

    def test_repository_config_passes(self):
        config = Path(__file__).resolve().parents[2] / "zensical.toml"
        self.assertEqual(main([str(config)]), 0)

    def test_missing_page_in_a_section_fails_and_is_named(self):
        toml = '[project]\nnav = [{ "Home" = "index.md" }, { "Guides" = [{ "Setup" = "guides/setup.md" }] }]\n'
        code, stderr = self.run_main(toml, pages=["index.md"])
        self.assertEqual(code, 1)
        self.assertIn("'Setup' -> guides/setup.md", stderr)

    def test_urls_anchors_and_plain_strings_resolve(self):
        toml = ('[project]\ndocs_dir = "docs"\nnav = ["index.md", { "Setup" = "guides/setup.md#install" },'
                ' { "Repo" = "https://github.com/jesse-slaton/powershell-utilities" }]\n')
        self.assertEqual(self.run_main(toml, pages=["index.md", "guides/setup.md"]), (0, ""))

    def test_target_outside_docs_dir_fails_even_if_the_file_exists(self):
        toml = '[project]\nnav = [{ "Readme" = "../README.md" }, { "Sneaky" = "guides/../../x.md" }]\n'
        with tempfile.TemporaryDirectory() as root:
            Path(root, "docs", "guides").mkdir(parents=True)
            Path(root, "README.md").write_text("# Readme\n", encoding="utf-8")
            Path(root, "x.md").write_text("# X\n", encoding="utf-8")
            Path(root, "zensical.toml").write_text(toml, encoding="utf-8")
            stderr = io.StringIO()
            with contextlib.redirect_stderr(stderr):
                code = main([str(Path(root, "zensical.toml"))])
        self.assertEqual(code, 1)
        self.assertIn("'Readme' -> ../README.md: outside", stderr.getvalue())
        self.assertIn("'Sneaky' -> guides/../../x.md: outside", stderr.getvalue())

    def test_symlinked_page_inside_docs_dir_passes(self):
        with tempfile.TemporaryDirectory() as root:
            Path(root, "docs").mkdir()
            Path(root, "real.md").write_text("# Real\n", encoding="utf-8")
            Path(root, "docs", "linked.md").symlink_to(Path(root, "real.md"))
            Path(root, "zensical.toml").write_text('[project]\nnav = ["linked.md"]\n', encoding="utf-8")
            self.assertEqual(main([str(Path(root, "zensical.toml"))]), 0)

    def test_unreadable_config_exits_2(self):
        self.assertEqual(self.run_main("not toml = = 1\n")[0], 2)

    def test_root_document_not_linked_fails_and_is_named(self):
        toml = '[project]\nnav = ["index.md"]\n'
        with tempfile.TemporaryDirectory() as root:
            Path(root, "docs").mkdir()
            Path(root, "docs", "index.md").write_text("# Home\n", encoding="utf-8")
            Path(root, "STANDARDS.md").write_text("# Standards\n", encoding="utf-8")
            Path(root, "zensical.toml").write_text(toml, encoding="utf-8")
            stderr = io.StringIO()
            with contextlib.redirect_stderr(stderr):
                code = main([str(Path(root, "zensical.toml"))])
        self.assertEqual(code, 1)
        self.assertIn("'STANDARDS.md' is not linked", stderr.getvalue())

    def test_root_document_linked_from_a_page_passes(self):
        toml = '[project]\nrepo_url = "https://github.com/o/r"\nnav = ["index.md"]\n'
        root_files = {"STANDARDS.md": "# Standards\n"}
        code, stderr = self.run_main(
            toml, pages=["index.md"],
            page_text={"index.md": '# Home\n\n[standard](https://github.com/o/r/blob/main/STANDARDS.md "Standards")\n'},
            root_files=root_files,
        )
        self.assertEqual((code, stderr), (0, ""))

    def test_root_document_link_requires_this_repositories_blob_url(self):
        toml = '[project]\nrepo_url = "https://github.com/o/r"\nnav = ["index.md"]\n'
        code, stderr = self.run_main(
            toml, pages=["index.md"],
            page_text={"index.md": "# Home\n\n[standard](https://github.com/other/r/blob/main/STANDARDS.md)\n"},
            root_files={"STANDARDS.md": "# Standards\n"},
        )
        self.assertEqual(code, 1)
        self.assertIn("'STANDARDS.md' is not linked", stderr)

    def test_root_document_markdown_destination_forms_pass(self):
        toml = '[project]\nrepo_url = "https://github.com/o/r"\nnav = ["guides/index.md"]\n'
        link_forms = [
            '[s](https://github.com/o/r/blob/main/STANDARDS.md "Standards")',
            "[s](<https://github.com/o/r/blob/main/STANDARDS.md>)",
            '[s](<../../STANDARDS.md> "Standards")',
            '[s][ref]\n\n[ref]: <https://github.com/o/r/blob/main/STANDARDS.md> "Standards"',
            "[s][ref]\n\n[ref]: ../../STANDARDS.md 'Standards'",
            "[ref][]\n\n[ref]: https://github.com/o/r/blob/main/STANDARDS.md",
        ]
        root_files = {"STANDARDS.md": "# Standards\n"}
        for link in link_forms:
            with self.subTest(link=link):
                code, stderr = self.run_main(
                    toml, pages=["guides/index.md"],
                    page_text={"guides/index.md": f"# Guides\n\n{link}\n"},
                    root_files=root_files,
                )
                self.assertEqual((code, stderr), (0, ""))

    def test_unrendered_markdown_does_not_count_as_a_link(self):
        toml = '[project]\nrepo_url = "https://github.com/o/r"\nnav = ["index.md"]\n'
        bodies = [
            "# Home\n\n```markdown\n[standard](https://github.com/o/r/blob/main/STANDARDS.md)\n```\n",
            "# Home\n\n~~~\n[standard](https://github.com/o/r/blob/main/STANDARDS.md)\n~~~\n",
            "# Home\n\n<!-- [standard](https://github.com/o/r/blob/main/STANDARDS.md) -->\n",
            "# Home\n\n`[standard](https://github.com/o/r/blob/main/STANDARDS.md)`\n",
            "# Home\n\n[standard]: https://github.com/o/r/blob/main/STANDARDS.md\n",
        ]
        for body in bodies:
            with self.subTest(body=body):
                code, stderr = self.run_main(
                    toml, pages=["index.md"], page_text={"index.md": body},
                    root_files={"STANDARDS.md": "# Standards\n"},
                )
                self.assertEqual(code, 1)
                self.assertIn("'STANDARDS.md' is not linked", stderr)

    def test_used_reference_definition_counts_as_a_link(self):
        toml = '[project]\nrepo_url = "https://github.com/o/r"\nnav = ["index.md"]\n'
        code, stderr = self.run_main(
            toml, pages=["index.md"],
            page_text={"index.md": "# Home\n\n[the standard][standard]\n\n[standard]: https://github.com/o/r/blob/main/STANDARDS.md\n"},
            root_files={"STANDARDS.md": "# Standards\n"},
        )
        self.assertEqual((code, stderr), (0, ""))

    def test_relative_link_to_a_txt_root_document_resolves(self):
        toml = '[project]\nnav = ["index.md", { "Guides" = "guides/index.md" }]\n'
        with tempfile.TemporaryDirectory() as root:
            Path(root, "docs", "guides").mkdir(parents=True)
            Path(root, "docs", "index.md").write_text("# Home\n", encoding="utf-8")
            Path(root, "docs", "guides", "index.md").write_text(
                "# Guides\n\n[external](../../EXTERNAL_REPOS.txt)\n",
                encoding="utf-8",
            )
            Path(root, "EXTERNAL_REPOS.txt").write_text("# External\n", encoding="utf-8")
            Path(root, "zensical.toml").write_text(toml, encoding="utf-8")
            self.assertEqual(main([str(Path(root, "zensical.toml"))]), 0)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
