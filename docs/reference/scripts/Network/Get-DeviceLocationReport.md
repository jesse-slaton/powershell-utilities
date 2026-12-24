# Get-DeviceLocationReport

<!-- Generated from the comment-based help in Scripts/Network/Get-DeviceLocationReport.ps1. Edit the help there, not this page. -->

Reports the computer's approximate street address, coordinates and public IP address as one pipe-delimited line.

Script: [`Scripts/Network/Get-DeviceLocationReport.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/Get-DeviceLocationReport.ps1)

## Description

Asks the Windows location service for the device position through the Windows Runtime Geolocator (Windows.Devices.Geolocation.Geolocator), called from a small C\# helper compiled with Add-Type. A position up to one minute old is accepted. When location is turned off, denied to desktop apps, or does not answer within -TimeoutSeconds, the script stops with a terminating error that says why.

Otherwise it gets the public IP address from <http://ifconfig.me/ip> and reverse-geocodes the full-precision coordinates with the OpenStreetMap Nominatim service. Outputs one line in this form: &lt;Road&gt;\|&lt;City&gt;\|&lt;State&gt;\|&lt;CountryCode&gt;\|&lt;Latitude&gt;\|&lt;Longitude&gt;\|&lt;PublicIP&gt; with latitude and longitude rounded to two decimal places. Fields the service does not return are empty. Coordinates are always written with a period as the decimal separator, whatever the display language. Changes nothing.

## Syntax

```powershell
Get-DeviceLocationReport.ps1 [[-TimeoutSeconds] <int>] [<CommonParameters>]
```

## Parameters

### -TimeoutSeconds

How long to wait for a position, 1 to 600 seconds. Default 30.

- Type: `int`
- Mandatory: No
- Position: 0
- Default value: `30`
- Pipeline input: No

## Examples

### Example 1

```powershell
.\Get-DeviceLocationReport.ps1
```

Outputs the address, rounded coordinates and public IP of the computer.

### Example 2

```powershell
.\Get-DeviceLocationReport.ps1 -TimeoutSeconds 10
```

Waits at most 10 seconds for a position before stopping with an error.

## Notes

Requires Windows 10 or later with location services on and allowed for desktop apps, and network access to ifconfig.me and nominatim.openstreetmap.org (the exact coordinates are sent to Nominatim). Runs on PowerShell 7; it does not use System.Device, which PowerShell 7 does not have, and does not start another PowerShell. No admin rights needed.

Runs on this computer only, in an interactive desktop session: it has no -ComputerName or -HostName. Windows refuses the location position in a non-interactive session, such as WinRM, SSH or a scheduled task under another account, even with location services allowed (tested on Windows 11 26H2 for \#304).
