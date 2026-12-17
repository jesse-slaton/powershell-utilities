#Requires -Version 7.0

<#
.SYNOPSIS
    Tests whether web traffic is going through the Symantec (Broadcom) WSS/ThreatPulse proxy.

.DESCRIPTION
    Requests http://test.threatpulse.com and outputs True when the response contains the
    ThreatPulse "currently protecting your browser" text, otherwise False. If the request
    fails, it first outputs the HTTP status code of the failure (when there is one), then
    False.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same function on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget) and writes the same output for
    each target, with PSComputerName set to the target. A target that cannot be
    reached writes an error and the others still run.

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
    .\Test-Threatpulse.ps1

    True

.EXAMPLE
    .\Test-Threatpulse.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

    Checks PC01 and PC02 over WinRM.

.EXAMPLE
    .\Test-Threatpulse.ps1 -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519

    Checks server01 over SSH. Needs PowerShell 7 here and on server01.

.NOTES
    Needs outbound HTTP access to test.threatpulse.com. No admin rights needed. The request
    times out after 30 seconds.

    A remote run uses the proxy settings of the account that connects. Where the proxy is set
    per user, its result can differ from what the logged-on user gets.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Development/Test-Threatpulse/
#>

[CmdletBinding(DefaultParameterSetName = 'Local')]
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

function Test-Threatpulse {
    <#
    .SYNOPSIS
        Tests whether web traffic is going through the Symantec (Broadcom) WSS/ThreatPulse proxy.

    .EXAMPLE
        Test-Threatpulse

        True
    #>
    [CmdletBinding()]
    param ()

    try {
        $threatpulseResponse = Invoke-RestMethod -Uri 'http://test.threatpulse.com' -TimeoutSec 30
    } catch {
        $exception = $_.Exception
        if ($null -ne $exception -and $exception.PSObject.Properties['Response']) {
            $response = $exception.Response
            if ($null -ne $response -and $response.PSObject.Properties['StatusCode']) {
                $statusCode = $response.StatusCode
                if ($null -ne $statusCode) {
                    Write-Output ([int]$statusCode)
                }
            }
        }
        $false
        return
    }
    $threatpulseResponse -match 'Threatpulse is currently protecting your browser from'
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    Test-Threatpulse
} else {
    if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
        # This script requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
        # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
        $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
    }
    # The target receives the function as text, so it needs nothing that exists only here.
    $probe = [scriptblock]::Create(@"
Set-StrictMode -Version 3.0
function Test-Threatpulse {${function:Test-Threatpulse}}
Test-Threatpulse
"@)
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
