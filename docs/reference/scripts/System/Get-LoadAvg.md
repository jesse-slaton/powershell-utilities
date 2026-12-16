# Get-LoadAvg

<!-- Generated from the comment-based help in Scripts/System/Get-LoadAvg.ps1. Edit the help there, not this page. -->

Samples CPU load on a set of Active Directory computers and outputs an average per computer.

Script: [`Scripts/System/Get-LoadAvg.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Get-LoadAvg.ps1)

## Description

Gets the AD computers whose name matches the ComputerNameFilter wildcard, resolves each DNSHostName with Resolve-DnsName, and keeps the names that answer one ping (Test-Connection). For each reachable computer, in parallel, it reads the average Win32\_Processor LoadPercentage over CIM 10 times, 10 seconds apart, and divides the total by 10.

For each computer it outputs two objects: the string "&lt;ComputerName&gt;," and the numeric average. Read-only. A run takes roughly two minutes per batch of computers (ForEach-Object -Parallel default throttle of 5).

## Syntax

```powershell
Get-LoadAvg.ps1 [-ComputerNameFilter] <string> [<CommonParameters>]
```

## Parameters

### -ComputerNameFilter

Wildcard pattern the computer Name is matched against, passed to Get-ADComputer -Filter as "Name -like '&lt;pattern&gt;'". A single quote in the pattern is escaped.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
.\Get-LoadAvg.ps1 -ComputerNameFilter 'server*'
```

Outputs "&lt;ComputerName&gt;," followed by its average load for each reachable computer whose name starts with "server".

### Example 2

```powershell
.\Get-LoadAvg.ps1 -ComputerNameFilter 'server*' | Out-File .\loadavg.txt
```

Saves the results to a text file.

## Notes

Requires PowerShell 7 (\#Requires -Version 7.0; uses ForEach-Object -Parallel), the ActiveDirectory module (RSAT) and the DnsClient module. Needs network access to a domain controller and to the target computers, ICMP allowed, and CIM/WinRM access with rights to query Win32\_Processor on them (normally administrator).
