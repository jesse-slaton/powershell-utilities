# Find-WMIPigs

<!-- Generated from the comment-based help in Scripts/Network/Find-WMIPigs.ps1. Edit the help there, not this page. -->

Records WMI activity for a configurable number of seconds, matches it to the processes that made each call, and writes the result to a CSV file and a JSON file.

Script: [`Scripts/Network/Find-WMIPigs.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/Find-WMIPigs.ps1)

## Description

Changes system state when run. In order, the script:

```text
- Disables and re-enables the Microsoft-Windows-WMI-Activity/Trace log, which clears it.
- Sets processcreationincludecmdline_enabled = 1 (DWORD) under
  HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System\Audit, so process
  creation events record the command line (only if the Audit key already exists). This
  value is left in place.
- Enables success auditing for the "Process Creation" subcategory with auditpol.exe.
- Waits the number of seconds given by -DurationSeconds (5 by default), then disables the
  WMI trace log and disables success auditing for that subcategory. The earlier setting is
  not restored: auditing ends up disabled even if it was enabled before the script ran.
```

It then reads WMI-Activity event 11 and Security event 4688 from the last two hours, matches them on process ID (case-insensitively) and reports the time, process, WMI namespace and query, operation start, stop and elapsed time, command line and parent process. Every WMI operation is kept, with Security-log details where a match exists; a WMI operation that matches more than one Security event produces one row per match. The same rows are written to two files with the same base name: &lt;output folder&gt;\\WMIUsage-&lt;COMPUTERNAME&gt;\_&lt;yyyy-MM-dd\_HH-mm&gt;.csv and &lt;output folder&gt;\\WMIUsage-&lt;COMPUTERNAME&gt;\_&lt;yyyy-MM-dd\_HH-mm&gt;.json. The output folder is -OutputPath, else the machine SUPPORT\_PATH variable, else the user's temp folder (the machine TEMP when running as SYSTEM); it is created when it does not exist. The rows are not written to the pipeline. The only pipeline output is the New-ItemProperty result for the registry value and the status lines printed by the two auditpol.exe calls.

Supports -WhatIf and -Confirm: the whole capture is one confirmed operation. Under -WhatIf, or when the prompt is declined, nothing is changed, read or written.

## Syntax

```powershell
Find-WMIPigs.ps1 [[-DurationSeconds] <int>] [[-OutputPath] <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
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

Folder that receives the CSV and JSON files. When blank, the machine SUPPORT\_PATH variable is used, else the user's temp folder (the machine TEMP when running as SYSTEM). Created when it does not exist.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
.\Find-WMIPigs.ps1
```

Run from an elevated PowerShell session while the suspected WMI-heavy process is busy. Writes the CSV and JSON files under the machine SUPPORT\_PATH folder, or the temp folder when that variable is not set.

### Example 2

```powershell
.\Find-WMIPigs.ps1 -DurationSeconds 30 -OutputPath 'D:\Reports'
```

Records 30 seconds of WMI activity instead of the default 5 seconds, then writes the CSV and JSON files under D:\\Reports.

## Notes

Requires Windows and an elevated session (it writes HKLM, runs auditpol.exe and wevtutil, and reads the Security log). Only WMI calls made during the capture window set by -DurationSeconds are captured, because the trace log is cleared at the start. Process names for WMI calls without a matching Security event come from Get-Process, so a process that has exited shows no name.
