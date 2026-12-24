# powershell-utilities

PowerShell 7 scripts and modules for Windows system administration: Active Directory and Group
Policy, networking and time, Office, storage health, security posture, and everyday helpers.
Every script and every exported module command carries comment-based help, and every one has
Pester behavior tests that run in CI on each pull request.

The [documentation site](https://jesse-slaton.github.io/powershell-utilities/) has the guides, one
generated reference page per script and exported module command, and the standards.

## Requirements

- PowerShell 7.0 or later. Windows PowerShell 5.1 is not supported.
- Windows for most scripts. Each script's `.NOTES` help names what else it needs: admin rights,
  RSAT (`ActiveDirectory`, `GroupPolicy`), Office, or a vendor agent.
- Optional, for the Markdown check in the [git hooks](#git-hooks): Node.js 22 or later (with
  npm), which the pinned `markdownlint-cli2` requires.

## Getting started

Clone the repository, then read a script's help before running it:

```powershell
Get-Help './Scripts/Network/Get-TimeZoneConfiguration.ps1' -Full
./Scripts/Network/Get-TimeZoneConfiguration.ps1
```

Quote the path when it has a space (`DSQuery Shortcut.ps1`). The help says what a script changes,
and whether it supports `-WhatIf`.

Modules are not published to a gallery. Import one from the clone:

```powershell
Import-Module ./Modules/MsiTools/MsiTools.psd1
Get-Content C:\Temp\install.log | Format-MsiLog
```

or copy its folder into a folder on `$env:PSModulePath` and run `Import-Module MsiTools`.

## Modules

| Module | What it does | Commands |
| --- | --- | --- |
| `AgentContract` | The rules for a script that an AI agent may run: JSON output, fixed exit codes, an allowed root folder, an item cap and a dry run with a plan token. PowerShell 7.4 or later. See the [guide](docs/guides/agent-scripts.md). | `Invoke-AgentContract`, `Exit-AgentContract` |
| `BaselineAudit` | Read, summarize and view the baseline audit result that the HardeningKitty and PowerSTIG audit scripts write. Viewing a saved result needs only PowerShell 7, not the audit tool. | `Read-BaselineAuditResult`, `Get-BaselineAuditSummary`, `Export-BaselineAuditHtml` |
| `ChromeProfile` | Back up and restore a Google Chrome profile or its bookmarks, and list installed extensions. | `Backup-ChromeProfile`, `Restore-ChromeProfile`, `Backup-ChromeBookmark`, `Restore-ChromeBookmark`, `Get-ChromeExtension` |
| `DisaStig` | The PowerSTIG helpers that `Invoke-PowerStigAudit.ps1` uses: host and prerequisite checks, STIG selection, STIG data reading and MOF compilation. Windows PowerShell 5.1 (Desktop edition) only. | `Test-StigAuditHost`, `Get-StigMissingPrerequisite`, `Get-StigPowerStigModuleBase`, `Get-StigAuditOperatingSystem`, `Resolve-StigAuditTarget`, `Select-StigRelease`, `Get-StigDefinition`, `Resolve-StigAuditDomain`, `Invoke-StigMofCompile` |
| `MsiTools` | Color an MSI log on the console and read the properties of an MSI file. | `Format-MsiLog`, `Get-MsiFileInfo` |
| `OfficeC2R` | Query Office Click-to-Run (update channel, version, bitness) and switch its update channel. | `Get-OfficeC2RChannel`, `Get-OfficeC2RVersion`, `Get-OfficeC2RBitness`, `Get-Bitness`, `Set-OfficeC2RChannel` |
| `PathRepair` | Find and repair malformed PATH entries, and restore the User PATH from its backup. | `Get-MalformedPathEntry`, `Repair-PathEntry`, `Restore-PathFromBackup` |
| `RemoteTarget` | Run a script block locally, or on remote computers over WinRM (`-ComputerName`) or SSH (`-HostName`), with the target parameters of `Invoke-Command`. Loads on Windows PowerShell 5.1 and PowerShell 7. | `Invoke-ScriptOnTarget` |
| `SearchableLog` | A synchronous single-file logger: plain ASCII, one line per entry, plus a console status mark. | `Initialize-LogSession`, `Write-Log`, `Close-LogSession`, `Format-LogText`, `Format-StatusMark` |
| `SecurityPosture` | BitLocker volume status with its Active Directory recovery backup, and Device Guard properties and status. | `Get-BitLockerVolumeStatus`, `Get-DeviceGuardSecurityProperty`, `Get-DeviceGuardStatus` |
| `SettingsBackup` | Read, compare and restore registry values under `HKEY_LOCAL_MACHINE` with their exact kind and data, for scripts that back up a setting before they change it. Loads on Windows PowerShell 5.1 and PowerShell 7. | `Get-SettingRegistryValue`, `Get-SettingBackupState`, `Get-SettingValueText`, `Restore-SettingRegistryValue` |
| `Shortcut` | Create, read, change and delete Windows shortcut (`.lnk`) and Internet shortcut (`.url`) files without `WScript.Shell`. Windows only. | `New-Shortcut`, `Get-Shortcut`, `Set-Shortcut`, `Remove-Shortcut` |
| `StorageHealth` | Disk, SMART, SSD and Volume Shadow Copy checks for the local computer. | `Get-DriveHealth`, `Get-SmartAttribute`, `Test-SSD`, `Test-ShadowCopy`, `Get-LastShadowCopyDate`, `Get-ShadowStorageMaxSize`, `Enable-SystemDriveRestore` |
| `SupportPath` | Pick the folder a script writes to: its own parameter, else the machine `SUPPORT_PATH` or `SUPPORT_LOGS_PATH` variable that `Initialize-SupportPath.ps1` sets, else the user or SYSTEM temp folder. | `Resolve-SupportPath` |

Some commands also answer to an older name through an alias (for example `Colorize-MsiLog`);
`Get-Command -Module <Name>` lists them.

## Scripts

| Category | Script | What it does |
| --- | --- | --- |
| `ActiveDirectory` | `Get-AllWorkstationsOUs` | Exports stale enabled Windows workstation accounts and their OUs to a CSV file. |
| `ActiveDirectory` | `Get-GPProcessingTime` | Gets Group Policy processing time from the Group Policy event log on local and remote computers. |
| `ActiveDirectory` | `Get-LastComputerPolicyRefresh` | Reports how long ago Group Policy last finished processing for the computer. |
| `Application` | `Remove-TableauDesktop` | Runs a Tableau Desktop uninstaller silently. |
| `Development` | `Test-Threatpulse` | Tests whether web traffic goes through the Symantec (Broadcom) WSS/ThreatPulse proxy. |
| `FileSystem` | `Get-WiredLANProfile` | Outputs the 802.1X settings of the first wired LAN profile and the dot3svc status. |
| `FileSystem` | `Read-XmlFile` | Defines `Read-XmlFile`, which loads a file as an `[xml]` document. |
| `FileSystem` | `Test-JsonFile` | Tests whether a file contains valid JSON. |
| `FileSystem` | `Test-XmlFile` | Tests whether a file contains valid XML. |
| `General` | `DSQuery Shortcut` | Creates "Manage Distribution Lists" shortcuts that open the Active Directory Find dialog. |
| `General` | `Get-COMObject` | Defines `Get-ComObject` and lists the registered COM ProgIDs. |
| `General` | `Get-IndexedItem` | Defines `Get-IndexedItem`, which gets files indexed by Windows Search. |
| `General` | `Get-ServiceNowUserList` | Checks domain credentials against Active Directory and reads every ServiceNow user record. |
| `General` | `Get-Weather` | Defines `Get-Weather`, which returns the current weather for a postal code from OpenWeatherMap. |
| `General` | `Get-WindowsErrorCodeInfo` | Defines `Get-WindowsErrorCodeInfo`, which looks up Windows error codes. |
| `General` | `Initialize-SupportPath` | Creates the support folder and its compressed Logs folder and sets the machine `SUPPORT_PATH` and `SUPPORT_LOGS_PATH` variables. |
| `General` | `New-MtrWallpaper` | Sets a random custom wallpaper on a Microsoft Teams Room system. |
| `General` | `Restart-DLO` | Restarts the DLO (Desktop and Laptop Option) backup client and clears the user's DLO settings. |
| `General` | `Search-WindowsIndex` | Defines `Search-WindowsIndex`, which finds files through the Windows Search index. |
| `General` | `ConvertTo-TextCase` | Defines `ConvertTo-TextCase`, which converts text to a chosen case, and `Set-ProperCase`. |
| `General` | `Test-VPNConnection` | Defines `Test-VPNConnection`, which checks for an active VPN connection. |
| `Network` | `Disable-NetBiosOverTcpIp` | Disables NetBIOS over TCP/IP on every IP-enabled adapter. |
| `Network` | `Enable-NtpClient` | Points the Windows Time service at time.windows.com with a 15-minute poll interval. |
| `Network` | `Enable-TimeZoneUpdate` | Turns on automatic time zone updates (the tzautoupdate service and location access). |
| `Network` | `Find-WMIPigs` | Records WMI activity for a set number of seconds (five by default), matches it to the calling processes, and writes CSV and JSON plus the report rows to the pipeline. |
| `Network` | `Get-CrestronAPIData` | Reads account, device, group and status data from the Crestron XiO Cloud API. |
| `Network` | `Get-DeviceLocationReport` | Reports the computer's approximate address, coordinates and public IP address. |
| `Network` | `Get-DuplicateIpComputer` | Lists Active Directory computers whose DNS name resolves to another computer's IPv4 address. |
| `Network` | `Get-TimeZoneConfiguration` | Reports the automatic time zone and NTP settings. |
| `Network` | `Test-DomainSecureChannel` | Tests the computer's secure channel to its domain. |
| `Office` | `Get-OutlookInbox` | Defines `Search-Office2016`, which searches indexed Outlook items through Windows Search. |
| `Office` | `Get-PowerShellType` | Defines `Get-PowerShellType`, which reports the PowerShell edition and platform. |
| `Office` | `Invoke-OfficeLanguagePackDialog` | Shows a dialog that adds or removes an Office 365 language pack. |
| `Office` | `Test-Command` | Defines `Test-Command`, which reports whether a command is available. |
| `Office` | `Test-SoapData` | Defines `Test-SoapData`, which checks that a web response contains a SOAP body. |
| `System` | `Get-LoadAvg` | Samples CPU load on Active Directory computers and outputs an average per computer. |
| `System` | `Get-OSArchitecture` | Reports whether the operating system is 64-bit or 32-bit. |
| `System` | `Get-WMIActivityTrace` | Captures WMI activity for three minutes and reports which processes ran which operations. |
| `System` | `Install-PSWindowsUpdateModule-Package` | Installs the PSWindowsUpdate module if it is missing. |
| `System` | `Remove-WsusSetting` | Removes the Windows Update (WSUS) policy settings and restarts the Windows Update service. |
| `System` | `Reset-AclInheritance` | Defines `Reset-AclInheritance`, which removes explicit ACEs and re-enables inheritance. |
| `System` | `Reset-Display` | Disables and re-enables every monitor device to reset the displays. |
| `System` | `Update-PSModule` | Defines `Update-PSModule`, which updates Gallery modules and removes older versions. |
| `Utilities` | `Export-GPOAudit` | Exports an HTML report for every Group Policy Object in the domain. |

### Renamed scripts

A scheduled task or a deployment that uses the old path has to be changed.

| Old path | New path |
| --- | --- |
| `Analyze-HelpCoverage.ps1` | `Measure-HelpCoverage.ps1` |
| `Scripts/ActiveDirectory/GetLastComputerPolicyRefresh.ps1` | `Scripts/ActiveDirectory/Get-LastComputerPolicyRefresh.ps1` |
| `Scripts/Application/RemoveTableauDesktop.ps1` | `Scripts/Application/Remove-TableauDesktop.ps1` |
| `Scripts/General/CreateSupportPath.ps1` | `Scripts/General/Initialize-SupportPath.ps1` |
| `Scripts/Network/CheckDomainTrust.ps1` | `Scripts/Network/Test-DomainSecureChannel.ps1` |
| `Scripts/Network/DisableNetBIOS.ps1` | `Scripts/Network/Disable-NetBiosOverTcpIp.ps1` |
| `Scripts/Network/EnableNTPClient.ps1` | `Scripts/Network/Enable-NtpClient.ps1` |
| `Scripts/Network/EnableTimeZoneUpdate.ps1` | `Scripts/Network/Enable-TimeZoneUpdate.ps1` |
| `Scripts/Network/GetLocation.ps1` | `Scripts/Network/Get-DeviceLocationReport.ps1` |
| `Scripts/Network/GetTZConfiguration.ps1` | `Scripts/Network/Get-TimeZoneConfiguration.ps1` |
| `Scripts/Network/multipleips.ps1` | `Scripts/Network/Get-DuplicateIpComputer.ps1` |
| `Scripts/Office/ChangeOLP.ps1` | `Scripts/Office/Invoke-OfficeLanguagePackDialog.ps1` |
| `Scripts/System/PSWindowsUpdateModule-Package.ps1` | `Scripts/System/Install-PSWindowsUpdateModule-Package.ps1` |
| `Scripts/System/RemoveWSUSSettings.ps1` | `Scripts/System/Remove-WsusSetting.ps1` |
| `Scripts/System/ResetDisplay.ps1` | `Scripts/System/Reset-Display.ps1` |
| `Scripts/System/UpdatePSModules.ps1` | `Scripts/System/Update-PSModule.ps1` |
| `Scripts/Utilities/GPOAudit.ps1` | `Scripts/Utilities/Export-GPOAudit.ps1` |

## Repository layout

```text
powershell-utilities/
  Scripts/       # Scripts by category (see "Scripts" above)
  Modules/       # One folder per module (see "Modules" above)
  Tests/         # Pester tests: Tests/Unit for behavior, repository-wide checks at the top
  Tools/         # Git hooks, Test-ScriptPatterns.ps1 (rules in .pattern-gate.toml), pinned lint tools
  .github/       # CI: tests, pattern check, gitleaks, pull request label and milestone checks
```

## Git hooks

An optional pre-commit hook catches encoding, formatting, analyzer, spelling, Markdown and
grammar problems before CI does. Nothing is installed until you run, once per clone (needs
PowerShell 7 and the pinned test dependencies from `Tests/Install-TestDependencies.ps1`):

```powershell
pwsh -NoProfile -File Tools/Install-GitHooks.ps1
```

The installer writes a small shim into the clone's hooks directory (`git rev-parse
--git-common-dir`, so linked worktrees work). It never writes git configuration and never sets
`core.hooksPath`; when a `core.hooksPath` is already in effect, it prints a notice and leaves
git configuration unchanged, while still writing the shim to the common hooks directory (git
runs it only if the configured hooks path chains to that directory). It refuses to overwrite a
hook it did not write unless you pass `-Force` (the old hook is backed up), and `-Uninstall`
removes only its own shim. The logic lives in `Tools/Hooks/` and updates with the repository.

The hook judges staged (index) content, not the working tree:

- **PowerShell checks** run on staged `.ps1`, `.psm1` and `.psd1` files: the encoding rule
  (the same rule as `Get-PowerShellEncodingProblem` in `Tests/TestHelpers.psm1`; the hook keeps
  its own copy in `Tools/Hooks/GitHooks.psm1`, so it never loads test code), formatting with
  `Invoke-Formatter` (`PSScriptAnalyzerSettings.psd1`), and PSScriptAnalyzer. On a formatting
  failure run `pwsh -NoProfile -File Tools/Hooks/Invoke-PreCommit.ps1 -Fix`, then `git add` the files.
  `-Fix` rewrites in place on Windows and writes a `<file>.formatted` sidecar on macOS and Linux
  (keeping the source file mode) for you to review and move over the file; it refuses symbolic
  links, junctions or other reparse points in the path, hard-linked files on Windows (where it
  rewrites in place), and staged blobs that change during the run.
- **Text checks** run on every commit that stages text, including a docs-only commit, before the
  PowerShell early exit: `typos` on all staged text files (`.typos.toml`), `markdownlint-cli2` on
  staged Markdown (`.markdownlint-cli2.jsonc`, line length off), and the `prose-tooling` grammar
  client on staged Markdown. A missing tool skips with a printed notice. A `TYPOS_BIN`,
  `MARKDOWNLINT_CLI2_BIN`, `PROSE_TOOLING_DIR` or `PROSE_TOOLING_PYTHON` override that names a
  missing file blocks. `prose-tooling` uses `PROSE_TOOLING_DIR` (default
  `~/Developer/prose-tooling`) and only a local LanguageTool server (`PROSE_LINT_SERVER`, default
  `http://localhost:8081`); proxy variables are cleared for the client. CI always runs `typos`
  and `markdownlint-cli2` over the whole tree (job `text-check`), and the local gate runs them
  too (skipped there when the tool, or for Markdown the locked `Tools/Lint` install, is absent). The grammar check does not run in CI or the local
  gate.

Install `typos` from <https://github.com/crate-ci/typos>, and the pinned `markdownlint-cli2` with
`npm ci --prefix Tools/Lint`, which needs Node.js 22 or later (its `engines` requirement).
That install uses the lockfile and its security overrides, and the hook finds it there before
any copy on `PATH`; a global npm install skips both. Tool versions are pinned in
`.lint-tools.toml`; CI installs the same versions (typos verified by SHA-256,
`markdownlint-cli2` from the committed lockfile) and fails when its pins differ.
To skip the hook once, use `git commit --no-verify`; an automated agent must fix the failure
instead.

## Contributing

Install the pinned test modules, follow the coding standard, write tests, and run the local gate
before pushing:

```powershell
. ./Tests/Install-TestDependencies.ps1
```

The [contributor guide](https://jesse-slaton.github.io/powershell-utilities/guides/contributing/)
covers the coding standard, the module layout, and the checks a change must pass. It links to
[STANDARDS.md](./STANDARDS.md) rather than repeating it.

`Get-DriveHealth`, `Get-ShadowStorageMaxSize`, `Get-OfficeC2RVersion` and `Get-MalformedPathEntry`
also exist as Windows PowerShell 5.1 copies in tanium-powershell, inlined into its packages and
sensors. A fix to one of them here needs a matching change there.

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
- Help is read in the shell with `Get-Help <path-or-function> -Full`. The documentation site
  (#261) has one reference page per script and exported module function under `docs/reference/`,
  generated from this help by `Tools/Docs/Build-ReferenceDocs.ps1`, so the help stays the single
  source. After a help change, run that script and commit the pages; the gate and the Docs
  workflow run it with `-Check` and fail when a page is out of date (#293).
- The first `.LINK` of every script and exported function is its page URL (`SiteUrl` in
  `.reference-docs.psd1`), so `Get-Help <name> -Online` opens the page; other `.LINK` lines follow
  it. A function library's functions share the library's page URL. `-Check` fails when one is
  missing or wrong; `Build-ReferenceDocs.ps1 -FixLinks` sets them (#294).
- `Measure-HelpCoverage.ps1` grades every file against this standard (Complete, Partial or None)
  without running any script. Run it locally before opening a PR; CI fails on anything outside
  `Tests/**` graded below Complete and on any function nested inside another function, which is
  reported as an ungraded nested helper. The three helpers that predate that check are listed in
  `Tests/NestedHelpersBaseline.psd1`, each as `EnclosingFunction/NestedFunction`; an entry that
  no longer matches a helper fails the check too.

### Module layout standard

Every module follows this layout; `Tests/Modules.Tests.ps1` enforces it.

```text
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

Exceptions: `DisaStig` declares `PowerShellVersion = '5.1'` and `CompatiblePSEditions = @('Desktop')`,
because the PowerSTIG audit it serves runs only on Windows PowerShell 5.1. `RemoteTarget` declares
`PowerShellVersion = '5.1'` and `CompatiblePSEditions = @('Desktop', 'Core')`, because scripts on
both editions use it for their remote target parameters (STANDARDS.md, "Remote targets").
`SettingsBackup` declares the same two values, because scripts on both editions back up settings.
`AgentContract` declares `PowerShellVersion = '7.4'`, because it turns on
`$PSNativeCommandUseErrorActionPreference`, which is a stable feature only from 7.4.
`Tests/Modules.Tests.ps1` lists all four by name; every other module follows the table.

Module behavior tests live in `Tests/Unit/` with the script tests rather than inside the module
folder: CI runs the test files listed in `Tests/shards.psd1` on PowerShell 7, the shared harness
is there, and the orphaned-test check covers them. A test imports the manifest (importing only defines
functions) and mocks with `-ModuleName <Name>`; wrap COM, registry, network and other
machine-touching calls in a `Private/` helper so they can be mocked on any OS. A test that must use
the real Windows-only object (for example the Windows Installer COM object) goes in the same file,
in its own `Describe` with `-Skip:(-not $script:onWindows)`, where `$script:onWindows = $env:OS -eq 'Windows_NT'`
is set in `BeforeDiscovery`.

## Documentation

The [documentation site](https://jesse-slaton.github.io/powershell-utilities/) has the guides, the
reference pages, and the standards. In this repository:

- [SECURITY.md](./SECURITY.md) - How to report a vulnerability
- [Tests/README.md](./Tests/README.md) - How the test suite is organized and run
