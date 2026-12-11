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
[CmdletBinding(SupportsShouldProcess)]
param ()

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
            if ($PSCmdlet.ShouldProcess("$($nic.Description)", 'Disable NetBIOS over TCP/IP')) {
                Invoke-CimMethod -InputObject $nic -MethodName SetTcpipNetbios -Arguments @{ TcpipNetbiosOptions = [uint32]2 }
            }
        } catch {
            Write-Error -ErrorRecord $_
        }
    }
}

Disable-NetBiosOverTcpIp
