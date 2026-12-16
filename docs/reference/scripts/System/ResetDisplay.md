# ResetDisplay

<!-- Generated from the comment-based help in Scripts/System/ResetDisplay.ps1. Edit the help there, not this page. -->

Disables and re-enables every monitor device to reset the displays.

Script: [`Scripts/System/ResetDisplay.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/ResetDisplay.ps1)

## Description

Finds all Win32\_PnPEntity devices whose Service is "monitor". For each one it runs Disable-PnpDevice, waits 2 seconds, then runs Enable-PnpDevice (both with -Confirm:\$false). Screens may go blank briefly while this runs. Writes "Monitor reset process completed." to the verbose stream when done. Supports -WhatIf and -Confirm.

## Syntax

```powershell
ResetDisplay.ps1 [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Examples

### Example 1

```powershell
.\ResetDisplay.ps1
```

Resets every monitor device.

## Notes

Requires administrator rights (Disable-PnpDevice and Enable-PnpDevice) and the PnpDevice module that ships with Windows 8 / Server 2012 and later. Changes device state.
