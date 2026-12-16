# Get-LastShadowCopyDate

<!-- Generated from the comment-based help in Modules/StorageHealth/Public/Get-LastShadowCopyDate.ps1. Edit the help there, not this page. -->

Returns the creation date of the newest Volume Shadow Copy on the local computer.

Module: [StorageHealth](index.md). Source: [`Modules/StorageHealth/Public/Get-LastShadowCopyDate.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/StorageHealth/Public/Get-LastShadowCopyDate.ps1)

## Description

Reads Win32\_ShadowCopy and returns the newest InstallDate as a string in the form "ddd, dd MMM yyyy HH:mm zzz" with the colon removed from the UTC offset (for example "Thu, 05 Nov 2026 14:30 -0800"). Day and month names follow the current culture. Read-only.

With no shadow copies it returns nothing and writes a verbose message. A failed CIM query (for example access denied) is a terminating error, not an empty result.

Formerly Scripts/Backup/GetLastVSSSnapDate.ps1. The query now runs in the current process instead of through Invoke-Command -ComputerName ., so WinRM is not needed and it runs in the PowerShell edition that calls it.

## Syntax

```powershell
Get-LastShadowCopyDate [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Get-LastShadowCopyDate
```

Thu, 05 Nov 2026 14:30 -0800

### Example 2

```powershell
if (Test-ShadowCopy) { Get-LastShadowCopyDate } else { 'none' }
```

Prints the newest shadow copy date, or "none" when there are no shadow copies.

## Notes

Windows only. Reading Win32\_ShadowCopy normally requires administrator rights. Runs on PowerShell 7, from 64-bit or 32-bit PowerShell: on 64-bit Windows a 32-bit caller is answered through the 64-bit shadow copy provider. Part of the StorageHealth module.
