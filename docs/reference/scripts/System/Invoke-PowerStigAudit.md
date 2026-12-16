# Invoke-PowerStigAudit

<!-- Generated from the comment-based help in Scripts/System/Invoke-PowerStigAudit.ps1. Edit the help there, not this page. -->

Audits the local computer against a DISA STIG with PowerSTIG and writes the shared audit JSON report.

Script: [`Scripts/System/Invoke-PowerStigAudit.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Invoke-PowerStigAudit.ps1)

## Description

Resolves the running Windows version and role to the matching PowerSTIG 4.30.0 STIG, compiles a DSC configuration to a unique temp folder, and tests the computer with Test-DscConfiguration -ReferenceConfiguration. For supported automated rules (Registry, WindowsFeature, and WindowsOptionalFeature) it reads the current value with Invoke-DscResource -Method Get using the module name and version from that sub-rule's DSC result entry, and leaves CurrentValue null for other resource types or when no module metadata is available; it never asks for Method Set. CurrentValue lists only the sub-rule's compared Name\=Value pairs sorted by name and joined by '; '; a value containing ';', '\=', or a double quote is wrapped in double quotes with embedded quotes doubled, and array values are joined with ', '. It never calls Start-DscConfiguration and changes no settings. The shared contract JSON is UTF-8 without a BOM; an optional STIG Viewer checklist is created with New-StigCheckList, and each automated rule's checklist status is then set from the report's result. Manual rules are Manual, missing results NotRead, and nothing unread is Passed. A rule PowerSTIG skips because its organizational value is empty is NotRead. On a domain-joined computer the domain and forest names are passed to PowerSTIG so user-rights rules include the domain groups. Supports Windows 10, Windows 11, and Server 2016 through 2025; refuses others.

## Syntax

```powershell
Invoke-PowerStigAudit.ps1 [-OutputPath] <string> [[-ChecklistPath] <string>] [<CommonParameters>]
```

## Parameters

### -OutputPath

Path of the shared contract JSON report file.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

### -ChecklistPath

Optional path of a STIG Viewer .ckl checklist to create with New-StigCheckList. Must differ from OutputPath.

- Type: `string`
- Mandatory: No
- Position: 1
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

## Notes

Windows PowerShell 5.1 (Desktop edition, 64-bit) only; PowerShell 7 and a 32-bit process on 64-bit Windows are refused. Requires administrator elevation, a running WinRM service, and PowerSTIG 4.30.0 with its 14 required modules installed at exactly the listed versions under \$env:ProgramFiles\\WindowsPowerShell\\Modules (outside this repository). Newer versions and copies in other folders do not satisfy the check: the composite resources import fixed module versions, and the LCM runs as SYSTEM, which does not see per-user module folders; the check accepts only that folder. From an elevated PowerShell 7 session, save PowerSTIG and those exact versions listed in the 4.30.0 manifest RequiredModules with Save-PSResource -Path "\$env:ProgramFiles\\WindowsPowerShell\\Modules".

The DSC Local Configuration Manager runs as SYSTEM and uses the machine-wide execution policy (MachinePolicy Group Policy first, then LocalMachine), not the caller's Process or CurrentUser policy. A scope value of Default counts as unset. On a client with both machine scopes unset the policy is Restricted. The audit stops before compiling when that effective machine policy cannot be determined or is anything other than RemoteSigned, Unrestricted, or Bypass. Fix LocalMachine with Set-ExecutionPolicy -Scope LocalMachine RemoteSigned from an elevated 64-bit Windows PowerShell 5.1 session; when MachinePolicy Group Policy sets it, have an administrator change the computer Group Policy to allow the modules (Set-ExecutionPolicy -Scope LocalMachine cannot override it). SYSTEM's own CurrentUser policy and a machine-wide PSExecutionPolicyPreference environment variable are not checked; a mismatch shows as a DSC error, never a false Passed. Applies no configuration. Standalone servers use the MS STIG. The report names the STIG version used.

Not standalone: the script imports this repository's DisaStig module from ../../Modules/DisaStig relative to the script, so copy that folder with it.
