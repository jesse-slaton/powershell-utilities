function ConvertTo-SettingBackupData {
    <#
    .SYNOPSIS
        Turns JSON data back into the type that its registry kind needs.

    .DESCRIPTION
        Throws when the data does not fit the kind, or the kind is unknown. Arrays are returned whole, so
        an empty MultiString or Binary value stays an array.

    .PARAMETER Kind
        Registry kind that the backup recorded.

    .PARAMETER Data
        Data as ConvertFrom-Json returned it.

    .PARAMETER Label
        Start of each error message.

    .EXAMPLE
        ConvertTo-SettingBackupData -Kind DWord -Data 4294967295 -Label 'The recorded value'

        Returns -1, the signed form that the registry uses.

    .EXAMPLE
        ConvertTo-SettingBackupData -Kind Binary -Data @(1, 255) -Label 'The recorded value'

        Returns a byte array.

    .NOTES
        Reads and changes nothing.
        Private to SettingsBackup.
    #>
    [CmdletBinding()]
    param([string]$Kind, $Data, [string]$Label)
    $integer = $Data -is [int] -or $Data -is [long]
    switch ($Kind) {
        'DWord' {
            if (-not $integer -or $Data -lt -2147483648 -or $Data -gt 4294967295) { throw "$Label does not fit DWord." }
            if ($Data -gt 2147483647) { return [int]($Data - 4294967296) }
            return [int]$Data
        }
        'QWord' { if (-not $integer) { throw "$Label does not fit QWord." }; return [long]$Data }
        'Binary' {
            if ($Data -isnot [array] -or @($Data | Where-Object { ($_ -isnot [int] -and $_ -isnot [long]) -or $_ -lt 0 -or $_ -gt 255 }).Count -gt 0) { throw "$Label does not fit Binary." }
            return , [byte[]]$Data
        }
        'MultiString' {
            if ($Data -isnot [array] -or @($Data | Where-Object { $_ -isnot [string] }).Count -gt 0) { throw "$Label does not fit MultiString." }
            return , [string[]]$Data
        }
        default {
            if (@('String', 'ExpandString') -notcontains $Kind) { throw "$Label has the unknown registry kind '$Kind'." }
            if ($Data -isnot [string]) { throw "$Label does not fit $Kind." }
            return $Data
        }
    }
}
