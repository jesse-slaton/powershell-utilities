<#
.SYNOPSIS
    Lists Active Directory computers whose DNS name resolves to the same IPv4 address as another computer.

.DESCRIPTION
    Gets every computer in the current domain with Get-ADComputer -Properties
    IPv4Address (the ActiveDirectory module resolves IPv4Address through DNS), finds
    the IPv4 addresses that occur more than once, and collects each computer whose
    address matches one of them.

    Outputs a Format-Table of Name and IPv4Address for those computers. When an
    address is shared by three or more computers, each of them is listed more than
    once. Changes nothing.

.EXAMPLE
    .\Get-DuplicateIpComputer.ps1

    Shows the computers that share an IPv4 address in DNS.

.NOTES
    Requires the ActiveDirectory module (RSAT), a domain-joined computer and read
    access to the domain and DNS. Can take a long time in a large domain because each
    computer's address is looked up in DNS. No admin rights needed. Works in PowerShell 7
    on Windows with the ActiveDirectory module.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Network/Get-DuplicateIpComputer/
#>

#Requires -Version 7.0
[CmdletBinding()]
param ()

Set-StrictMode -Version 3.0

function Get-DuplicateIpComputer {
    <#
    .SYNOPSIS
        Returns the Active Directory computers whose DNS name resolves to an IPv4 address that another computer also has.

    .DESCRIPTION
        A computer whose address is shared by three or more computers is returned once for each
        extra occurrence of that address, so it appears more than once. Computers with no
        IPv4 address are ignored.
    #>
    [CmdletBinding()]
    param ()

    #Define an empty array to store computers with duplicate IP address registrations in DNS
    $duplicateComp = @()

    #Get all computers in the current Active Directory domain along with the IPv4 address
    #The IPv4 address is not a property on the computer account so a DNS lookup is performed
    #The list of computers is sorted based on IPv4 address and assigned to the variable $comp
    $comp = Get-ADComputer -Filter * -Properties ipv4address | Sort-Object -Property ipv4address

    #For each computer object returned, assign just a sorted list of all
    #of the IPv4 addresses for each computer to $sortedIpv4
    $sortedIpv4 = $comp | ForEach-Object { $_.ipv4address } | Sort-Object

    #For each computer object returned, assign just a sorted, unique list
    #of all of the IPv4 addresses for each computer to $uniqueIpv4
    $uniqueIpv4 = $comp | ForEach-Object { $_.ipv4address } | Sort-Object | Get-Unique

    #compare $uniqueIpv4 to $sortedIpv4 and assign just the additional
    #IPv4 addresses in $sortedIpv4 to $duplicateIpv4
    $duplicateIpv4 = Compare-Object -ReferenceObject $uniqueIpv4 -DifferenceObject $sortedIpv4 | ForEach-Object { $_.inputobject }

    #For each instance in $duplicateIpv4 and for each instance
    #in $comp, compare $duplicateIpv4 to $comp If they are equal, assign
    #the computer object to array $duplicateComp
    foreach ($duplicateInst in $duplicateIpv4) {
        foreach ($compInst in $comp) {
            if (!($duplicateInst.compareto($compInst.ipv4address))) {
                $duplicateComp = $duplicateComp + $compInst
            }
        }
    }

    $duplicateComp
}

#Import the Active Directory Module
Import-Module ActiveDirectory

#Pipe all of the duplicate computers to a formatted table
Get-DuplicateIpComputer | Format-Table name, ipv4address -a
