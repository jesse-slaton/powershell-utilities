# Get-ShadowStorageMaxSize

<!-- Generated from the comment-based help in Modules/StorageHealth/Public/Get-ShadowStorageMaxSize.ps1. Edit the help there, not this page. -->

Returns the shadow storage maximum size of the system drive as a percentage and in GB.

Module: [StorageHealth](index.md). Source: [`Modules/StorageHealth/Public/Get-ShadowStorageMaxSize.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/StorageHealth/Public/Get-ShadowStorageMaxSize.ps1)

## Description

Reads the Win32\_Volume for the system drive (\$env:SystemDrive) and the Win32\_ShadowStorage association whose volume is that drive, and returns one object with Drive, MaxSpacePercent (MaxSpace as a percentage of the volume capacity) and MaxSpaceGB. Both numbers are rounded to two decimals. Read-only.

A missing volume or shadow storage association, or a failed CIM query, is a terminating error.

Formerly a standalone package script (now in tanium-powershell). Win32\_ShadowStorage cannot be read from 32-bit PowerShell on 64-bit Windows ("Initialization failure"); the former script re-ran itself in the 64-bit Windows PowerShell (sysnative powershell.exe) for that reason. This function asks WMI for the 64-bit provider instead, so it answers in the calling process from either bitness and from PowerShell 7 as well.

## Syntax

```powershell
Get-ShadowStorageMaxSize [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Get-ShadowStorageMaxSize
```

```text
Drive MaxSpacePercent MaxSpaceGB
----- --------------- ----------
C:                 10      47.62
```

### Example 2

```powershell
$s = Get-ShadowStorageMaxSize; "$($s.MaxSpacePercent)|$($s.MaxSpaceGB)"
```

Writes the pipe-delimited line the former deployment package wrote.

## Notes

Windows only. Reading Win32\_ShadowStorage normally requires administrator rights. Runs on PowerShell 7. Part of the StorageHealth module.
