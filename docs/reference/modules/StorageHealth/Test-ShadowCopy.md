# Test-ShadowCopy

<!-- Generated from the comment-based help in Modules/StorageHealth/Public/Test-ShadowCopy.ps1. Edit the help there, not this page. -->

Reports whether the local computer has at least one Volume Shadow Copy.

Module: [StorageHealth](index.md). Source: [`Modules/StorageHealth/Public/Test-ShadowCopy.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/StorageHealth/Public/Test-ShadowCopy.ps1)

## Description

Reads Win32\_ShadowCopy and returns \$true when there is at least one shadow copy and \$false when there are none. The result is wrapped in an array before it is counted, so a single shadow copy reads as \$true. A failed CIM query (for example access denied) is a terminating error, not \$false. Read-only.

Formerly Scripts/Backup/GetVSSHasSnapshot.ps1. The query now runs in the current process instead of through Invoke-Command -ComputerName ., so WinRM is not needed and it runs in the PowerShell edition that calls it.

## Syntax

```powershell
Test-ShadowCopy [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Test-ShadowCopy
```

True

### Example 2

```powershell
if (-not (Test-ShadowCopy)) { Write-Warning 'No restore points or shadow copies.' }
```

Warns when the computer has no shadow copies.

## Notes

Windows only. Reading Win32\_ShadowCopy normally requires administrator rights. Runs on PowerShell 7, from 64-bit or 32-bit PowerShell: on 64-bit Windows a 32-bit caller is answered through the 64-bit shadow copy provider. Part of the StorageHealth module.
