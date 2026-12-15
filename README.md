# powershell-utilities

## Status

**Cleanup done: scripts documented, tested and on PowerShell 7**

This repository was created from a reorganization of a monolithic PowerShell script collection.
That cleanup is finished (milestones M1 to M9 are closed):

- Every script and exported function has comment-based help, and legacy WMI calls are replaced
  with CIM. `Analyze-HelpCoverage.ps1` still grades one script (`Scripts/Network/GetLocation.ps1`)
  and some private module helpers below Complete; `Tests/StandardsBaseline.psd1` lists them and
  #262 clears them.
- Related scripts are consolidated into the modules below
  ([#2](https://github.com/jesse-slaton/powershell-utilities/issues/2)).
- Scripts that the PowerShell 7 inventory ([MIGRATION.md](MIGRATION.md)) marked retire are
  archived ([ARCHIVED.md](ARCHIVED.md)), and the rest run on PowerShell 7.
- Every remaining script and module has Pester behavior tests, run in CI on every pull request
  ([#1](https://github.com/jesse-slaton/powershell-utilities/issues/1)).

Planned: a documentation site generated from the help
([#261](https://github.com/jesse-slaton/powershell-utilities/issues/261)), and CIS, Microsoft and
DISA STIG baseline audits ([BASELINE-AUDIT.md](BASELINE-AUDIT.md), #254 to #257).

> **Note**: Path Commander (the Windows PATH TUI manager) has been moved to its own repository:
> https://github.com/jesse-slaton/cli-tools

## Purpose

General-purpose PowerShell utilities for system administration

## Current State

- [x] Initial import complete
- [x] VBScript dependencies removed
- [x] Comment-based help on every script (#4)
- [x] Real Pester tests and CI (#1)
- [x] Related scripts consolidated into modules (#2)
- [x] `Get-WmiObject` replaced with CIM cmdlets (#3)
- [x] Retired scripts archived, the rest moved to PowerShell 7 (M5, M8)
- [x] Coding standard written and checked in CI (M6)
- [ ] Documentation site (#261)

## Structure

```
powershell-utilities/
  Scripts/       # Scripts grouped by category (see "Scripts" below)
  Modules/       # PowerShell modules, one folder per module (see "Modules" below)
  Tests/         # Pester tests: Tests/Unit for behavior, repository-wide checks at the top
  Tools/         # Test-ScriptPatterns.ps1, the AST pattern gate (rules in .pattern-gate.toml)
  .github/       # CI: tests, pattern check, gitleaks, pull request label and milestone checks
```

## Scripts

| Category | Scripts |
| --- | --- |
| `ActiveDirectory` | `Get-AllWorkstationsOUs`, `Get-GPProcessingTime`, `GetLastComputerPolicyRefresh` |
| `Application` | `RemoveTableauDesktop` |
| `Development` | `Test-Threatpulse` |
| `FileSystem` | `Get-WiredLANProfile`, `Read-XmlFile`, `Test-JsonFile`, `Test-XmlFile` |
| `General` | `CreateSupportPath`, `DSQuery Shortcut`, `Get-COMObject`, `get-indexedItem`, `Get-ServiceNowUserList`, `Get-Weather`, `Get-WindowsErrorCodeInfo`, `New-MtrWallpaper`, `Restart-DLO`, `Search-WindowsIndex`, `Set-ProperCase`, `Test-VPNConnection` |
| `Network` | `CheckDomainTrust`, `DisableNetBIOS`, `EnableNTPClient`, `EnableTimeZoneUpdate`, `Find-WMIPigs`, `Get-CrestronAPIData`, `GetLocation`, `GetTZConfiguration`, `multipleips` |
| `Office` | `ChangeOLP`, `Get-OutlookInbox`, `Get-PowerShellType`, `Test-Command`, `Test-SoapData` |
| `System` | `Get-LoadAvg`, `Get-OSArchitecture`, `Get-WMIActivityTrace`, `PSWindowsUpdateModule-Package`, `RemoveWSUSSettings`, `Reset-AclInheritance`, `ResetDisplay`, `UpdatePSModules` |
| `Utilities` | `GPOAudit` |

Read any script's help with `Get-Help './Scripts/<Category>/<Name>.ps1' -Full` (quote the path:
`DSQuery Shortcut.ps1` has a space in its name).

## Modules

| Module | Exports | Replaces |
| --- | --- | --- |
| `ChromeProfile` | `Backup-ChromeProfile`, `Restore-ChromeProfile`, `Backup-ChromeBookmark` (alias `Backup-ChromeBookmarks`), `Restore-ChromeBookmark` (alias `Restore-ChromeBookmarks`), `Get-ChromeExtension` | `Scripts/FileSystem/ChromeProfileBackup.ps1`, `Scripts/FileSystem/ChromeProfileRestore.ps1`, `Scripts/Backup/Backup-ChromeBookmarks.ps1`, `Scripts/Backup/Restore-ChromeBookmarks.ps1`, `Scripts/Application/Get-ChromeExtension.ps1` (removed; no deployment tool used those paths). `Restore-ChromeProfile` refuses a zip made by the old backup script: extract it and copy its `ChromeProfileBackup` folder's contents into the profile by hand |
| `MsiTools` | `Format-MsiLog` (alias `Colorize-MsiLog`), `Get-MsiFileInfo` (alias `Get-MSIProperties`) | `Modules/MyMsiLogColorizer.psm1`, `Scripts/FileSystem/Get-MSIFileInfo.ps1` |
| `OfficeC2R` | `Get-OfficeC2RChannel` (alias `Get-Office365Channel`), `Get-OfficeC2RBitness` (alias `Get-OfficeClickToRunBitness`), `Get-Bitness`, `Get-OfficeC2RVersion`, `Set-OfficeC2RChannel` | `Scripts/Office/Get-Office365Channel.ps1`, `Scripts/Office/GetOffice365Channel-Package.ps1`, `Scripts/Office/GetOffice365Bitness.ps1`, `Scripts/Office/Get-Bitness.ps1`, `Scripts/Office/SwitchOfficeC2RChannel.ps1` (all removed; a caller of the switch script's exit code can run `$r = Set-OfficeC2RChannel -OfficeChannel <channel>; if ($r) { exit $r.ExitCode }; exit 1`) |
| `PathRepair` | `Get-MalformedPathEntry` (alias `Get-MalformedPathEntries`), `Repair-PathEntry` (alias `Repair-PathEntries`), `Restore-PathFromBackup` | `Scripts/System/Repair-PathEntries.ps1`, `Scripts/System/Restore-PathFromBackup.ps1` |
| `SecurityPosture` | `Get-BitLockerVolumeStatus`, `Get-DeviceGuardSecurityProperty`, `Get-DeviceGuardStatus` | `Scripts/Security/BitlockerLocalAdStatusReport.ps1`, `Scripts/Security/DGAvailableSecurityProperties.ps1`, `Scripts/Security/DGRequiredSecurityProperties.ps1`, `Scripts/Security/Get-DeviceGuardStatus.ps1` (paths removed, no wrappers) |
| `SearchableLog` | `Format-LogText`, `Format-StatusMark`, `Initialize-LogSession`, `Close-LogSession`, `Write-Log` | New: one synchronous logger for scripts and Tanium packages, so no script writes its own log lines |
| `StorageHealth` | `Enable-SystemDriveRestore`, `Get-DriveHealth`, `Get-LastShadowCopyDate`, `Get-ShadowStorageMaxSize`, `Get-SmartAttribute`, `Test-ShadowCopy`, `Test-SSD` | `Scripts/Backup/EnableSystemDriveSystemRestore.ps1`, `Scripts/Backup/GetLastVSSSnapDate.ps1`, `Scripts/Backup/GetVSSHasSnapshot.ps1`, `Scripts/FileSystem/Get-DriveHealthStats.ps1`, `Scripts/System/Get-SMART.ps1`, `Scripts/System/TestSSD.ps1` (removed, no wrappers) |

tanium-powershell carries a frozen Windows PowerShell 5.1 copy of `Get-DriveHealth`,
`Get-ShadowStorageMaxSize`, `Get-OfficeC2RVersion` and `Get-MalformedPathEntry`, inlined into its
packages and sensors, so a fix to one of them here needs a manual port there.

Modules are not published to any gallery. Install by path: import the manifest from a clone,

```powershell
Import-Module ./Modules/MsiTools/MsiTools.psd1
Get-Content C:\Temp\install.log | Format-MsiLog
```

or copy the module folder into a folder on `$env:PSModulePath` and run `Import-Module MsiTools`.
Publishing to the PowerShell Gallery, if wanted, gets its own issue.

### Module layout standard

Every module follows this layout; `Tests/Modules.Tests.ps1` enforces it.

```
Modules/
  <Name>/
    <Name>.psd1        # manifest
    <Name>.psm1        # loader: dot-sources Private/*.ps1 then Public/*.ps1, exports Public
    Public/<Verb-Noun>.ps1   # one exported function per file, file named after the function
    Private/*.ps1      # internal helpers, never exported
Tests/Unit/<Name>.Tests.ps1  # behavior tests for the module
```

- `Modules/` holds only module folders. Scripts live under `Scripts/<Category>/`.
- Use approved verbs. When a function is renamed, keep the old name as an `[Alias()]` on the
  function and list it in `AliasesToExport`.
- Comment-based help goes inside each function body and meets the standard below.

Manifest rules:

| Key | Rule |
| --- | --- |
| `RootModule` | `<Name>.psm1` |
| `FunctionsToExport` | Explicit list, no wildcard; exactly the `Public/*.ps1` file names |
| `AliasesToExport`, `CmdletsToExport`, `VariablesToExport` | Explicit lists, `@()` when empty |
| `PowerShellVersion` | `'7.0'` |
| `CompatiblePSEditions` | `@('Core')` |
| `RequiredModules` | Declared, `@()` when there are none |

Module behavior tests live in `Tests/Unit/` with the script tests rather than inside the module
folder: CI runs `./Tests` on PowerShell 7, the shared harness is there, and the orphaned-test check
covers them. A test imports the manifest (importing only defines
functions) and mocks with `-ModuleName <Name>`; wrap COM, registry, network and other
machine-touching calls in a `Private/` helper so they can be mocked on any OS. A test that must use
the real Windows-only object (for example the Windows Installer COM object) goes in the same file,
in its own `Describe` with `-Skip:(-not $script:onWindows)`, where `$script:onWindows = $env:OS -eq 'Windows_NT'`
is set in `BeforeDiscovery`.

## Prerequisites

PowerShell 7.0 or later. Windows PowerShell 5.1 is not supported (#145): module manifests
require 7.0, and the scripts are written and tested for PowerShell 7 only. Some scripts still
lack the `#Requires -Version 7.0` line the standard asks for; `Tests/StandardsBaseline.psd1` lists
them, and #262 clears them. Most scripts are Windows-only; each script's `.NOTES` help names its
own prerequisites (admin rights, RSAT, a vendor agent).

### Required PowerShell Modules

```powershell
# Install the pinned test modules (Pester 5.6.1, PSScriptAnalyzer 1.23.0). Uses Install-PSResource
# from PowerShell 7.4; on 7.0-7.3 install Microsoft.PowerShell.PSResourceGet first.
. ./Tests/Install-TestDependencies.ps1
# ActiveDirectory ships with RSAT, not the PowerShell Gallery.
```

### External Repositories

Some scripts depend on external repositories. See `EXTERNAL_REPOS.txt` for:
- Repositories to star for updates
- Installation instructions

## Contributing

1. Follow the [PowerShell coding standard](./STANDARDS.md), including approved PowerShell verbs (`Get-Verb`) for new script and function names
2. Write tests for all new scripts
3. Add comment-based help that meets the standard below
4. Run the local gate before pushing, as listed in `.gates.toml`: the Pester suite (it includes
   the analyzer and standards checks), `Tools/Test-ScriptPatterns.ps1`, and `actionlint` when a
   workflow changes
5. Create feature branches for changes
6. Save PowerShell files (`.ps1`, `.psm1`, `.psd1`) as UTF-8. A BOM is allowed but not
   required. Never UTF-16: secret scanners cannot read it. `Tests/Encoding.Tests.ps1` fails on a
   tracked UTF-16 file, and the Gitleaks workflow scans the new commits of each pull request and
   of each push to `main` for credentials.
7. Keep UTF-16 out of every file type. Any added or changed file that starts with a UTF-16 byte
   order mark fails, and PowerShell files must be UTF-8 and never UTF-16 without a byte order
   mark. The Gitleaks workflow checks every commit, so re-encoding the file in a later commit
   does not clear it.

### Comment-based help standard

Every `.ps1` under `Scripts/` and `Modules/`, and every exported function in a `.psm1`, has a
comment-based help block with:

| Keyword | Requirement |
| --- | --- |
| `.SYNOPSIS` | One line saying what it does |
| `.DESCRIPTION` | What it reads or changes, and its output |
| `.PARAMETER` | One per declared parameter |
| `.EXAMPLE` | At least one; at least two when it takes parameters |
| `.NOTES` | Prerequisites: admin rights, a vendor agent (Tanium, Altiris, ...), required modules, PowerShell edition. Write `None` if there are none |

Rules:

- Place the block at the top of a script (before `param()`), or as the first thing inside a
  function body.
- Test files (`Tests/**`) are exempt.
- Help is read in the shell with `Get-Help <path-or-function> -Full`. There are no separate
  per-script Markdown pages yet: the planned documentation site (#261) will generate them from
  this help, so the help stays the single source.
- `Analyze-HelpCoverage.ps1` grades every file against this standard (Complete, Partial or None)
  without running any script. Run it locally before opening a PR; CI fails on anything outside
  `Tests/**` graded below Complete, with today's offenders listed in `Tests/StandardsBaseline.psd1`.

## Documentation

- [STANDARDS.md](./STANDARDS.md) - The PowerShell coding standard: naming, output, errors, style and how each rule is checked
- [Tests/README.md](./Tests/README.md) - How the test suite is organized and run
- [MIGRATION.md](./MIGRATION.md) - The PowerShell 7 inventory: which scripts were kept, moved or retired
- [SECURITY.md](./SECURITY.md) - How to report a vulnerability
- [EXTERNAL_REPOS.txt](./EXTERNAL_REPOS.txt) - Upstream sources for archived and vendored scripts
- [BASELINE-AUDIT.md](./BASELINE-AUDIT.md) - Which CIS, Microsoft and STIG baseline audit tool to use
- [ARCHIVED.md](./ARCHIVED.md) - First-party scripts removed from main, and where to find them in git history
- Comment-based help in each script: `Get-Help <path-to-script> -Full` (see the standard above)

---

Initial import: 2025-10-14 (tag `v0.1-baseline`)

