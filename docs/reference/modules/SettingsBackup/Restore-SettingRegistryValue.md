# Restore-SettingRegistryValue

<!-- Generated from the comment-based help in Modules/SettingsBackup/Public/Restore-SettingRegistryValue.ps1. Edit the help there, not this page. -->

Puts one recorded registry value back, or deletes a value that did not exist.

Module: [SettingsBackup](index.md). Source: [`Modules/SettingsBackup/Public/Restore-SettingRegistryValue.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SettingsBackup/Public/Restore-SettingRegistryValue.ps1)

## Description

Writes the recorded data with its original kind, or deletes the value when the backup says that it did not exist. A key that is gone is created again for a write. A key left empty stays. Throws when the key cannot be opened or the write fails.

It does not ask and has no -WhatIf: the caller asks once for the whole restore. Give it only a row whose state came from Get-SettingBackupState, which checks that the data fits its kind.

## Syntax

```powershell
Restore-SettingRegistryValue [[-Row] <object>] [<CommonParameters>]
```

## Parameters

### -Row

Object with Key, ValueName, Existed, CurrentValueType and ValueData. Key is a full HKEY\_LOCAL\_MACHINE path. CurrentValueType and ValueData are the recorded kind and data.

- Type: `object`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
$row = [pscustomobject]@{ Key = 'HKEY_LOCAL_MACHINE\SOFTWARE\Contoso'; ValueName = 'Enabled'; Existed = $true; CurrentValueType = 'DWord'; ValueData = 0 }
Restore-SettingRegistryValue -Row $row
```

Writes 0 as a DWord to the value Enabled.

### Example 2

```powershell
Restore-SettingRegistryValue -Row ([pscustomobject]@{ Key = 'HKEY_LOCAL_MACHINE\SOFTWARE\Contoso'; ValueName = 'Enabled'; Existed = $false })
```

Deletes the value Enabled, because it did not exist when the backup was written.

## Notes

Part of the SettingsBackup module. Windows PowerShell 5.1 or PowerShell 7. Windows only. Needs administrator elevation. Writes to or deletes from HKEY\_LOCAL\_MACHINE.
