function Get-SettingObjectValue {
    <#
    .SYNOPSIS
        Returns a property of an object, or null when it is missing.

    .DESCRIPTION
        Strict mode stops on a missing property, and a row of a JSON backup may not have every property.

    .PARAMETER InputObject
        Object to read. It may be null.

    .PARAMETER Name
        Name of the property.

    .EXAMPLE
        Get-SettingObjectValue -InputObject $entry -Name 'Existed'

        Returns the value of Existed, or null when the row does not have it.

    .EXAMPLE
        Get-SettingObjectValue -InputObject $null -Name 'Existed'

        Returns null.

    .NOTES
        Reads only.
        Private to SettingsBackup.
    #>
    [CmdletBinding()]
    param($InputObject, [string]$Name)
    if ($null -eq $InputObject) { return $null }
    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) { return $null }
    return $property.Value
}
