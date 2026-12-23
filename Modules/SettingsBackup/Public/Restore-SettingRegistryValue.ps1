function Restore-SettingRegistryValue {
    <#
    .SYNOPSIS
        Puts one recorded registry value back, or deletes a value that did not exist.

    .DESCRIPTION
        Writes the recorded data with its original kind, or deletes the value when the backup says that it
        did not exist. A key that is gone is created again for a write. A key left empty stays. Throws when
        the key cannot be opened or the write fails.

        It does not ask and has no -WhatIf: the caller asks once for the whole restore. Give it only a row
        whose state came from Get-SettingBackupState, which checks that the data fits its kind.

    .PARAMETER Row
        Object with Key, ValueName, Existed, CurrentValueType and ValueData. Key is a full
        HKEY_LOCAL_MACHINE path. CurrentValueType and ValueData are the recorded kind and data.

    .EXAMPLE
        $row = [pscustomobject]@{ Key = 'HKEY_LOCAL_MACHINE\SOFTWARE\Contoso'; ValueName = 'Enabled'; Existed = $true; CurrentValueType = 'DWord'; ValueData = 0 }
        Restore-SettingRegistryValue -Row $row

        Writes 0 as a DWord to the value Enabled.

    .EXAMPLE
        Restore-SettingRegistryValue -Row ([pscustomobject]@{ Key = 'HKEY_LOCAL_MACHINE\SOFTWARE\Contoso'; ValueName = 'Enabled'; Existed = $false })

        Deletes the value Enabled, because it did not exist when the backup was written.

    .NOTES
        Part of the SettingsBackup module. Windows PowerShell 5.1 or PowerShell 7.
        Windows only. Needs administrator elevation. Writes to or deletes from HKEY_LOCAL_MACHINE.

    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/SettingsBackup/Restore-SettingRegistryValue/
    #>
    [CmdletBinding()]
    param($Row)
    $registryKey = Open-SettingRegistryKey -Key $Row.Key -Create:$Row.Existed
    if ($null -eq $registryKey) {
        if ($Row.Existed) { throw "The registry key '$($Row.Key)' could not be opened." }
        return
    }
    try {
        if (-not $Row.Existed) { $registryKey.DeleteValue($Row.ValueName, $false); return }
        $kind = [Microsoft.Win32.RegistryValueKind]$Row.CurrentValueType
        switch ($Row.CurrentValueType) {
            'DWord' { $registryKey.SetValue($Row.ValueName, [int]$Row.ValueData, $kind) }
            'QWord' { $registryKey.SetValue($Row.ValueName, [long]$Row.ValueData, $kind) }
            'Binary' { $registryKey.SetValue($Row.ValueName, [byte[]]$Row.ValueData, $kind) }
            'MultiString' { $registryKey.SetValue($Row.ValueName, [string[]]$Row.ValueData, $kind) }
            default { $registryKey.SetValue($Row.ValueName, [string]$Row.ValueData, $kind) }
        }
    } finally { $registryKey.Dispose() }
}
