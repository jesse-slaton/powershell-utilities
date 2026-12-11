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
        Asks whether one adapter may be changed, honoring -WhatIf and -Confirm.

    .DESCRIPTION
        A nested function so tests can replace the confirmation and exercise the
        non-interactive -Confirm failure without prompting.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param ($Adapter)

    # pattern-ok: shouldprocess-try the caller wraps this call in try/catch and reports a prompt failure per adapter
    $PSCmdlet.ShouldProcess("$($Adapter.Description)", 'Disable NetBIOS over TCP/IP')
}

function Disable-NetBiosOverTcpIp {
    <#
    .SYNOPSIS
        Calls SetTcpipNetbios(2) on every IP-enabled network adapter and outputs each CIM method result.
        Supports -WhatIf and -Confirm.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param ()

    $nics = Get-CimInstance -Query 'SELECT * from Win32_NetworkAdapterConfiguration WHERE IPEnabled = TRUE'
    foreach ($nic in $nics) {
        # A non-interactive -Confirm makes ShouldProcess throw; report it and go on to the next adapter.
        try {
            if (Request-NetBiosConfirmation -Adapter $nic) {
                Invoke-NetBiosDisable -Adapter $nic
            }
        } catch {
            Write-Error -ErrorRecord $_
        }
    }
}

Disable-NetBiosOverTcpIp
