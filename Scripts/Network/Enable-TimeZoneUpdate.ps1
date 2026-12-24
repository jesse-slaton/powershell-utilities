<#
.SYNOPSIS
    If the tzautoupdate service is not already set to Automatic, sets it to Automatic, allows location access if it is denied, and starts the service.

.DESCRIPTION
    Does nothing (and outputs nothing) when the tzautoupdate service startup type is
    already Automatic. Otherwise it:
    - reads the Value entry under
      HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location;
      if it is "Deny", outputs "Location is disabled" and sets it to "Allow",
      otherwise outputs "Location is enabled";
    - sets tzautoupdate to start automatically;
    - starts the tzautoupdate service, which may finish and stop again by itself.

    Note that "Location is disabled" describes the state before the script changed it.

    A step that fails stops the script with an error. If the location setting cannot be read
    or changed, the service is left as it was.
    Supports -WhatIf and -Confirm: the whole change is one confirmed operation.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same functions on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget) and writes its
    output with PSComputerName set to the target. A target that cannot be reached writes an
    error and the others still run.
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
    .\Enable-TimeZoneUpdate.ps1

    Enables automatic time zone updates and system location access if they are not
    already on.

.EXAMPLE
    .\Enable-TimeZoneUpdate.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

    Enables automatic time zone updates on PC01 and PC02 over WinRM.

.EXAMPLE
    .\Enable-TimeZoneUpdate.ps1 -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf

    Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7
    here and on PC01.

.NOTES
    Requires administrator rights and PowerShell 7. Allowing location access affects the whole device.
    Get-TimeZoneConfiguration.ps1 reports on these settings.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Network/Enable-TimeZoneUpdate/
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

function Enable-TimeZoneUpdate {
    <#
    .SYNOPSIS
        Allows location access if it is denied, sets tzautoupdate to Automatic and starts it, unless it is already Automatic.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param ()

    if ((Get-Service -Name tzautoupdate -ErrorAction Stop).StartType -eq 'Automatic') {
        return
    }

    # With several remote targets, the preview and the question have to say which one they mean.
    $changeTarget = 'tzautoupdate'
    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget = "tzautoupdate on $([Environment]::MachineName)" }
    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($changeTarget, 'allow location access for the computer if it is denied, start the service automatically and start it')
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
    if (-not $approved) { return }

    # -Confirm was answered above, so every command below passes -Confirm:$false. Otherwise each
    # would prompt again, and declining one would leave the change half done.

    # Location first: once the service is Automatic, the next run does nothing, so a failure here
    # has to come before that.
    $regPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location\'
    if ((Get-ItemProperty -Path $regPath -Name Value -ErrorAction Stop).Value -eq 'Deny') {
        Write-Output 'Location is disabled'
        # pattern-ok: nested-confirm the whole change is gated by the ShouldProcess at the top of Enable-TimeZoneUpdate
        Set-ItemProperty -Path $regPath -Name Value -Value 'Allow' -Confirm:$false -ErrorAction Stop
    } else {
        Write-Output 'Location is enabled'
    }
    Set-Service -Name tzautoupdate -StartupType Automatic -Confirm:$false -ErrorAction Stop
    try {
        Start-Service -Name tzautoupdate -Confirm:$false -ErrorAction Stop
    } catch {
        # The service can finish and stop by itself before Start-Service sees it running. Start-Service
        # reports that as StartServiceFailed, and Windows records exit code 0. A start that Windows
        # refused has another error ID, and the exit code is then left over from an earlier run.
        if ($_.FullyQualifiedErrorId -notlike 'StartServiceFailed,*' -or
            (Get-CimInstance -ClassName Win32_Service -Filter "Name='tzautoupdate'" -ErrorAction Stop).ExitCode -ne 0) {
            throw
        }
    }
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # In a try, so that a refusal in the function ends the run: outside a try, a throw does not
    # stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
    try { Enable-TimeZoneUpdate } catch { $PSCmdlet.ThrowTerminatingError($_) }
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
function Enable-TimeZoneUpdate {${function:Enable-TimeZoneUpdate}}
Enable-TimeZoneUpdate @Arguments
"@)
    # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
    # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
    $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium' }
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
