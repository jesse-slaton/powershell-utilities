# Get-Bitness

<!-- Generated from the comment-based help in Modules/OfficeC2R/Public/Get-Bitness.ps1. Edit the help there, not this page. -->

Reports whether the current PowerShell process is 32-bit or 64-bit.

Module: [OfficeC2R](index.md). Source: [`Modules/OfficeC2R/Public/Get-Bitness.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/OfficeC2R/Public/Get-Bitness.ps1)

## Description

Outputs 'x86' when \[IntPtr\]::Size is 4, 'x64' when it is 8, and 'Unknown' otherwise. This is the bitness of the running PowerShell process, not of the operating system or of Office: 32-bit PowerShell on 64-bit Windows reports 'x86'. Use Get-OfficeC2RBitness for the bitness of Office. Read-only.

Replaces Scripts/Office/Get-Bitness.ps1, which had to be dot-sourced.

## Syntax

```powershell
Get-Bitness [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Get-Bitness
```

x64

### Example 2

```powershell
if ((Get-Bitness) -eq 'x86') { Write-Warning 'Running in 32-bit PowerShell' }
```

Warns when the session is a 32-bit process.

## Notes

None. Part of the OfficeC2R module.
