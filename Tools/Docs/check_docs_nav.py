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


def page_link_targets(text):
    """Return the set of link targets in a Markdown page's text."""
    targets = set()
    targets.update(match.group(1) for match in re.finditer(r"\]\(([^)\s]+)\)", text))
    targets.update(match.group(1) for match in re.finditer(r"^\s*\[[^\]]*\]:\s*(\S+)", text, re.MULTILINE))
    targets.update(match.group(1) for match in re.finditer(r"""<a\b[^>]*\bhref=["']([^"']+)["']""", text))
    return targets


def _references_root_document(target, name):
    """Return True when a link target names the root document as a path segment."""
    path = target.split("#", 1)[0].split("?", 1)[0]
    return path == name or path.endswith("/" + name)


def unlinked_root_documents(config_path):
    """Return messages for root documents that no page under docs_dir links to."""
    config_path = Path(config_path)
    project = tomllib.loads(config_path.read_text(encoding="utf-8"))["project"]
    docs_dir = config_path.parent / project.get("docs_dir", "docs")
    targets = set()
    for page in docs_dir.rglob("*.md"):
        targets |= page_link_targets(page.read_text(encoding="utf-8"))
    problems = []
    for name in ROOT_DOCUMENTS:
        if not (config_path.parent / name).is_file():
            continue
        if not any(_references_root_document(target, name) for target in targets):
            problems.append(f"{config_path}: root document '{name}' is not linked from any page in {docs_dir}")
    return problems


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
    def run_main(self, toml, pages=()):
        with tempfile.TemporaryDirectory() as root:
            for page in pages:
                path = Path(root, "docs", page)
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("# Page\n", encoding="utf-8")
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
        toml = '[project]\nnav = ["index.md"]\n'
        with tempfile.TemporaryDirectory() as root:
            Path(root, "docs").mkdir()
            Path(root, "docs", "index.md").write_text(
                "# Home\n\n[standard](https://github.com/o/r/blob/main/STANDARDS.md)\n",
                encoding="utf-8",
            )
            Path(root, "STANDARDS.md").write_text("# Standards\n", encoding="utf-8")
            Path(root, "zensical.toml").write_text(toml, encoding="utf-8")
            self.assertEqual(main([str(Path(root, "zensical.toml"))]), 0)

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
