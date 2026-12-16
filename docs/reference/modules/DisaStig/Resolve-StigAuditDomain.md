# Resolve-StigAuditDomain

<!-- Generated from the comment-based help in Modules/DisaStig/Public/Resolve-StigAuditDomain.ps1. Edit the help there, not this page. -->

Returns the domain and forest names to pass to PowerSTIG.

Module: [DisaStig](index.md). Source: [`Modules/DisaStig/Public/Resolve-StigAuditDomain.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/DisaStig/Public/Resolve-StigAuditDomain.ps1)

## Description

Returns empty names for a computer that is not domain joined. For a domain-joined computer it returns the domain and the forest from Get-StigAuditForestName. When the forest cannot be read it writes a warning and uses the domain name as the forest name.

## Syntax

```powershell
Resolve-StigAuditDomain [[-PartOfDomain] <bool>] [[-DomainName] <string>] [<CommonParameters>]
```

## Parameters

### -PartOfDomain

Whether the computer is domain joined, from Win32\_ComputerSystem.

- Type: `bool`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: ByPropertyName

### -DomainName

Domain name from Win32\_ComputerSystem. Formerly -Domain; that name is kept as an alias. Both parameters accept pipeline input by property name, so a Win32\_ComputerSystem object can be piped in; each piped object is resolved separately.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: ByPropertyName
- Aliases: `Domain`

## Examples

### Example 1

```powershell
Resolve-StigAuditDomain -PartOfDomain $true -DomainName 'corp.example.com'
```

Returns the domain and its forest.

### Example 2

```powershell
Resolve-StigAuditDomain -PartOfDomain $false -DomainName 'WORKGROUP'
```

Returns an empty DomainName and ForestName.

## Notes

Part of the DisaStig module. Queries the domain only; changes nothing.
