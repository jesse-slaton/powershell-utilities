# Get-SettingBackupState

<!-- Generated from the comment-based help in Modules/SettingsBackup/Public/Get-SettingBackupState.ps1. Edit the help there, not this page. -->

Reads one recorded registry state from a row of a JSON backup and checks it.

Module: [SettingsBackup](index.md). Source: [`Modules/SettingsBackup/Public/Get-SettingBackupState.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SettingsBackup/Public/Get-SettingBackupState.ps1)

## Description

Returns one object with Existed, ValueType and ValueData, with the data in the type that its registry kind needs. Throws, with the label in the message, when the row does not say whether the value existed, has data for a value that did not exist, has no data for one that did, names an unknown kind, or has data that does not fit its kind.

## Syntax

```powershell
Get-SettingBackupState [[-Entry] <object>] [[-ExistedName] <string>] [[-TypeName] <string>] [[-DataName] <string>] [[-Label] <string>] [<CommonParameters>]
```

## Parameters

### -Entry

Row of the backup, as ConvertFrom-Json returns it.

- Type: `object`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -ExistedName

Name of the property that says whether the value existed.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

### -TypeName

Name of the property with the registry kind.

- Type: `string`
- Mandatory: No
- Position: 2
- Default value: None
- Pipeline input: No

### -DataName

Name of the property with the data.

- Type: `string`
- Mandatory: No
- Position: 3
- Default value: None
- Pipeline input: No

### -Label

Start of each error message, such as: The recorded value of rule 1.

- Type: `string`
- Mandatory: No
- Position: 4
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
$entry = '{ "Existed": true, "CurrentValueType": "DWord", "ValueData": 1 }' | ConvertFrom-Json
Get-SettingBackupState -Entry $entry -ExistedName Existed -TypeName CurrentValueType -DataName ValueData -Label 'The recorded value'
```

Returns Existed True, ValueType DWord and ValueData 1.

### Example 2

```powershell
Get-SettingBackupState -Entry ([pscustomobject]@{ Existed = $false }) -ExistedName Existed -TypeName CurrentValueType -DataName ValueData -Label 'The recorded value'
```

Returns Existed False with no kind and no data: a restore deletes the value.

## Notes

Part of the SettingsBackup module. Windows PowerShell 5.1 or PowerShell 7. Reads and changes nothing outside the row.
