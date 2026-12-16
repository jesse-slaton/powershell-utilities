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

## Check your changes

The pull request check runs three commands. Run them before you push:

```bash
python3 -m unittest Tools/Docs/check_docs_nav.py
python3 Tools/Docs/check_docs_nav.py
.venv-docs/bin/zensical build --strict
```

`zensical build --strict` fails on a broken link or anchor, but it does not fail on a nav entry
whose page is missing. `check_docs_nav.py` covers that case.

The site is published to GitHub Pages from `main` after each merge. A local build leaves out
`site_url`, which the workflow sets from the repository name, so the local sitemap is empty.
