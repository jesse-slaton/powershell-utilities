function Get-OfficeC2RVersion {
    <#
    .SYNOPSIS
        Looks up the installed Office Click-to-Run build in Microsoft's Office release feed.

    .DESCRIPTION
        Reads VersionToReport from HKLM\SOFTWARE\Microsoft\Office\ClickToRun\Configuration
        (64-bit registry view), downloads Microsoft's Office Click-to-Run release feed from
        https://clients.config.office.net/releases/v1.0/OfficeReleases, and outputs one object
        per feed entry whose legacyVersion equals the installed version (the full build, such as
        16.0.17928.20114), in feed order. A build that is in two channel groups gives two
        objects. The objects have the properties:

        Version           [string]   the release version (releaseVersion), such as 2408.
        Channel           [string]   the display label for the group's channelId (see below).
        Build             [version]  the build number (buildVersion), such as 17928.20114.
        ReleaseDate       [datetime] the UTC calendar date of availabilityDate, at midnight.
        EndOfSupportDate  [datetime] the UTC calendar date of endOfSupportDate, at midnight, or
                          '' (an empty string) when the feed has no end of support date (a
                          missing, null or empty value, or the year-one placeholder date).

        The feed is a JSON array of channel groups. Each group has channelId, channel,
        alternateNames, latestVersion and officeVersions, and each officeVersions entry has
        legacyVersion, releaseVersion, buildVersion, availabilityDate, endOfSupportDate and
        cdnBaseUrl. A date with a UTC offset is converted to UTC before its calendar date is
        taken; a date with no offset is read as UTC. Both PowerShell editions give the same
        result.

        Channel labels: Current is Current Channel, CurrentPreview is Current Channel
        (Preview), MonthlyEnterprise is Monthly Enterprise Channel, SemiAnnual is Semi-Annual
        Enterprise Channel, SemiAnnualPreview is Semi-Annual Enterprise Channel (Preview),
        BetaChannel is Beta Channel, PerpetualVL2024 is Office LTSC 2024, PerpetualVL2021 is
        Office LTSC 2021 and PerpetualVL2019 is Office 2019. A channelId not in this list gets
        the group's own channel code as its label.

        The feed lists a rolling window of recent builds, not every build ever released. A
        build older than the window is valid input and gives an empty result, not an error.

        When the Configuration key does not exist or VersionToReport is not set, it writes
        a non-terminating error and downloads nothing. When the registry read itself fails
        (such as access denied), it writes that error, not a "not installed" one, and
        downloads nothing. A failed download, a response that is not valid JSON, a feed with no
        groups, a group without channelId or officeVersions, an entry without legacyVersion, or
        a matching entry whose buildVersion or dates cannot be read is a terminating error.
        Read-only on this computer.

    .EXAMPLE
        Get-OfficeC2RVersion

        Outputs the feed entries for the installed build, one per channel group that lists it.

    .EXAMPLE
        Get-OfficeC2RVersion | Select-Object -First 1 -ExpandProperty Channel

        Outputs the channel label of the first matching entry.

    .NOTES
        Requires internet access to clients.config.office.net (Microsoft) and Office
        Click-to-Run installed. Windows only. Reads HKLM without administrator rights. Part of
        the OfficeC2R module.

        The lookup body is ported from tanium-powershell at d47ee6b
        (Packages/Office/GetOfficeVersion-Package.ps1), where it replaced the retired
        third-party list site (tanium-powershell #174). This copy keeps the module's own
        registry reader, Get-OfficeC2RConfigurationValue, instead of the inlined one. A fix to
        the lookup in either repository needs a manual port to the other. The request has a 30
        second timeout.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    function Get-OfficeC2RFeedValue {
        # Strict mode throws on a missing property; this returns $null instead.
        param($Object, [string]$Name)
        $property = $Object.PSObject.Properties[$Name]
        if ($null -eq $property) {
            return $null
        }
        $property.Value
    }

    function ConvertTo-OfficeC2RDate {
        # The UTC calendar date of a feed date. ConvertFrom-Json on PowerShell 7 already turns
        # ISO 8601 strings into [datetime] (Local when the text has an offset); Windows
        # PowerShell 5.1 leaves them as strings. Both give the same date here. Returns '' for
        # null, empty or the year-one placeholder; throws for text that is not a date.
        param($Value, [string]$Name)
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

    try {
        $config = Get-OfficeC2RConfigurationValue -Name 'VersionToReport' -ErrorAction Stop
    } catch {
        $PSCmdlet.WriteError($_)
        return
    }
    if ($null -eq $config) {
        Write-Error -Message 'Office Click-to-Run configuration is not found. Office may not be installed.' -Category ObjectNotFound
        return
    }
    $installed = [string]$config['VersionToReport'] -as [version]
    if ($null -eq $installed) {
        Write-Error -Message "The VersionToReport value is not set or is not a version: '$($config['VersionToReport'])'." -Category InvalidData
        return
    }

    $channelLabels = @{
        Current           = 'Current Channel'
        CurrentPreview    = 'Current Channel (Preview)'
        MonthlyEnterprise = 'Monthly Enterprise Channel'
        SemiAnnual        = 'Semi-Annual Enterprise Channel'
        SemiAnnualPreview = 'Semi-Annual Enterprise Channel (Preview)'
        BetaChannel       = 'Beta Channel'
        PerpetualVL2024   = 'Office LTSC 2024'
        PerpetualVL2021   = 'Office LTSC 2021'
        PerpetualVL2019   = 'Office 2019'
    }

    $response = Invoke-WebRequest -Uri 'https://clients.config.office.net/releases/v1.0/OfficeReleases' -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
    $body = [string]$response.Content
    try {
        $parsed = $body | ConvertFrom-Json -ErrorAction Stop
    } catch {
        throw "The Office release feed is not valid JSON: $($_.Exception.Message)"
    }
    # The contract is a JSON array. Check the text after parsing succeeded, not the parsed object:
    # a one-group array and a single object are otherwise hard to tell apart once PowerShell has
    # unrolled them.
    if ($body.TrimStart() -notmatch '^\[') {
        throw 'The Office release feed is not a JSON array of channel groups.'
    }
    # Assign first, then wrap: Windows PowerShell 5.1's ConvertFrom-Json writes a top-level JSON
    # array as one object, so @() around the pipeline would give a single element that is the
    # array itself. @($parsed) enumerates it on both editions, and keeps one group a list.
    $groups = @($parsed)
    if ($groups.Count -eq 0) {
        throw 'The Office release feed has no channel groups.'
    }
    foreach ($group in $groups) {
        if ($null -eq $group -or [string]::IsNullOrEmpty([string](Get-OfficeC2RFeedValue -Object $group -Name 'channelId'))) {
            throw 'The Office release feed has a channel group without a channelId.'
        }
        # Inspect the property, not Get-OfficeC2RFeedValue: an empty array comes back as no
        # output from a function, which would look like a missing property. An empty group is
        # valid and is skipped; a non-array officeVersions breaks the contract.
        $versions = $group.PSObject.Properties['officeVersions']
        if ($null -eq $versions -or $null -eq $versions.Value) {
            throw "The Office release feed has the channel group '$($group.channelId)' without officeVersions."
        }
        if ($versions.Value -isnot [System.Collections.IList]) {
            throw "The Office release feed has the channel group '$($group.channelId)' with officeVersions that are not an array."
        }
        foreach ($entry in @($group.officeVersions)) {
            if ($null -eq $entry -or [string]::IsNullOrEmpty([string](Get-OfficeC2RFeedValue -Object $entry -Name 'legacyVersion'))) {
                throw "The Office release feed has an entry without legacyVersion in the channel group '$($group.channelId)'."
            }
        }
    }

    foreach ($group in $groups) {
        $channel = $channelLabels[[string]$group.channelId]
        if ($null -eq $channel) {
            $channel = [string](Get-OfficeC2RFeedValue -Object $group -Name 'channel')
            if ([string]::IsNullOrEmpty($channel)) {
                $channel = [string]$group.channelId
            }
        }
        foreach ($entry in @($group.officeVersions)) {
            if (([string]$entry.legacyVersion -as [version]) -ne $installed) {
                continue
            }
            $build = [string](Get-OfficeC2RFeedValue -Object $entry -Name 'buildVersion') -as [version]
            if ($null -eq $build) {
                throw "The Office release feed has buildVersion '$(Get-OfficeC2RFeedValue -Object $entry -Name 'buildVersion')' for build $($entry.legacyVersion), which is not a version."
            }
            $released = ConvertTo-OfficeC2RDate -Value (Get-OfficeC2RFeedValue -Object $entry -Name 'availabilityDate') -Name "availabilityDate for build $($entry.legacyVersion)"
            if ($released -isnot [datetime]) {
                throw "The Office release feed has no availabilityDate for build $($entry.legacyVersion)."
            }
            $releaseVersion = [string](Get-OfficeC2RFeedValue -Object $entry -Name 'releaseVersion')
            if ([string]::IsNullOrEmpty($releaseVersion)) {
                throw "The Office release feed has no releaseVersion for build $($entry.legacyVersion)."
            }
            [pscustomobject]@{
                Version          = $releaseVersion
                Channel          = $channel
                Build            = $build
                ReleaseDate      = $released
                EndOfSupportDate = ConvertTo-OfficeC2RDate -Value (Get-OfficeC2RFeedValue -Object $entry -Name 'endOfSupportDate') -Name "endOfSupportDate for build $($entry.legacyVersion)"
            }
        }
    }
}
