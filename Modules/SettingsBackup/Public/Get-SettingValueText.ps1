function Get-SettingValueText {
    <#
    .SYNOPSIS
        Returns one text for the kind and data of a registry value, to compare two values.

    .DESCRIPTION
        Two values are the same when their texts are the same, compared with case (-ceq). The text of a
        value that does not exist is absent. A DWord is compared as unsigned, so -1 and 4294967295 give the
        same text.

    .PARAMETER Exists
        Whether the value exists. When it is false the other parameters are not used.

    .PARAMETER Kind
        Registry kind: String, ExpandString, MultiString, Binary, DWord or QWord.

    .PARAMETER Data
        Data of the value.

    .EXAMPLE
        Get-SettingValueText -Exists $true -Kind DWord -Data -1

        Returns dword|4294967295.

    .EXAMPLE
        (Get-SettingValueText -Exists $true -Kind DWord -Data 1) -ceq (Get-SettingValueText -Exists $true -Kind String -Data '1')

        Returns False: the data looks the same, but the kinds differ.

    .NOTES
        Part of the SettingsBackup module. Windows PowerShell 5.1 or PowerShell 7.
        Reads and changes nothing.

    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/SettingsBackup/Get-SettingValueText/
    #>
    [CmdletBinding()]
    param([bool]$Exists, [string]$Kind, $Data)
    # .NET reads the DWord 0xFFFFFFFF as -1, and a baseline can write it as 4294967295.
    if (-not $Exists) { return 'absent' }
    $text = switch ($Kind) {
        'DWord' { ([long]$Data -band 4294967295).ToString([Globalization.CultureInfo]::InvariantCulture) }
        'QWord' { ([long]$Data).ToString([Globalization.CultureInfo]::InvariantCulture) }
        'Binary' { [System.BitConverter]::ToString([byte[]]@($Data)) }
        'MultiString' { "$(@($Data).Count):$(@($Data) -join [char]0)" }
        default { [string]$Data }
    }
    return "$($Kind.ToLowerInvariant())|$text"
}
