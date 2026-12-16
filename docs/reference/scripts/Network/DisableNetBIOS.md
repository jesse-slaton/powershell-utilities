# DisableNetBIOS

<!-- Generated from the comment-based help in Scripts/Network/DisableNetBIOS.ps1. Edit the help there, not this page. -->

Disables NetBIOS over TCP/IP on every IP-enabled network adapter of the local computer.

Script: [`Scripts/Network/DisableNetBIOS.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/DisableNetBIOS.ps1)

## Description

Queries Win32\_NetworkAdapterConfiguration for adapters with IPEnabled \= TRUE and calls SetTcpipNetbios(2) on each one, which sets the adapter's NetBIOS setting to Disabled. Outputs the CIM method result object for each adapter; check its ReturnValue property for the outcome (0 means success).

## Syntax

```powershell
DisableNetBIOS.ps1 [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Examples

### Example 1

```powershell
.\DisableNetBIOS.ps1
```

Disables NetBIOS over TCP/IP on all IP-enabled adapters.

## Notes

Requires administrator rights. Uses the CIM cmdlets, so it runs on PowerShell 7.
