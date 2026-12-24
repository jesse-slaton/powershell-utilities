# Get-CrestronAPIData

<!-- Generated from the comment-based help in Scripts/Network/Get-CrestronAPIData.ps1. Edit the help there, not this page. -->

Reads account, device, group and device status data from the Crestron XiO Cloud API.

Script: [`Scripts/Network/Get-CrestronAPIData.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/Get-CrestronAPIData.ps1)

## Description

Reads the account ID and API key from the CRESTRON\_XIO\_ACCOUNT\_ID and CRESTRON\_XIO\_API\_KEY environment variables and sends the key in the XiO-subscription-key header. Calls the XiO Cloud API at <https://api.crestron.io/api/V1> to fetch the account, its devices and its groups, then fetches the status of each device (by device-cid), waiting 120 seconds after each status call. Each request fails after 60 seconds without a response.

A normal run writes one object to the pipeline, after the last status call, with the properties Account, Devices, Groups and DeviceStatus.

A dot-sourced run writes nothing. It sets \$account, \$devices, \$groups and \$deviceStatus in your session instead, and leaves strict mode 3.0 on there.

The script stops before the first request when either environment variable is missing or blank. When the account, devices or groups request fails, it writes that error and no object. In both cases a dot-sourced run leaves the four variables empty. When one device status request fails, it writes that error and goes on to the next device, unless \$ErrorActionPreference is Stop.

Changes nothing on the remote side (GET requests only).

## Syntax

```powershell
Get-CrestronAPIData.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
$env:CRESTRON_XIO_ACCOUNT_ID = '<AccountId>'
$env:CRESTRON_XIO_API_KEY = '<ApiKey>'
$data = .\Get-CrestronAPIData.ps1
$data.DeviceStatus
```

Runs the script, keeps the object it writes and shows the device status records.

### Example 2

```powershell
. .\Get-CrestronAPIData.ps1
$deviceStatus
```

With the two environment variables set, dot-sources the script and shows the device status records from the variable it sets.

## Notes

Requires a Crestron XiO Cloud account and API subscription key, supplied through the two environment variables above (no credentials are stored in the script), and network access to api.crestron.io. Runtime is at least two minutes per device. No admin rights needed. Works in PowerShell 7.
