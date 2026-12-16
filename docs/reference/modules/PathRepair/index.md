# PathRepair

<!-- Generated from the comment-based help in Modules/PathRepair/PathRepair.psd1. Edit the help there, not this page. -->

PATH environment variable helpers: report and repair malformed PATH entries, and restore the User PATH from its BADPATH backup.

Manifest: [`Modules/PathRepair/PathRepair.psd1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/PathRepair/PathRepair.psd1). Version 0.1.0, PowerShell 7.0 or later, editions: Core.

## Commands

| Command | Synopsis |
| --- | --- |
| [Get-MalformedPathEntry](Get-MalformedPathEntry.md) | Reports malformed entries in the PATH environment variable of the current process. |
| [Repair-PathEntry](Repair-PathEntry.md) | Repairs malformed entries in the User PATH, locally or on a remote computer. |
| [Restore-PathFromBackup](Restore-PathFromBackup.md) | Restores the User PATH from the BADPATH backup variable. |

## Aliases

| Alias | Command |
| --- | --- |
| `Get-MalformedPathEntries` | [Get-MalformedPathEntry](Get-MalformedPathEntry.md) |
| `Repair-PathEntries` | [Repair-PathEntry](Repair-PathEntry.md) |
