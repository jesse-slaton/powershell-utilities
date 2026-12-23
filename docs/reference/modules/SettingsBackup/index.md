# SettingsBackup

<!-- Generated from the comment-based help in Modules/SettingsBackup/SettingsBackup.psd1. Edit the help there, not this page. -->

Reads, compares and restores registry values under HKEY\_LOCAL\_MACHINE with their exact kind and data, for the scripts that back up a setting before they change it.

Manifest: [`Modules/SettingsBackup/SettingsBackup.psd1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SettingsBackup/SettingsBackup.psd1). Version 0.1.0, PowerShell 5.1 or later, editions: Desktop, Core.

## Commands

| Command | Synopsis |
| --- | --- |
| [Get-SettingBackupState](Get-SettingBackupState.md) | Reads one recorded registry state from a row of a JSON backup and checks it. |
| [Get-SettingRegistryValue](Get-SettingRegistryValue.md) | Reads one registry value under HKEY\_LOCAL\_MACHINE with its exact kind and data. |
| [Get-SettingValueText](Get-SettingValueText.md) | Returns one text for the kind and data of a registry value, to compare two values. |
| [Restore-SettingRegistryValue](Restore-SettingRegistryValue.md) | Puts one recorded registry value back, or deletes a value that did not exist. |
