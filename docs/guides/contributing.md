# Contributing code

This guide covers how to change a script or a module and which checks a change must pass. The
coding rules are in
[STANDARDS.md](https://github.com/jesse-slaton/powershell-utilities/blob/main/STANDARDS.md), with
how each rule is checked. This guide links to it and does not repeat it. For pages on this site,
see [Contributing to the documentation](../contributing.md).

## Set up

Install the pinned test modules, Pester 5.6.1 and PSScriptAnalyzer 1.23.0, from the repository
root in PowerShell 7:

```powershell
. ./Tests/Install-TestDependencies.ps1
```

The installer uses `Install-PSResource`, which ships with PowerShell 7.4. On 7.0 to 7.3, install
the `Microsoft.PowerShell.PSResourceGet` module first.

An optional pre-commit hook checks staged files before each commit. Install it once per clone:

```powershell
pwsh -NoProfile -File Tools/Install-GitHooks.ps1
```

Work on a branch. Changes reach `main` only through a pull request.

## What a change needs

- Code that follows
  [STANDARDS.md](https://github.com/jesse-slaton/powershell-utilities/blob/main/STANDARDS.md).
- Comment-based help for every script and every exported function. `Analyze-HelpCoverage.ps1`
  grades it, and the Pester suite fails on any file outside `Tests/` graded below Complete.
- Behavior tests in `Tests/Unit/<Name>.Tests.ps1`. Add a new test file to the `rest` list in
  `Tests/shards.psd1`. [Tests/README.md](https://github.com/jesse-slaton/powershell-utilities/blob/main/Tests/README.md)
  explains how to write one without running the script under test.
- Current reference pages. After a help change, run
  `pwsh -NoProfile -File Tools/Docs/Build-ReferenceDocs.ps1` and commit the pages it writes.

## Module structure

Every module under `Modules/` has the same parts. `Tests/Modules.Tests.ps1` checks them: the
layout, the manifest, the import, and that the module exports exactly what its manifest declares.

```mermaid
flowchart LR
  manifest["Name.psd1: manifest"] -->|"RootModule"| loader["Name.psm1: loader"]
  loader -->|"dot-sources first"| private["Private/*.ps1: helpers, never exported"]
  loader -->|"then dot-sources"| public["Public/Verb-Noun.ps1: one function per file"]
  public -->|"Export-ModuleMember"| exported["Exported commands and aliases"]
  manifest -->|"FunctionsToExport, AliasesToExport"| exported
```

- The manifest names the loader as its `RootModule` and lists the exported functions and aliases
  by name, with no wildcard.
- The loader dot-sources every `Private/*.ps1` file, then every `Public/*.ps1` file, and exports
  the public functions.
- Each `Public/` file holds one function and is named after it. To add a command, add its file
  and add its name to `FunctionsToExport`.
- Every module declares PowerShell 7.0 and the Core edition, except `DisaStig`, which declares
  Windows PowerShell 5.1 and the Desktop edition for the PowerSTIG audit.

## Run the checks locally

`.gates.toml` lists the local gate. Run these from the repository root before you push. A step
whose tool is not installed is skipped by the gate. CI runs every check below except
`actionlint`, which runs locally only, so run it whenever you change a workflow.

| Step | Command | What it checks |
| --- | --- | --- |
| Pester | `Invoke-Pester ./Tests` after the installer above | The whole suite, including the parse, analyzer, standards, encoding and help checks |
| Pattern gate | `pwsh -NoProfile -File ./Tools/Test-ScriptPatterns.ps1` | The AST rules in `.pattern-gate.toml` |
| Spelling | `typos --config .typos.toml --format brief` | Spelling in every text file |
| Markdown | `Tools/Lint/node_modules/.bin/markdownlint-cli2 "**/*.[mM][dD]"` | Markdown structure, with `.markdownlint-cli2.jsonc` |
| Reference pages | `pwsh -NoProfile -File ./Tools/Docs/Build-ReferenceDocs.ps1 -Check` | The reference pages match the help |
| Docs nav | `python3 -m unittest Tools/Docs/check_docs_nav.py && python3 Tools/Docs/check_docs_nav.py` | Every nav entry has a page |
| Workflows | `actionlint` | The GitHub Actions workflow files (local only; CI does not run it) |

Install the pinned Markdown linter with `npm ci --prefix Tools/Lint`, which needs Node.js 22 or
later. The versions of `typos` and `markdownlint-cli2` are pinned in `.lint-tools.toml`. The
strict site build runs in CI only. To run it locally, see
[Contributing to the documentation](../contributing.md#check-your-changes).

## Pull request checks

Every pull request runs the workflows below. Three checks are required before a merge to `main`:
**Pester (PowerShell 7)**, **gitleaks** and **Build site**. They are drawn with a thick border.

```mermaid
flowchart LR
  pr["Pull request"] --> test["Test workflow"]
  pr --> docsflow["Docs workflow"]
  pr --> leaks["Gitleaks workflow"]
  pr --> meta["PR labels and PR milestone workflows"]
  test --> shards["Pester shards: git-hooks, standards, rest"]
  shards --> p7["Pester (PowerShell 7)"]
  test --> p51["Pester (Windows PowerShell 5.1)"]
  test --> others["Pattern check, Text characters, Text check, PSScriptAnalyzer"]
  docsflow --> build["Build site"]
  leaks --> gl["gitleaks"]
  p7 --> merge{"Squash merge to main"}
  build --> merge
  gl --> merge
  merge --> deploy["Deploy site to GitHub Pages"]
  classDef required stroke-width:4px
  class p7,build,gl required
```

- **Pester (PowerShell 7)** passes only when all three Pester shards pass. The shards run the
  test files listed in `Tests/shards.psd1` on Windows.
- **Build site** runs the docs nav check and its tests, the reference page drift check, and
  `zensical build --strict`.
- **gitleaks** scans the new commits of the pull request for credentials. It runs the copy of
  the workflow on the base branch, so a pull request cannot change its own scan.
- The other jobs report on every pull request but do not block a merge. **Pester (Windows
  PowerShell 5.1)** runs the PowerSTIG script tests on a real 5.1 host. **Pattern check (AST
  rules)**, **Text characters (no emoji)** and **Text check (spelling, Markdown structure)** run
  the same checks as the local gate. **PSScriptAnalyzer (informational)** lists analyzer
  warnings and runs the layout rules again, so a violation names its file and rule.
- The PR labels and PR milestone workflows copy labels and the milestone from the issues the
  pull request body references, such as `Closes #12` or `Part of #12`. They never block a merge.
- After the merge, the Docs workflow publishes the site to GitHub Pages from `main`.

The `main` branch also requires one approving review, resolved review threads and signed
commits, and it accepts squash merges only.
