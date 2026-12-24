#Requires -Version 7.0

<#
.SYNOPSIS
    Runs the Tableau Desktop uninstaller passed as the first argument, silently, on this
    computer or on remote computers.

.DESCRIPTION
    URL-decodes the first positional argument (the uninstaller path, optionally followed
    by ' /modify'), removes ' /modify' from it, and starts that file with the arguments
    '/uninstall /quiet' in a hidden window, waiting for it to finish. The path names the
    uninstaller on the machine it runs on.

    Exit codes 0, 1605 and 3010 mean the uninstall succeeded; the script writes a success
    line. Any other exit code, or a start that failed before a process ran, writes an
    error. The script exits 0, or 1 when the local run or any target reported an error.

    Supports -WhatIf and -Confirm: the whole uninstall is one confirmed operation.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same function on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget). A target that cannot be reached writes an error and the
    others still run.
    An error that would stop a local run is written as an error for that target;
    -ErrorAction Stop makes it stop the run.
    -WhatIf and -Confirm apply to each target: the preview or question names the target.

.PARAMETER UninstallString
    The uninstaller path on this computer, or on the target, optionally followed by
    ' /modify'. Passed positionally, as in
    .\Remove-TableauDesktop.ps1 '<UninstallString>'.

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
    .\Remove-TableauDesktop.ps1 '<UninstallString>'

    Runs the given uninstaller with '/uninstall /quiet' after removing a trailing
    ' /modify'.

.EXAMPLE
    .\Remove-TableauDesktop.ps1 -UninstallString '<UninstallString>' -WhatIf

    Shows which uninstaller would run without starting it.

.EXAMPLE
    .\Remove-TableauDesktop.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential) -UninstallString '<UninstallString>'

    Runs the uninstaller on PC01 and PC02 over WinRM; the path names the uninstaller on
    each target.

.EXAMPLE
    .\Remove-TableauDesktop.ps1 -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -UninstallString '<UninstallString>' -WhatIf

    Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7
    here and on PC01.

.NOTES
    Requires administrator rights. The argument must be only the uninstaller path,
    optionally followed by ' /modify'; any quotes or other arguments in it become part of
    the path passed to Start-Process.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Application/Remove-TableauDesktop/
#>

[CmdletBinding(DefaultParameterSetName = 'Local', SupportsShouldProcess)]
param(
    [Parameter(Position = 0, Mandatory)]
    [string]$UninstallString,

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

function Remove-TableauDesktop {
    <#
    .SYNOPSIS
        Runs the Tableau Desktop uninstaller, silently.

    .DESCRIPTION
        URL-decodes the uninstaller path (optionally followed by ' /modify'), removes
        ' /modify', and starts it with '/uninstall /quiet' in a hidden window, waiting
        for it to finish. A failed start or a non-success exit code is reported as an
        error; the script reads the error to set its exit code.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Position = 0, Mandatory)]
        [string]$UninstallString
    )

    # With several remote targets, the preview and the question have to say which one they mean.
    $changeTarget = $UninstallString
    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget = "$UninstallString on $([Environment]::MachineName)" }
    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($changeTarget, 'run the Tableau Desktop uninstaller silently')
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end the function.
    if (-not $approved) { return }

    $uninstallerPath = [System.Uri]::UnescapeDataString($UninstallString).Replace(' /modify', '')
    $arguments = '/uninstall /quiet'

    # The errors below use -ErrorAction Continue so that a caller with $ErrorActionPreference = 'Stop'
    # still reaches the failure exit code.
    $uninstaller = $null
    $startError = ''
    try {
        $uninstaller = Start-Process -FilePath $uninstallerPath -ArgumentList $arguments -WindowStyle Hidden -Wait -ErrorAction Stop -PassThru -Confirm:$false
    } catch {
        $startError = " $($_.Exception.Message)"
    }

    if ($null -eq $uninstaller) {
        Write-Error -Message "The Tableau Desktop uninstaller could not be started.$startError" -ErrorAction Continue
        return
    }

    if ($uninstaller.ExitCode -in 0, 1605, 3010) {
        Write-Output 'Removed Tableau Desktop'
    } else {
        Write-Error -Message "The Tableau Desktop uninstaller failed with exit code $($uninstaller.ExitCode)." -ErrorAction Continue
    }
}

$exitCode = 0
try {
    if ($PSCmdlet.ParameterSetName -eq 'Local') {
        # A failed uninstall is reported as an error, so the error count decides the exit code.
        Remove-TableauDesktop -UninstallString $UninstallString -ErrorVariable localErrors
        if ($localErrors.Count -gt 0) { $exitCode = 1 }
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
function Remove-TableauDesktop {${function:Remove-TableauDesktop}}
Remove-TableauDesktop @Arguments
"@)
        # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
        # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
        $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium'; UninstallString = $UninstallString }
        Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
        # A module does not see this script's error preference, so it is passed on: an
        # unreachable target then stops the run only when the caller asked for that. Ignore would
        # leave the error variable empty and the exit code 0, so SilentlyContinue replaces it.
        $errorPreference = "$ErrorActionPreference"
        if ($errorPreference -eq 'Ignore') { $errorPreference = 'SilentlyContinue' }
        Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $errorPreference -ErrorVariable targetErrors
        if ($targetErrors.Count -gt 0) { $exitCode = 1 }
    }
} catch {
    # An error that ends the script skips the exit below. A caller that used & would then read the
    # $LASTEXITCODE of an earlier command, and with -ErrorAction SilentlyContinue the script goes on.
    $exitCode = 1
    $global:LASTEXITCODE = $exitCode
    throw
}
exit $exitCode
