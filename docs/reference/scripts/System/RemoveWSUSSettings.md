# RemoveWSUSSettings

<!-- Generated from the comment-based help in Scripts/System/RemoveWSUSSettings.ps1. Edit the help there, not this page. -->

Removes the Windows Update (WSUS) policy settings and restarts the Windows Update service.

Script: [`Scripts/System/RemoveWSUSSettings.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/RemoveWSUSSettings.ps1)

## Description

The script defines the Remove-WSUSSettings function and then calls it, so running the file applies the change directly.

Remove-WSUSSettings stops the wuauserv service (it stops if this fails), removes the WUServer and WUStatusServer values, then deletes the whole HKLM:\\SOFTWARE\\Policies\\Microsoft\\Windows\\WindowsUpdate key recursively. That also removes every other Windows Update policy under it, including the AU subkey. It then sets wuauserv to Automatic startup and starts it. Produces no output on success.

Supports -WhatIf and -Confirm: the whole change is one confirmed operation.

If the settings come from Group Policy, the next policy refresh writes them back.

## Syntax

```powershell
RemoveWSUSSettings.ps1 [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Examples

### Example 1

```powershell
.\RemoveWSUSSettings.ps1
```

Points the computer back at Windows Update instead of the configured WSUS server.

## Notes

Requires administrator rights. Changes system configuration.
