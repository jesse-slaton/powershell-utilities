# Initialize-LogSession

<!-- Generated from the comment-based help in Modules/SearchableLog/Public/Initialize-LogSession.ps1. Edit the help there, not this page. -->

Starts a synchronous log session: one file, one minimum level, one source name.

Module: [SearchableLog](index.md). Source: [`Modules/SearchableLog/Public/Initialize-LogSession.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SearchableLog/Public/Initialize-LogSession.ps1)

## Description

Sets the session that Write-Log uses. There is no background runspace and nothing to wait for at exit, so the logger is safe in a Tanium package and in a scheduled task.

With no Path and no Directory, the log is written to \`&lt;logs folder&gt;/&lt;Source&gt;.log\`, where the logs folder is the machine SUPPORT\_LOGS\_PATH variable, else the user's temp folder (the machine TEMP when running as SYSTEM), as Resolve-SupportPath decides. With a Directory, the log is written to \`&lt;Directory&gt;/Logs/&lt;Source&gt;.log\`. The folder is created when it does not exist. The file is written as plain ASCII, one entry per line, and rotates to \`&lt;path&gt;.1\` when it reaches MaxBytes, keeping one backup.

A log that cannot be written warns once and never stops the caller. When no logs folder can be found at all (no machine variable and no temp folder), the session warns once and writes to the PowerShell streams only; its Path is then empty.

## Syntax

```powershell
Initialize-LogSession [-Source] <string> [[-Path] <string>] [[-Directory] <string>] [[-MinimumLevel] <string>] [[-MaxBytes] <int>] [<CommonParameters>]
```

## Parameters

### -Source

Name of the script or function that owns the log, written in every entry and used as the default file name. It must be a leaf name: letters, digits, dot, underscore or hyphen, up to 100 characters, not ending in a dot, and not a Windows device name, including a name such as CON.txt that Windows still treats as the device.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

### -Path

Full path of the log file. Overrides Directory and the default name.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

### -Directory

Folder that holds a Logs folder for the log, when Path is not given. When blank, the log goes to the support logs folder described above, not to the current location.

- Type: `string`
- Mandatory: No
- Position: 2
- Default value: None
- Pipeline input: No

### -MinimumLevel

Lowest level that is written. Debug, Verbose, Info (the default), Warn or Error.

- Type: `string`
- Mandatory: No
- Position: 3
- Default value: `'Info'`
- Pipeline input: No
- Accepted values: `Debug`, `Verbose`, `Info`, `Warn`, `Error`

### -MaxBytes

Size at which the current file rotates to \`&lt;path&gt;.1\`. Zero disables rotation.

- Type: `int`
- Mandatory: No
- Position: 4
- Default value: `5MB`
- Pipeline input: No

## Examples

### Example 1

```powershell
$session = Initialize-LogSession -Source 'Get-Probe' -Directory $PSScriptRoot
```

Logs to \`&lt;script folder&gt;/Logs/Get-Probe.log\` at Info and above.

### Example 2

```powershell
$session = Initialize-LogSession -Source 'Get-Probe'
```

Logs to \`&lt;SUPPORT\_LOGS\_PATH&gt;/Get-Probe.log\`, or to \`&lt;temp folder&gt;/Get-Probe.log\` when the machine variable is not set.

### Example 3

```powershell
Initialize-LogSession -Source 'Deploy-Package' -Path 'C:\ProgramData\Logs\deploy.log' -MinimumLevel Debug -MaxBytes 1MB
```

Logs to the given file at Debug and above, rotating at one megabyte.

## Notes

Added by \#194. Part of Modules/SearchableLog.
