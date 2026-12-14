#Requires -Version 7.0

<#
.SYNOPSIS
    Exports stale enabled Windows workstation computer accounts and their OUs to a CSV file.

.DESCRIPTION
    Queries Active Directory with Get-ADComputer for enabled computer accounts whose
    OperatingSystem contains 'Windows' but not 'Windows Server' and whose lastLogon is
    older than the cutoff, loading all properties (-Properties *). The cutoff is
    DaysInactive days in the past, so only computers that have been inactive that long
    are listed. A computer whose lastLogon has no value is not matched, because the
    comparison against the cutoff never succeeds for a missing date. lastLogon is written
    by the domain controller that authenticated the computer and is not replicated, so it
    can differ between domain controllers.

    For each computer it writes a row with the columns Computer, Operating System, and
    OU (the distinguished name with its first component (the computer CN) removed) to
    OutputPath with Export-Csv, overwriting an existing file. Produces no console output.

.PARAMETER OutputPath
    Path of the CSV file to write. The folder must already exist. Defaults to
    workstationOUs.csv in the current user's Documents folder.

.PARAMETER DaysInactive
    How many days without a logon before a computer counts as inactive. A computer is
    listed when its lastLogon is older than this many days in the past. Defaults to 45.

.EXAMPLE
    .\Get-AllWorkstationsOUs.ps1

    Writes the list of workstations inactive for 45 days or more to workstationOUs.csv in
    the current user's Documents folder.

.EXAMPLE
    .\Get-AllWorkstationsOUs.ps1 -OutputPath 'C:\Reports\workstationOUs.csv' -DaysInactive 90

    Writes the list of workstations inactive for 90 days or more to
    C:\Reports\workstationOUs.csv.

.NOTES
    Requires the ActiveDirectory module (RSAT) and network access to a domain controller,
    run as a domain user with read access to computer objects. Loading every property for
    every workstation can be slow in a large domain.
#>

[CmdletBinding()]
param(
    # CSV file to write. Defaults to workstationOUs.csv in the current user's Documents folder.
    [string]$OutputPath = (Join-Path -Path ([Environment]::GetFolderPath('MyDocuments')) -ChildPath 'workstationOUs.csv'),

    # How many days without a logon before a computer counts as inactive.
    [ValidateRange(1, 3650)]
    [int]$DaysInactive = 45
)

Set-StrictMode -Version 3.0

function Get-AllWorkstationsOUs {
    <#
    .SYNOPSIS
        Lists stale enabled Windows workstations and their OUs.
    #>
    [CmdletBinding()]
    param(
        [string]$OutputPath = (Join-Path -Path ([Environment]::GetFolderPath('MyDocuments')) -ChildPath 'workstationOUs.csv'),
        [ValidateRange(1, 3650)]
        [int]$DaysInactive = 45
    )

    $cutoff = (Get-Date).AddDays(-$DaysInactive)
    $workstations = Get-ADComputer -Filter {
        OperatingSystem -notLike '*Windows Server*'
        -and OperatingSystem -like '*Windows*'
        -and Enabled -eq $true
        -and lastLogon -lt $cutoff } -Properties *

    $rows = foreach ($workstation in $workstations) {
        [pscustomobject]@{
            Computer          = $workstation.Name
            'Operating System' = $workstation.OperatingSystem
            OU                = $workstation.DistinguishedName -creplace '^[^,]*,', ''
        }
    }

    $rows | Export-Csv -Path $OutputPath
}

Get-AllWorkstationsOUs -OutputPath $OutputPath -DaysInactive $DaysInactive
