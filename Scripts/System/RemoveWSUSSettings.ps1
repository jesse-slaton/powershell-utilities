#Requires -Version 7.0

<#
.SYNOPSIS
    Removes the Windows Update (WSUS) policy settings and restarts the Windows Update service.

.DESCRIPTION
    The script defines the Remove-WSUSSettings function and then calls it, so running the
    file applies the change directly.

    Remove-WSUSSettings stops the wuauserv service (it stops if this fails), removes the
    WUServer and WUStatusServer values, then deletes the whole
    HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate key recursively. That also
    removes every other Windows Update policy under it, including the AU subkey. It then
    sets wuauserv to Automatic startup and starts it. Produces no output on success.

    Supports -WhatIf and -Confirm: the whole change is one confirmed operation.

    If the settings come from Group Policy, the next policy refresh writes them back.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same functions on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget). A target that cannot be reached writes an error and the others
    still run.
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
    .\RemoveWSUSSettings.ps1

    Points the computer back at Windows Update instead of the configured WSUS server.

.EXAMPLE
    .\RemoveWSUSSettings.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

    Removes the WSUS settings on PC01 and PC02 over WinRM.

.EXAMPLE
    .\RemoveWSUSSettings.ps1 -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf

    Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7
    here and on PC01.

.NOTES
    Requires administrator rights. Changes system configuration.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/RemoveWSUSSettings/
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

function Remove-WSUSSettings {
    <#
    .SYNOPSIS
        Removes the Windows Update (WSUS) policy settings and restarts the Windows Update service.

    .DESCRIPTION
        Does the steps listed in the help of the script, in that order.
        Supports -WhatIf and -Confirm: the whole change is one confirmed operation.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param ()

    # With several remote targets, the preview and the question have to say which one they mean.
    $changeTarget = 'wuauserv'
    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget = "wuauserv on $([Environment]::MachineName)" }
    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($changeTarget, 'stop the Windows Update service, remove the WSUS policy settings and start it again')
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
    if (-not $approved) { return }

    # -Confirm was answered above, so every command below passes -Confirm:$false. Otherwise each
    # would prompt again, and declining one would leave the change half done.

    # Stop the Windows Update service
    Stop-Service -Name wuauserv -Confirm:$false -ErrorAction Stop

    # Delete the registry keys. Each value and the key are absent when the WSUS policy was
    # never set, which is not an error.
    $policyKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    Remove-ItemProperty -Path $policyKey -Name 'WUServer' -Confirm:$false -ErrorAction SilentlyContinue # absent when the policy was never set
    Remove-ItemProperty -Path $policyKey -Name 'WUStatusServer' -Confirm:$false -ErrorAction SilentlyContinue # absent when the policy was never set
    # pattern-ok: nested-confirm the whole change is gated by the ShouldProcess at the top of Remove-WSUSSettings
    Remove-Item -LiteralPath $policyKey -Recurse -Confirm:$false -ErrorAction SilentlyContinue # absent when the policy was never set

    # Reset the Windows Update service
    Set-Service -Name wuauserv -StartupType Automatic -Confirm:$false -ErrorAction SilentlyContinue # best effort: the start below reports a service that cannot run
    Start-Service -Name wuauserv -Confirm:$false -ErrorAction Stop
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # In a try, so that a refusal in the function ends the run: outside a try, a throw does not
    # stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
    try { Remove-WSUSSettings } catch { $PSCmdlet.ThrowTerminatingError($_) }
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
function Remove-WSUSSettings {${function:Remove-WSUSSettings}}
Remove-WSUSSettings @Arguments
"@)
    # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
    # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
    $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium' }
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
