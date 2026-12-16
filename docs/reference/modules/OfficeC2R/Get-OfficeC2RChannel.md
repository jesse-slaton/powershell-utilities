# Get-OfficeC2RChannel

<!-- Generated from the comment-based help in Modules/OfficeC2R/Public/Get-OfficeC2RChannel.ps1. Edit the help there, not this page. -->

Outputs the Microsoft 365 Apps (Office Click-to-Run) update channel name.

Module: [OfficeC2R](index.md). Source: [`Modules/OfficeC2R/Public/Get-OfficeC2RChannel.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/OfficeC2R/Public/Get-OfficeC2RChannel.ps1)

Aliases: `Get-Office365Channel`.

## Description

Reads CDNBaseUrl from HKLM\\SOFTWARE\\Microsoft\\Office\\ClickToRun\\Configuration (64-bit registry view) and outputs the channel name for the GUID at the end of the URL: Monthly Enterprise Channel, Current Channel, Current Channel (Preview), Semi-Annual Enterprise Channel, Semi-Annual Enterprise Channel (Preview), Beta Channel or DevMain Channel. Any other URL is output as "Unknown Channel - CDNBaseUrl: &lt;url&gt;". The http and https forms of a URL match alike.

When the Configuration key does not exist (Office Click-to-Run is not installed) or CDNBaseUrl is not set, it writes a non-terminating error and outputs nothing. When the registry read itself fails (such as access denied), it writes that error, not a "not installed" one, and outputs nothing. Read-only.

Replaces Scripts/Office/Get-Office365Channel.ps1 (whose function name is kept as an alias) and Scripts/Office/GetOffice365Channel-Package.ps1. The package script relaunched itself in 64-bit Windows PowerShell to read the 64-bit registry; this function reads the 64-bit view directly, so no relaunch is needed.

## Syntax

```powershell
Get-OfficeC2RChannel [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Get-OfficeC2RChannel
```

Monthly Enterprise Channel

### Example 2

```powershell
Get-Office365Channel -ErrorAction SilentlyContinue
```

Uses the old function name; outputs nothing when Office Click-to-Run is not installed.

## Notes

None. Windows only. Reads HKLM without administrator rights. Part of the OfficeC2R module.
