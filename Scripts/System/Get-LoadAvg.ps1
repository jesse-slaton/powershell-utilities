#Requires -Version 7.0

<#
.SYNOPSIS
    Samples CPU load on a set of Active Directory computers and outputs an average per computer.

.DESCRIPTION
    Picks the target computers, then measures each one on the target itself through
    Invoke-ScriptOnTarget (Modules/RemoteTarget): it reads the average Win32_Processor
    LoadPercentage 10 times, 10 seconds apart, and divides the total by 10.

    The targets come from one of these:

    - -ComputerNameFilter (the default): gets the AD computers whose name matches the
      wildcard, resolves each DNSHostName with Resolve-DnsName, and keeps the names that
      answer one ping (Test-Connection), as before. A computer that does not answer the ping
      is skipped without an error, as before; -Verbose names it. The reachable names go to
      the helper as -ComputerName over WinRM, with -Credential, -Port, -UseSSL and
      -ConfigurationName if given.
    - -ComputerName (WinRM, or SSH with -SSHTransport), -HostName (SSH) or -Session: those
      targets, with no AD lookup and no ping.

    For each computer it outputs two objects, as before: the string "<ComputerName>," and the
    numeric average, so piping to Out-File writes the same file. The name is the one the
    session was opened with (PSComputerName): the resolved DNS name for -ComputerNameFilter,
    the given name for -ComputerName and -HostName, and the session's computer for -Session.
    The pairs come in the order the targets finish, as before.

    A target that cannot be connected to, or whose measurement fails, writes an error and the
    others still run; it outputs no pair. Before, a computer that answered the ping but failed
    the CIM query wrote errors and still output its name. -ErrorAction Stop makes the first
    such error stop the run.

    Read-only. Every target is measured at the same time, up to -ThrottleLimit (default 32;
    the previous fan-out ran 5 at once), so a run takes about two minutes per batch of
    -ThrottleLimit computers.

.PARAMETER ComputerNameFilter
    Wildcard pattern the computer Name is matched against, passed to Get-ADComputer
    -Filter as "Name -like '<pattern>'". A single quote in the pattern is escaped.

.PARAMETER ComputerName
    The computers to measure over WinRM, or over SSH with -SSHTransport, instead of the AD
    lookup.

.PARAMETER Credential
    The account for the WinRM connection. Defaults to the current user.

.PARAMETER Port
    The port for the WinRM or SSH connection. Defaults to the transport's default port.

.PARAMETER UseSSL
    Connects over WinRM with HTTPS.

.PARAMETER ConfigurationName
    The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7, the
    endpoint that Enable-PSRemoting creates when it runs in PowerShell 7. The measurement
    also runs on Windows PowerShell 5.1, so Microsoft.PowerShell (the WinRM default) works
    on a target without PowerShell 7.

.PARAMETER HostName
    The computers to measure over SSH. Each may be written user@host.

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
    The most targets to connect to and measure at once. Defaults to 32.

.OUTPUTS
    System.String, System.Double

    For each computer, the string "<ComputerName>," followed by its average load.

.EXAMPLE
    .\Get-LoadAvg.ps1 -ComputerNameFilter 'server*'

    Outputs "<ComputerName>," followed by its average load for each reachable computer
    whose name starts with "server".

.EXAMPLE
    .\Get-LoadAvg.ps1 -ComputerNameFilter 'server*' | Out-File .\loadavg.txt

    Saves the results to a text file.

.EXAMPLE
    .\Get-LoadAvg.ps1 -ComputerNameFilter 'server*' -Credential (Get-Credential) -ThrottleLimit 10

    Measures the matching computers with another account, at most 10 at a time.

.EXAMPLE
    .\Get-LoadAvg.ps1 -ComputerName PC01, PC02

    Measures PC01 and PC02 over WinRM on their PowerShell.7 endpoint, without an AD lookup.

.EXAMPLE
    .\Get-LoadAvg.ps1 -HostName admin@srv01 -KeyFilePath ~/.ssh/id_ed25519

    Measures srv01 over SSH.

