# Get-OfficeC2RVersion

<!-- Generated from the comment-based help in Modules/OfficeC2R/Public/Get-OfficeC2RVersion.ps1. Edit the help there, not this page. -->

Looks up the installed Office Click-to-Run build in Microsoft's Office release feed.

Module: [OfficeC2R](index.md). Source: [`Modules/OfficeC2R/Public/Get-OfficeC2RVersion.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/OfficeC2R/Public/Get-OfficeC2RVersion.ps1)

## Description

Reads VersionToReport from HKLM\\SOFTWARE\\Microsoft\\Office\\ClickToRun\\Configuration (64-bit registry view), downloads Microsoft's Office Click-to-Run release feed from <https://clients.config.office.net/releases/v1.0/OfficeReleases>, and outputs one object per feed entry whose legacyVersion equals the installed version (the full build, such as 16.0.17928.20114), in feed order. A build that is in two channel groups gives two objects. The objects have the properties:

```text
Version           [string]   the release version (releaseVersion), such as 2408.
Channel           [string]   the display label for the group's channelId (see below).
Build             [version]  the build number (buildVersion), such as 17928.20114.
ReleaseDate       [datetime] the UTC calendar date of availabilityDate, at midnight.
EndOfSupportDate  [datetime] the UTC calendar date of endOfSupportDate, at midnight, or
                  '' (an empty string) when the feed has no end of support date (a
                  missing, null or empty value, or the year-one placeholder date).
```

The feed is a JSON array of channel groups. Each group has channelId, channel, alternateNames, latestVersion and officeVersions, and each officeVersions entry has legacyVersion, releaseVersion, buildVersion, availabilityDate, endOfSupportDate and cdnBaseUrl. A date with a UTC offset is converted to UTC before its calendar date is taken; a date with no offset is read as UTC. Both PowerShell editions give the same result.

Channel labels: Current is Current Channel, CurrentPreview is Current Channel (Preview), MonthlyEnterprise is Monthly Enterprise Channel, SemiAnnual is Semi-Annual Enterprise Channel, SemiAnnualPreview is Semi-Annual Enterprise Channel (Preview), BetaChannel is Beta Channel, PerpetualVL2024 is Office LTSC 2024, PerpetualVL2021 is Office LTSC 2021 and PerpetualVL2019 is Office 2019. A channelId not in this list gets the group's own channel code as its label.

The feed lists a rolling window of recent builds, not every build ever released. A build older than the window is valid input and gives an empty result, not an error.

When the Configuration key does not exist or VersionToReport is not set, it writes a non-terminating error and downloads nothing. When the registry read itself fails (such as access denied), it writes that error, not a "not installed" one, and downloads nothing. A failed download, a response that is not valid JSON, a feed with no groups, a group without channelId or officeVersions, an entry without legacyVersion, or a matching entry whose buildVersion or dates cannot be read is a terminating error. Read-only on this computer.

## Syntax

```powershell
Get-OfficeC2RVersion [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Get-OfficeC2RVersion
```

Outputs the feed entries for the installed build, one per channel group that lists it.

### Example 2

```powershell
Get-OfficeC2RVersion | Select-Object -First 1 -ExpandProperty Channel
```

Outputs the channel label of the first matching entry.

## Notes

Requires internet access to clients.config.office.net (Microsoft) and Office Click-to-Run installed. Windows only. Reads HKLM without administrator rights. Part of the OfficeC2R module.

The lookup body is ported from tanium-powershell at d47ee6b (Packages/Office/GetOfficeVersion-Package.ps1), where it replaced the retired third-party list site (tanium-powershell \#174). This copy keeps the module's own registry reader, Get-OfficeC2RConfigurationValue, instead of the inlined one. A fix to the lookup in either repository needs a manual port to the other. The request has a 30 second timeout.
