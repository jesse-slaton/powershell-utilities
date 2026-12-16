# Get-DriveHealth

<!-- Generated from the comment-based help in Modules/StorageHealth/Public/Get-DriveHealth.ps1. Edit the help there, not this page. -->

Returns selected SMART health attributes for each disk, read from WMI or from smartctl.

Module: [StorageHealth](index.md). Source: [`Modules/StorageHealth/Public/Get-DriveHealth.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/StorageHealth/Public/Get-DriveHealth.ps1)

## Description

Returns one object per disk with DriveLetter, FriendlyName, SerialNumber, BusType, FirmwareVersion and the normalized values (not raw counts) of five SMART attributes: ReallocatedSectorsCount (5), ReportedUncorrectableErrors (187), CommandTimeout (188), CurrentPendingSectorCount (197) and UncorrectableSectorCount (198). An attribute the disk does not report is \$null. A disk with no SMART data gets no object. Read-only.

-Source Wmi (the default) lists disks with Get-Disk whose BusType is ATA, SATA, RAID, NVMe, USB or SAS, and parses each disk's MSStorageDriver\_FailurePredictData instance from root\\WMI. DriveLetter is \$null on this path.

-Source Smartctl runs smartctl -A for each fixed logical disk (Win32\_LogicalDisk, DriveType 3) and reads the VALUE column of its attribute table. FriendlyName, SerialNumber, BusType and FirmwareVersion come from the disk that holds the drive letter.

Merges the old Wmi drive-health script and the old Smartctl drive-health sensor (that sensor now lives in tanium-powershell). Fixed on the way: each attribute is read from its own record (the old Wmi script put the last attribute's value in every column and carried values over from the previous disk), and every drive is reported (the old sensor kept only the last drive).

## Syntax

```powershell
Get-DriveHealth [[-Source] <string>] [<CommonParameters>]
```

## Parameters

### -Source

Wmi (the default) to read SMART data from root\\WMI, or Smartctl to run smartctl.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: `'Wmi'`
- Pipeline input: No
- Accepted values: `Wmi`, `Smartctl`

## Examples

### Example 1

```powershell
Get-DriveHealth | Format-Table -AutoSize
```

Shows the SMART health attributes of every physical disk.

### Example 2

```powershell
Get-DriveHealth -Source Smartctl | Where-Object { $_.ReallocatedSectorsCount -lt 100 }
```

Lists fixed drives whose reallocated-sectors value has dropped below 100.

## Notes

Windows only. Requires administrator rights and the Storage module (Get-Disk, Get-Partition). -Source Smartctl also requires smartctl.exe (smartmontools) on PATH. Runs on PowerShell 7. Part of the StorageHealth module.
