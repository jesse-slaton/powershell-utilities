#Requires -Version 7.0

<#
.SYNOPSIS
    Reads account, device, group and device status data from the Crestron XiO Cloud API.

.DESCRIPTION
    Reads the account ID and API key from the CRESTRON_XIO_ACCOUNT_ID and
    CRESTRON_XIO_API_KEY environment variables and sends the key in the
    XiO-subscription-key header. Calls the XiO Cloud API at https://api.crestron.io/api/V1
    to fetch the account, its devices and its groups, then fetches the status of each
    device (by device-cid), waiting 120 seconds after each status call. Each request
    fails after 60 seconds without a response.

    A normal run writes one object to the pipeline, after the last status call, with the
    properties Account, Devices, Groups and DeviceStatus.

    A dot-sourced run writes nothing. It sets $account, $devices, $groups and
    $deviceStatus in your session instead, and leaves strict mode 3.0 on there.

    The script stops before the first request when either environment variable is missing
    or blank. When the account, devices or groups request fails, it writes that error and
    no object. In both cases a dot-sourced run leaves the four variables empty. When one
    device status request fails, it writes that error and goes on to the next device,
    unless $ErrorActionPreference is Stop.

    Changes nothing on the remote side (GET requests only).

.EXAMPLE
    $env:CRESTRON_XIO_ACCOUNT_ID = '<AccountId>'
    $env:CRESTRON_XIO_API_KEY = '<ApiKey>'
    $data = .\Get-CrestronAPIData.ps1
    $data.DeviceStatus

    Runs the script, keeps the object it writes and shows the device status records.

.EXAMPLE
    . .\Get-CrestronAPIData.ps1
    $deviceStatus

    With the two environment variables set, dot-sources the script and shows the device
    status records from the variable it sets.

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

Set-StrictMode -Version 3.0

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
    # Without these three there is no result, so a failure here ends the function.
    try {
        $account = Invoke-RestMethod "$rootUrl/account/accountid/$AccountId/account" -Headers $headers -TimeoutSec $TimeoutSeconds
        $devices = Invoke-RestMethod "$rootUrl/device/accountid/$AccountId/devices" -Headers $headers -TimeoutSec $TimeoutSeconds
        $groups = Invoke-RestMethod "$rootUrl/group/accountid/$AccountId/groups" -Headers $headers -TimeoutSec $TimeoutSeconds
    } catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }
    # Read the property through PSObject so strict mode does not fail when the account has no devices.
    $deviceCids = @(foreach ($device in @($devices)) {
            if ($null -eq $device) { continue }
            $deviceCidProperty = $device.PSObject.Properties['device-cid']
            if ($null -ne $deviceCidProperty -and $null -ne $deviceCidProperty.Value) { $deviceCidProperty.Value }
        })
    $deviceStatus = foreach ($deviceCid in $deviceCids) {
        # Caught here, because a try block in the caller would otherwise end the loop.
        try {
            Invoke-RestMethod "$rootUrl/device/accountid/$AccountId/devicecid/$deviceCid/status" -Headers $headers -TimeoutSec $TimeoutSeconds
        } catch {
            $PSCmdlet.WriteError($_)
        }
        Start-Sleep -Seconds $StatusDelaySeconds
    }
    [pscustomobject]@{
        Account      = $account
        Devices      = $devices
        Groups       = $groups
        DeviceStatus = $deviceStatus
    }
}

# Emptied first, so a failed dot-sourced run does not leave the data of an earlier one.
$crestronData = $account = $devices = $groups = $deviceStatus = $null

$missingNames = @('CRESTRON_XIO_ACCOUNT_ID', 'CRESTRON_XIO_API_KEY' |
        Where-Object { [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($_)) })
if ($missingNames.Count -gt 0) {
    $message = "Set the environment variable $($missingNames -join ', ') before running this script."
    $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
            [System.InvalidOperationException]::new($message), 'CrestronCredentialMissing',
            [System.Management.Automation.ErrorCategory]::InvalidOperation, $null))
}

$crestronData = Get-CrestronXioData -AccountId $env:CRESTRON_XIO_ACCOUNT_ID -ApiKey $env:CRESTRON_XIO_API_KEY
if ($null -eq $crestronData) { return }

if ($MyInvocation.InvocationName -eq '.') {
    $account = $crestronData.Account
    $devices = $crestronData.Devices
    $groups = $crestronData.Groups
    $deviceStatus = $crestronData.DeviceStatus
} else {
    $crestronData
}
