# Getting started

This guide shows what you need, how to get the code, and how to run a script, load a function
library, or import a module. It ends with where to find help for each command.

## Requirements

- **PowerShell 7.0 or later** for almost everything. Many scripts state it with
  `#Requires -Version 7.0`. Scripts without a `#Requires` line target PowerShell 7 too. The
  [migration inventory](https://github.com/jesse-slaton/powershell-utilities/blob/main/MIGRATION.md)
  records how each script was checked for it. Every module manifest asks for 7.0, except `DisaStig`,
  `RemoteTarget` and `SettingsBackup`, which ask for 5.1, and `AgentContract`, which asks for 7.4.
- **Windows PowerShell 5.1** for the PowerSTIG tools only: `Invoke-PowerStigAudit.ps1`,
  `Set-DisaStigSettings.ps1` and the `DisaStig` module they import. These scripts declare both
  `#Requires -Version 5.1` and `#Requires -PSEdition Desktop`, so PowerShell 7 refuses to run
  them. See [Baseline audits](baseline-audit.md).
- **Windows** for most scripts. The `.NOTES` section of each script's help says what else it
  needs, such as administrator rights, RSAT, Office or a vendor agent.

## Get the code

The modules are not published to a gallery. Clone the repository and work from the clone:

```bash
git clone https://github.com/jesse-slaton/powershell-utilities.git
cd powershell-utilities
```

The repository has four main folders, plus `docs/` for this site. The diagram shows what each holds and how they relate.

```mermaid
flowchart LR
  scripts["Scripts: one folder per category"]
  modules["Modules: one folder per module"]
  tests["Tests: Pester tests and repository checks"]
  tools["Tools: git hooks, pattern gate, docs generator, lint tools"]
  docs["docs: this site"]
  scripts -->|"a few import a module"| modules
  tests -->|"behavior tests in Tests/Unit"| scripts
  tests -->|"behavior tests in Tests/Unit"| modules
  tools -->|"reference pages from the help"| docs
```

- `Scripts/<Category>/` holds the scripts, grouped as in the
  [reference](../reference/index.md).
- `Modules/<Name>/` holds one module per folder. See
  [module structure](contributing.md#module-structure).
- `Tests/` holds the Pester suite. `Tests/Unit/` holds the behavior tests, one file per script or
  module.
- `Tools/` holds the pre-commit hook, the pattern gate (`Test-ScriptPatterns.ps1`), the reference
  page generator (`Tools/Docs/`) and the pinned Markdown linter (`Tools/Lint/`).

## Run a script

Read a script's help before you run it. The help says what the script reads or changes, and
whether it supports `-WhatIf`.

```powershell
Get-Help ./Scripts/Network/Get-TimeZoneConfiguration.ps1 -Full
./Scripts/Network/Get-TimeZoneConfiguration.ps1
```

Quote a path that has a space:

```powershell
Get-Help './Scripts/General/DSQuery Shortcut.ps1' -Full
```

The scripts that import a module (the baseline audit scripts) load it from `../../Modules/`
relative to the script. Copy the module folder too if you copy such a script elsewhere.

## Load a function library

Some scripts only define a function. Their synopsis starts with "Defines", for example
`ConvertTo-TextCase.ps1`. Dot-source the script to define its functions in your session, then call one:

```powershell
. ./Scripts/General/ConvertTo-TextCase.ps1
ConvertTo-TextCase 'JOHN SMITH' -Case Proper
```

## Import a module

Import a module from the clone by its manifest:

```powershell
Import-Module ./Modules/MsiTools/MsiTools.psd1
Get-Command -Module MsiTools
```

To import it by name, copy its folder into a folder on `$env:PSModulePath`, then run
`Import-Module MsiTools`. Some commands also answer to an older name through an alias, for
example `Colorize-MsiLog`. `Get-Command -Module <Name>` lists them.

## Output folders

A script writes its output where its help says. When a script takes a `-Path` or `-OutputPath`
parameter, that folder wins:

```powershell
New-Item -ItemType Directory -Path C:\Audit -Force
./Scripts/System/Invoke-HardeningKittyAudit.ps1 -Benchmark CIS -OutputPath C:\Audit\cis.json
```

The output folder must exist before the script runs.

For scripts that use the [SupportPath](../reference/modules/SupportPath/index.md) module's
`Resolve-SupportPath`, when no parameter names a folder the folder comes from the machine
`SUPPORT_PATH` (or `SUPPORT_LOGS_PATH` for logs). One script sets it (its page is in the
[reference](../reference/index.md), under General):

```powershell
./Scripts/General/Initialize-SupportPath.ps1 -Path D:\Support
```

When neither a parameter nor the machine variable names a folder, those scripts fall back to the
TEMP folder: the machine TEMP when it runs as SYSTEM, otherwise the user TEMP. Other scripts may
write elsewhere; for example `Invoke-OfficeLanguagePackDialog.ps1` writes `configure.xml` in the
current directory. Check each script's help for its output location.

## Find help

- In the shell, run `Get-Help <path> -Full` for a script, or `Get-Help <Command> -Full` for a
  module command after you import the module.
- `Get-Help <name> -Online` opens the command's reference page in your browser: the first `.LINK`
  of every script and exported function is its page URL. For example,
  `Get-Help ./Scripts/System/Get-LoadAvg.ps1 -Online`. It works for a module command after you
  import the module, for a dot-sourced function, and for a script run by path.
- On this site, the [reference](../reference/index.md) has one page per script and per exported
  module command. It is generated from the same comment-based help.
- Scripts that were removed are listed in
  [ARCHIVED.md](https://github.com/jesse-slaton/powershell-utilities/blob/main/ARCHIVED.md), with
  the reason and the commit to restore each one from.
- To report a vulnerability, follow
  [SECURITY.md](https://github.com/jesse-slaton/powershell-utilities/blob/main/SECURITY.md).
