<#
.SYNOPSIS
    Disables NetBIOS over TCP/IP on every IP-enabled network adapter of the local computer.

.DESCRIPTION
    Queries Win32_NetworkAdapterConfiguration for adapters with IPEnabled = TRUE and
    calls SetTcpipNetbios(2) on each one, which sets the adapter's NetBIOS setting to
    Disabled. Outputs the CIM method result object for each adapter; check its
    ReturnValue property for the outcome (0 means success).

.EXAMPLE
    .\DisableNetBIOS.ps1

    Disables NetBIOS over TCP/IP on all IP-enabled adapters.

.NOTES
    Requires administrator rights. Uses the CIM cmdlets, so it runs on PowerShell 7.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Network/DisableNetBIOS/
#>

#Requires -Version 7.0
[CmdletBinding(SupportsShouldProcess)]
param ()

Set-StrictMode -Version 3.0

function Invoke-NetBiosDisable {
    <#
    .SYNOPSIS
        Calls SetTcpipNetbios(2) on one adapter and outputs the CIM method result.

    .DESCRIPTION
        The CIM call lives in its own function so tests can replace it: on Windows the real
        Invoke-CimMethod requires a CimInstance, which cannot be mocked with a plain object,
        while this wrapper takes the adapter untyped.
    #>
    [CmdletBinding()]
    param ($Adapter)

    Invoke-CimMethod -InputObject $Adapter -MethodName SetTcpipNetbios -Arguments @{ TcpipNetbiosOptions = [uint32]2 }
}

function Request-NetBiosConfirmation {
    <#
    .SYNOPSIS
        Asks whether one adapter may be changed, through the caller's confirmation context.

    .DESCRIPTION
        Takes the confirmation scriptblock (ConfirmAction, named so it does not shadow the -Confirm common parameter) so every adapter shares the calling cmdlet's
        instance: a 'Yes to All' answer then covers the remaining adapters instead of prompting
        again. The check itself is a nested function so tests can replace it and exercise the
        non-interactive -Confirm failure without prompting.
    #>
    param ($Adapter, [scriptblock]$ConfirmAction)

    # relative-import-ok: $ConfirmAction is a scriptblock value, not a path
    & $ConfirmAction $Adapter
}

function Disable-NetBiosOverTcpIp {
    <#
    .SYNOPSIS
        Calls SetTcpipNetbios(2) on every IP-enabled network adapter and outputs each CIM method result.
        Supports -WhatIf and -Confirm.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param ()

    # One scriptblock, so every adapter uses this cmdlet's ShouldProcess instance and a
    # 'Yes to All' answer is remembered.
    # pattern-ok: shouldprocess-try the caller wraps every call in try/catch and reports a prompt failure per adapter
    $confirm = { param($adapter) $PSCmdlet.ShouldProcess("$($adapter.Description)", 'Disable NetBIOS over TCP/IP') }

    $nics = Get-CimInstance -Query 'SELECT * from Win32_NetworkAdapterConfiguration WHERE IPEnabled = TRUE'
    foreach ($nic in $nics) {
        # A non-interactive -Confirm makes ShouldProcess throw; report it and go on to the next adapter.
        try {
            if (Request-NetBiosConfirmation -Adapter $nic -ConfirmAction $confirm) {
                Invoke-NetBiosDisable -Adapter $nic
            }
        } catch {
            Write-Error -ErrorRecord $_ -ErrorAction Continue
        }
    }
}

Disable-NetBiosOverTcpIp
