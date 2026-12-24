<#
.SYNOPSIS
    Reports the automatic time zone and NTP settings of this or remote computers as one pipe-delimited line.

.DESCRIPTION
    Reads, from the 64-bit view of HKLM:
    - CapabilityAccessManager\ConsentStore\location Value (True when it is "Allow");
    - W32Time\Parameters Type (True when it is "NTP");
    - W32Time\Parameters NtpServer (True when it is exactly "time.windows.com,0x9");
    and the StartType and Status of the tzautoupdate service.

    Outputs one line in this form:
    <StartType>|<Status>|<LocationAllowed>|<TypeIsNTP>|<NtpServerMatches>
    where the last three fields are True or False. Changes nothing.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same functions on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget) and writes one line per target, with PSComputerName set to the
    target. A target that cannot be reached writes an error and the others still run.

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
    .\Get-TimeZoneConfiguration.ps1

    Outputs a line such as <StartType>|<Status>|True|True|False.

.EXAMPLE
    .\Get-TimeZoneConfiguration.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

    Checks PC01 and PC02 over WinRM, on their PowerShell.7 endpoint. Each line has
    PSComputerName set to the target.

.EXAMPLE
    .\Get-TimeZoneConfiguration.ps1 -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519

    Checks server01 over SSH. Needs PowerShell 7 here and on server01.

.NOTES
    No admin rights needed on this computer. If one of the registry keys is missing, OpenSubKey returns
    nothing and the GetValue call on it fails with a "null-valued expression" error.
    That error stops only that statement, so the script continues: the matching field
    is empty and the line is still written. Works in PowerShell 7.
    Enable-TimeZoneUpdate.ps1 and Enable-NtpClient.ps1 change the settings it checks.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target; in testing, membership in Remote Management Users was not
    enough to open a session on that endpoint. SSH needs PowerShell 7 on both ends, with the powershell SSH subsystem
    configured on the target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Network/Get-TimeZoneConfiguration/
#>

#Requires -Version 7.0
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

function Open-LocalMachineRegistry64 {
    <#
    .SYNOPSIS
        Opens the 64-bit view of HKEY_LOCAL_MACHINE for reading.
    #>
    [CmdletBinding()]
    param ()

    [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry64')
}

function Get-TimeZoneConfiguration {
    <#
    .SYNOPSIS
        Returns the automatic time zone and NTP settings as one pipe-delimited line.
    #>
    [CmdletBinding()]
    param ()

    $wlsKeyPath = "SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\CapabilityAccessManager\\ConsentStore\\location"
    $ntpKeyPath = "SYSTEM\\CurrentControlSet\\Services\\W32Time\\Parameters"
    $ntpServerKeyPath = "SYSTEM\\CurrentControlSet\\Services\\W32Time\\Parameters"

    $reg = Open-LocalMachineRegistry64

    $wlsRegKey = $reg.OpenSubKey($wlsKeyPath)
    $ntpRegKey = $reg.OpenSubKey($ntpKeyPath)
    $ntpServerRegKey = $reg.OpenSubKey($ntpServerKeyPath)

    $wlsStatus = $wlsRegKey.GetValue('Value') -eq "Allow"
    $ntpStatus = $ntpRegKey.GetValue('Type') -eq "NTP"
    $ntpServerStatus = $ntpServerRegKey.GetValue('NtpServer') -eq "time.windows.com,0x9"

    $tzAutoUpdate = Get-Service -Name tzautoupdate | Select-Object -Property StartType, Status

    Write-Output "$($tzAutoUpdate.StartType)|$($tzAutoUpdate.Status)|$($wlsStatus)|$($ntpStatus)|$($ntpServerStatus)"
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    Get-TimeZoneConfiguration
} else {
    if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
        # This script requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
        # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
        $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
    }
    # The target receives the functions as text, so it needs nothing that exists only here.
    $probe = [scriptblock]::Create(@"
Set-StrictMode -Version 3.0
function Open-LocalMachineRegistry64 {${function:Open-LocalMachineRegistry64}}
function Get-TimeZoneConfiguration {${function:Get-TimeZoneConfiguration}}
Get-TimeZoneConfiguration
"@)
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
