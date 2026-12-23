@{
    RootModule           = 'SettingsBackup.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = '748054a8-17db-4c3b-935d-3eb81388c09b'
    Author               = 'powershell-utilities contributors'
    Description          = 'Reads, compares and restores registry values under HKEY_LOCAL_MACHINE with their exact kind and data, for the scripts that back up a setting before they change it.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    RequiredModules      = @()
    FunctionsToExport    = @('Get-SettingBackupState', 'Get-SettingRegistryValue', 'Get-SettingValueText', 'Restore-SettingRegistryValue')
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
}
