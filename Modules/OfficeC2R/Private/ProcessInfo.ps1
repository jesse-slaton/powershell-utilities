# Wraps the process facts OfficeC2R reads and the release-feed value helpers, so tests can
# mock them or call them directly without a registry read or download.

function Get-OfficeC2RPointerSize {
    <#
    .SYNOPSIS
        Returns the pointer size of the current process in bytes.

    .DESCRIPTION
        Returns [IntPtr]::Size: 4 in a 32-bit process, 8 in a 64-bit process. Read-only.
        Private to OfficeC2R.

    .EXAMPLE
        Get-OfficeC2RPointerSize

    .NOTES
        None.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param()

    [IntPtr]::Size
}

function Get-OfficeC2RFeedValue {
    <#
    .SYNOPSIS
        Returns a named property value from an Office release feed object, or $null.

    .DESCRIPTION
        Reads the named property with PSObject.Properties so a missing property returns $null
        under strict mode instead of throwing. Returns the property value as found. Private
        to OfficeC2R.

    .PARAMETER Object
        The feed group or officeVersions entry to read.

    .PARAMETER Name
        The property name, such as channelId, legacyVersion or availabilityDate.

    .EXAMPLE
        Get-OfficeC2RFeedValue -Object $entry -Name 'legacyVersion'

        Returns the entry's legacyVersion, or $null when it has no such property.

    .EXAMPLE
        Get-OfficeC2RFeedValue -Object $group -Name 'channel'

        Returns the group's channel code, or $null when it is missing.

    .NOTES
        None.
    #>
    [CmdletBinding()]
    param(
        $Object,
        [string]$Name
    )

    # Strict mode throws on a missing property; this returns $null instead.
    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property) {
        return $null
    }
    $property.Value
}

function ConvertTo-OfficeC2RDate {
    <#
    .SYNOPSIS
        Returns the UTC calendar date of an Office release feed date as a datetime.

    .DESCRIPTION
        Converts a feed date value to midnight UTC on its UTC calendar date. A date with an
        offset is converted to UTC first; a datetime or ISO 8601 text with no offset is read
        as UTC. Returns '' for $null, empty text or the year-one placeholder date. Throws
        when the text is not a date. Private to OfficeC2R.

    .PARAMETER Value
        The feed date value: a datetime, DateTimeOffset, ISO 8601 string, $null or empty.

    .PARAMETER Name
        The feed field name, used in the error message when the text is not a date.

    .EXAMPLE
        ConvertTo-OfficeC2RDate -Value '2024-08-27T07:00:00Z' -Name 'availabilityDate'

        Returns 2024-08-27 at midnight UTC.

    .EXAMPLE
        ConvertTo-OfficeC2RDate -Value '0001-01-01T00:00:00Z' -Name 'endOfSupportDate'

        Returns an empty string for the year-one placeholder date.

    .NOTES
        None.
    #>
    [CmdletBinding()]
    param(
        $Value,
        [string]$Name
    )

    # The UTC calendar date of a feed date. ConvertFrom-Json on PowerShell 7 already turns
    # ISO 8601 strings into [datetime] (Local when the text has an offset); Windows
    # PowerShell 5.1 leaves them as strings. Both give the same date here.
    $utc = [datetime]::MinValue
    if ($null -eq $Value) {
        return ''
    } elseif ($Value -is [datetimeoffset]) {
        $utc = $Value.UtcDateTime
    } elseif ($Value -is [datetime]) {
        $utc = $Value
        if ($utc.Kind -ne [System.DateTimeKind]::Unspecified) {
            $utc = $utc.ToUniversalTime()
        }
    } else {
        $text = ([string]$Value).Trim()
        if ($text.Length -eq 0) {
            return ''
        }
        $styles = [System.Globalization.DateTimeStyles]::AdjustToUniversal -bor [System.Globalization.DateTimeStyles]::AssumeUniversal
        if (-not [datetime]::TryParse($text, [System.Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$utc)) {
            throw "The Office release feed has $Name '$text', which is not a date."
        }
    }
    if ($utc.Year -eq 1) {
        return ''
    }
    [datetime]::SpecifyKind($utc.Date, [System.DateTimeKind]::Utc)
}
