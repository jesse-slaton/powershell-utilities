# EnableTimeZoneUpdate

<!-- Generated from the comment-based help in Scripts/Network/EnableTimeZoneUpdate.ps1. Edit the help there, not this page. -->

If the tzautoupdate service is not already set to Automatic, sets it to Automatic, allows location access if it is denied, and starts the service.

Script: [`Scripts/Network/EnableTimeZoneUpdate.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/EnableTimeZoneUpdate.ps1)

## Description

```text
Does nothing (and outputs nothing) when the tzautoupdate service startup type is
already Automatic. Otherwise it:
- sets tzautoupdate to start automatically;
- reads the Value entry under
  HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location;
  if it is "Deny", outputs "Location is disabled" and sets it to "Allow",
  otherwise outputs "Location is enabled";
- starts the tzautoupdate service.
```

Note that "Location is disabled" describes the state before the script changed it.

## Syntax

```powershell
EnableTimeZoneUpdate.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
.\EnableTimeZoneUpdate.ps1
```

Enables automatic time zone updates and system location access if they are not already on.

## Notes

Requires administrator rights. Allowing location access affects the whole device. Works in PowerShell 7. GetTZConfiguration.ps1 reports on these settings.
