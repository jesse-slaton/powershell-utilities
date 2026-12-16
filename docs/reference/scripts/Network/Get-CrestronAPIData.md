# Get-CrestronAPIData

<!-- Generated from the comment-based help in Scripts/Network/Get-CrestronAPIData.ps1. Edit the help there, not this page. -->

Reads account, device, group and device status data from the Crestron XiO Cloud API into variables.

Script: [`Scripts/Network/Get-CrestronAPIData.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/Get-CrestronAPIData.ps1)

## Description

Reads the account ID and API key from the CRESTRON\_XIO\_ACCOUNT\_ID and CRESTRON\_XIO\_API\_KEY environment variables and sends the key in the XiO-subscription-key header. Calls the XiO Cloud API at <https://api.crestron.io/api/V1> to fetch the account, its devices and its groups into \$Account, \$Devices and \$Groups, then fetches the status of each device (by device-cid) into \$DeviceStatus, waiting 120 seconds after each status call. Each request fails after 60 seconds without a response.

The script writes nothing to the pipeline. To use the data, dot-source it so the variables stay in your session. Changes nothing on the remote side (GET requests only).

## Syntax

```powershell
Get-CrestronAPIData.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
$env:CRESTRON_XIO_ACCOUNT_ID = '<AccountId>'
$env:CRESTRON_XIO_API_KEY = '<ApiKey>'
. .\Get-CrestronAPIData.ps1
$DeviceStatus
```

Dot-sources the script and shows the collected device status records.

## Notes

Requires a Crestron XiO Cloud account and API subscription key, supplied through the two environment variables above (no credentials are stored in the script), and network access to api.crestron.io. Runtime is at least two minutes per device. No admin rights needed. Works in PowerShell 7.
