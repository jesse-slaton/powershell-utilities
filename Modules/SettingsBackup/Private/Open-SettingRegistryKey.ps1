function Open-SettingRegistryKey {
    <#
    .SYNOPSIS
        Opens a registry key under HKEY_LOCAL_MACHINE for writing.

    .DESCRIPTION
        Returns the open key, or null when the key does not exist and -Create is not given. The caller
        disposes it.

    .PARAMETER Key
        Full HKEY_LOCAL_MACHINE path of the key.

    .PARAMETER Create
        Creates the key when it does not exist.

    .EXAMPLE
        Open-SettingRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Contoso'

        Opens the key for writing.

    .EXAMPLE
        Open-SettingRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Contoso' -Create

        Creates the key when it does not exist, and opens it for writing.

    .NOTES
        Windows only. Restore-SettingRegistryValue reaches the registry only through this function, so
        tests can mock it on any OS.
        Private to SettingsBackup.
    #>
    [CmdletBinding()]
    param([string]$Key, [switch]$Create)
    $subKey = $Key -replace '^HKEY_LOCAL_MACHINE\\', ''
    if ($Create) { return [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey($subKey) }
    return [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($subKey, $true)
}
