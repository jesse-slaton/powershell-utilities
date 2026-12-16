# Invoke-HardeningKittyAudit

<!-- Generated from the comment-based help in Scripts/System/Invoke-HardeningKittyAudit.ps1. Edit the help there, not this page. -->

Audits this Windows computer against a CIS or Microsoft security baseline with HardeningKitty and writes the shared result JSON plus an HTML report.

Script: [`Scripts/System/Invoke-HardeningKittyAudit.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Invoke-HardeningKittyAudit.ps1)

## Description

Runs Invoke-HardeningKitty in Audit mode only and never changes a setting. The script has no parameter that reaches another HardeningKitty mode, passes no write-mode parameter, and calls no command that changes a registry value, a service or a policy. The only files it writes are the JSON result and the HTML report.

The script selects the one HardeningKitty finding list that matches the installed Windows product, release, edition and, for Microsoft server baselines, the server role. When no list matches exactly, it stops with an error that names the supported releases; it never falls back to the nearest list. Windows 11 is detected by build number (22000 or later), because a Windows 11 registry still reports a Windows 10 ProductName. The CIS Server 2022 entry always selects the newest published benchmark (4.0.0): every Server 2022 build reports release 21H2, while that benchmark is labeled 22H2, so the older 1.0.0 list is never selected.

The result follows the shared baseline audit contract also written by the PowerSTIG audit (\#256): one UTF-8 JSON file without a byte order mark, with one row per setting. An HTML report is written beside it with the same base name and the .html extension. The command also returns one object per setting.

Machine settings need an elevated PowerShell 7 session. User lists audit the signed-in user's settings, so run that scope as the user, not elevated.

## Syntax

```powershell
Invoke-HardeningKittyAudit.ps1 [-Benchmark] <string> [[-Scope] <string>] [[-OutputPath] <string>] [[-HardeningKittyModulePath] <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -Benchmark

The benchmark family to audit: CIS or Microsoft.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No
- Accepted values: `CIS`, `Microsoft`

### -Scope

Machine for the machine-wide list (elevated), or User for the current user's list (not elevated). Defaults to Machine.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: `'Machine'`
- Pipeline input: No
- Accepted values: `Machine`, `User`

### -OutputPath

Path of the JSON result. It must end in .json. The HTML report is written beside it with the same base name and the .html extension. When blank, a generated baseline-audit-&lt;computer&gt;-&lt;benchmark&gt;-&lt;timestamp&gt;.json is written to the machine SUPPORT\_PATH folder, else the user's temp folder (the machine TEMP when running as SYSTEM). The parent folder must already exist.

- Type: `string`
- Mandatory: No
- Position: 2
- Default value: None
- Pipeline input: No

### -HardeningKittyModulePath

Optional path to the installed HardeningKitty 0.9.4 manifest or module folder. Use it when the module is not on PSModulePath. The version is checked either way; another version is refused.

- Type: `string`
- Mandatory: No
- Position: 3
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
.\Invoke-HardeningKittyAudit.ps1 -Benchmark CIS -Scope Machine -OutputPath C:\Audit\cis.json
```

Runs a CIS machine audit in an elevated session and writes C:\\Audit\\cis.json and C:\\Audit\\cis.html, then returns one object per setting.

### Example 2

```powershell
.\Invoke-HardeningKittyAudit.ps1 -Benchmark Microsoft -Scope User
```

Audits the current user's settings against the Microsoft baseline as a normal user, with the result files in the machine SUPPORT\_PATH folder, or the temp folder when that is not set.

### Example 3

```powershell
Import-Module .\Modules\BaselineAudit\BaselineAudit.psd1
Get-BaselineAuditSummary -Path C:\Audit\cis.json
```

Summarises a saved result later without running the audit again.

## Notes

Requires Windows and PowerShell 7.0 or later. HardeningKitty 0.9.4 must be installed under a PSModulePath folder such as %ProgramFiles%\\WindowsPowerShell\\Modules\\HardeningKitty\\0.9.4 with its lists folder; the audit stops with install steps when it is missing. Download the pinned release from <https://github.com/scipag/HardeningKitty/archive/refs/tags/v.0.9.4.zip>.

NotRead rule: a setting is NotRead when HardeningKitty did not read a value. When HardeningKitty used the finding list's default because the setting is absent or could not be read, that default is never shown as the current value. A failed verdict on such a row stays Failed with a null current value, because a missing setting is a real finding; a passed verdict on such a row becomes NotRead, because a value that was not read is never reported as passed. A finding HardeningKitty skipped (no admin rights or a missing tool), and a secedit finding whose exported value is empty, are NotRead too.

On a non-English system locale some upstream checks parse English tool output (auditpol in particular), so those rows can show Failed with an empty current value rather than NotRead; they are never Passed.

The audit is read-only: no setting is changed. Read the saved result later with the BaselineAudit module on PowerShell 7 (Read-BaselineAuditResult, Get-BaselineAuditSummary, Export-BaselineAuditHtml).
