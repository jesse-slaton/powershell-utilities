#Requires -Version 7.0

<#
.SYNOPSIS
    Disables and re-enables every monitor device to reset the displays.

.DESCRIPTION
    Finds all Win32_PnPEntity devices whose Service is "monitor". For each one it runs
    Disable-PnpDevice, waits 2 seconds, then runs Enable-PnpDevice (both with
    -Confirm:$false). The enable runs in a finally block, so a run that fails or is
    interrupted between the two commands still tries to enable the monitor instead of
    leaving it dark. A failing monitor writes an error and does not stop the others,
    also with -ErrorAction Stop. For a target, that error then stops the run here, after the
    target has handled every monitor.
    Screens may go blank briefly while this runs. Writes
    "Monitor reset process completed." to the verbose stream when done. Supports -WhatIf
    and -Confirm: the whole change is one confirmed operation.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same function on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget). A target that cannot be reached writes an error and the
    others still run.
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
    .\Reset-Display.ps1

    Resets every monitor device.

.EXAMPLE
    .\Reset-Display.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

    Resets the monitor devices on PC01 and PC02 over WinRM.

.EXAMPLE
    .\Reset-Display.ps1 -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf

    Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7
    here and on PC01.

.NOTES
    Requires administrator rights (Disable-PnpDevice and Enable-PnpDevice) and the
    PnpDevice module that ships with Windows 8 / Server 2012 and later. Changes device
    state.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Reset-Display/
#>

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

function Reset-Display {
    <#
    .SYNOPSIS
        Disables and re-enables every monitor device to reset the displays.

    .DESCRIPTION
        Disables and re-enables each Win32_PnPEntity device whose Service is "monitor",
        waiting 2 seconds between the two calls. Each monitor is enabled in a finally
        block, so a failed or interrupted run still tries to enable it, and a failing
        monitor writes an error but does not stop the others. Supports -WhatIf and
        -Confirm.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param ()

    # With several remote targets, the preview and the question have to say which one they mean.
    $changeTarget = 'the monitor devices'
    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget = "the monitor devices on $([Environment]::MachineName)" }
    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($changeTarget, 'disable and re-enable every monitor device')
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end the function.
    if (-not $approved) { return }

    # -Confirm was answered above, so every command below passes -Confirm:$false. Otherwise each
    # would prompt again, and declining one would leave a monitor disabled.

    $monitors = Get-CimInstance -Namespace root\CIMV2 -ClassName Win32_PnPEntity |
        Where-Object { $_.Service -eq 'monitor' }

    foreach ($monitor in $monitors) {
        $deviceId = $monitor.DeviceID
        try {
            try {
                Disable-PnpDevice -InstanceId $deviceId -Confirm:$false -ErrorAction Stop
                Start-Sleep -Seconds 2
            } catch {
                # Reported here, because an error from the enable below would replace it.
                Write-Error -ErrorRecord $_ -ErrorAction Continue
            } finally {
                # A monitor left disabled on an unattended display stays off, so the enable runs
                # even when the disable failed or the run was interrupted.
                Enable-PnpDevice -InstanceId $deviceId -Confirm:$false -ErrorAction Stop
            }
        } catch {
            # One failing monitor must not stop the others; its error still reaches the caller.
            Write-Error -ErrorRecord $_ -ErrorAction Continue
        }
    }

    Write-Verbose 'Monitor reset process completed.'
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # In a try, so that a refusal in the function ends the run: outside a try, a throw does not
    # stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
    try { Reset-Display } catch { $PSCmdlet.ThrowTerminatingError($_) }
} else {
    if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
        # This script requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
        # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
        $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
    }
    # The target receives the function as text, so it needs nothing that exists only here.
    $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments)
Set-StrictMode -Version 3.0
function Reset-Display {${function:Reset-Display}}
Reset-Display @Arguments
"@)
    # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
    # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
    $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium' }
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
