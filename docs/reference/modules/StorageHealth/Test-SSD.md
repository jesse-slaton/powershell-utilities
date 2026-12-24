# Test-SSD

<!-- Generated from the comment-based help in Modules/StorageHealth/Public/Test-SSD.ps1. Edit the help there, not this page. -->

Returns \$true when a physical disk is a solid state disk (SSD) and \$false when it is not; outputs nothing for a disk that it did not check or could not read.

Module: [StorageHealth](index.md). Source: [`Modules/StorageHealth/Public/Test-SSD.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/StorageHealth/Public/Test-SSD.ps1)

## Description

Reads two properties of \\\\.\\PhysicalDrive&lt;PhysicalDiskId&gt; through kernel32 DeviceIoControl calls: the nominal media rotation rate (ATA IDENTIFY DEVICE) and the seek penalty (IOCTL\_STORAGE\_QUERY\_PROPERTY). Returns \$true when the disk reports no rotation rate or no seek penalty, and \$false when it reports both. When one call fails, that check counts as "spinning disk" and the result depends on the other check; the failure is written to the verbose stream. When both calls fail for a disk, the answer is unknown, so the function writes one non-terminating error naming the disk and both failure messages, outputs nothing for that disk, and continues with the next one. Read-only.

-Confirm asks one question for both checks of a disk. A disk skipped by -WhatIf, or declined at the prompt, is not checked: the function outputs nothing for it and writes a line to the verbose stream. When -Confirm cannot ask its question, as in a non-interactive session, the function reads nothing and outputs nothing.

Accepts disk numbers from the pipeline, for example from Get-PhysicalDisk.

Formerly Scripts/System/TestSSD.ps1. It also supersedes Scripts/System/DetectSSD.ps1, which compiled the same two checks but never ran them.

## Syntax

```powershell
Test-SSD [-PhysicalDiskId] <int> [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -PhysicalDiskId

The physical disk number (the N in \\\\.\\PhysicalDriveN), as in the DeviceId of Get-PhysicalDisk.

- Type: `int`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: ByValue, ByPropertyName

## Outputs

System.Boolean. One value per checked disk. A disk that was not checked (-WhatIf or a declined prompt) outputs nothing. A disk whose two checks both failed outputs nothing and writes a non-terminating error (ErrorId TestSSD.BothChecksFailed, category ReadError).

## Examples

### Example 1

```powershell
Get-PhysicalDisk | Select-Object -ExpandProperty DeviceId | Test-SSD
```

Tests every physical disk on the local computer.

### Example 2

```powershell
if (Test-SSD -PhysicalDiskId 0) { $delay = 0 }
```

Sets \$delay to 0 when the first physical disk is an SSD.

## Notes

Windows only. The rotation-rate check opens the drive for read and write and needs administrator rights; without them only the seek-penalty check decides. Runs on PowerShell 7. Part of the StorageHealth module.

The both-checks-failed error is written with -ErrorAction Continue (the STANDARDS.md rule for per-item failures), so the caller's -ErrorAction or \$ErrorActionPreference neither suppresses it nor makes it terminating; filter it from the error stream instead.
