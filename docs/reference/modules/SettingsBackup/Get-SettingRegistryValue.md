# Get-SettingRegistryValue

<!-- Generated from the comment-based help in Modules/SettingsBackup/Public/Get-SettingRegistryValue.ps1. Edit the help there, not this page. -->

Reads one registry value under HKEY\_LOCAL\_MACHINE with its exact kind and data.

Module: [SettingsBackup](index.md). Source: [`Modules/SettingsBackup/Public/Get-SettingRegistryValue.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SettingsBackup/Public/Get-SettingRegistryValue.ps1)

## Description

Returns one object with Exists, ValueType and ValueData. ValueType is the registry kind, such as DWord or ExpandString, and an ExpandString is returned unexpanded. When the key or the value does not exist, Exists is false, ValueType is empty and ValueData is null. Throws when the key cannot be opened for reading.

## Syntax

```powershell
Get-SettingRegistryValue [[-Key] <string>] [[-ValueName] <string>] [<CommonParameters>]
```

## Parameters

### -Key

Full path of the registry key, such as HKEY\_LOCAL\_MACHINE\\SOFTWARE\\Contoso. A path without a hive name is read relative to HKEY\_LOCAL\_MACHINE.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -ValueName

Name of the registry value.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Get-SettingRegistryValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Contoso' -ValueName 'Enabled'
```

Returns, for example, Exists True, ValueType DWord and ValueData 1.

### Example 2

```powershell
(Get-SettingRegistryValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Contoso' -ValueName 'Missing').Exists
```

Returns False for a value that does not exist.

## Notes

Part of the SettingsBackup module. Windows PowerShell 5.1 or PowerShell 7. Windows only. Reads only.
