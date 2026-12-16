# Get-DeviceGuardSecurityProperty

<!-- Generated from the comment-based help in Modules/SecurityPosture/Public/Get-DeviceGuardSecurityProperty.ps1. Edit the help there, not this page. -->

Reports which Device Guard security properties are available or required on this computer.

Module: [SecurityPosture](index.md). Source: [`Modules/SecurityPosture/Public/Get-DeviceGuardSecurityProperty.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SecurityPosture/Public/Get-DeviceGuardSecurityProperty.ps1)

## Description

Reads AvailableSecurityProperties or RequiredSecurityProperties (chosen by -Property) from Win32\_DeviceGuard and returns one object with a Boolean per security property, in this order: Hypervisor, SecureBoot, DmaProtection, SecureMemoryOverwrite, NxProtections, SmmMitigations. A property is True when the CIM array contains its value (1 to 6). With -AsString the same flags are returned as one line of True/False values joined by '\|', in the same order.

On an operating system older than Windows 10 (version 10.0) Win32\_DeviceGuard does not exist: the function writes a warning and returns nothing, or returns 'N/A' with -AsString. If Win32\_DeviceGuard or Win32\_OperatingSystem cannot be read, it writes a non-terminating error and returns nothing. Read-only.

Replaces Scripts/Security/DGAvailableSecurityProperties.ps1 (-Property Available) and Scripts/Security/DGRequiredSecurityProperties.ps1 (-Property Required). Those scripts wrote the line with Write-Host and set the Nth flag when the array had an Nth element rather than when it held the value N; this function tests the value and writes to the pipeline. The script paths were removed without wrappers: no deployment tool depends on them.

## Syntax

```powershell
Get-DeviceGuardSecurityProperty [-Property] <string> [-AsString] [<CommonParameters>]
```

## Parameters

### -Property

Available reads AvailableSecurityProperties (what the hardware and firmware offer). Required reads RequiredSecurityProperties (what the configured policy requires).

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No
- Accepted values: `Available`, `Required`

### -AsString

Return the legacy pipe-delimited line, for example True\|True\|False\|False\|True\|False, instead of an object.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Get-DeviceGuardSecurityProperty -Property Available
```

Returns an object such as Hypervisor\=True, SecureBoot\=True, DmaProtection\=False, ...

### Example 2

```powershell
Get-DeviceGuardSecurityProperty -Property Required -AsString
```

Returns a line such as True\|True\|False\|False\|False\|False, or N/A before Windows 10.

## Notes

Windows 10 or later for Win32\_DeviceGuard. No admin rights needed. Works in Windows PowerShell 7.x (CIM cmdlets). Part of the SecurityPosture module.
