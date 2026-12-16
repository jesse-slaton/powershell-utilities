# Get-OfficeC2RBitness

<!-- Generated from the comment-based help in Modules/OfficeC2R/Public/Get-OfficeC2RBitness.ps1. Edit the help there, not this page. -->

Outputs whether the installed Office Click-to-Run is 32-bit or 64-bit.

Module: [OfficeC2R](index.md). Source: [`Modules/OfficeC2R/Public/Get-OfficeC2RBitness.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/OfficeC2R/Public/Get-OfficeC2RBitness.ps1)

Aliases: `Get-OfficeClickToRunBitness`.

## Description

Reads Platform from HKLM\\SOFTWARE\\Microsoft\\Office\\ClickToRun\\Configuration (64-bit registry view) and outputs "32-bit" for x86, "64-bit" for x64, or "Unknown Office Platform: &lt;value&gt;" for anything else.

When the Configuration key does not exist (Office Click-to-Run is not installed) or Platform is not set, it writes a non-terminating error and outputs nothing. When the registry read itself fails (such as access denied), it writes that error, not a "not installed" one, and outputs nothing. Read-only.

Replaces Scripts/Office/GetOffice365Bitness.ps1; its function name Get-OfficeClickToRunBitness is kept as an alias.

## Syntax

```powershell
Get-OfficeC2RBitness [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Get-OfficeC2RBitness
```

64-bit

### Example 2

```powershell
Get-OfficeClickToRunBitness -ErrorAction SilentlyContinue
```

Uses the old function name; outputs nothing when Office Click-to-Run is not installed.

## Notes

None. Windows only. Reads HKLM without administrator rights. Only Click-to-Run installations are detected; MSI-based Office is reported as not found. Part of the OfficeC2R module.
