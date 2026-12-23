# Get-SettingValueText

<!-- Generated from the comment-based help in Modules/SettingsBackup/Public/Get-SettingValueText.ps1. Edit the help there, not this page. -->

Returns one text for the kind and data of a registry value, to compare two values.

Module: [SettingsBackup](index.md). Source: [`Modules/SettingsBackup/Public/Get-SettingValueText.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SettingsBackup/Public/Get-SettingValueText.ps1)

## Description

Two values are the same when their texts are the same, compared with case (-ceq). The text of a value that does not exist is absent. A DWord is compared as unsigned, so -1 and 4294967295 give the same text.

## Syntax

```powershell
Get-SettingValueText [[-Exists] <bool>] [[-Kind] <string>] [[-Data] <object>] [<CommonParameters>]
```

## Parameters

### -Exists

Whether the value exists. When it is false the other parameters are not used.

- Type: `bool`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -Kind

Registry kind: String, ExpandString, MultiString, Binary, DWord or QWord.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

### -Data

Data of the value.

- Type: `object`
- Mandatory: No
- Position: 2
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Get-SettingValueText -Exists $true -Kind DWord -Data -1
```

Returns dword\|4294967295.

### Example 2

```powershell
(Get-SettingValueText -Exists $true -Kind DWord -Data 1) -ceq (Get-SettingValueText -Exists $true -Kind String -Data '1')
```

Returns False: the data looks the same, but the kinds differ.

## Notes

Part of the SettingsBackup module. Windows PowerShell 5.1 or PowerShell 7. Reads and changes nothing.
