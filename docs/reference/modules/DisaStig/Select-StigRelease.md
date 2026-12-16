# Select-StigRelease

<!-- Generated from the comment-based help in Modules/DisaStig/Public/Select-StigRelease.ps1. Edit the help there, not this page. -->

Returns the newest PowerSTIG STIG version for a technology, version and role.

Module: [DisaStig](index.md). Source: [`Modules/DisaStig/Public/Select-StigRelease.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/DisaStig/Public/Select-StigRelease.ps1)

## Description

Lists the STIGs PowerSTIG has for the technology with Get-Stig, keeps those with a matching TechnologyVersion and, for a server, a matching TechnologyRole, and returns the highest version as a string. Throws when none match.

## Syntax

```powershell
Select-StigRelease [[-Technology] <string>] [[-OsVersion] <string>] [[-OsRole] <string>]
```

## Parameters

### -Technology

PowerSTIG technology: WindowsClient or WindowsServer.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -OsVersion

Technology version, for example 11 or 2022.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

### -OsRole

Server role, DC or MS. Ignored for WindowsClient.

- Type: `string`
- Mandatory: No
- Position: 2
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Select-StigRelease -Technology WindowsServer -OsVersion 2022 -OsRole MS
```

Returns the newest Windows Server 2022 member server STIG version.

### Example 2

```powershell
Select-StigRelease -Technology WindowsClient -OsVersion 11 -OsRole ''
```

Returns the newest Windows 11 STIG version.

## Notes

Part of the DisaStig module. Needs PowerSTIG 4.30.0 imported, because Get-Stig is a PowerSTIG command. Reads only.
