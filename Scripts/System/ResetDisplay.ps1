#Requires -Version 7.0

<#
.SYNOPSIS
    Disables and re-enables every monitor device to reset the displays.

.DESCRIPTION
    Finds all Win32_PnPEntity devices whose Service is "monitor". For each one it runs
    Disable-PnpDevice, waits 2 seconds, then runs Enable-PnpDevice (both with
    -Confirm:$false). Screens may go blank briefly while this runs. Writes
    "Monitor reset process completed." to the verbose stream when done. Supports -WhatIf
    and -Confirm.

.EXAMPLE
    .\ResetDisplay.ps1

    Resets every monitor device.

.NOTES
    Requires administrator rights (Disable-PnpDevice and Enable-PnpDevice) and the
    PnpDevice module that ships with Windows 8 / Server 2012 and later. Changes device
    state.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/ResetDisplay/
#>

[CmdletBinding(SupportsShouldProcess)]
param()

Set-StrictMode -Version 3.0

function Reset-Display {
    <#
    .SYNOPSIS
        Disables and re-enables every monitor device to reset the displays.

    .DESCRIPTION
        Disables and re-enables each Win32_PnPEntity device whose Service is "monitor",
        waiting 2 seconds between the two calls. Supports -WhatIf and -Confirm.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param()

    try {
        if (-not $PSCmdlet.ShouldProcess('the monitor devices', 'disable and re-enable every monitor device')) {
            return
        }
    } catch {
        # A non-interactive -Confirm cannot prompt; report it and change nothing.
        Write-Error -ErrorRecord $_
        return
    }

    $monitors = Get-CimInstance -Namespace root\CIMV2 -ClassName Win32_PnPEntity |
        Where-Object { $_.Service -eq 'monitor' }

    foreach ($monitor in $monitors) {
        $deviceId = $monitor.DeviceID
        Disable-PnpDevice -InstanceId $deviceId -Confirm:$false
        Start-Sleep -Seconds 2
        Enable-PnpDevice -InstanceId $deviceId -Confirm:$false
    }

    Write-Verbose 'Monitor reset process completed.'
}

Reset-Display
