# Get-DeviceGuardStatus

<!-- Generated from the comment-based help in Modules/SecurityPosture/Public/Get-DeviceGuardStatus.ps1. Edit the help there, not this page. -->

Returns the names of the Device Guard available and required security properties.

Module: [SecurityPosture](index.md). Source: [`Modules/SecurityPosture/Public/Get-DeviceGuardStatus.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SecurityPosture/Public/Get-DeviceGuardStatus.ps1)

## Description

Reads Win32\_DeviceGuard and translates each value of AvailableSecurityProperties and RequiredSecurityProperties to its name (0 None, 1 Hypervisor, 2 Secure Boot, 3 DMA Protection, 4 Secure Memory Overwrite, 5 NX Protections, 6 SMM Mitigations, 7 MBEC/GMET, 8 APIC Virtualization; any other value becomes 'Unknown (&lt;value&gt;)'). Returns one object with the string arrays AvailableSecurityProperties and RequiredSecurityProperties. With -AsString it returns the legacy line '&lt;available&gt;\|&lt;required&gt;', the names in each part separated by spaces. On an operating system older than Windows 10 (version 10.0) Win32\_DeviceGuard does not exist: the function writes a warning and returns nothing, or returns 'N/A' with -AsString, the same as Get-DeviceGuardSecurityProperty. If Win32\_DeviceGuard or Win32\_OperatingSystem cannot be read, it writes a non-terminating error and returns nothing. Read-only.

Replaces Scripts/Security/Get-DeviceGuardStatus.ps1, which wrote the line with Write-Host and translated the required part with the available loop's last value. The script path was removed without a wrapper: no deployment tool depends on it.

## Syntax

```powershell
Get-DeviceGuardStatus [-AsString] [<CommonParameters>]
```

## Parameters

### -AsString

Return the legacy line, for example 'Hypervisor Secure Boot\|Hypervisor', instead of an object.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Get-DeviceGuardStatus
```

Returns an object such as AvailableSecurityProperties \= Hypervisor, Secure Boot and RequiredSecurityProperties \= Hypervisor.

### Example 2

```powershell
Get-DeviceGuardStatus -AsString
```

Returns a line such as 'Hypervisor Secure Boot DMA Protection\|Hypervisor'.

## Notes

Windows 10 or later for Win32\_DeviceGuard. No admin rights needed. Works in Windows PowerShell 7.x (CIM cmdlets). Part of the SecurityPosture module.
