# Get-WMIActivityTrace

<!-- Generated from the comment-based help in Scripts/System/Get-WMIActivityTrace.ps1. Edit the help there, not this page. -->

Captures WMI activity for 3 minutes and reports which processes ran which WMI operations.

Script: [`Scripts/System/Get-WMIActivityTrace.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Get-WMIActivityTrace.ps1)

## Description

```text
On a local run, installs the Join-Object module from the PowerShell Gallery
(Install-PSResource, on every run); a remote target must already have it. It
compiles a small C# helper for process I/O priority. Then:
- Clears and enables the Microsoft-Windows-WMI-Activity/Trace event log (disabling
  and re-enabling it clears it).
- Sets ProcessCreationIncludeCmdLine_Enabled = 1 under
  HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System\Audit and enables
  success auditing for the Process Creation and Process Termination subcategories,
  each only when it is not already on.
- Waits 180 seconds.
- Disables the trace log, and success auditing for each subcategory this run turned
  on. The command-line registry value is left set.
```

It then reads event ID 11 from the trace log and events 4688/4689 from the Security log (from two hours before the start), maps process IDs to names using the running processes and the 4688 events, and joins each WMI operation to the security events by process ID with Join-Object. The process list is taken before and after the trace, so a process that exited in between is still named; when a process ID is in both lists, the later one wins. Output is the joined records grouped by Operation (Group-Object), with Computer Name, Time Created, Process ID, ProcessName, Operation, WMI Namespace, WMI Query, operation start/stop/elapsed time, Command Line and Parent Process Name. Namespace and query are filled only for ExecQuery operations.

Audit policy for process creation and termination is restored to what the script found: a subcategory whose success auditing was already on stays on. The settings are read before the trace log is touched, from an auditpol.exe /backup file (its numeric setting value and subcategory GUID, which do not change with the display language); the temporary file is deleted afterwards. A subcategory whose setting cannot be read is left as it is, with a warning naming it, so the report may lack its Security-log details. Once the trace starts, the trace log and the auditing this run turned on are turned off again even when the run fails or is stopped during the wait; a run that failed before turning auditing on leaves auditing as it was. A wevtutil or auditpol.exe command that exits nonzero writes an error naming the command. A capture with no WMI activity writes one warning and returns nothing.

Supports -WhatIf and -Confirm: the whole trace is one confirmed operation, and nothing runs when it is skipped.

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget). Join-Object must already be on each target: a remote run never installs it, and a target without it refuses with an error before it changes the trace log or auditing. A target returns its records ungrouped, each with PSComputerName set to the target, and this computer groups the records of all targets by Operation, so the output has the same shape as a local run with every record intact (a grouped object loses its records when it crosses a remoting session). A target that cannot be reached or fails writes an error and the others still run; -ErrorAction Stop makes it stop the run. -WhatIf and -Confirm apply to each target, and the preview or question names it.

## Syntax

```powershell
Get-WMIActivityTrace.ps1 [-WhatIf] [-Confirm] [<CommonParameters>]
Get-WMIActivityTrace.ps1 -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Get-WMIActivityTrace.ps1 [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Get-WMIActivityTrace.ps1 -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Get-WMIActivityTrace.ps1 -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -ComputerName

The computers to trace over WinRM, or over SSH with -SSHTransport.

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

The computers to trace over SSH. Each may be written user@host.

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

The most targets to connect to and trace at once. Defaults to 32.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName, Session

## Examples

### Example 1

```powershell
.\Get-WMIActivityTrace.ps1
```

Records WMI activity for 3 minutes and outputs the operations grouped by type.

### Example 2

```powershell
.\Get-WMIActivityTrace.ps1 | ForEach-Object Group | Export-Csv .\WMIUsage.csv -NoTypeInformation
```

Saves the individual records to a CSV file.

### Example 3

```powershell
.\Get-WMIActivityTrace.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)
```

Records 3 minutes of WMI activity on PC01 and PC02 at the same time, over WinRM on their PowerShell.7 endpoint, and outputs the records of both grouped by operation; each record has PSComputerName set to its target.

## Notes

Requires administrator rights (wevtutil, auditpol, the Security log and HKLM) on the computer it traces. A local run also needs internet access to the PowerShell Gallery for Join-Object and PSResourceGet (PowerShell 7.4\+, or the Microsoft.PowerShell.PSResourceGet module on 7.0-7.3). It changes the audit policy and clears the WMI-Activity/Trace log of the computer it traces: this computer on a local run, each target on a remote run, which needs no gallery access.

Remote targets need PowerShell 7 and an account that is an administrator there. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint; SSH needs the powershell SSH subsystem on the target. Install Join-Object on each target first, for example with Install-PSResource -Name Join-Object -Repository PSGallery run there in PowerShell 7 (\#323 tracks installing prerequisites on targets). Each target waits its own 180 seconds; targets run in parallel up to -ThrottleLimit, and targets beyond it run in later waves.
