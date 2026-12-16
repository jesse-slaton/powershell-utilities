# Enable-SystemDriveRestore

<!-- Generated from the comment-based help in Modules/StorageHealth/Public/Enable-SystemDriveRestore.ps1. Edit the help there, not this page. -->

Turns on System Restore for the system drive and caps its shadow storage at 10 percent.

Module: [StorageHealth](index.md). Source: [`Modules/StorageHealth/Public/Enable-SystemDriveRestore.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/StorageHealth/Public/Enable-SystemDriveRestore.ps1)

## Description

Calls the Enable method of the root/default SystemRestore CIM class for the system drive (\$env:SystemDrive, for example C:\\) and waits until it is enabled, then runs vssadmin resize ShadowStorage for the same drive with /MaxSize\=10%. Returns the vssadmin output lines. Changes system configuration.

A non-zero return value from SystemRestore.Enable throws before vssadmin runs. A vssadmin failure (a non-zero exit code or an "Error:" line in its output) throws too. Supports -WhatIf and -Confirm.

Formerly Scripts/Backup/EnableSystemDriveSystemRestore.ps1, which used Enable-ComputerRestore. That cmdlet does not exist in PowerShell 7, so the CIM method it wrapped is called directly instead.

## Syntax

```powershell
Enable-SystemDriveRestore [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Enable-SystemDriveRestore
```

Enables System Restore on the system drive and limits its shadow storage to 10% of the drive.

### Example 2

```powershell
Enable-SystemDriveRestore -WhatIf
```

Shows what would change without changing anything.

## Notes

Windows client editions only (the SystemRestore class does not exist on Windows Server). Requires administrator rights and vssadmin.exe. Runs only in 64-bit PowerShell: vssadmin.exe is not visible to a 32-bit process on 64-bit Windows, so from 32-bit PowerShell this throws before changing anything. Part of the StorageHealth module.
