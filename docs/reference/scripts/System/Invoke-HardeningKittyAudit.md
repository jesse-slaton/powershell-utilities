# Invoke-HardeningKittyAudit

<!-- Generated from the comment-based help in Scripts/System/Invoke-HardeningKittyAudit.ps1. Edit the help there, not this page. -->

Audits this Windows computer, or remote computers, against a CIS or Microsoft security baseline with HardeningKitty and writes the shared result JSON plus an HTML report.

Script: [`Scripts/System/Invoke-HardeningKittyAudit.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Invoke-HardeningKittyAudit.ps1)

## Description

Runs Invoke-HardeningKitty in Audit mode only and never changes a setting. The script has no parameter that reaches another HardeningKitty mode, passes no write-mode parameter, and calls no command that changes a registry value, a service or a policy. Apart from an opt-in -InstallPrerequisites install of the pinned HardeningKitty 0.9.4 release, the only files it writes are the JSON result and the HTML report.

HardeningKitty 0.9.4 must be installed under a PSModulePath folder with its lists folder. Without -InstallPrerequisites, a missing module stops the audit with the manual install steps. With -InstallPrerequisites, the script downloads the pinned v.0.9.4 archive, verifies its SHA256 hash before extraction, and copies HardeningKitty.psd1, HardeningKitty.psm1 and the whole lists folder into \$env:ProgramFiles\\WindowsPowerShell\\Modules\\HardeningKitty\\0.9.4. The install is opt-in and High impact: it asks once before installing, -WhatIf installs nothing, and -Confirm:\$false installs without a prompt. -PrerequisiteSource takes a local copy of the pinned archive instead of downloading it; the caller's file is hash-checked before the prompt, then copied to a private temporary file whose hash is checked again before extraction, so a replacement while the prompt is open cannot be extracted. Installs for the same destination are serialized, and on Windows the temporary staging folder is restricted to the installing identity, Administrators and SYSTEM before any file is written. The module and complete lists folder are copied before the manifest is published last with an atomic rename. A wrong hash or a failed copy leaves the destination as it was and cleans up the temporary folder; if a rollback cannot restore the previous files, the preserved backup path is named in a warning. What was installed is logged to the support logs folder (SUPPORT\_LOGS\_PATH).

The script selects the one HardeningKitty finding list that matches the installed Windows product, release, edition and, for Microsoft server baselines, the server role. Microsoft has no separate standalone list, so a server that is not a domain controller uses the member-server list even when it is workgroup-joined; domain controllers use the DC list. When no list matches exactly, it stops with an error that names the supported releases; it never falls back to the nearest list. Windows 11 is detected by build number (22000 or later), because a Windows 11 registry still reports a Windows 10 ProductName. The CIS Server 2022 entry always selects the newest published benchmark (4.0.0): every Server 2022 build reports release 21H2, while that benchmark is labeled 22H2, so the older 1.0.0 list is never selected.

The result follows the shared baseline audit contract also written by the PowerSTIG audit (\#256): one UTF-8 JSON file without a byte order mark, with one row per setting. An HTML report is written beside it with the same base name and the .html extension. The command also returns one object per setting. Each row carries the finding list's comparison Operator (\=, !\=, &lt;\=, &gt;\=, &lt;\=!0, \=\|0, contains or notcontains), so a rule such as "not named Administrator" does not read as its opposite. A list row that uses any other operator stops the audit before HardeningKitty runs.

Machine settings need an elevated PowerShell 7 session. User lists audit the signed-in user's settings, so run that scope as the user, not elevated.

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget), which sends the BaselineAudit and SupportPath modules into the session, so nothing from this repository has to be installed there. Each target audits itself and writes its JSON and HTML files on the target, under -OutputPath or the target's SUPPORT\_PATH or temp folder; the files are not copied back. The rows are also written to the pipeline, and each remote row carries PSComputerName set to the target. A target that cannot be reached, or whose audit stops with an error (HardeningKitty missing, no matching list), writes an error and the others still run; -ErrorAction Stop makes it stop the run. -WhatIf and -Confirm apply to each target, and the preview or question names the target. -Scope User is refused with a remote target before any session opens: the remote session runs as the connecting account, so it would audit that account instead of a user, and that account's elevated token is refused by the User scope.

## Syntax

```powershell
Invoke-HardeningKittyAudit.ps1 [-Benchmark] <string> [[-Scope] <string>] [[-OutputPath] <string>] [[-HardeningKittyModulePath] <string>] [-InstallPrerequisites] [-PrerequisiteSource <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
Invoke-HardeningKittyAudit.ps1 [-Benchmark] <string> [[-Scope] <string>] [[-OutputPath] <string>] [[-HardeningKittyModulePath] <string>] -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-InstallPrerequisites] [-PrerequisiteSource <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
Invoke-HardeningKittyAudit.ps1 [-Benchmark] <string> [[-Scope] <string>] [[-OutputPath] <string>] [[-HardeningKittyModulePath] <string>] [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-InstallPrerequisites] [-PrerequisiteSource <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
Invoke-HardeningKittyAudit.ps1 [-Benchmark] <string> [[-Scope] <string>] [[-OutputPath] <string>] [[-HardeningKittyModulePath] <string>] -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-InstallPrerequisites] [-PrerequisiteSource <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
Invoke-HardeningKittyAudit.ps1 [-Benchmark] <string> [[-Scope] <string>] [[-OutputPath] <string>] [[-HardeningKittyModulePath] <string>] -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-InstallPrerequisites] [-PrerequisiteSource <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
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

Machine for the machine-wide list (elevated), or User for the current user's list (not elevated). Defaults to Machine. User is refused with a remote target: run it locally as the user instead.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: `'Machine'`
- Pipeline input: No
- Accepted values: `Machine`, `User`

### -OutputPath

Path of the JSON result. It must end in .json. The HTML report is written beside it with the same base name and the .html extension. When blank, a generated baseline-audit-&lt;computer&gt;-&lt;benchmark&gt;-&lt;timestamp&gt;.json is written to the machine SUPPORT\_PATH folder, else the user's temp folder (the machine TEMP when running as SYSTEM). The parent folder must already exist. With a remote target it must be a local full path on the target, such as D:\\Audit\\cis.json; a UNC path cannot be reached from a remote session. Omit it (or pass an empty string) to use the target's SUPPORT\_PATH or temp folder.

- Type: `string`
- Mandatory: No
- Position: 2
- Default value: None
- Pipeline input: No

### -HardeningKittyModulePath

Optional path to the installed HardeningKitty 0.9.4 manifest or module folder. Use it when the module is not on PSModulePath. The version is checked either way; another version is refused. With a remote target it must be a local full path on the target, such as C:\\Tools\\HardeningKitty\\0.9.4.

- Type: `string`
- Mandatory: No
- Position: 3
- Default value: None
- Pipeline input: No

### -ComputerName

The computers to audit over WinRM, or over SSH with -SSHTransport.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName

### -Credential

The account for the WinRM connection. Defaults to the current user.

- Type: `pscredential`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -Port

The port for the WinRM or SSH connection. Defaults to the transport's default port.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName

### -UseSSL

Connects over WinRM with HTTPS.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -ConfigurationName

The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7, the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7, because this script needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -HostName

The computers to audit over SSH. Each may be written user@host.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: HostName

### -SSHTransport

With -ComputerName, connects over SSH instead of WinRM.

- Type: `switch`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName

### -UserName

The account for the SSH connection. Defaults to the current user.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

### -KeyFilePath

The private key file for the SSH connection.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

### -Subsystem

The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

### -Session

Sessions you opened with New-PSSession. They are used as they are and left open.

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
- Parameter sets: ComputerName, SSHComputerName, HostName, Session

### -InstallPrerequisites

Installs the pinned HardeningKitty 0.9.4 release into \$env:ProgramFiles\\WindowsPowerShell\\Modules\\HardeningKitty\\0.9.4 when the module is missing, verifies the archive SHA256 before extraction, and logs the install to the support logs folder. Opt-in and High impact: without it the audit only checks and reports the install steps. -WhatIf installs nothing; -Confirm:\$false installs without a prompt. Needs Windows and an elevated PowerShell 7 session. With a remote target the install runs on the target, and -Confirm:\$false is required unless -WhatIf is given, because a remote session cannot show the High-impact confirmation. An explicit -HardeningKittyModulePath is never repaired by this install: a missing or invalid value there is reported as is without downloading or installing. Never bootstraps anything beyond the pinned archive.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -PrerequisiteSource

Path to a local copy of the pinned HardeningKitty v.0.9.4 zip archive, such as one copied to an offline computer. Requires -InstallPrerequisites; the script refuses it without the switch. The archive is still checked against the pinned SHA256 and no download is made. With a remote target it must be a local full path on the target, such as C:\\Packages\\HardeningKitty-v.0.9.4.zip. Empty (the default) downloads the archive from GitHub.

- Type: `string`
- Mandatory: No
- Position: Named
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

### Example 4

```powershell
.\Invoke-HardeningKittyAudit.ps1 -Benchmark CIS -ComputerName PC01, PC02 -Credential (Get-Credential) -OutputPath D:\Audit\cis.json
```

Audits PC01 and PC02 over WinRM, on their PowerShell.7 endpoint, with the HardeningKitty 0.9.4 installed on each. Each target writes D:\\Audit\\cis.json and D:\\Audit\\cis.html on itself, and every row comes back on the pipeline with PSComputerName set to the target.

### Example 5

```powershell
.\Invoke-HardeningKittyAudit.ps1 -Benchmark CIS -InstallPrerequisites -Confirm:$false -OutputPath C:\Audit\cis.json
```

Downloads the pinned HardeningKitty 0.9.4 archive, verifies its SHA256, installs it for all users without a prompt, and runs the CIS machine audit. Add -PrerequisiteSource C:\\Packages\\HardeningKitty-v.0.9.4.zip to install from a local copy of the archive instead of downloading it.

## Notes

Requires Windows and PowerShell 7.0 or later. HardeningKitty 0.9.4 must be installed under a PSModulePath folder such as %ProgramFiles%\\WindowsPowerShell\\Modules\\HardeningKitty\\0.9.4 with its lists folder; without -InstallPrerequisites the audit stops with install steps when it is missing. The pinned release is <https://github.com/scipag/HardeningKitty/archive/refs/tags/v.0.9.4.zip> with SHA256 cb1b9e8ec531de2e22f5dc0d178059e4a4836b54935dcd856ef4414a7ffdc14d. -InstallPrerequisites downloads or reads the pinned archive, verifies that hash, extracts it to a temporary folder that is removed afterward, and installs to the machine module folder, so it needs an elevated session. It refuses a non-Windows or non-elevated run and never bootstraps any other dependency.

NotRead rule: a setting is NotRead when HardeningKitty did not read a value. When HardeningKitty used the finding list's default because the setting is absent or could not be read, that default is never shown as the current value. A failed verdict on such a row stays Failed with a null current value, because a missing setting is a real finding; a passed verdict on such a row becomes NotRead, because a value that was not read is never reported as passed. A finding HardeningKitty skipped (no admin rights or a missing tool), and a secedit finding whose exported value is empty, are NotRead too.

On a non-English system locale some upstream checks parse English tool output (auditpol in particular), so those rows can show Failed with an empty current value rather than NotRead; they are never Passed.

The audit is read-only: no setting is changed. Read the saved result later with the BaselineAudit module on PowerShell 7 (Read-BaselineAuditResult, Get-BaselineAuditSummary, Export-BaselineAuditHtml).

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint; SSH needs the powershell SSH subsystem configured on the target. The connecting account must be an administrator on the target, because the Machine scope needs an elevated session there; over WinRM, UAC remote restrictions filter a local administrator's token unless it is the built-in Administrator or a domain account. -Verbose reports where each target wrote its files. HardeningKitty 0.9.4 with its lists folder must be installed on each target, in a PSModulePath folder or at -HardeningKittyModulePath; without -InstallPrerequisites this script does not install it, and a target without it reports the install steps as its error. With -InstallPrerequisites the target installs the missing module itself, but a remote session cannot show the High-impact confirmation, so a remote run with -InstallPrerequisites is refused before any session opens unless -Confirm:\$false is given (or -WhatIf, which installs nothing).
