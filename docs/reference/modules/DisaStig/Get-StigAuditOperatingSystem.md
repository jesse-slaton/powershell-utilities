# Get-StigAuditOperatingSystem

<!-- Generated from the comment-based help in Modules/DisaStig/Public/Get-StigAuditOperatingSystem.ps1. Edit the help there, not this page. -->

Returns the operating system and domain facts that select the STIG.

Module: [DisaStig](index.md). Source: [`Modules/DisaStig/Public/Get-StigAuditOperatingSystem.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/DisaStig/Public/Get-StigAuditOperatingSystem.ps1)

## Description

Reads Win32\_OperatingSystem and Win32\_ComputerSystem and returns one object with Caption, Version, BuildNumber, ProductType, OperatingSystemSKU, CSName, DomainRole, PartOfDomain and Domain. Throws when either CIM query fails.

## Syntax

```powershell
Get-StigAuditOperatingSystem
```

## Examples

### Example 1

```powershell
Get-StigAuditOperatingSystem
```

Returns the facts of the local computer.

## Notes

Part of the DisaStig module. Windows only. Reads only, through CIM.
