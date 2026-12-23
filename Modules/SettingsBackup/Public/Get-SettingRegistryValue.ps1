function Get-SettingRegistryValue {
    <#
    .SYNOPSIS
        Reads one registry value under HKEY_LOCAL_MACHINE with its exact kind and data.

    .DESCRIPTION
        Returns one object with Exists, ValueType and ValueData. ValueType is the registry kind, such as
        DWord or ExpandString, and an ExpandString is returned unexpanded. When the key or the value does
        not exist, Exists is false, ValueType is empty and ValueData is null. Throws when the key cannot
        be opened for reading.

    .PARAMETER Key
        Full path of the registry key, such as HKEY_LOCAL_MACHINE\SOFTWARE\Contoso. A path without a hive
        name is read relative to HKEY_LOCAL_MACHINE.

    .PARAMETER ValueName
        Name of the registry value.

    .EXAMPLE
        Get-SettingRegistryValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Contoso' -ValueName 'Enabled'

        Returns, for example, Exists True, ValueType DWord and ValueData 1.

    .EXAMPLE
        (Get-SettingRegistryValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Contoso' -ValueName 'Missing').Exists

        Returns False for a value that does not exist.

    .NOTES
        Part of the SettingsBackup module. Windows PowerShell 5.1 or PowerShell 7.
        Windows only. Reads only.

    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/SettingsBackup/Get-SettingRegistryValue/
    #>
    [CmdletBinding()]
    param([string]$Key, [string]$ValueName)
    $subKey = $Key
    if ($subKey -match '^HKEY_LOCAL_MACHINE\\(?<rest>.+)$') { $subKey = $Matches['rest'] }
    $registryKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($subKey)
    if ($null -eq $registryKey) { return [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null } }
    try {
        if (@($registryKey.GetValueNames()) -notcontains $ValueName) { return [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null } }
        $value = $registryKey.GetValue($ValueName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        $kind = $registryKey.GetValueKind($ValueName).ToString()
        return [pscustomobject]@{ Exists = $true; ValueType = $kind; ValueData = $value }
    } finally { $registryKey.Dispose() }
}
