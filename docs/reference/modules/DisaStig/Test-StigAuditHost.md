# Test-StigAuditHost

<!-- Generated from the comment-based help in Modules/DisaStig/Public/Test-StigAuditHost.ps1. Edit the help there, not this page. -->

Throws unless the host is 64-bit Windows PowerShell 5.1 (Desktop edition).

Module: [DisaStig](index.md). Source: [`Modules/DisaStig/Public/Test-StigAuditHost.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/DisaStig/Public/Test-StigAuditHost.ps1)

## Description

Checks the PowerShell edition and version, and refuses a 32-bit process on 64-bit Windows, because that process reads a WOW64-redirected execution policy key. Returns nothing when the host is supported. Each parameter defaults to the running host.

## Syntax

```powershell
Test-StigAuditHost [[-Edition] <string>] [[-PSVersion] <version>] [[-Is64BitOperatingSystem] <bool>] [[-Is64BitProcess] <bool>]
```

## Parameters

### -Edition

PowerShell edition to check. Defaults to \$PSVersionTable.PSEdition.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: `$PSVersionTable.PSEdition`
- Pipeline input: No

### -PSVersion

PowerShell version to check. Defaults to \$PSVersionTable.PSVersion.

- Type: `version`
- Mandatory: No
- Position: 1
- Default value: `$PSVersionTable.PSVersion`
- Pipeline input: No

### -Is64BitOperatingSystem

Whether Windows is 64-bit. Defaults to \[Environment\]::Is64BitOperatingSystem.

- Type: `bool`
- Mandatory: No
- Position: 2
- Default value: `[Environment]::Is64BitOperatingSystem`
- Pipeline input: No

### -Is64BitProcess

Whether the process is 64-bit. Defaults to \[Environment\]::Is64BitProcess.

- Type: `bool`
- Mandatory: No
- Position: 3
- Default value: `[Environment]::Is64BitProcess`
- Pipeline input: No

## Examples

### Example 1

```powershell
Test-StigAuditHost
```

Throws when the current host is not 64-bit Windows PowerShell 5.1.

### Example 2

```powershell
Test-StigAuditHost -Edition Core -PSVersion '7.4.0'
```

Throws, because PowerShell 7 is refused.

## Notes

Part of the DisaStig module. Reads only; no admin rights needed.
