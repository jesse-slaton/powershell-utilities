# Restart-DLO

<!-- Generated from the comment-based help in Scripts/General/Restart-DLO.ps1. Edit the help there, not this page. -->

Restarts the DLO (Desktop and Laptop Option) backup client and clears the current user's DLO settings.

Script: [`Scripts/General/Restart-DLO.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Restart-DLO.ps1)

## Description

In order, the script:

```text
1. Stops the DLOChangeJournalSvc service with -Force. If that fails, it terminates
   every DLOChangeLogSvcu.exe process through Win32_Process.
2. Terminates every DLOClientu.exe process (for all users) through Win32_Process.
3. Deletes every DLO folder one level under the current user's
   $env:LOCALAPPDATA (the path $env:LOCALAPPDATA\*\DLO), recursively and with
   -Force.
4. Starts DLOChangeJournalSvc.
5. Starts DloClientu.exe with the argument -u, from the first match of
   $env:SystemDrive\Program Files*\*\*DLO\DLO\DloClientu.exe after sorting by
   VersionInfo.
```

Terminate calls write their result objects to the output.

Supports -WhatIf and -Confirm: the whole restart is one confirmed operation.

## Syntax

```powershell
Restart-DLO.ps1 [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Examples

### Example 1

```powershell
.\Restart-DLO.ps1
```

Run from an elevated prompt in the affected user's session: resets that user's DLO settings and restarts DLO.

## Notes

Requires administrator rights (stops a service and other users' processes) and the DLO client installed (Get-Service writes an error if DLOChangeJournalSvc does not exist). Deletes user settings, so run it as the user whose DLO profile should be reset. Uses the CIM cmdlets; requires PowerShell 7.