.NOTES
    Requires PowerShell 7 (#Requires -Version 7.0) and the repository's Modules folder next to
    Scripts on this computer. -ComputerNameFilter also needs the ActiveDirectory module (RSAT)
    and the DnsClient module here, network access to a domain controller, and ICMP allowed to
    the targets. Each target needs PowerShell remoting and an account allowed to use it with
    rights to query Win32_Processor (normally administrator). Over WinRM, run Enable-PSRemoting
    in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, or pass
    -ConfigurationName Microsoft.PowerShell. Before, the script queried CIM over WinRM from
    this computer, which needed no PowerShell remoting endpoint. SSH needs PowerShell 7 here
    and the powershell SSH subsystem on the target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Get-LoadAvg/
#>

[CmdletBinding(DefaultParameterSetName = 'ComputerNameFilter')]
param(
    # Position 0 keeps the positional filter of earlier versions; the other parameters are named.
    [Parameter(Mandatory, Position = 0, ParameterSetName = 'ComputerNameFilter')]
    [string]$ComputerNameFilter,

    [Parameter(Mandatory, ParameterSetName = 'ComputerName')]
    [Parameter(Mandatory, ParameterSetName = 'SSHComputerName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$ComputerName,

    [Parameter(ParameterSetName = 'ComputerNameFilter')]
    [Parameter(ParameterSetName = 'ComputerName')]
    [pscredential]$Credential,

    [Parameter(ParameterSetName = 'ComputerNameFilter')]
    [Parameter(ParameterSetName = 'ComputerName')]
    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateRange(1, 65535)]
    [int]$Port,

    [Parameter(ParameterSetName = 'ComputerNameFilter')]
    [Parameter(ParameterSetName = 'ComputerName')]
    [switch]$UseSSL,

    [Parameter(ParameterSetName = 'ComputerNameFilter')]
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

    [ValidateRange(1, 2147483647)]
    [int]$ThrottleLimit
)

Set-StrictMode -Version 3.0

function Test-ComputerReachable {
    <#
    .SYNOPSIS
        True when a computer answers one ping.

    .PARAMETER ComputerName
        Computer to ping.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ComputerName
    )

    Test-Connection -TargetName $ComputerName -Quiet -Count 1
}

function Get-LoadAverageSample {
    <#
    .SYNOPSIS
        Samples the average Win32_Processor LoadPercentage on this computer 10 times and returns the mean.

    .DESCRIPTION
        Runs on the target: Get-ComputerLoadAverage sends this function to each target as text.
        Uses only built-in commands, so it also runs on Windows PowerShell 5.1.
    #>
    [CmdletBinding()]
    param()

    $loadAccumulator = 0.0
    for ($sample = 0; $sample -lt 10; $sample++) {
        $loadAccumulator += (Get-CimInstance -Namespace Root\Cimv2 -ClassName win32_processor -ErrorAction Stop |
                Measure-Object -Property LoadPercentage -Average).Average
        Start-Sleep -Seconds 10
    }
    $loadAccumulator / 10
}

function Get-ComputerLoadAverage {
    <#
    .SYNOPSIS
        Picks the targets, measures each one on the target with Invoke-ScriptOnTarget, and outputs the name and the average.

    .DESCRIPTION
        With a ComputerNameFilter key in BoundParameters, builds the Get-ADComputer filter from
        it, resolves each computer's DNSHostName, keeps the names that answer one ping (in
        parallel, with the reachability function recreated in each runspace from its
        definition text, because functions and mocks are not visible inside
        ForEach-Object -Parallel), and hands them to the helper as ComputerName. Otherwise the
        target parameters in BoundParameters go to the helper as they are. WinRM targets get
        the PowerShell.7 endpoint unless a ConfigurationName is given.

        Get-LoadAverageSample travels to the targets as text and returns one object with an
        Average; each comes back with PSComputerName and is split here into "<name>," and the
        average, so two targets cannot interleave.

    .PARAMETER BoundParameters
        The script's $PSBoundParameters: ComputerNameFilter, or the target parameters of
        Invoke-ScriptOnTarget, plus Credential, Port, UseSSL, ConfigurationName and
        ThrottleLimit. Not changed.

    .PARAMETER ReachabilityDefinition
        Source text of the per-computer reachability function, recreated in each parallel
        runspace. Defaults to the body of Test-ComputerReachable. Exposed so tests can run
        the parallel ping with a harmless definition.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$BoundParameters,

        [string]$ReachabilityDefinition = (${function:Test-ComputerReachable}.ToString())
    )

    $target = @{}
    foreach ($key in $BoundParameters.Keys) {
        $target[$key] = $BoundParameters[$key]
    }

    if ($target.ContainsKey('ComputerNameFilter')) {
        $escapedName = ([string]$target['ComputerNameFilter']).Replace("'", "''")
        $target.Remove('ComputerNameFilter')
        $adFilter = "Name -like '$escapedName'"

        $adComputers = Get-ADComputer -Filter $adFilter |
            Select-Object -ExpandProperty DNSHostName |
            ForEach-Object { Resolve-DnsName -Name $_ | Select-Object -Property Name -Unique }

        $reachableComputers = @($adComputers | ForEach-Object -Parallel {
                $test = [scriptblock]::Create($using:ReachabilityDefinition)
                # relative-import-ok: $test is a recreated script block, not a path
                if (& $test $_.Name) { $_.Name } else { Write-Verbose "$($_.Name) does not answer a ping; skipped." -Verbose:($using:VerbosePreference -ne 'SilentlyContinue') }
            })

        # No reachable computer outputs nothing, as before; the helper refuses an empty list.
        if ($reachableComputers.Count -eq 0) {
            return
        }
        $target['ComputerName'] = $reachableComputers
    }

    if ($target.ContainsKey('ComputerName') -and -not ($target.ContainsKey('SSHTransport') -and [bool]$target['SSHTransport']) -and -not $target.ContainsKey('ConfigurationName')) {
        # The WinRM default endpoint is Windows PowerShell 5.1; this script's targets get
        # PowerShell 7 unless the user names an endpoint. -SSHTransport:$false still means WinRM.
        $target['ConfigurationName'] = 'PowerShell.7'
    }

    # The target receives the function as text, so it needs nothing that exists only here.
    $probe = [scriptblock]::Create(@"
Set-StrictMode -Version 3.0
function Get-LoadAverageSample {${function:Get-LoadAverageSample}}
[pscustomobject]@{ Average = Get-LoadAverageSample }
"@)
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -BoundParameters $target -ErrorAction $ErrorActionPreference | ForEach-Object {
        "$($_.PSComputerName),"
        $_.Average
    }
}

Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
Get-ComputerLoadAverage -BoundParameters $PSBoundParameters
