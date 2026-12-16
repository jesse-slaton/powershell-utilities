#Requires -Version 7.0

<#
.SYNOPSIS
    Samples CPU load on a set of Active Directory computers and outputs an average per computer.

.DESCRIPTION
    Gets the AD computers whose name matches the ComputerNameFilter wildcard, resolves each
    DNSHostName with Resolve-DnsName, and keeps the names that answer one ping
    (Test-Connection). For each reachable computer, in parallel, it reads the average
    Win32_Processor LoadPercentage over CIM 10 times, 10 seconds apart, and divides the
    total by 10.

    For each computer it outputs two objects: the string "<ComputerName>," and the
    numeric average. Read-only. A run takes roughly two minutes per batch of computers
    (ForEach-Object -Parallel default throttle of 5).

.PARAMETER ComputerNameFilter
    Wildcard pattern the computer Name is matched against, passed to Get-ADComputer
    -Filter as "Name -like '<pattern>'". A single quote in the pattern is escaped.

.EXAMPLE
    .\Get-LoadAvg.ps1 -ComputerNameFilter 'server*'

    Outputs "<ComputerName>," followed by its average load for each reachable computer
    whose name starts with "server".

.EXAMPLE
    .\Get-LoadAvg.ps1 -ComputerNameFilter 'server*' | Out-File .\loadavg.txt

    Saves the results to a text file.

.NOTES
    Requires PowerShell 7 (#Requires -Version 7.0; uses ForEach-Object -Parallel), the
    ActiveDirectory module (RSAT) and the DnsClient module. Needs network access to a
    domain controller and to the target computers, ICMP allowed, and CIM/WinRM access
    with rights to query Win32_Processor on them (normally administrator).
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Get-LoadAvg/
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ComputerNameFilter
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
        Samples the average Win32_Processor LoadPercentage on one computer 10 times and returns the mean.

    .PARAMETER ComputerName
        Computer to sample over CIM.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ComputerName
    )

    $loadAccumulator = 0.0
    for ($sample = 0; $sample -lt 10; $sample++) {
        $loadAccumulator += (Get-CimInstance -Namespace Root\Cimv2 -ClassName win32_processor -ComputerName $ComputerName |
                Measure-Object -Property LoadPercentage -Average).Average
        Start-Sleep -Seconds 10
    }
    $loadAccumulator / 10
}

function Get-ComputerLoadAverage {
    <#
    .SYNOPSIS
        Resolves and pings the AD computers matching a filter, then samples each reachable one in parallel.

    .DESCRIPTION
        Builds the Get-ADComputer filter from ComputerNameFilter, resolves each computer's
        DNSHostName, keeps the names that answer one ping, then samples each reachable
        computer in parallel with Get-LoadAverageSample. The reachability and sampling
        functions are passed into each runspace by their definition text, because functions
        and mocks are not visible inside ForEach-Object -Parallel.

    .PARAMETER ComputerNameFilter
        Wildcard pattern the computer Name is matched against, passed to Get-ADComputer
        -Filter as "Name -like '<pattern>'".

    .PARAMETER ReachabilityDefinition
        Source text of the per-computer reachability function, recreated in each parallel
        runspace. Defaults to the body of Test-ComputerReachable. Exposed so tests can run
        the parallel ping with a harmless definition.

    .PARAMETER SamplingDefinition
        Source text of the per-computer sampling function, recreated in each parallel
        runspace. Defaults to the body of Get-LoadAverageSample. Exposed so tests can run
        the parallel sampling with a harmless definition.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ComputerNameFilter,

        [string]$ReachabilityDefinition = (${function:Test-ComputerReachable}.ToString()),

        [string]$SamplingDefinition = (${function:Get-LoadAverageSample}.ToString())
    )

    $escapedName = $ComputerNameFilter.Replace("'", "''")
    $adFilter = "Name -like '$escapedName'"

    $adComputers = Get-ADComputer -Filter $adFilter |
        Select-Object -ExpandProperty DNSHostName |
        ForEach-Object { Resolve-DnsName -Name $_ | Select-Object -Property Name -Unique }

    $reachableComputers = @($adComputers | ForEach-Object -Parallel {
            $test = [scriptblock]::Create($using:ReachabilityDefinition)
            # relative-import-ok: $test is a recreated script block, not a path
            if (& $test $_.Name) { $_.Name }
        })

    $reachableComputers | ForEach-Object -Parallel {
        $sample = [scriptblock]::Create($using:SamplingDefinition)
        # relative-import-ok: $sample is a recreated script block, not a path
        [pscustomobject]@{ ComputerName = $_; Average = & $sample $_ }
    } | ForEach-Object {
        # Split each pair here, not in the parallel block, where two computers could interleave.
        "$($_.ComputerName),"
        $_.Average
    }
}

Get-ComputerLoadAverage -ComputerNameFilter $ComputerNameFilter
