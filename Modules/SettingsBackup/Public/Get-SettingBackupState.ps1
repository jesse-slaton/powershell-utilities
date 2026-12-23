function Get-SettingBackupState {
    <#
    .SYNOPSIS
        Reads one recorded registry state from a row of a JSON backup and checks it.

    .DESCRIPTION
        Returns one object with Existed, ValueType and ValueData, with the data in the type that its
        registry kind needs. Throws, with the label in the message, when the row does not say whether the
        value existed, has data for a value that did not exist, has no data for one that did, names an
        unknown kind, or has data that does not fit its kind.

    .PARAMETER Entry
        Row of the backup, as ConvertFrom-Json returns it.

    .PARAMETER ExistedName
        Name of the property that says whether the value existed.

    .PARAMETER TypeName
        Name of the property with the registry kind.

    .PARAMETER DataName
        Name of the property with the data.

    .PARAMETER Label
        Start of each error message, such as: The recorded value of rule 1.

    .EXAMPLE
        $entry = '{ "Existed": true, "CurrentValueType": "DWord", "ValueData": 1 }' | ConvertFrom-Json
        Get-SettingBackupState -Entry $entry -ExistedName Existed -TypeName CurrentValueType -DataName ValueData -Label 'The recorded value'

        Returns Existed True, ValueType DWord and ValueData 1.

    .EXAMPLE
        Get-SettingBackupState -Entry ([pscustomobject]@{ Existed = $false }) -ExistedName Existed -TypeName CurrentValueType -DataName ValueData -Label 'The recorded value'

        Returns Existed False with no kind and no data: a restore deletes the value.

    .NOTES
        Part of the SettingsBackup module. Windows PowerShell 5.1 or PowerShell 7.
        Reads and changes nothing outside the row.

    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/SettingsBackup/Get-SettingBackupState/
    #>
    [CmdletBinding()]
    param($Entry, [string]$ExistedName, [string]$TypeName, [string]$DataName, [string]$Label)
    $existed = Get-SettingObjectValue -InputObject $Entry -Name $ExistedName
    if ($existed -isnot [bool]) { throw "$Label has no true or false $ExistedName." }
    $state = [pscustomobject]@{ Existed = $existed; ValueType = ''; ValueData = $null }
    # The data property is read directly: Get-SettingObjectValue would unroll an empty array to null.
    $property = $Entry.PSObject.Properties[$DataName]
    if (-not $existed) {
        if ($null -ne $property -and $null -ne $property.Value) { throw "$Label did not exist, but the backup has data for it." }
        return $state
    }
    if ($null -eq $property -or $null -eq $property.Value) { throw "$Label existed, but the backup has no data for it." }
    $state.ValueType = [string](Get-SettingObjectValue -InputObject $Entry -Name $TypeName)
    $state.ValueData = ConvertTo-SettingBackupData -Kind $state.ValueType -Data $property.Value -Label $Label
    return $state
}
