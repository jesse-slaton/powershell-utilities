<#
.SYNOPSIS
    Points the Windows Time service at time.windows.com, sets a 15-minute poll interval, and sets the service to start automatically.

.DESCRIPTION
    Writes these registry values:
    - HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\Parameters NtpServer =
      "time.windows.com,0x9" (String)
    - HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpClient
      SpecialPollInterval = 900 (DWORD, seconds)
    Then sets the w32time service startup type to Automatic.

    It does not change the Parameters Type value, and it does not start, restart or
    resync the service, so the new settings take effect only after the service next
    reads its configuration (for example after a restart). Produces no output.

    A failed write stops the script with an error, so the steps after it are not done.
    Supports -WhatIf and -Confirm: the whole change is one confirmed operation.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same functions on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget). A target that cannot be reached writes an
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
    .\Enable-NtpClient.ps1

    Applies the time server, poll interval and startup type.

.EXAMPLE
    .\Enable-NtpClient.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

    Applies the settings on PC01 and PC02 over WinRM.

.EXAMPLE
    .\Enable-NtpClient.ps1 -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf

    Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7
    here and on PC01.

.NOTES
    Requires administrator rights and PowerShell 7.
    Get-TimeZoneConfiguration.ps1 reports on these settings, as does
    GetWindowsTimeSettings-Package.ps1, now in jesse-slaton/tanium-powershell.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Network/Enable-NtpClient/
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

function Enable-NtpClient {
    <#
    .SYNOPSIS
        Writes the NTP server and poll interval registry values and sets the w32time service to start automatically.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param ()

    # With several remote targets, the preview and the question have to say which one they mean.
    $changeTarget = 'w32time'
    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget = "w32time on $([Environment]::MachineName)" }
    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($changeTarget, 'use time.windows.com, poll every 15 minutes and start the service automatically')
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
    if (-not $approved) { return }

    # -Confirm was answered above, so every command below passes -Confirm:$false. Otherwise each
    # would prompt again, and declining one would leave the change half done.

    # Set the time server to time.windows.com
    # pattern-ok: nested-confirm the whole change is gated by the ShouldProcess at the top of Enable-NtpClient
    Set-ItemProperty -Path HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\Parameters -Name NtpServer -Value 'time.windows.com,0x9' -Type String -Confirm:$false -ErrorAction Stop

    # Configure the time service to start automatically and sync every 15 minutes
    # pattern-ok: nested-confirm the whole change is gated by the ShouldProcess at the top of Enable-NtpClient
    Set-ItemProperty -Path HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpClient -Name SpecialPollInterval -Value 900 -Type DWORD -Confirm:$false -ErrorAction Stop
    Set-Service -Name w32time -StartupType Automatic -Confirm:$false -ErrorAction Stop
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # In a try, so that a refusal in the function ends the run: outside a try, a throw does not
    # stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
    try { Enable-NtpClient } catch { $PSCmdlet.ThrowTerminatingError($_) }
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
function Enable-NtpClient {${function:Enable-NtpClient}}
Enable-NtpClient @Arguments
"@)
    # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
    # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
    $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium' }
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
