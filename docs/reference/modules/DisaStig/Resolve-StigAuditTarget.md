# Resolve-StigAuditTarget

<!-- Generated from the comment-based help in Modules/DisaStig/Public/Resolve-StigAuditTarget.ps1. Edit the help there, not this page. -->

Maps operating system facts to the PowerSTIG technology, version and role.

Module: [DisaStig](index.md). Source: [`Modules/DisaStig/Public/Resolve-StigAuditTarget.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/DisaStig/Public/Resolve-StigAuditTarget.ps1)

## Description

Returns Technology, OsVersion, OsRole and Benchmark. A client (ProductType 1) maps to Windows 10 (builds 10240 to 19045) or Windows 11 (build 22000 or later). A server maps by build to Windows Server 2016, 2019, 2022 or 2025, with role DC on a domain controller and MS otherwise. Throws for any other build and for Windows multi-session.

## Syntax

```powershell
Resolve-StigAuditTarget [[-Caption] <string>] [[-Version] <string>] [[-BuildNumber] <int>] [[-ProductType] <int>] [[-DomainRole] <int>] [[-OperatingSystemSKU] <int>]
```

## Parameters

### -Caption

Operating system caption. Used in error messages and to detect Windows multi-session.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -Version

Operating system version. Used in error messages.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

### -BuildNumber

Operating system build number.

- Type: `int`
- Mandatory: No
- Position: 2
- Default value: None
- Pipeline input: No

### -ProductType

Win32\_OperatingSystem ProductType: 1 client, 2 domain controller, 3 server.

- Type: `int`
- Mandatory: No
- Position: 3
- Default value: None
- Pipeline input: No

### -DomainRole

Win32\_ComputerSystem DomainRole; 4 and 5 are domain controllers.

- Type: `int`
- Mandatory: No
- Position: 4
- Default value: None
- Pipeline input: No

### -OperatingSystemSKU

Win32\_OperatingSystem OperatingSystemSKU; 175 is Windows multi-session. Defaults to 0.

- Type: `int`
- Mandatory: No
- Position: 5
- Default value: `0`
- Pipeline input: No

## Examples

### Example 1

```powershell
Resolve-StigAuditTarget -Caption 'Microsoft Windows 11 Enterprise' -Version '10.0.22631' -BuildNumber 22631 -ProductType 1 -DomainRole 1
```

Returns Technology WindowsClient and OsVersion 11.

### Example 2

```powershell
$os = Get-StigAuditOperatingSystem
Resolve-StigAuditTarget -Caption $os.Caption -Version $os.Version -BuildNumber $os.BuildNumber -ProductType $os.ProductType -DomainRole $os.DomainRole -OperatingSystemSKU $os.OperatingSystemSKU
```

Resolves the target of the local computer.

## Notes

Part of the DisaStig module. Reads nothing; maps the values it is given.
