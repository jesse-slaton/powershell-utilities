# Find-WMIPigs

<!-- Generated from the comment-based help in Scripts/Network/Find-WMIPigs.ps1. Edit the help there, not this page. -->

Records WMI activity for a configurable number of seconds, matches it to the processes that made each call, and writes the result to a CSV file, a JSON file and the pipeline.

Script: [`Scripts/Network/Find-WMIPigs.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/Find-WMIPigs.ps1)

## Description

Changes system state when run. In order, the script:

```text
- Disables and re-enables the Microsoft-Windows-WMI-Activity/Trace log, which clears it.
- Sets processcreationincludecmdline_enabled = 1 (DWORD) under
  HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System\Audit, so process
  creation events record the command line (only if the Audit key already exists). This
  value is left in place.
- Enables success auditing for the "Process Creation" subcategory with auditpol.exe, unless
  it is already on. The setting is read first, before the trace log is touched, from an
  auditpol.exe /backup file (its numeric setting value and subcategory GUID, which do not
  change with the display language); the temporary file is deleted afterwards. When the
  setting cannot be read, the script writes a warning naming the subcategory and leaves it
  as it is, so the report may lack Security-log details.
- Waits the number of seconds given by -DurationSeconds (5 by default), then disables the
  WMI trace log and, only when this run turned it on, success auditing for that
  subcategory. Auditing that was already on before the run stays on.
```

It then reads WMI-Activity event 11 and Security event 4688 from the last two hours, matches them on process ID (case-insensitively) and reports the time, process, WMI namespace and query, operation start, stop and elapsed time, command line and parent process. Every WMI operation is kept, with Security-log details where a match exists; a WMI operation that matches more than one Security event produces one row per match. The same rows are written to two files with the same base name: &lt;output folder&gt;\\WMIUsage-&lt;COMPUTERNAME&gt;\_&lt;yyyy-MM-dd\_HH-mm&gt;.csv and &lt;output folder&gt;\\WMIUsage-&lt;COMPUTERNAME&gt;\_&lt;yyyy-MM-dd\_HH-mm&gt;.json. The output folder is -OutputPath, else the machine SUPPORT\_PATH variable, else the user's temp folder (the machine TEMP when running as SYSTEM); it is created when it does not exist. The rows are also written to the pipeline, one object per row. The incidental output that used to leak (the New-ItemProperty result and the status lines printed by wevtutil and auditpol.exe) is kept off the pipeline and written through Write-Verbose instead.

Supports -WhatIf and -Confirm: the whole capture is one confirmed operation. Under -WhatIf, or when the prompt is declined, nothing is changed, read or written. Once the trace starts, the trace log, and process creation auditing when this run turned it on, are turned off again even when the capture fails or is stopped. A capture window with no WMI activity is not an error: it writes one warning, writes empty CSV and JSON files, and returns no rows.

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget), which sends the SupportPath module into the session so Resolve-SupportPath exists there. Each target blocks for -DurationSeconds while it captures, and -ThrottleLimit caps how many targets run at once; targets beyond the limit run in later waves, each capturing its own window, so the run takes about ceil(targets / ThrottleLimit) x DurationSeconds. A target that cannot be reached writes an error and the others still run. An error that would stop a local run is written as an error for that target; -ErrorAction Stop makes it stop the run. -WhatIf and -Confirm apply to each target: the preview or question names the target. The report rows are also written to the pipeline from a remote target, and each remote row carries PSComputerName set to the target.

## Syntax

```powershell
Find-WMIPigs.ps1 [[-DurationSeconds] <int>] [[-OutputPath] <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
Find-WMIPigs.ps1 [[-DurationSeconds] <int>] [[-OutputPath] <string>] -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Find-WMIPigs.ps1 [[-DurationSeconds] <int>] [[-OutputPath] <string>] [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Find-WMIPigs.ps1 [[-DurationSeconds] <int>] [[-OutputPath] <string>] -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Find-WMIPigs.ps1 [[-DurationSeconds] <int>] [[-OutputPath] <string>] -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -DurationSeconds

Number of seconds to capture WMI activity, from 1 to 3600. Defaults to 5.

- Type: `int`
- Mandatory: No
- Position: 0
- Default value: `5`
- Pipeline input: No

### -OutputPath

Folder that receives the CSV and JSON files. When blank, the machine SUPPORT\_PATH variable is used, else the user's temp folder (the machine TEMP when running as SYSTEM). Created when it does not exist. With a remote target it must be a local full path on the target, such as D:\\Reports; a UNC path cannot be reached from a remote session. Omit it (or pass an empty string) to use the target's SUPPORT\_PATH or temp folder.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

### -ComputerName

The computers to change over WinRM, or over SSH with -SSHTransport.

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

The computers to change over SSH. Each may be written user@host.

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

## Outputs

PSCustomObject

One object per report row, with these properties: Time Created, Process ID, Process Name, Operation, WMI Namespace, WMI Query, WMI Operation Start Time, WMI Operation Stop Time, WMI Operation Elapsed Time (ms), Command Line and Parent Process Name. With a remote target, each row also has PSComputerName set to the target.

## Examples

### Example 1

```powershell
.\Find-WMIPigs.ps1
```

Run from an elevated PowerShell session while the suspected WMI-heavy process is busy. Writes the CSV and JSON files under the machine SUPPORT\_PATH folder, or the temp folder when that variable is not set, and writes the report rows to the pipeline.

### Example 2

```powershell
.\Find-WMIPigs.ps1 -DurationSeconds 30 -OutputPath 'D:\Reports'
```

Records 30 seconds of WMI activity instead of the default 5 seconds, then writes the CSV and JSON files under D:\\Reports and the report rows to the pipeline.

### Example 3

```powershell
.\Find-WMIPigs.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential) -OutputPath 'D:\Reports'
```

Captures 5 seconds of WMI activity on PC01 and PC02 over WinRM, on their PowerShell.7 endpoint, and writes each report row to the pipeline with PSComputerName set to the target. Each target writes its own CSV and JSON files under D:\\Reports on that target.

## Notes

Requires Windows and an elevated session on each computer it runs on (it writes HKLM, runs auditpol.exe and wevtutil, and reads the Security log). Only WMI calls made during the capture window set by -DurationSeconds are captured, because the trace log is cleared at the start. Process names for WMI calls without a matching Security event come from Get-Process, so a process that has exited shows no name.

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, and use an account that is an administrator on the target. SSH needs the powershell SSH subsystem configured on the target.
