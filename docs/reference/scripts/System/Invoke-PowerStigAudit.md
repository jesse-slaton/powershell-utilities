# Invoke-PowerStigAudit

<!-- Generated from the comment-based help in Scripts/System/Invoke-PowerStigAudit.ps1. Edit the help there, not this page. -->

Audits the local computer, or remote computers over WinRM, against a DISA STIG with PowerSTIG and writes the shared audit JSON report.

Script: [`Scripts/System/Invoke-PowerStigAudit.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Invoke-PowerStigAudit.ps1)

## Description

Resolves the running Windows version and role to the matching PowerSTIG 4.30.0 STIG, compiles a DSC configuration to a unique temp folder, and tests the computer with Test-DscConfiguration -ReferenceConfiguration. For supported automated rules (Registry, WindowsFeature, and WindowsOptionalFeature) it reads the current value with Invoke-DscResource -Method Get using the module name and version from that sub-rule's DSC result entry, and leaves CurrentValue null for other resource types or when no module metadata is available; it never asks for Method Set. CurrentValue lists only the sub-rule's compared Name\=Value pairs sorted by name and joined by '; '; a value containing ';', '\=', or a double quote is wrapped in double quotes with embedded quotes doubled, and array values are joined with ', '. It never calls Start-DscConfiguration and changes no settings. The shared contract JSON is UTF-8 without a BOM; an optional STIG Viewer checklist is created with New-StigCheckList, and each automated rule's checklist status is then set from the report's result. Manual rules are Manual, missing results NotRead, and nothing unread is Passed. A rule PowerSTIG skips because its organizational value is empty is NotRead. On a domain-joined computer the domain and forest names are passed to PowerSTIG so user-rights rules include the domain groups. Supports Windows 10, Windows 11, and Server 2016 through 2025; refuses others. Rules whose Windows feature is unavailable on this host, and ACL rules whose principal cannot be resolved on this host, are skipped during compilation and reported NotRead instead of stopping the whole audit; manual rules are also left out of the compiled MOF.

With no target parameter it runs on this computer and returns the report object, as before. -WhatIf runs every check and then stops before compiling or writing anything; -Confirm asks once, at that point.

With -InstallPrerequisites, when a prerequisite is missing the script installs PowerSTIG 4.30.0 and its required modules into \$env:ProgramFiles\\WindowsPowerShell\\Modules (for all users, where the LCM running as SYSTEM searches) before it audits. The install is opt-in and High impact: it asks once before installing, -WhatIf installs nothing, and -Confirm:\$false installs without a prompt. Without the switch nothing is ever installed; a missing prerequisite still stops the audit with the install steps. The install uses Install-PSResource (PSResourceGet) and falls back to Install-Module (PowerShellGet v2) where PSResourceGet is absent; -PrerequisiteSource names a registered repository for both, such as an offline one, and empty uses PSGallery for both. What is installed is logged to the support logs folder.

With -ComputerName or -Session it runs the same functions on each target over WinRM through Invoke-ScriptOnTarget (Modules/RemoteTarget), which sends this repository's DisaStig module into the session, so DisaStig is not installed there. Each target checks its own edition, architecture and prerequisites (PowerSTIG 4.30.0 and its modules) before it compiles or writes anything, then audits itself and writes the JSON report, and the checklist when asked, on the target; the files are not copied back. Each rule row of the report comes back on the pipeline with PSComputerName set to the target. Read a report later with Invoke-Command -ComputerName PC01 \{ Get-Content -LiteralPath D:\\Audit\\stig.json -Raw \}, or copy it with Copy-Item -FromSession. A target that cannot be reached, or whose audit stops with an error, writes an error and the others still run; -ErrorAction Stop makes it stop the run. -WhatIf and -Confirm apply to each target, and the preview or question names the target.

## Syntax

```powershell
Invoke-PowerStigAudit.ps1 [-OutputPath] <string> [[-ChecklistPath] <string>] [-InstallPrerequisites] [-PrerequisiteSource <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
Invoke-PowerStigAudit.ps1 [-OutputPath] <string> [[-ChecklistPath] <string>] -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-InstallPrerequisites] [-PrerequisiteSource <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
Invoke-PowerStigAudit.ps1 [-OutputPath] <string> [[-ChecklistPath] <string>] -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-InstallPrerequisites] [-PrerequisiteSource <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -OutputPath

Path of the shared contract JSON report file. With a remote target it must be a local full path on the target, such as D:\\Audit\\stig.json; a UNC path cannot be reached from a remote session.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

### -ChecklistPath

Optional path of a STIG Viewer .ckl checklist to create with New-StigCheckList. Must differ from OutputPath. With a remote target it must be a local full path on the target, such as D:\\Audit\\stig.ckl; omit it, or pass an empty string, for no checklist.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

### -ComputerName

The computers to audit over WinRM. SSH is not offered: PowerSTIG needs Windows PowerShell 5.1.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -Credential

The account for the WinRM connection. Defaults to the current user.

- Type: `pscredential`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -Port

The port for the WinRM connection. Defaults to the WinRM default port.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -UseSSL

Connects over WinRM with HTTPS.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -ConfigurationName

The WinRM session configuration (endpoint) on the target. Defaults to Microsoft.PowerShell, the 64-bit Windows PowerShell 5.1 endpoint that PowerSTIG needs.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -Session

WinRM sessions you opened with New-PSSession. They are used as they are and left open; a session that is not WinRM is refused before anything runs.

- Type: `System.Management.Automation.Runspaces.PSSession[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Session

### -ThrottleLimit

The most targets to connect to and run on at once. Defaults to 32.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, Session

### -InstallPrerequisites

Installs PowerSTIG 4.30.0 and its required modules, for all users, when any is missing, before the audit runs. Opt-in and High impact: without it the audit only checks and reports what is missing. -WhatIf installs nothing; -Confirm:\$false installs without a prompt. With a remote target the install runs on the target, and -Confirm:\$false is required unless -WhatIf is given, because a remote session cannot show the High-impact confirmation. Windows PowerShell 5.1 does not ship PSResourceGet, so where Install-PSResource is absent the Install-Module fallback needs NuGet provider 2.8.5.201 or later and the named repository already installed; the script never bootstraps NuGet or registers a repository.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -PrerequisiteSource

Name of a registered PSResourceGet or PowerShellGet repository to install the prerequisites from, such as an offline repository. Requires -InstallPrerequisites; the script refuses it without the switch. Empty (the default) uses PSGallery. An offline repository must contain the full package dependency closure.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
.\Invoke-PowerStigAudit.ps1 -OutputPath C:\Temp\stig-audit.json
```

Audits the local computer and writes the JSON report.

### Example 2

```powershell
.\Invoke-PowerStigAudit.ps1 -OutputPath C:\Temp\stig-audit.json -ChecklistPath C:\Temp\stig-audit.ckl -Verbose
```

Also writes a STIG Viewer checklist and prints the STIG version and release.

### Example 3

```powershell
.\Invoke-PowerStigAudit.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential) -OutputPath D:\Audit\stig.json
```

Audits PC01 and PC02 over WinRM on their Microsoft.PowerShell endpoint. Each target writes D:\\Audit\\stig.json on itself, and every rule row comes back with PSComputerName set to it.

### Example 4

```powershell
$session = New-PSSession -ComputerName SRV01
.\Invoke-PowerStigAudit.ps1 -Session $session -OutputPath D:\Audit\stig.json -ChecklistPath D:\Audit\stig.ckl
Copy-Item -FromSession $session -Path D:\Audit\stig.json, D:\Audit\stig.ckl -Destination C:\Reports
```

Audits SRV01 in a session you opened, then copies the report and checklist back; the session stays open.

### Example 5

```powershell
.\Invoke-PowerStigAudit.ps1 -OutputPath C:\Temp\stig-audit.json -InstallPrerequisites -Confirm:$false
```

Installs PowerSTIG 4.30.0 and its required modules, for all users, without a prompt, then runs the audit. Use -PrerequisiteSource LocalPsRepo to install from an offline repository instead of the PowerShell Gallery.

## Notes

Windows PowerShell 5.1 (Desktop edition, 64-bit) only; PowerShell 7 and a 32-bit process on 64-bit Windows are refused. Requires administrator elevation, a running WinRM service, and PowerSTIG 4.30.0 with its 14 required modules installed at exactly the listed versions under \$env:ProgramFiles\\WindowsPowerShell\\Modules (outside this repository). Newer versions and copies in other folders do not satisfy the check: the composite resources import fixed module versions, and the LCM runs as SYSTEM, which does not see per-user module folders; the check accepts only that folder. From an elevated PowerShell 7 session, save PowerSTIG and those exact versions listed in the 4.30.0 manifest RequiredModules with Save-PSResource -Path "\$env:ProgramFiles\\WindowsPowerShell\\Modules", or run this script with -InstallPrerequisites to install them from an elevated 64-bit Windows PowerShell 5.1 session instead.

The DSC Local Configuration Manager runs as SYSTEM and uses the machine-wide execution policy (MachinePolicy Group Policy first, then LocalMachine), not the caller's Process or CurrentUser policy. A scope value of Default counts as unset. On a client with both machine scopes unset the policy is Restricted. The audit stops before compiling when that effective machine policy cannot be determined or is anything other than RemoteSigned, Unrestricted, or Bypass. Fix LocalMachine with Set-ExecutionPolicy -Scope LocalMachine RemoteSigned from an elevated 64-bit Windows PowerShell 5.1 session; when MachinePolicy Group Policy sets it, have an administrator change the computer Group Policy to allow the modules (Set-ExecutionPolicy -Scope LocalMachine cannot override it). SYSTEM's own CurrentUser policy and a machine-wide PSExecutionPolicyPreference environment variable are not checked; a mismatch shows as a DSC error, never a false Passed. Applies no configuration. Standalone servers use the MS STIG. The report names the STIG version used.

Not standalone: the script imports this repository's DisaStig module from ../../Modules/DisaStig relative to the script, so copy that folder with it. Remote targets also need ../../Modules/RemoteTarget on this computer.

Remote targets: WinRM only, on the default Microsoft.PowerShell endpoint (64-bit Windows PowerShell 5.1) unless -ConfigurationName names another; a PowerShell 7 or 32-bit endpoint is refused on the target before any change. Every requirement above applies on each target: PowerSTIG 4.30.0 and its required modules installed there (a target without them reports what is missing unless -InstallPrerequisites installs them there), a running WinRM service and the machine execution policy. The connecting account must be an administrator on the target; over WinRM, UAC remote restrictions filter a local administrator's token unless it is the built-in Administrator or a domain account. With -InstallPrerequisites the target installs the missing modules itself, but a remote session cannot show the High-impact confirmation, so a run against remote targets with -InstallPrerequisites is refused before any session opens unless -Confirm:\$false is given (or -WhatIf, which installs nothing).

Windows PowerShell 5.1 does not ship PSResourceGet. Where Install-PSResource is absent, the script falls back to Install-Module (PowerShellGet v2), which needs NuGet provider 2.8.5.201 or later and the named repository (PSGallery by default) already registered; the script never bootstraps NuGet or registers repositories. An offline repository must contain the package's full dependency closure, including Vmware.vSphereDsc.
