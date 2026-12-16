# Restore-PathFromBackup

<!-- Generated from the comment-based help in Modules/PathRepair/Public/Restore-PathFromBackup.ps1. Edit the help there, not this page. -->

Restores the User PATH from the BADPATH backup variable.

Module: [PathRepair](index.md). Source: [`Modules/PathRepair/Public/Restore-PathFromBackup.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/PathRepair/Public/Restore-PathFromBackup.ps1)

## Description

Reads the User-scope BADPATH variable (the backup of the original User PATH that Repair-PathEntry writes before it changes anything), writes it back to the User-scope PATH, then deletes the User-scope PATH\_FIX\_DATE variable if it is set, and tells running programs about the change (WM\_SETTINGCHANGE); a failed broadcast is only a warning, since PATH is restored by then. BADPATH itself is left in place. Writes an error and changes nothing when BADPATH is not set. Outputs nothing; -Verbose reports each step.

BADPATH is read from HKCU\\Environment as written, without expanding %VAR% references, and PATH is written with the registry value kind BADPATH has, so a REG\_EXPAND\_SZ backup comes back as REG\_EXPAND\_SZ with its %USERPROFILE%-style text.

Both variables are read from the User scope, not from the current process, so a backup written earlier in the same session is found.

Formerly Scripts/System/Restore-PathFromBackup.ps1.

## Syntax

```powershell
Restore-PathFromBackup [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Restore-PathFromBackup
```

Restores the User PATH from BADPATH and deletes PATH\_FIX\_DATE.

### Example 2

```powershell
Restore-PathFromBackup -WhatIf
```

Shows what would be restored without changing anything.

## Notes

Windows only: the User environment scope is stored in the registry. The new PATH applies to processes started afterwards, not to the current session. The Machine PATH is never read or changed.

A BADPATH written by the old Scripts/System/Repair-PathEntries.ps1 holds the merged Machine and User PATH of that process, not the User PATH, so restoring it copies Machine entries into the User PATH. Repair-PathEntry marks its own backups with the User-scope variable BADPATH\_SCOPE\=User\|&lt;PATH\_FIX\_DATE&gt;, and this function warns unless that marker names the current PATH\_FIX\_DATE. The old script rewrites PATH\_FIX\_DATE without touching the marker, so a backup it wrote after a newer repair still warns. It does not back up the User PATH it overwrites, and every applying repair replaces BADPATH, so only one generation is kept. Part of the PathRepair module.
