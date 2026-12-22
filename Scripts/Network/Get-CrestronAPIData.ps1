#Requires -Version 7.0

<#
.SYNOPSIS
    Reads account, device, group and device status data from the Crestron XiO Cloud API into variables.

.DESCRIPTION
    Reads the account ID and API key from the CRESTRON_XIO_ACCOUNT_ID and
    CRESTRON_XIO_API_KEY environment variables and sends the key in the
    XiO-subscription-key header. Calls the XiO Cloud API at https://api.crestron.io/api/V1
    to fetch the account, its devices and its groups into $Account, $Devices and
    $Groups, then fetches the status of each device (by device-cid) into
    $DeviceStatus, waiting 120 seconds after each status call. Each request fails after
    60 seconds without a response.

    The script writes nothing to the pipeline. To use the data, dot-source it so the
    variables stay in your session. Changes nothing on the remote side (GET requests
    only).

.EXAMPLE
    $env:CRESTRON_XIO_ACCOUNT_ID = '<AccountId>'
    $env:CRESTRON_XIO_API_KEY = '<ApiKey>'
    . .\Get-CrestronAPIData.ps1
    $DeviceStatus

    Dot-sources the script and shows the collected device status records.

.NOTES
    Requires a Crestron XiO Cloud account and API subscription key, supplied through
    the two environment variables above (no credentials are stored in the script), and
    network access to api.crestron.io. Runtime is at least two minutes per device. No
    admin rights needed. Works in PowerShell 7.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Network/Get-CrestronAPIData/
#>
[CmdletBinding()]
param ()

function Get-CrestronXioData {
    <#
    .SYNOPSIS
        Fetches the account, devices, groups and per-device status from the Crestron XiO Cloud API and returns them as one object.

    .PARAMETER AccountId
        Crestron XiO account ID.

    .PARAMETER ApiKey
        Crestron XiO API subscription key, sent in the XiO-subscription-key header.

    .PARAMETER StatusDelaySeconds
        Seconds to wait after each device status call. Defaults to 120.

    .PARAMETER TimeoutSeconds
        Seconds to wait for each API response before it fails. Defaults to 60.
    #>
    [CmdletBinding()]
    param (
        [string]$AccountId,

        [string]$ApiKey,

        [int]$StatusDelaySeconds = 120,

        [int]$TimeoutSeconds = 60
    )

    Set-StrictMode -Version 3.0
    $rootUrl = 'https://api.crestron.io/api/V1'
    $headers = New-Object 'System.Collections.Generic.Dictionary[[String],[String]]'
    $headers.Add('XiO-subscription-key', "$ApiKey")
    $account = Invoke-RestMethod "$rootUrl/account/accountid/$AccountId/account" -Headers $headers -TimeoutSec $TimeoutSeconds
    $devices = Invoke-RestMethod "$rootUrl/device/accountid/$AccountId/devices" -Headers $headers -TimeoutSec $TimeoutSeconds
    $groups = Invoke-RestMethod "$rootUrl/group/accountid/$AccountId/groups" -Headers $headers -TimeoutSec $TimeoutSeconds
    # Read the property through PSObject so strict mode does not fail when the account has no devices.
    $deviceCids = @(foreach ($device in @($devices)) {
            if ($null -eq $device) { continue }
            $deviceCidProperty = $device.PSObject.Properties['device-cid']
            if ($null -ne $deviceCidProperty -and $null -ne $deviceCidProperty.Value) { $deviceCidProperty.Value }
        })
    $deviceStatus = foreach ($deviceCid in $deviceCids) {
        Invoke-RestMethod "$rootUrl/device/accountid/$AccountId/devicecid/$deviceCid/status" -Headers $headers -TimeoutSec $TimeoutSeconds
        Start-Sleep -Seconds $StatusDelaySeconds
    }
    [pscustomobject]@{
        Account      = $account
        Devices      = $devices
        Groups       = $groups
        DeviceStatus = $deviceStatus
    }
}

$crestronData = Get-CrestronXioData -AccountId $env:CRESTRON_XIO_ACCOUNT_ID -ApiKey $env:CRESTRON_XIO_API_KEY
$Account = $crestronData.Account
$Devices = $crestronData.Devices
$Groups = $crestronData.Groups
$DeviceStatus = $crestronData.DeviceStatus
