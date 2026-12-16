# StorageHealth

<!-- Generated from the comment-based help in Modules/StorageHealth/StorageHealth.psd1. Edit the help there, not this page. -->

Disk, SMART, SSD and Volume Shadow Copy checks for the local computer.

Manifest: [`Modules/StorageHealth/StorageHealth.psd1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/StorageHealth/StorageHealth.psd1). Version 0.1.0, PowerShell 7.0 or later, editions: Core.

## Commands

| Command | Synopsis |
| --- | --- |
| [Enable-SystemDriveRestore](Enable-SystemDriveRestore.md) | Turns on System Restore for the system drive and caps its shadow storage at 10 percent. |
| [Get-DriveHealth](Get-DriveHealth.md) | Returns selected SMART health attributes for each disk, read from WMI or from smartctl. |
| [Get-LastShadowCopyDate](Get-LastShadowCopyDate.md) | Returns the creation date of the newest Volume Shadow Copy on the local computer. |
| [Get-ShadowStorageMaxSize](Get-ShadowStorageMaxSize.md) | Returns the shadow storage maximum size of the system drive as a percentage and in GB. |
| [Get-SmartAttribute](Get-SmartAttribute.md) | Returns the raw SMART attribute records of each disk that reports SMART data. |
| [Test-ShadowCopy](Test-ShadowCopy.md) | Reports whether the local computer has at least one Volume Shadow Copy. |
| [Test-SSD](Test-SSD.md) | Returns \$true when a physical disk is a solid state disk (SSD) and \$false when it is not; outputs nothing and writes an error when neither check can be read. |
