# PowerShell coding standard

This file is the coding standard for every PowerShell file in this repository (`.ps1`, `.psm1`,
`.psd1`). It applies to new and changed code. Untouched legacy files are tracked in a baseline
(rule 14) and are brought into line when a PR edits them.

Contents: [Scope](#scope) | [Related standards](#related-standards) | [1 File names](#1-file-names) | [2 Indentation](#2-indentation) | [3 Output streams](#3-output-streams) | [4 Legacy APIs](#4-legacy-apis) | [5 Module management](#5-module-management) | [6 Aliases](#6-aliases-and-positional-parameters) | [7 Errors](#7-errors) | [8 Header](#8-header) | [9 Strict mode](#9-strict-mode) | [10 Braces and whitespace](#10-braces-and-whitespace) | [11 Casing](#11-casing) | [12 Encoding](#12-encoding-and-line-endings) | [13 switch vs if](#13-branching-switch-vs-if) | [Output folders](#output-folders) | [Remote targets](#remote-targets) | [Agent-callable scripts](#agent-callable-scripts) | [14 Enforcement](#14-enforcement)

## Scope

`Tests/**` is exempt from rule 1 (Pester needs `<Name>.Tests.ps1`) and from all of rule 8 (the
header rules, including help, which the
[Comment-based help standard](./README.md#comment-based-help-standard) already exempts). Fixture
files under `Tests/Fixtures/`, and files a test writes, are exempt from every rule except rule 12,
because a fixture may need to break a rule on purpose but must never be UTF-16
(`Tests/Encoding.Tests.ps1` checks every tracked file). The exemptions are implemented in #152.

## Related standards

These are not repeated here:

- Comment-based help: [Comment-based help standard](./README.md#comment-based-help-standard) (#54).
- Module layout and manifests: [Module layout standard](./README.md#module-layout-standard) (#40),
  enforced by `Tests/Modules.Tests.ps1`.

## About the checks

Every rule below names the check that enforces it. The checks landed in four parts of #151:

1. #152: the baseline mechanism, the extended `PSScriptAnalyzerSettings.psd1` (it already exists
   and carries the compatibility rules CI uses), whitespace, brace and indentation rules,
   line endings, `.editorconfig`, `.gitattributes`, and the scope exemptions.
2. #153: streams, aliases, errors and header rules.
3. #154: custom AST rules (an AST rule reads the parsed script, so it can check what the stock
   analyzer cannot): legacy APIs, module management, `switch` vs `if`.
4. #155: file-name, strict-mode and casing checks.

\#156 added the comment-based help grade to the gate, so every rule has a running check.

## 1. File names

Rule: name each script `Verb-Noun.ps1`. The verb is an approved verb, the noun is a singular
PascalCase noun. `-Sensor` and `-Package` are the only allowed suffixes after the noun. No
spaces, no underscores.

```powershell
Get-InstalledSoftware.ps1           # good
Get-AttachedMonitorInfo-Sensor.ps1  # good: -Sensor suffix
get_installed_softwares.ps1         # bad: underscores, lower case, plural noun
Fetch-Data.ps1                      # bad: Fetch is not an approved verb
```

Two kinds of file have another name (#395):

- A file in a module's `Private/` folder with more than one function may have a PascalCase noun that
  says what its helpers are for, such as `PathHelpers.ps1`. With one function, it has the name of
  that function.
- `.build.ps1` in the repository root, because Invoke-Build looks for that name.

Rule 1a: approved verbs are required in both places, function names and file names. The file-name
check takes the part before the first hyphen and tests it against `(Get-Verb).Verb`.

Why: `Verb-Noun` names are what PowerShell users expect, they sort and tab-complete predictably, and
they match the function inside. Spaces and underscores break quoting and the naming convention.
Approved verbs are checked twice because PSScriptAnalyzer only inspects function definitions and
never looks at file names.

How it is checked:

- File name (Verb-Noun, approved verb, allowed suffixes only, and the two exceptions): a custom check
  in `Tests/Test-PowerShellStandards.ps1` (#155), with `Tests/**` exempt.
- Function names: PSScriptAnalyzer `PSUseApprovedVerbs`, run by `Tests/Test-PowerShellStandards.ps1`
  (#152).

## 2. Indentation

Rule: 4 spaces per level, no tabs. A pipeline continuation line is indented one extra level.

```powershell
Get-CimInstance -ClassName Win32_Service |
    Where-Object { $_.State -eq 'Running' } |
    Select-Object -Property Name, StartMode
```

Why: one indentation width keeps diffs small and the code readable in every editor, and tabs render
at different widths. The continuation indent shows which lines belong to one statement.

How it is checked: PSScriptAnalyzer `PSUseConsistentIndentation` with spaces and size 4, which
also flags tab-indented lines, run by `Tests/Test-PowerShellStandards.ps1` (#152).
`.editorconfig` sets the same width in editors.

## 3. Output streams

Rule: `Write-Host` is banned.

- Data goes to the pipeline (implicit output or `Write-Output`).
- Diagnostics go to `Write-Verbose`.
- Problems go to `Write-Warning` or `Write-Error`.
- Long runs report with `Write-Progress`.
- Logs go through `Modules/SearchableLog`: `Initialize-LogSession` then `Write-Log`. It writes one
  plain-ASCII line per entry to a file and the matching stream. `Start-Transcript` is allowed only
  for interactive troubleshooting, because a transcript copies console text unfiltered.

```powershell
Write-Host "Found $count disks"                      # bad
Write-Verbose "Found $count disks"                    # good: diagnostics
[pscustomobject]@{ Name = $name; Free = $free }       # good: data
```

Why: `Write-Host` bypasses the pipeline, so callers cannot capture, redirect, filter or test its
output, and a script that prints instead of returning objects cannot be composed with other
commands. Separate streams let the caller choose what to see.

How it is checked: PSScriptAnalyzer `PSAvoidUsingWriteHost`, run by
`Tests/Test-PowerShellStandards.ps1` (#153). For log content, `Tests/TextCharacters.Tests.ps1`
rejects non-ASCII in tracked files, and `Tests/Unit/SearchableLog.Tests.ps1` pins the entry layout,
the sanitizer, the stream mapping and the rotation (#193, #194).

## 4. Legacy APIs

Rule: these are banned. Each check message names the replacement.

| Banned | Use instead |
| --- | --- |
| `Get-WmiObject`, `Remove-WmiObject`, `Set-WmiInstance`, `Invoke-WmiMethod`, `Register-WmiEvent`, `[wmi]`, `[wmiclass]`, `[wmisearcher]` | `Get-CimInstance`, `Set-CimInstance`, `New-CimInstance` (`Set-WmiInstance` creating an instance), `Remove-CimInstance`, `Invoke-CimMethod`, `Register-CimIndicationEvent` (for `Register-WmiEvent`) |
| `Net.WebClient`, `HttpWebRequest` | `Invoke-RestMethod`, `Invoke-WebRequest` |
| `New-Object PSObject` followed by `Add-Member` | `[pscustomobject]@{ ... }` |
| `wmic`, `reg.exe`, `net.exe` where a cmdlet exists | the matching cmdlet (`Get-CimInstance`, `Get-ItemProperty`, `Get-SmbShare`, and so on) |
| `Invoke-Expression` | a direct call, `&`, or a parameter; allowed only with a justified suppression (below) |
| `[Reflection.Assembly]::LoadWithPartialName` | `Add-Type -AssemblyName` |

```powershell
# bad
$os = Get-WmiObject -Class Win32_OperatingSystem
# good
$os = Get-CimInstance -ClassName Win32_OperatingSystem
```

Suppressing `Invoke-Expression` takes a `SuppressMessage` attribute with a written justification.
Use this exact form (the attribute goes on the function or script `param` block):

```powershell
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingInvokeExpression', '',
    Justification = 'The command text comes from the signed vendor manifest, not from user input.')]
```

An empty or missing `Justification` is still a violation. The stock `PSAvoidUsingInvokeExpression`
at Error flags the call, but it accepts a suppression with no `Justification`, so the custom rule
in #154 also enforces a non-empty one.

Why: the WMI cmdlets are Windows PowerShell only and are removed in PowerShell 7; CIM works in
both. `WebClient` and `HttpWebRequest` are superseded and need far more code than the web
cmdlets. `Add-Member` on a bare object is slow and verbose next to a `[pscustomobject]` literal.
The old command-line tools return text that must be parsed, where cmdlets return objects.
`Invoke-Expression` runs a string as code, which is a code-injection risk. `LoadWithPartialName`
loads whichever assembly version it finds first.

How it is checked:

- A custom AST rule that names the replacement, run by `Tests/Test-PowerShellStandards.ps1`
  (#154). It covers the WMI cmdlets, the `[wmi]`, `[wmiclass]` and `[wmisearcher]` accelerators,
  `WebClient` and `HttpWebRequest`, and `LoadWithPartialName`.
- `Invoke-Expression`: PSScriptAnalyzer `PSAvoidUsingInvokeExpression`, plus a custom rule that
  accepts it only with a `SuppressMessage` attribute carrying a non-empty `Justification`.

## 5. Module management

Rule: install and update modules with PSResourceGet (`Install-PSResource`, `Find-PSResource`,
`Update-PSResource`, `Get-InstalledPSResource`).

- PSResourceGet ships with PowerShell 7.4 and later. On PowerShell 7.0 to 7.3 it is a host
  prerequisite: install the `Microsoft.PowerShell.PSResourceGet` module once, by hand, before
  running the script. A script does not bootstrap it; when `Install-PSResource` is missing on
  PowerShell 7 it stops with an error that names the module, as
  `Tests/Install-TestDependencies.ps1` does.

- PowerShellGet v2 (`Find-Module`, `Update-Module`) is banned for new and changed code since #145
  dropped Windows PowerShell 5.1. `Install-Module` is banned too, with one narrow exception: the
  PowerSTIG audit (#256) runs on Windows PowerShell 5.1, which does not ship PSResourceGet, so its
  DisaStig install helper may fall back to `Install-Module` when `Install-PSResource` is absent. The
  fallback call must be inside `Invoke-StigModuleInstall` in
  `Modules/DisaStig/Private/Install-StigModule.ps1`, in an `else` or later `elseif` branch whose
  earlier `if` condition is a single positive `Get-Command -Name Install-PSResource` availability
  check; the checker exempts only that structure, so any other `Install-Module` is still flagged. One legacy admin script,
  `Scripts/System/Update-PSModule.ps1`, is a separate tracked exception: its whole job is managing
  modules installed with PowerShellGet v2, and it is recorded in the standards baseline until it is
  migrated. Without `-InstallPrerequisites` the PowerSTIG audit script still installs nothing; its
  prerequisites are either saved from an elevated PowerShell 7 session with
  `Save-PSResource -Path "$env:ProgramFiles\WindowsPowerShell\Modules"` (the LCM runs as SYSTEM and
  searches there), using the exact module versions in the PowerSTIG 4.30.0 manifest RequiredModules
  because the composite resources import fixed versions, or installed by the script's
  `-InstallPrerequisites` switch, which uses `Install-PSResource` first and the `Install-Module`
  fallback above. The script reports what is missing either way.
- Bootstraps that install the NuGet package provider (`Install-PackageProvider NuGet`) or register
  the gallery (`Register-PSRepository PSGallery`) are banned.
- Forcing TLS 1.2 is not needed: PowerShell 7 negotiates it.

```powershell
if (-not (Get-Command -Name Install-PSResource -ErrorAction Ignore)) {  # absent on 7.0-7.3
    throw 'Install the Microsoft.PowerShell.PSResourceGet module first (it ships with PowerShell 7.4+).'
}
Install-PSResource -Name Pester -Scope CurrentUser
```

Why: PSResourceGet is the maintained successor to PowerShellGet v2 and ships with current
PowerShell. The v2 bootstraps change machine-wide package and repository state, and a global TLS
change affects every other script in the session.

How it is checked: custom AST rules in `Tests/Test-PowerShellStandards.ps1` (#154) flag a
PowerShellGet v2 call outside a `PSEdition -eq 'Desktop'` guard, the NuGet and
`Register-PSRepository` bootstraps, and a `[Net.ServicePointManager]::SecurityProtocol`
assignment outside the `Desktop` fallback branch.

## 6. Aliases and positional parameters

Rule: no aliases in committed code. Write `Where-Object`, not `?` or `where`; `ForEach-Object`, not
`%`; `Get-ChildItem`, not `ls` or `dir`. A positional parameter is allowed only for the obvious first
parameter; name every other one (at most one positional argument per command).

```powershell
gci C:\Temp | ? { $_.Length -gt 1MB }                          # bad
Get-ChildItem -Path C:\Temp | Where-Object { $_.Length -gt 1MB }  # good
Get-Content $path                                              # good: obvious first parameter
Copy-Item $source $destination                                 # bad: name -Destination
```

Why: aliases differ between platforms and can be redefined, so a script may behave differently from
one machine to the next. Full names are searchable and self-describing. `Invoke-ScriptAnalyzer -Fix
-IncludeRule PSAvoidUsingCmdletAliases` expands aliases for you.

How it is checked:

- PSScriptAnalyzer `PSAvoidUsingCmdletAliases`, run by `Tests/Test-PowerShellStandards.ps1`.
- PSScriptAnalyzer `PSAvoidUsingPositionalParameters`. It fires only at 3 or more positional
  arguments, so it does not catch `Copy-Item $source $destination`.
- A custom check for at most one positional argument per command. It applies to PowerShell
  commands only: a native tool (`git -C dir add`) and the Pester DSL (`Describe 'name' { }`)
  take positional arguments that cannot be named.

## 7. Errors

Rules:

- Where a failure matters, use `-ErrorAction Stop` inside `try`/`catch`.
- A failure on one item writes `Write-Error -ErrorAction Continue` and the loop continues. A
  failure of the whole run throws. The explicit `-ErrorAction Continue` matters: a caller that sets
  `$ErrorActionPreference = 'Stop'` would otherwise turn that `Write-Error` into a terminating
  error and end the loop at the first bad item.
- No empty `catch` blocks.
- Setting `SilentlyContinue` or `Ignore` by any route needs an explanatory comment on the same
  line or the line directly above: `-ErrorAction`, `-WarningAction`, `-InformationAction` and
  `-ProgressAction`, written in full, by their aliases (`-ea`, `-wa`, `-infa`, `-proga`) or by an
  unambiguous prefix (`-ErrorA`); numeric values (`-ea 0`); a splatted hashtable that sets one;
  `$PSDefaultParameterValues`; and assignments to `$ErrorActionPreference` and the other
  preference variables.
- Sensor and package scripts (`*-Sensor.ps1`, `*-Package.ps1`) end with an explicit top-level
  `exit` code.

```powershell
foreach ($itemPath in $Path) {
    try {
        $item = Get-Item -Path $itemPath -ErrorAction Stop
    } catch {
        Write-Error -ErrorAction Continue "Cannot read '$itemPath': $($_.Exception.Message)"
        continue
    }
    $item
}

# The key is absent on clean installs, which is not an error.
$value = Get-ItemProperty -Path $key -Name Version -ErrorAction SilentlyContinue
$value = Get-ItemProperty -Path $key -Name Version -ErrorAction Ignore  # absent on clean installs
```

Why: PowerShell's default is to print a non-terminating error and keep going, so without
`-ErrorAction Stop` a `catch` never runs. An empty `catch` or a bare `SilentlyContinue` hides the
failure, so the next reader cannot tell whether it was intended. Sensor and package runners read the
exit code to decide success.

How it is checked:

- `PSAvoidUsingEmptyCatchBlock`, run by `Tests/Test-PowerShellStandards.ps1`.
- A custom AST check for `SilentlyContinue`/`Ignore` without a comment on the same or the
  preceding line, covering `-ErrorAction`, `-WarningAction`, `-InformationAction` and
  `-ProgressAction` written in full, by alias or by an unambiguous prefix, a numeric value, a
  splatted hashtable that sets one, `$PSDefaultParameterValues`, and assignments to the
  corresponding preference variables.
- A custom AST check for a missing top-level `exit` in `*-Sensor.ps1` and `*-Package.ps1`.

## 8. Header

Rule: every script starts with:

- Comment-based help graded Complete (see the
  [Comment-based help standard](./README.md#comment-based-help-standard), #54).
- `#Requires -Version 7.0` (add `-Modules` or `-RunAsAdministrator` as needed), or 7.4 for an
  [agent-callable script](#agent-callable-scripts).
- A blank line between the help block and any comment or `#Requires` line above it. Without the
  blank line, `Get-Help` and `Measure-HelpCoverage.ps1` do not find the help block.
- `[CmdletBinding()]` and a `param()` block, even when there are no parameters.
- `SupportsShouldProcess` on anything that changes state, with `-WhatIf` and `-Confirm` honored
  through `$PSCmdlet.ShouldProcess`. Set `$approved = $false`, assign the answer inside a `try`
  whose `catch` ends with `throw`, and test `$approved` after the `catch`. A non-interactive
  `-Confirm` makes `ShouldProcess` throw, and with `-ErrorAction SilentlyContinue` a `throw` does
  not end the function (#337).

Exception (issues #256 and #257): the PowerSTIG scripts `Scripts/System/Invoke-PowerStigAudit.ps1`
and `Scripts/System/Set-DisaStigSettings.ps1` are Windows PowerShell 5.1 only because PowerSTIG
4.30.0 requires 5.1. Each starts with
`#Requires -Version 5.1` and `#Requires -PSEdition Desktop` in place of `#Requires -Version 7.0`,
and checks the edition and version in code with an error naming Windows PowerShell 5.1 (Desktop
edition). The allowances are listed in `Tests/Test-PowerShellStandards.ps1`. `Tests/TestHelpers.psm1`
is allowed `#Requires -Version 5.1` with no edition line so the Windows PowerShell 5.1 CI job can
load the shared test helpers. The existing `.ps1` files of the `Modules/DisaStig` module (#257) and
`Modules/RemoteTarget` (#304) carry `#Requires -Version 5.1` with no edition line, matching their
manifests (`PowerShellVersion = '5.1'` for DisaStig with `CompatiblePSEditions = @('Desktop')`, and
both editions for RemoteTarget); an edition line would stop the PowerShell 7 tests from importing
either module. Those headers are allowed but not required under the module function file rule below.
`Modules/SettingsBackup` (#255) has the same manifest values as RemoteTarget, and its files have no
header.
No other file has an exception.

Module function files (#262): a file in a module's `Public/` or `Private/` folder that only defines
functions is dot-sourced by the module's loader (`Modules/<Name>/<Name>.psm1`), so the loader carries
the header for it. Such a file needs no file-level `param()` block, because the function's own
`[CmdletBinding()]` and `param()` are what count, and needs no `#Requires` line, because the module's
version requirement is the manifest's (`PowerShellVersion` in `Modules/<Name>/<Name>.psd1`). A new
file should omit the file-level header; existing files that carry one are allowed to keep it.

Function libraries (#395): a script under `Scripts/` that only defines functions, which a user
dot-sources, needs no `param()` block at the top. Its functions carry their own. It does need the
`#Requires` line.

```powershell
#Requires -Version 7.0

<#
.SYNOPSIS
...
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [string]$Name
)
```

Why: `[CmdletBinding()]` gives the script the common parameters (`-Verbose`, `-ErrorAction`) that
rules 3 and 7 rely on. `SupportsShouldProcess` lets a user preview a change with `-WhatIf` before it
happens. `#Requires` fails fast with a clear message on an unsupported host instead of failing
halfway.

How it is checked:

- `[CmdletBinding()]`, `param()` and `#Requires -Version 7.0`: custom AST checks in
  `Tests/Test-PowerShellStandards.ps1` (#153).
- `SupportsShouldProcess` on functions: PSScriptAnalyzer
  `PSUseShouldProcessForStateChangingFunctions`. The stock rule checks functions only, not scripts.
- `SupportsShouldProcess` on scripts: a custom check that a script whose top level (outside any
  function) calls a state-changing cmdlet declares `[CmdletBinding(SupportsShouldProcess)]`. The
  verbs are Remove, Set, Stop, New, Restart, Disable, Enable, Update, Install, Uninstall, Start,
  Clear, Add, Move, Copy, Rename, Reset, Repair, Register and Unregister, minus the commands that
  create an object or wait in-process: New-Object, New-TimeSpan, New-Guid, Add-Member, Add-Type,
  Update-FormatData, Update-TypeData and Start-Sleep.
- Help grade: `Measure-HelpCoverage.ps1` grades every file, and
  `Tests/Test-PowerShellStandards.ps1` fails on any item outside `Tests/**` graded below Complete.
  The baseline has no comment-based help entries, so every item must be Complete (#156).
  Functions nested inside another function are reported as ungraded nested helpers and also fail
  the check; any that predate it are listed in `Tests/NestedHelpersBaseline.psd1` as
  `EnclosingFunction/NestedFunction` entries (#265). An entry that matches no helper is
  reported as stale and fails the check.

## 9. Strict mode

Rule: call `Set-StrictMode -Version 3.0` at the top level of every module `.psm1` and every new or
ported script. Pin `3.0`; do not use `-Version Latest`. Existing scripts adopt it when a PR edits
them.

Why: strict mode turns use of an unset variable and reads of a missing property into errors, which
catches typos that would otherwise return `$null`. `Latest` changes meaning with each PowerShell
release, so a new release could break a script that did not change.

Three kinds of file are exempt:

- Pester test files (`*.Tests.ps1`) are not strict (#281). Pester runs `BeforeAll`, `It` and the
  functions defined in them in its own scopes, which a top-level `Set-StrictMode` line does not
  reach, so an unset variable read inside a test still returns `$null`. A top-level line in a test
  file has no effect; the existing ones are harmless and need not be added to new test files.
- A module function file (`Modules/<Name>/Public/*.ps1` or `Private/*.ps1`) (#262). The loader
  dot-sources the file into the module scope, where the loader's top-level `Set-StrictMode -Version
  3.0` covers its functions. A new file needs no top-level `Set-StrictMode` line (and no `param()`
  or `#Requires` line); existing files that already carry that header are allowed to keep it. The
  strict-mode exemption applies only once the module loader itself sets strict mode; until then the
  function files keep their `MissingStrictMode` finding in the baseline (#262).
- A script under `Scripts/` that only defines functions (#395). A top-level line would turn strict mode
  on in the session that dot-sources it. Instead, every function in it calls `Set-StrictMode -Version
  3.0` itself, as the first statement of its `begin` block, or of its body when it has no blocks. A
  `dynamicparam` block needs it too. The check names a function that does not.

How it is checked: a custom AST check in `Tests/Test-PowerShellStandards.ps1` for a top-level
`Set-StrictMode -Version 3.0` (#155), with the three exemptions above.

## 10. Braces and whitespace

Rule: one true brace style (OTBS): the opening brace stays on the line of the statement, and
`else`, `elseif`, `catch` and `finally` go on the line of the closing brace. Put spaces around
operators and after commas. No trailing whitespace. At most one blank line in a row.

```powershell
if ($ready) {
    Start-Work
} else {
    Write-Warning 'Not ready.'
}
$list = @(1, 2, 3)
$sum = $a + $b
```

Why: one layout keeps diffs about behavior instead of formatting, and trailing whitespace and
runs of blank lines are pure noise.

How it is checked:

- PSScriptAnalyzer `PSPlaceOpenBrace`, `PSPlaceCloseBrace` and `PSUseConsistentWhitespace`, run by
  `Tests/Test-PowerShellStandards.ps1`.
- PSScriptAnalyzer `PSAvoidTrailingWhitespace`, for trailing whitespace.
- A custom check in the same script for more than one blank line in a row: no stock analyzer rule
  covers it.
- `.editorconfig` mirrors the whitespace rules.

## 11. Casing

Rule:

- PascalCase: functions, parameters, script-scope and module-scope variables, public properties.
- camelCase: local variables.
- Lower-case keywords (`if`, `foreach`, `function`, `param`).
- Canonical casing for cmdlet names (`Get-ChildItem`, not `get-childitem`).

Variable names are case-insensitive in PowerShell, so `$Path` and `$path` are the same variable.
camelCase versus PascalCase is a reading aid, never a way to make two variables. A local must not
reuse a parameter's name in another case.

```powershell
function Get-DiskReport {
    param([string]$ComputerName)
    $diskCount = 0
    foreach ($disk in Get-CimInstance -ClassName Win32_LogicalDisk) { $diskCount++ }
}
```

Why: the casing tells the reader a variable's scope at a glance, and it matches how the built-in
cmdlets and .NET types are written.

How it is checked: PSScriptAnalyzer `PSUseCorrectCasing`, plus custom AST checks in
`Tests/Test-PowerShellStandards.ps1` for keyword case, PascalCase parameters, camelCase locals,
and a local that reuses a parameter's name in another case (#155). Scriptblock parameters, which
are usually short predicates such as `param($node)`, are not held to PascalCase.

## 12. Encoding and line endings

Rule:

- Files are UTF-8. A byte order mark is optional; never UTF-16.
- LF line endings in the repository, set by `.gitattributes`: `* text=auto`, `*.ps1`, `*.psm1`
  and `*.psd1` use `text eol=lf`, and a `.reg` export keeps its UTF-16LE working-tree form while
  the stored blob is UTF-8.
- Every file ends with a final newline.
- `.editorconfig` mirrors the whitespace rules so editors match.

Why: byte-based secret scanners cannot read UTF-16, and a fixed line ending and final newline keep
diffs clean across Windows and Unix. PowerShell 7 reads BOM-less UTF-8, so a BOM is optional.

How it is checked:

- Valid UTF-8, never UTF-16, optional BOM: `Tests/Encoding.Tests.ps1` runs today (#108, #126).
- LF line endings and final newline: `Tests/Test-PowerShellStandards.ps1` reads the raw bytes, so
  a CRLF file fails even on a Windows checkout.
- `.gitattributes` (`* text=auto`, `text eol=lf` for `*.ps1`, `*.psm1` and `*.psd1`, the
  UTF-16LE working-tree form for `*.reg`) and `.editorconfig` entries; `Tests/Encoding.Tests.ps1`
  asserts the effective attributes with `git check-attr`.

## 13. Branching (switch vs if)

Rule: an `if`/`elseif` chain that compares ONE variable to 3 or more constants with `-eq` must be a
`switch`. Every `switch` has a `default` clause: a fallback value, `Write-Error`, or `throw`, so an
unexpected value is never silently ignored. `if` stays the norm for boolean conditions, ranges, and
one or two branches.

```powershell
# bad: one variable, three constants
if ($mode -eq 'Fast') { ... } elseif ($mode -eq 'Safe') { ... } elseif ($mode -eq 'Full') { ... }

# good
switch ($mode) {
    'Fast'  { ... }
    'Safe'  { ... }
    'Full'  { ... }
    default { throw "Unknown mode '$mode'." }
}
```

Because `switch` runs every matching case unless one ends with `break`, and walks an array one
element at a time:

- In a `switch` whose cases can overlap (`-Regex`, `-Wildcard`, or a script-block condition such as
  `{ $_ -gt 5 }`), every non-default case ends with `break` or `continue`. A switch of distinct
  constants needs neither.
- Use `continue` when the input can be a collection. `continue` moves to the next element; `break`
  stops the whole switch and skips the remaining elements.
- Duplicate constant labels are an error.
- To run several matching cases on purpose, put a `# switch-fallthrough: <reason>` comment on the
  case's line or the line directly above it. The reason must not be empty.

```powershell
switch -Wildcard ($fileName) {
    # switch-fallthrough: a .ps1 file is counted as a script and as PowerShell
    '*.ps1' { $scripts++ }
    '*.ps*' { $powerShell++; continue }
    default { $other++ }
}
```

Why: a `switch` states "one value, many cases" directly, and the required `default` stops a new or
mistyped value from falling through without any effect. The `break`/`continue` rules exist because
overlapping cases otherwise run together, which is rarely intended.

How it is checked: custom AST rules in `Tests/Test-PowerShellStandards.ps1` (#154) for an `if`
chain of 3 or more `-eq` tests on one variable, a `switch` with no `default`, a missing `break`
or `continue` in an overlapping switch (unless the non-empty `# switch-fallthrough:` comment is
present), and duplicate constant labels.

## Output folders

Rule: a script that writes files (reports, exports, logs) never hardcodes the folder. It takes
the folder from its own parameter (for example `-OutputPath` or `-LogPath`) and, when that is not
given, calls `Resolve-SupportPath` from `Modules/SupportPath`. The resolver returns, in this order:

1. The script's own parameter value, when it is not blank.
2. The machine-scope variable that `Scripts/General/Initialize-SupportPath.ps1` sets: `SUPPORT_PATH`
   (the support folder) for `-Kind Support`, `SUPPORT_LOGS_PATH` (the compressed logs folder) for
   `-Kind Logs`. A blank value counts as not set.
3. A temp folder: the current user's `%TEMP%`, or, when the process runs as SYSTEM, the machine
   `TEMP` variable (normally `C:\Windows\Temp`), never the SYSTEM profile's own temp folder.

`Initialize-SupportPath.ps1 [-Path <folder>] [-LogsPath <folder>]` needs an elevated session. The
support folder is `-Path`, else the existing machine `SUPPORT_PATH`, else `%ProgramData%\Support`;
the logs folder is `-LogsPath`, else (when `-Path` is also omitted) the existing machine
`SUPPORT_LOGS_PATH`, else `Logs` under the support folder. It supports `-WhatIf`. No script
defaults to `C:\Support` or any other fixed root.

```powershell
Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SupportPath/SupportPath.psd1') -ErrorAction Stop
$logFolder = Resolve-SupportPath -Kind Logs -Path $LogPath
```

Why: scripts that hardcode `C:\Support\Logs` or `C:\GPOExport` fail when the folder is missing, and a
nonstandard root folder is not a safe assumption. One resolver gives every script, and every script
repository that follows the same contract, the same answer. The variable is read from the machine
scope, not `$env:`, because a long-running process such as the Tanium client keeps the environment it
started with and does not see a variable set later until it restarts. A script that must run on
Windows PowerShell 5.1 (a Tanium sensor) copies the three function definitions it needs,
`Resolve-SupportPath`, `Read-EnvironmentVariable` and `Test-SystemIdentity`, without the
`#Requires -Version 7.0` line at the top of each module file (the functions themselves use only 5.1
syntax), and keeps their tests.

How it is checked: `Tests/Unit/SupportPath.Tests.ps1` covers the order above with the environment
mocked (parameter, machine variable, user TEMP and SYSTEM TEMP), and
`Tests/Unit/Initialize-SupportPath.Tests.ps1` covers the producer, including a rerun with no arguments and
the non-elevated failure. `Find-WMIPigs.ps1`, `Export-GPOAudit.ps1`, `Invoke-HardeningKittyAudit.ps1`,
`Get-AllWorkstationsOUs.ps1` and `Initialize-LogSession` resolve their default folder this way, and each
has tests for the parameter, machine variable and temp cases.

## Remote targets

Rule: a script that can act on another computer takes the target parameters of `Invoke-Command`,
with the same names and parameter sets, and runs its work through `Invoke-ScriptOnTarget` from
`Modules/RemoteTarget` (#304):

| Set | Parameters | Behavior |
| --- | --- | --- |
| Local (default) | none | Runs in this process; the output is unchanged. |
| WinRM | `-ComputerName <string[]>`, `-Credential`, `-Port`, `-UseSSL`, `-ConfigurationName` | Opens one session per name, runs, and removes the sessions. |
| SSH | `-HostName <string[]>`, or `-ComputerName` with `-SSHTransport`; `-UserName`, `-KeyFilePath`, `-Port`, `-Subsystem` | The same over SSH. |
| Existing sessions | `-Session <PSSession[]>` | Runs in the caller's sessions and never closes them. |

- `-ThrottleLimit` belongs to every remote set. Remote results carry `PSComputerName`.
- An older target parameter name such as `-Computer` or `-Server` becomes an `[Alias()]` on
  `-ComputerName`.
- SSH remoting needs PowerShell 7 on both ends. On Windows PowerShell 5.1, which has WinRM only,
  the SSH set throws an error that names PowerShell 7; it never falls back to WinRM. A script that
  runs only on 5.1 offers only the local, WinRM and session sets.
- The script block runs on the target: it cannot call functions defined in the script or modules
  that exist only on this computer, and it takes its inputs from `-ArgumentList`, not `$using:`
  variables, which fail on the local path. A repo module the script block needs travels with
  `-Module`, which sends the module source into the session and builds it in memory there, so
  nothing is installed on the target; the wrapper checks each manifest's PowerShellVersion,
  CompatiblePSEditions and RequiredModules (by name) against the endpoint before building anything, and
  refuses a module the endpoint cannot run. `-Module` needs a FullLanguage endpoint: a JEA
  endpoint refuses the wrapper itself, and a ConstrainedLanguage endpoint gets an error saying so.
  A PowerShell 7 module on the default WinRM endpoint is refused with a message to pass
  `-ConfigurationName PowerShell.7` or use SSH.

```powershell
[CmdletBinding(DefaultParameterSetName = 'Local')]
param(
    [Parameter(Mandatory, ParameterSetName = 'ComputerName')]
    [Parameter(Mandatory, ParameterSetName = 'SSHComputerName')]
    [Alias('Computer', 'Server')]
    [string[]]$ComputerName,

    # ... the other target parameters, in the parameter sets of Invoke-ScriptOnTarget ...

    [string]$Name = 'WinRM'
)

function Get-ServiceState {
    param([string]$Name)
    (Get-Service -Name $Name).Status
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    Get-ServiceState -Name $Name
} else {
    $probe = [scriptblock]::Create(@"
param(`$Name)
function Get-ServiceState {${function:Get-ServiceState}}
Get-ServiceState -Name `$Name
"@)
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $Name -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
```

- The local path does not import the module, so a script copied on its own still works locally.
- The text sent to the target is built from the script's own functions, so there is one copy of the
  logic. Only function definitions go into that text; a user's value always goes through
  `-ArgumentList`.
- A module does not see the calling script's `$ErrorActionPreference`, so the script passes it as
  `-ErrorAction`.
- A script that needs PowerShell 7 sets `-ConfigurationName` to `PowerShell.7` for WinRM targets when
  the user gave no endpoint, because the WinRM default is Windows PowerShell 5.1. See
  `Scripts/Network/Get-TimeZoneConfiguration.ps1`.
- A script that changes something sends the `-WhatIf` and `-Confirm` values in effect to the target,
  because the target sees neither. See `Scripts/FileSystem/Get-WiredLANProfile.ps1`.

`-BoundParameters` keeps only the target parameters from the script's `$PSBoundParameters`, so the
script does not repeat the list of names.

A file that only defines functions, which a user dot-sources, puts the target parameters on the
function itself, so running or dot-sourcing the file still only defines functions. Without a target
the function runs as before. With one, it sends its own text and its helpers' (`${function:Name}`)
and calls itself on the target with only its own arguments, so it takes the local path there. It
finds the module through `$PSScriptRoot`, which inside a function is the folder of the file that
defines it. Such a file has no top-level `param ()` or `Set-StrictMode`: dot-sourcing it would turn
strict mode on for the caller and hide its functions from the reference page, so the function sets
`Set-StrictMode -Version 3.0` in its own `begin` block, and so does each helper (rules 8 and 9). A function that takes pipeline input collects it in
`process` and sends it in one call from `end`, so piped values share one set of sessions and nothing
piped opens none. It declares the pipeline parameter for each parameter set by name, not once for
all sets: otherwise PowerShell cannot choose between the `ComputerName` and `SSHComputerName` sets
while it waits for piped input. When that parameter is optional, it takes no pipeline input in the
`SSHComputerName` set, or the choice still fails (see `Scripts/System/Update-PSModule.ps1`). See
`Scripts/General/Test-VPNConnection.ps1`, and `Scripts/System/Reset-AclInheritance.ps1` for pipeline
input; `Tests/RemoteTargetFunctions.Tests.ps1` checks each such function.

Why: one set of names that matches the native cmdlets, so a user who knows `Invoke-Command` knows
every script. Sessions are opened and removed in one place, so a failing target or script block
cannot leave a session open, and a caller's own sessions are never closed for it. SSH reaches
computers that WinRM cannot, such as Linux hosts and computers outside the domain.

How it is checked: `Tests/Unit/RemoteTarget.Tests.ps1` covers each set with the session cmdlets
mocked: the local path opens nothing, the sessions the helper opens are removed even when the
script block throws, caller sessions are not removed, `-ThrottleLimit` is forwarded, and SSH is
refused on Windows PowerShell 5.1.

## Agent-callable scripts

Rule: a script that an AI agent may run by itself is marked with this comment on a line of its own.
Put it below the `#Requires` line, where a reader looks for it; the gate accepts it anywhere:

```powershell
#Requires -Version 7.4
# agent-callable
```

The marker is opt-in, and the rules below apply only to marked scripts. Other scripts keep returning
objects. The gate also skips them in the test folders of `.pattern-gate.toml` (`Tests/` here). A marked script does its work through the `AgentContract` module, as the
[agent-callable scripts guide](./docs/guides/agent-scripts.md) shows (#374, #375).

Launch rule: start a marked script with `pwsh -NoProfile -NonInteractive -File <script>`, never with
`-Command`. With `-Command`, PowerShell reads the arguments as code, and an exit code other than 0
becomes 1.

Checked by machine:

| Pattern gate rule | Requires |
| --- | --- |
| `agent-marker` | the marker, in every script that calls `Invoke-AgentContract` |
| `agent-requires` | `#Requires -Version 7.4` |
| `agent-contract` | an `Import-Module` of `AgentContract.psd1` through `$PSScriptRoot`, with the path written in that command and outside any branch; `Invoke-AgentContract` as the last statement; no `exit`, and no `return` that ends the script |
| `agent-parameter` | `SupportsShouldProcess`, `[switch]$Describe`, `[switch]$Apply` and `[string]$PlanToken` |
| `agent-output` | no `Write-Host`, `Out-Host`, `Out-Default`, `[Console]`, `$Host.UI` or `$PSCmdlet` output anywhere, and no `Write-Output`, `Write-Warning` or bare value outside a function or script block |
| `agent-json-depth` | `-Depth` on every `ConvertTo-Json` |

`Write-Warning` and output are allowed inside the `GetItem`, `TestItem` and `SetItem` blocks, because
the module collects them. The blocks of `ForEach-Object`, `&` and `.` count as the code around them. The
module checks the rest of the parameter table on every run, and stops with exit code 70 when it is wrong.

Each marked script also needs a case file in `Tests/AgentReplay/`. `Tests/AgentReplay.Tests.ps1` uses it
to run the script the way an agent misuses it: paths outside the root, missing and out-of-range values,
no token or the token of another plan, too many items, an invented flag, and the same apply run twice
(#376). CI fails when a marked script has no case file. [Tests/README.md](./Tests/README.md#agent-replay-cases)
describes the file.

Needs review. The gate does not run the code, and the replay sees only the paths that it runs:

- How the script is started: documentation, scheduled tasks and agent instructions follow the launch rule.
- Nothing else prints before the contract call: a command whose output is not captured, a function that
  prints, or an import without `3>$null`.
- Nothing else ends the script before the contract call, such as an error or `[Environment]::Exit()`.
- A splatted `ConvertTo-Json` has a `Depth`, and every `-Depth` is deep enough for the data.
- `GetItem` changes nothing and lists the wanted result, `TestItem` checks what `SetItem` changes, and
  `SetItem` changes only its item.
- `PathProperty` names every item property that holds a path, and `MaxItem` is a sensible limit.
- No secret is in an item, a warning or a message.

Why: an agent acts on exit codes and on what it reads from stdout, and it repeats and guesses. One
stray line breaks the JSON, and a script without a dry run and a token changes things on the first guess.

How it is checked: `Tools/Test-ScriptPatterns.ps1` ([Pattern gate](#pattern-gate)), with a passing and
a failing example of each rule in `Tests/PatternPolicy.Tests.ps1`, the header check of rule 8, and the
replay in `Tests/AgentReplay.Tests.ps1`.

## 14. Enforcement

Every rule above is an error for new and changed code. Violations that already exist are recorded in
a checked-in baseline with one entry per file and per rule (`Tests/StandardsBaseline.psd1`, #152).

- CI fails on a violation that is not in the baseline.
- CI also fails when a baselined violation has been fixed but its entry is still listed. So the
  baseline only ever shrinks.
- A PR that edits a file makes that file compliant: fix every violation in it and delete its
  baseline entries in the same PR.

Why: a baseline lets the standard go live without a repo-wide rewrite, and the shrink-only check
keeps the old debt from growing or being forgotten.

How it is checked: `Tests/Test-PowerShellStandards.ps1` runs in the Pester suite, which is a required
check on PowerShell 7, and again in the CI analyzer job where it fails the step. It uses the extended `PSScriptAnalyzerSettings.psd1` and the baseline.

### Analyzer rules

`PSScriptAnalyzerSettings.psd1` configures the PSScriptAnalyzer rules. Besides the rules that the
sections above name, these are decided (#396):

| Rule | Decision | Why |
| --- | --- | --- |
| `PSUseDeclaredVarsMoreThanAssignments` | enforced outside `Tests/` | An unused variable is a leftover or a typo |
| `PSAvoidAssignmentToAutomaticVariable` | enforced outside `Tests/` | PowerShell can overwrite such a variable, or the script changes it for others |
| `PSShouldProcess` | enforced outside `Tests/` | `SupportsShouldProcess` without a question makes `-WhatIf` a false promise |
| `PSUseSingularNouns` | enforced outside `Tests/` | Rule 1. `Data`, `Windows`, `Bytes` and `Metadata` are allowed |
| `PSAvoidUsingComputerNameHardcoded` | enforced outside `Tests/` | A script must not name one computer |
| `PSAvoidGlobalVars` | enforced outside `Tests/` | A script must not leave state in the session |
| `PSReviewUnusedParameter` | off | It does not see a use inside a nested script block, and most findings were wrong |
| `PSUseOutputTypeCorrectly` | off | The help names the output, and the rule asks for types that say less |

Tests are left out because a mock needs the parameter names of the real command, a test shares
variables between its blocks, and its computer names are made up.

Where an enforced rule is wrong, put a `SuppressMessage` attribute with a `Justification` on the
function, not an entry in the baseline.

How it is checked: `Tests/Test-PowerShellStandards.ps1`, with a failing example of each rule in
`Tests/Standards.Tests.ps1`. The informational analyzer step reports the other default rules and the
PowerShell 7 compatibility rules.

### Pattern gate

`Tools/Test-ScriptPatterns.ps1` parses every tracked `.ps1` and `.psm1` outside the configured
skip paths (`Tests/Fixtures/` here) and fails on code patterns that keep reaching review. It is adopted from `jesse-slaton/tanium-powershell` at commit `45470bd`
(#176) and keeps its rules, plus `shouldprocess-rethrow` (#337) and the `agent-*` rules (#375).

| Rule | Severity | Detects |
| --- | --- | --- |
| `move-force-replace` | error | `Move-Item -Force` in endpoint code (`Scripts/`) |
| `literal-path` | error | a variable given to `-Path`/`-FilePath`, or positionally, where `-LiteralPath` exists |
| `web-timeout` | error | `Invoke-WebRequest` or `Invoke-RestMethod` without `-TimeoutSec` |
| `shouldprocess-try` | error | `$PSCmdlet.ShouldProcess` outside a `try` body |
| `shouldprocess-rethrow` | error | code after the `try` that runs when `ShouldProcess` could not ask and errors are silenced: a `return` inside the `try`, a `catch` that only leaves the loop, or an answer variable not set to `$false` before it or not tested by a guard that leaves (#337) |
| `silentlycontinue-comment` | error | `-ErrorAction SilentlyContinue`/`Ignore`, or a preference set to them, with no comment on the line or the line above |
| `parse-error` | error | the script does not parse at all; always reported, whatever the syntax rules |
| `ps51-syntax` | off here | ternary, `??`/`??=`, `&&`/`\|\|`, `?.`/`?[]`; the rule stays in the shared script for tanium-powershell, and this repository turns it off in `.pattern-gate.toml` since #145 dropped 5.1 |
| `agent-*` | error | six rules for [agent-callable scripts](#agent-callable-scripts) |
| `fixed-temp-name` | warning | a string constant ending in `.tmp` |
| `nested-confirm` | warning | a file write in a `SupportsShouldProcess` function outside the gate, without `-WhatIf:$false -Confirm:$false` |
| `test-child-stderr` | warning | in `Tests/`, `2>&1` in a block without `$ErrorActionPreference = 'Continue'` |

Windows PowerShell 5.1 scripts are checked by the Windows PowerShell 5.1 CI job (`pester-ps51`) instead of the `ps51-syntax` rule.

Suppress one line with `# pattern-ok: <rule-id> <reason>` on the line or the line above. A
suppression with no reason, or naming an unknown rule, is itself an error and cannot be turned off.

Findings that predate the gate are recorded in `.pattern-baseline.psd1`, one count per file and
rule; a new error-level occurrence fails (a new warning is reported but does not fail by itself), an
entry that records more than the tree has fails, and an entry added or increased over the base branch
fails, so the baseline only shrinks. The gate also compares the findings themselves with the base
branch: an error-level finding that replaces a baselined one at the same count fails, while a warning
replacement is reported but does not fail. The base comparison needs a resolvable base ref: a shallow
checkout without the base branch skips it, so pass `-BaselineBase <ref>` when the gate cannot resolve
one.

## Existing checks

These already run and enforce part of this standard:

- `Tests/Encoding.Tests.ps1`: tracked `.ps1`, `.psm1` and `.psd1` files are valid UTF-8, never
  UTF-16 (rule 12).
- `Tests/Test-PowerShellStandards.ps1`: the layout rules (2 and 10), the line-ending rules (12),
  the output, alias, error, ShouldProcess and header rules (3, 6, 7 and 8), the legacy API,
  module management and branching rules (4, 5 and 13), and the file-name, strict-mode and casing
  rules (1, 9 and 11), with `Tests/StandardsBaseline.psd1` holding the violations that predate
  them (#152, #153, #154, #155).
- `Tests/Repository.Tests.ps1`: no script loads a dependency from a working-directory-relative
  path (a related load-safety rule, #120, not one of the 14 numbered rules).
- `Tests/Modules.Tests.ps1`: the module layout standard (#40).
- `Measure-HelpCoverage.ps1`: grades comment-based help (rule 8, #54); the gate calls it and fails
  on a grade below Complete (#156).
- `Tests/TextCharacters.Tests.ps1`: no emoji, zero-width or bidirectional control character,
  no-break space, stray byte-order mark, or typographic quote or dash outside Markdown prose in
  any tracked text file, so every file stays findable with Ctrl+F, grep and findstr (#193).
