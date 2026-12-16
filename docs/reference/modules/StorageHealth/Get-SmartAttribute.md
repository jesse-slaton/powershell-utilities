# Get-SmartAttribute

<!-- Generated from the comment-based help in Modules/StorageHealth/Public/Get-SmartAttribute.ps1. Edit the help there, not this page. -->

Returns the raw SMART attribute records of each disk that reports SMART data.

Module: [StorageHealth](index.md). Source: [`Modules/StorageHealth/Public/Get-SmartAttribute.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/StorageHealth/Public/Get-SmartAttribute.ps1)

## Description

Reads MSStorageDriver\_FailurePredictData from the root\\WMI namespace and, for each disk returned, parses its VendorSpecific buffer into SMART attribute records. Returns one object per attribute with InstanceName (the disk), AttrID, StatusFlag1, StatusFlag2, AttrValue (normalized value), WorstValue, Raws (the six raw bytes) and Reserved. Unused attribute slots and bytes past the 30-entry attribute table are skipped. Read-only.

Formerly Scripts/System/Get-SMART.ps1, which wrote one unlabeled table per disk and relaunched itself elevated in powershell.exe (Windows PowerShell 5.1). A function cannot relaunch its caller, so this throws when the session is not elevated; start PowerShell with Run as administrator instead.

## Syntax

```powershell
Get-SmartAttribute [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Get-SmartAttribute | Format-Table -GroupBy InstanceName
```

Shows one SMART attribute table per disk, labeled with the disk.

### Example 2

```powershell
Get-SmartAttribute | Where-Object AttrID -eq 194
```

Returns the temperature attribute of each disk.

## Notes

Windows only. Requires administrator rights. Only disks whose driver exposes SMART data through WMI are listed (typically ATA/SATA; often not NVMe or USB disks). Runs on PowerShell 7. Part of the StorageHealth module.
