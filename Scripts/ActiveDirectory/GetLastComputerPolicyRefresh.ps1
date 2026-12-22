#Requires -Version 7.0

<#
.SYNOPSIS
    Reports how long ago Group Policy last finished processing for this computer or remote computers.

.DESCRIPTION
    Reads the endTimeHi and endTimeLo values of the core Group Policy extension state
    key (HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\State\Machine\
    Extension-List\{00000000-0000-0000-0000-000000000000}), combines them into a
    file time, and writes the time elapsed since then as text:

    - "Less than 1 hour", "1 hour" or "<n> hours" when it was under a day ago
    - "1 day" or "<n> days" when it was 1 to 364 days ago
    - "Over 1 year" when it was 365 days or more ago
    - "Could not get last GPUpdate datetime" if the registry values are missing or
      cannot be read or converted

    With no target parameter it runs in-process in the current PowerShell and needs no
    PowerShell remoting. With -ComputerName, -HostName or -Session it runs the same
    functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget), measured
    against the target's clock, and writes one line per target with PSComputerName set to
    the target. A target that cannot be reached writes an error and the others still run.
    Read-only.

    The key is read through the 64-bit registry view
    ([Microsoft.Win32.RegistryView]::Registry64), so a 32-bit host on 64-bit Windows
    reads the same values as a 64-bit host whether or not WOW64 redirects this key.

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
    .\GetLastComputerPolicyRefresh.ps1

    3 hours

.EXAMPLE
    .\GetLastComputerPolicyRefresh.ps1 -ComputerName PC01, PC02

    Checks PC01 and PC02 over WinRM as the current user. Each line has PSComputerName set
    to the target.

.EXAMPLE
    .\GetLastComputerPolicyRefresh.ps1 -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519

    Checks server01 over SSH. Needs PowerShell 7 here and on server01.

.NOTES
    Windows PowerShell 5.1 or PowerShell 7 on Windows. Reading the key needs no
    administrator rights.

    Remote targets need the repository's Modules folder next to Scripts on this computer.
    Over WinRM, each target needs PowerShell remoting enabled (Enable-PSRemoting) and an
    account allowed to use it; the default endpoint (Windows PowerShell 5.1) is enough.
    SSH needs PowerShell 7 on both ends, with the powershell SSH subsystem configured on
    the target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/ActiveDirectory/GetLastComputerPolicyRefresh/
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

# The comment-based help above describes this script, not the functions below.
function Get-LocalMachineRegistryValue {
    <#
    .SYNOPSIS
        Returns one HKLM value from the 64-bit registry view, or $null when the key or value is missing.

    .DESCRIPTION
        Opens HKEY_LOCAL_MACHINE with RegistryView.Registry64, so a 32-bit PowerShell host
        on 64-bit Windows is not redirected to Wow6432Node. On 32-bit Windows the view
        falls back to the only registry there is.

    .PARAMETER SubKey
        Key path under HKEY_LOCAL_MACHINE.

    .PARAMETER Name
        Value name to read.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$SubKey,

        [Parameter(Mandatory)]
        [string]$Name
    )

    $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64)
    try {
        $key = $baseKey.OpenSubKey($SubKey)
        if ($null -eq $key) { return $null }
        try { $key.GetValue($Name) } finally { $key.Dispose() }
    } finally {
        $baseKey.Dispose()
    }
}

function Get-LastComputerPolicyRefresh {
    <#
    .SYNOPSIS
        Returns the time since the last computer Group Policy refresh as text.

    .PARAMETER Now
        The time to measure from. Defaults to the current time.
    #>
    param(
        [datetime]$Now = (Get-Date)
    )

    $subKey = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\State\Machine\Extension-List\{00000000-0000-0000-0000-000000000000}'
    $failure = 'Could not get last GPUpdate datetime'
    try {
        $endTimeHi = Get-LocalMachineRegistryValue -SubKey $subKey -Name 'endTimeHi'
        $endTimeLo = Get-LocalMachineRegistryValue -SubKey $subKey -Name 'endTimeLo'
        if ($null -eq $endTimeHi -or $null -eq $endTimeLo) { return $failure }
        # REG_DWORD values come back as signed Int32; mask the low half so a value with its
        # top bit set does not sign-extend over the high half.
        $fileTime = ([Int64]$endTimeHi -shl 32) -bor ([Int64]$endTimeLo -band [Int64]4294967295)
        $diff = New-TimeSpan -Start ([datetime]::FromFileTime($fileTime)) -End $Now
    } catch {
        return $failure
    }

    if ($diff.Days -ge 365) { return 'Over 1 year' }
    if ($diff.Days -eq 1) { return '1 day' }
    if ($diff.Days -gt 1) { return "$($diff.Days) days" }
    if ($diff.Hours -lt 1) { return 'Less than 1 hour' }
    if ($diff.Hours -eq 1) { return '1 hour' }
    "$($diff.Hours) hours"
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    Write-Output (Get-LastComputerPolicyRefresh)
} else {
    # The target receives the functions as text, so it needs nothing that exists only here.
    $probe = [scriptblock]::Create(@"
Set-StrictMode -Version 3.0
function Get-LocalMachineRegistryValue {${function:Get-LocalMachineRegistryValue}}
function Get-LastComputerPolicyRefresh {${function:Get-LastComputerPolicyRefresh}}
Get-LastComputerPolicyRefresh
"@)
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
