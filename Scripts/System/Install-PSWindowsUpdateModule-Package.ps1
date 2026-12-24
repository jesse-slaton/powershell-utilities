<#
.SYNOPSIS
    Installs the PSWindowsUpdate module from the PowerShell Gallery if it is not already installed.

.DESCRIPTION
    If Get-Module -ListAvailable finds PSWindowsUpdate, writes
    "PSWindowsUpdate Module is Already Installed." and does nothing else.

    Otherwise it installs PSWindowsUpdate for all users from the PSGallery repository
    with Install-PSResource (PSResourceGet, built into PowerShell 7.4 and later),
    trusting PSGallery for this install only, and writes which command it used. A
    host without PSResourceGet stops with an error that names the module.

    It changes no registry values, repository registrations or TLS settings.
    Supports -WhatIf and -Confirm. The exit code is 0, or 1 when any target reported an error
    or a local run failed.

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
    .\Install-PSWindowsUpdateModule-Package.ps1

    Installs PSWindowsUpdate, or reports that it is already installed.

.EXAMPLE
    .\Install-PSWindowsUpdateModule-Package.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

    Installs PSWindowsUpdate on PC01 and PC02 over WinRM.

.EXAMPLE
    .\Install-PSWindowsUpdateModule-Package.ps1 -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf

    Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7
    here and on PC01.

.NOTES
    Requires administrator rights (an all-users module install) and internet access
    to www.powershellgallery.com. PowerShell 7.x; PowerShell 7.0 to 7.3 need the
    Microsoft.PowerShell.PSResourceGet module installed first.

    Install location (-Scope AllUsers) is $env:ProgramFiles\PowerShell\Modules under
    PowerShell 7. Run the package under the host whose scripts will use PSWindowsUpdate.
    Each remote target downloads the module itself, so it needs the internet access.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Install-PSWindowsUpdateModule-Package/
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

function Get-ModuleInstaller {
    <#
    .SYNOPSIS
        Returns 'Install-PSResource' when PSResourceGet is available, and throws otherwise.

    .PARAMETER Edition
        PowerShell edition to decide for. Defaults to the running one.
    #>
    param(
        [string]$Edition = $PSVersionTable.PSEdition
    )

    # -ErrorAction SilentlyContinue: a missing command is reported by the throw below.
    if (Get-Command -Name Install-PSResource -ErrorAction SilentlyContinue) {
        'Install-PSResource'
    } else {
        throw "Install-PSResource is not available in this $Edition edition PowerShell host. Install the Microsoft.PowerShell.PSResourceGet module or upgrade to PowerShell 7.4 or later."
    }
}

function Install-PSWindowsUpdateModule {
    <#
    .SYNOPSIS
        Installs PSWindowsUpdate for all users from PSGallery unless it is already installed.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param ()

    if (Get-Module -ListAvailable -Name PSWindowsUpdate) {
        Write-Output 'PSWindowsUpdate Module is Already Installed.'
        return
    }

    $installer = Get-ModuleInstaller
    # With several remote targets, the preview and the question have to say which one they mean.
    $changeTarget = 'PSWindowsUpdate'
    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget = "PSWindowsUpdate on $([Environment]::MachineName)" }
    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($changeTarget, 'install the module for all users from the PowerShell Gallery')
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
    if (-not $approved) { return }

    # -Confirm was answered above, so the install does not ask again.
    Write-Output "Installing PSWindowsUpdate with $installer"
    Install-PSResource -Name PSWindowsUpdate -Repository PSGallery -Scope AllUsers -TrustRepository -AcceptLicense -Quiet -Confirm:$false -ErrorAction Stop
}

$exitCode = 0
try {
    if ($PSCmdlet.ParameterSetName -eq 'Local') {
        Install-PSWindowsUpdateModule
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
function Get-ModuleInstaller {${function:Get-ModuleInstaller}}
function Install-PSWindowsUpdateModule {${function:Install-PSWindowsUpdateModule}}
Install-PSWindowsUpdateModule @Arguments
"@)
        # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
        # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
        $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium' }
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
