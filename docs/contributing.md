# Contributing to the documentation

Pages are Markdown files under `docs/`, listed in the `nav` of `zensical.toml`. A page that is
not in the nav is not linked from the site.

## Build the site locally

The site uses [Zensical](https://zensical.org/) and needs Python 3.12 or later. From the
repository root:

```bash
python3 -m venv .venv-docs
.venv-docs/bin/pip install --require-hashes -r requirements-docs.txt
.venv-docs/bin/zensical serve
```

`zensical serve` builds the site and serves it at `http://localhost:8000`, rebuilding when a
file changes. On Windows, use `.venv-docs\Scripts` in place of `.venv-docs/bin`. The `.venv-docs`
folder and the `site/` output folder are ignored by git.

## Regenerate the reference pages

Every page under `docs/reference/`, and the Reference entry of the nav between the
`reference-nav` marker lines in `zensical.toml`, is generated from the comment-based help in
`Scripts/` and `Modules/`. Do not edit them by hand: change the help, then run (PowerShell 7):

```bash
pwsh -NoProfile -File Tools/Docs/Build-ReferenceDocs.ps1
```

The generator only parses the source; it never imports or runs a script. It stops with the path
of any file whose help has no `.SYNOPSIS`, and warns about weaker gaps such as a parameter with
no `.PARAMETER` text. `.reference-docs.psd1` at the repository root holds its settings. A page
URL follows from the file path: `reference/scripts/<Category>/<Name>/` for a script and
`reference/modules/<Module>/<Function>/` for a module function.

The first `.LINK` of each script and exported function is that page's URL (`SiteUrl` in
`.reference-docs.psd1`), so `Get-Help <name> -Online` opens it; other `.LINK` lines follow it. A
function library's functions share the library's page URL. After adding or renaming a command,
run `pwsh -NoProfile -File Tools/Docs/Build-ReferenceDocs.ps1 -FixLinks`, which sets the link and
regenerates the pages.

## Check your changes

The pull request check runs four commands. Run them before you push:

```bash
python3 -m unittest Tools/Docs/check_docs_nav.py
python3 Tools/Docs/check_docs_nav.py
pwsh -NoProfile -File Tools/Docs/Build-ReferenceDocs.ps1 -Check
.venv-docs/bin/zensical build --strict
```

The `-Check` run fails when a reference page or the nav no longer matches the help, or a first
`.LINK` is not the page URL.

`zensical build --strict` fails on a broken link or anchor, but it does not fail on a nav entry
whose page is missing. `check_docs_nav.py` covers that case.

The site is published to GitHub Pages from `main` after each merge. A local build leaves out
`site_url`, which the workflow sets from the repository name, so the local sitemap is empty.
