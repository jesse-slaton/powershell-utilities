#Requires -Version 7.0

<#
.SYNOPSIS
Reports whether the operating system of this computer, or of remote computers, is 64-bit or 32-bit.

.DESCRIPTION
Reads the Win32_Processor class (root/cimv2) with Get-CimInstance, takes the
AddressWidth of the processor whose DeviceID is CPU0, and writes one string to the
output: AMD64 when the width is 64, x86 when it is 32, and Unknown for any other
value (including when no CPU0 instance is returned). It changes nothing.

The script defines the Get-OSArchitecture function and then calls it, so running
the file produces the result directly.

With no target parameter it runs on this computer. With -ComputerName, -HostName
or -Session it runs the same function on each target through Invoke-ScriptOnTarget
(Modules/RemoteTarget) and writes one string per target, with PSComputerName set to
the target. A target that cannot be reached writes an error and the others still run.

.PARAMETER ComputerName
The computers to check over WinRM, or over SSH with -SSHTransport.

.PARAMETER Credential
The account for the WinRM connection. Defaults to the current user.

.PARAMETER Port
The port for the WinRM or SSH connection. Defaults to the transport's default port.

.PARAMETER UseSSL
Connects over WinRM with HTTPS.

.PARAMETER ConfigurationName
The WinRM session configuration (endpoint) on the target. Defaults to the WinRM
default, which is Windows PowerShell 5.1.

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
.\Get-OSArchitecture.ps1

AMD64

.EXAMPLE
.\Get-OSArchitecture.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

Checks PC01 and PC02 over WinRM. Each result has PSComputerName set to the target.

.EXAMPLE
.\Get-OSArchitecture.ps1 -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519

Checks server01 over SSH. Needs PowerShell 7 here and on server01.

.NOTES
Requires Windows and the CIM cmdlets (Windows PowerShell 3.0 or later, or
PowerShell 7 on Windows). No admin rights needed on this computer.

AddressWidth reports the width the operating system runs at, so a 32-bit Windows
on a 64-bit processor reports x86. A 64-bit ARM system would also report AMD64,
because only the address width is checked.

If the CIM query fails, the function throws a terminating error. It ends the
script, not the PowerShell session; run with powershell.exe -File, the process
exit code is 1. On a remote target the failure is written as an error for that
target and the script goes on, so its exit code can be 0; -ErrorAction Stop makes
the failure end the script.

Remote targets need Windows PowerShell 5.1 or PowerShell 7 here, with the repository's
Modules folder next to Scripts. Over WinRM, each target needs PowerShell remoting
enabled (Enable-PSRemoting); the default endpoint (Windows PowerShell 5.1) is enough.
Use an account that is an administrator on the target: membership in Remote Management
Users opens the session, but the CIM query is then refused with "Access denied". SSH needs PowerShell 7 on both ends, with the
powershell SSH subsystem configured on the target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Get-OSArchitecture/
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

# The comment-based help above describes this script, not the function below.
function Get-OSArchitecture {
    <#
    .SYNOPSIS
    Gets the Operating System architecture

    .DESCRIPTION
    Query WMI to determine OS Architecture, returning a string value of AMD64 or x86

    .EXAMPLE
    Get-OSArchitecture

    .OUTPUTS
    [string]

    .NOTES
    Created on 2019-04-11 by Jesse S.

    #>

    process {
        try {
            $processor = Get-CimInstance -Namespace Root/cimv2 -ClassName Win32_Processor -ErrorAction Stop
            $cpu0 = $processor | Where-Object { $_.DeviceID -eq 'CPU0' }
            # Strict mode refuses .AddressWidth on $null, and a $null width must still read Unknown.
            $architecture = if ($cpu0) { $cpu0.AddressWidth } else { $null }
            switch ($architecture) {
                64 {
                    'AMD64'
                }
                32 {
                    'x86'
                }
                default {
                    'Unknown'
                }
            }
        } catch {
            # Rethrow rather than [Environment]::Exit, which would end the whole
            # PowerShell process (and the caller's session) instead of this script.
            throw
        }
    }
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # In a try, so that a refusal in the function ends the run: outside a try, a throw does not
    # stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
    try { Get-OSArchitecture } catch { $PSCmdlet.ThrowTerminatingError($_) }
} else {
    # The target receives the function as text, so it needs nothing that exists only here.
    $probe = [scriptblock]::Create(@"
Set-StrictMode -Version 3.0
function Get-OSArchitecture {${function:Get-OSArchitecture}}
Get-OSArchitecture
"@)
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
