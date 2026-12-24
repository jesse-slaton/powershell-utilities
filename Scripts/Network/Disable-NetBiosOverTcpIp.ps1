<#
.SYNOPSIS
    Disables NetBIOS over TCP/IP on every IP-enabled network adapter of this computer or of remote computers.

.DESCRIPTION
    Queries Win32_NetworkAdapterConfiguration for adapters with IPEnabled = TRUE and
    calls SetTcpipNetbios(2) on each one, which sets the adapter's NetBIOS setting to
    Disabled. Outputs the CIM method result object for each adapter; check its
    ReturnValue property for the outcome (0 means success).

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same functions on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget) and writes the results with PSComputerName set to the target. A
    target that cannot be reached writes an error and the others still run.
    An error that would stop a local run is written as an error for that target;
    -ErrorAction Stop makes it stop the run.
    -WhatIf and -Confirm apply to each target: the preview or question names the target.

.PARAMETER ComputerName
    The computers to change over WinRM, or over SSH with -SSHTransport.

.PARAMETER Credential
    The account for the WinRM connection. Defaults to the current user.

.PARAMETER Port
    The port for the WinRM or SSH connection. Defaults to the transport's default port.

.PARAMETER UseSSL
    Connects over WinRM with HTTPS.

.PARAMETER ConfigurationName
    The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7,
    the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7, because
    this script needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

.PARAMETER HostName
    The computers to change over SSH. Each may be written user@host.

.PARAMETER SSHTransport
    With -ComputerName, connects over SSH instead of WinRM.

.PARAMETER UserName
    The account for the SSH connection. Defaults to the current user.

.PARAMETER KeyFilePath
    The private key file for the SSH connection.

.PARAMETER Subsystem
    The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

.PARAMETER Session
    Sessions you opened with New-PSSession. They are used as they are and left open.

.PARAMETER ThrottleLimit
    The most targets to connect to and run on at once. Defaults to 32.

.EXAMPLE
    .\Disable-NetBiosOverTcpIp.ps1

    Disables NetBIOS over TCP/IP on all IP-enabled adapters.

.EXAMPLE
    .\Disable-NetBiosOverTcpIp.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

    Disables NetBIOS over TCP/IP on PC01 and PC02 over WinRM.

.EXAMPLE
    .\Disable-NetBiosOverTcpIp.ps1 -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf

    Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7
    here and on PC01.

.NOTES
    Requires administrator rights. Uses the CIM cmdlets, so it runs on PowerShell 7.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Network/Disable-NetBiosOverTcpIp/
#>

#Requires -Version 7.0
[CmdletBinding(DefaultParameterSetName = 'Local', SupportsShouldProcess)]
param (
    [Parameter(Mandatory, ParameterSetName = 'ComputerName')]
    [Parameter(Mandatory, ParameterSetName = 'SSHComputerName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$ComputerName,

    [Parameter(ParameterSetName = 'ComputerName')]
    [pscredential]$Credential,

    [Parameter(ParameterSetName = 'ComputerName')]
    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateRange(1, 65535)]
    [int]$Port,

    [Parameter(ParameterSetName = 'ComputerName')]
    [switch]$UseSSL,

    [Parameter(ParameterSetName = 'ComputerName')]
    [ValidateNotNullOrEmpty()]
    [string]$ConfigurationName,

    [Parameter(Mandatory, ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$HostName,

    [Parameter(Mandatory, ParameterSetName = 'SSHComputerName')]
    [switch]$SSHTransport,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$UserName,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$KeyFilePath,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$Subsystem,

    [Parameter(Mandatory, ParameterSetName = 'Session')]
    [ValidateNotNullOrEmpty()]
    [System.Management.Automation.Runspaces.PSSession[]]$Session,

    [Parameter(ParameterSetName = 'ComputerName')]
    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [Parameter(ParameterSetName = 'Session')]
    [ValidateRange(1, 2147483647)]
    [int]$ThrottleLimit
)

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

    # -Confirm was answered for this adapter in Disable-NetBiosOverTcpIp, so it is not asked again.
    Invoke-CimMethod -InputObject $Adapter -MethodName SetTcpipNetbios -Arguments @{ TcpipNetbiosOptions = [uint32]2 } -Confirm:$false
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

    # With several remote targets, the preview and the question have to say which one they mean.
    $computer = ''
    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $computer = " on $([Environment]::MachineName)" }

    # One scriptblock, so every adapter uses this cmdlet's ShouldProcess instance and a
    # 'Yes to All' answer is remembered.
    # pattern-ok: shouldprocess-try the caller wraps every call in try/catch and reports a prompt failure per adapter
    $confirm = { param($adapter) $PSCmdlet.ShouldProcess("$($adapter.Description)$computer", 'Disable NetBIOS over TCP/IP') }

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

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    Disable-NetBiosOverTcpIp
} else {
    if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
        # This script requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
        # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
        $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
    }
    # The target receives the functions as text, so it needs nothing that exists only here.
    $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments)
Set-StrictMode -Version 3.0
function Invoke-NetBiosDisable {${function:Invoke-NetBiosDisable}}
function Request-NetBiosConfirmation {${function:Request-NetBiosConfirmation}}
function Disable-NetBiosOverTcpIp {${function:Disable-NetBiosOverTcpIp}}
Disable-NetBiosOverTcpIp @Arguments
"@)
    # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
    # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
    $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium' }
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
