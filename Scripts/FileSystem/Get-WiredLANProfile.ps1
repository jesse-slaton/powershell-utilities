<#
.SYNOPSIS
    Outputs the 802.1X settings of the first wired LAN profile and the dot3svc status.

.DESCRIPTION
    Checks the Wired AutoConfig service (dot3svc). If it is not running, the script sets
    it to start automatically and starts it (Set-Service -StartupType Automatic -Status
    Running), and throws "Check that dot3svc is running." if that fails. Supports -WhatIf
    and -Confirm for that service change; when it is skipped, the script writes nothing
    further and returns because netsh needs the service.

    It then runs 'netsh lan show profiles', parses the text output into one object per
    profile, and writes the first profile as one line:

        <ProfileOnInterface>|<Type>|<Enabled802_1x>|<Enforced802_1x>|<EAPType>|<AuthCredential802_1x>|<ServiceStatus>

    ServiceStatus is the dot3svc status read before any start attempt. If netsh returns
    no profile, the script writes one warning and outputs nothing.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same functions on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget) and writes one line per target,
    with PSComputerName set to the target. A target that cannot be
    reached writes an error and the others still run.
    An error that would stop a local run is written as an error for that target;
    -ErrorAction Stop makes it stop the run.
    -WhatIf and -Confirm apply to each target: the preview or question names the target's
    service, and a target whose change is skipped writes no line.

.PARAMETER ComputerName
    The computers to check over WinRM, or over SSH with -SSHTransport.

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
    The computers to check over SSH. Each may be written user@host.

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
    .\Get-WiredLANProfile.ps1

    <InterfaceName>|<Type>|Enabled|<Enforcement>|<EAPType>|<AuthCredential>|Running

.EXAMPLE
    .\Get-WiredLANProfile.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

    Checks PC01 and PC02 over WinRM.

.EXAMPLE
    .\Get-WiredLANProfile.ps1 -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519

    Checks server01 over SSH. Needs PowerShell 7 here and on server01.

.EXAMPLE
    .\Get-WiredLANProfile.ps1 -ComputerName PC01, PC02 -WhatIf

    Reads both targets and changes neither: where dot3svc is not running, it shows the
    service change instead of making it.

.NOTES
    Requires administrator rights when dot3svc is not running (it changes the service
    startup type and starts it). The parser reads English netsh output. PowerShell 7.0
    or later.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/FileSystem/Get-WiredLANProfile/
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

# The comment-based help above describes this script, not the function below.
function ConvertFrom-NetshProfiles {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [AllowNull()]
        [array]$Profiles
    )
    $hash = [ordered]@{}
    foreach ($line in $Profiles) {
        if ($null -eq $line) { continue }
        if ($line -notmatch "=======================================================================") {
            switch -Regex ($line) {
                '^Profile on interface\s+(?<ProfileOnInterface>.*$)' { $hash.ProfileOnInterface = $Matches.ProfileOnInterface; break }
                '^Applied:\s+(?<Applied>.*$)' { $hash.Applied = $Matches.Applied; break }
                '\s*Profile version\s*:\s+(?<ProfileVersion>.*$)' { $hash.ProfileVersion = $Matches.ProfileVersion; break }
                '\s{4,}Type\s*:\s+(?<Type>.*$)' { $hash.Type = $Matches.Type; break }
                '\s*AutoConfig Version\s*:\s+(?<AutoConfigVersion>.*$)' { $hash.AutoConfigVersion = $Matches.AutoConfigVersion; break }
                '\s*802\.1x\s*:\s+(?<Enforced802_1x>(?!Enabled).*$)' { $hash.Enforced802_1x = $Matches.Enforced802_1x; break }
                '\s*802\.1x\s*:\s+(?<Enabled802_1x>.*$)' { $hash.Enabled802_1x = $Matches.Enabled802_1x; break }
                '\s*EAP type\s*:\s+(?<EAPType>.*$)' { $hash.EAPType = $Matches.EAPType; break }
                '\s*802\.1X auth credential\s*:\s+(?<AuthCredential802_1x>.*$)' { $hash.AuthCredential802_1x = $Matches.AuthCredential802_1x; break }
                '\s*Cache user information\s*:\s+(?<CacheUserInformation>.*$)' { $hash.CacheUserInformation = $Matches.CacheUserInformation; Write-Output (New-Object psobject -Property $hash); break }
                default { break }
            }
        }
    }
}

function Get-WiredLANProfile {
    <#
    .SYNOPSIS
        Outputs the 802.1X settings of the first wired LAN profile and the dot3svc status.

    .DESCRIPTION
        Reads the dot3svc status, starts the service when it is not running, runs
        'netsh lan show profiles' and writes the first profile as one pipe-delimited line.
        Supports -WhatIf and -Confirm for the service start.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param ()

    $serviceName = 'dot3svc'
    $serviceStatus = (Get-Service -Name $serviceName).Status
    if ($serviceStatus -ne 'Running') {
        # With several remote targets, the preview and the question have to say which one they mean.
        $changeTarget = $serviceName
        if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget = "$serviceName on $([Environment]::MachineName)" }
        $approved = $false
        try {
            $approved = $PSCmdlet.ShouldProcess($changeTarget, 'set the service to start automatically and start it')
        } catch {
            # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
            throw
        }
        # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
        if (-not $approved) { return }
        try {
            Set-Service -Name $serviceName -StartupType Automatic -Status Running -ErrorAction Stop -Confirm:$false
        } catch {
            throw "Check that $serviceName is running."
        }
    }

    $dot1x = @(ConvertFrom-NetshProfiles -Profiles (& netsh lan show profiles))
    if ($dot1x.Count -eq 0) {
        Write-Warning 'No wired LAN profile was found.'
        return
    }

    $firstProfile = $dot1x[0]
    $values = foreach ($field in 'ProfileOnInterface', 'Type', 'Enabled802_1x', 'Enforced802_1x', 'EAPType', 'AuthCredential802_1x') {
        $property = $firstProfile.PSObject.Properties[$field]
        if ($property) { $property.Value } else { '' }
    }
    ($values + $serviceStatus) -join '|'
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # In a try, so that a refusal in the function ends the run: outside a try, a throw does not
    # stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
    try { Get-WiredLANProfile } catch { $PSCmdlet.ThrowTerminatingError($_) }
} else {
    if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
        # This script requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
        # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
        $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
    }
    # The target receives the functions as text, so it needs nothing that exists only here.
    $probe = [scriptblock]::Create(@"
param([hashtable]`$ShouldProcess)
Set-StrictMode -Version 3.0
function ConvertFrom-NetshProfiles {${function:ConvertFrom-NetshProfiles}}
function Get-WiredLANProfile {${function:Get-WiredLANProfile}}
Get-WiredLANProfile @ShouldProcess
"@)
    # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
    # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
    $shouldProcess = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium' }
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $shouldProcess -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
