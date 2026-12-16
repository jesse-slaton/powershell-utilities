# Get-OSArchitecture

<!-- Generated from the comment-based help in Scripts/System/Get-OSArchitecture.ps1. Edit the help there, not this page. -->

Reports whether the local operating system is 64-bit or 32-bit.

Script: [`Scripts/System/Get-OSArchitecture.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Get-OSArchitecture.ps1)

## Description

Reads the Win32\_Processor class (root/cimv2) with Get-CimInstance, takes the AddressWidth of the processor whose DeviceID is CPU0, and writes one string to the output: AMD64 when the width is 64, x86 when it is 32, and Unknown for any other value (including when no CPU0 instance is returned). It changes nothing.

The script defines the Get-OSArchitecture function and then calls it, so running the file produces the result directly.

## Syntax

```powershell
Get-OSArchitecture.ps1
```

## Examples

### Example 1

```powershell
.\Get-OSArchitecture.ps1
```

AMD64

## Notes

Requires Windows and the CIM cmdlets (Windows PowerShell 3.0 or later, or PowerShell 7 on Windows). No admin rights needed.

AddressWidth reports the width the operating system runs at, so a 32-bit Windows on a 64-bit processor reports x86. A 64-bit ARM system would also report AMD64, because only the address width is checked.

If the CIM query fails, the function throws a terminating error. It ends the script, not the PowerShell session; run with powershell.exe -File, the process exit code is 1.
