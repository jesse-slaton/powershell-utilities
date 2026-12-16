#Requires -Version 7.0

<#
.SYNOPSIS
    Exports stale enabled Windows workstation computer accounts and their OUs to a CSV file.

.DESCRIPTION
    Queries Active Directory with Get-ADComputer for enabled computer accounts whose
    OperatingSystem contains 'Windows' but not 'Windows Server' and whose LastLogonDate is
    older than the cutoff, loading all properties (-Properties *). The cutoff is
    DaysInactive days in the past, so only computers that have been inactive that long
    are listed. A computer with no LastLogonDate (it never logged on) is not listed.

    LastLogonDate comes from lastLogonTimestamp, which is replicated to every domain
    controller but updated only when it is older than the domain's sync interval (14 days
    by default). It can therefore be up to about 14 days behind, so a computer close to
    the cutoff may be listed although it logged on more recently. lastLogon is not used,
    because each domain controller keeps its own value and an active computer can look
    inactive on a controller that did not authenticate it.

    For each computer it writes a row with the columns Computer, Operating System, and
    OU (the distinguished name with its first component (the computer CN) removed) to
    OutputPath with Export-Csv, overwriting an existing file. Produces no console output.

.PARAMETER OutputPath
    Path of the CSV file to write. The folder must already exist. When blank, writes
    workstationOUs.csv to the machine SUPPORT_PATH folder, else the user's temp folder
    (the machine TEMP when running as SYSTEM).

.PARAMETER DaysInactive
    How many days without a logon before a computer counts as inactive. A computer is
    listed when its LastLogonDate is older than this many days in the past. Defaults to 45.

.EXAMPLE
    .\Get-AllWorkstationsOUs.ps1

    Writes the list of workstations inactive for 45 days or more to workstationOUs.csv in
    the machine SUPPORT_PATH folder, or the temp folder when that is not set.

.EXAMPLE
    .\Get-AllWorkstationsOUs.ps1 -OutputPath 'C:\Reports\workstationOUs.csv' -DaysInactive 90

    Writes the list of workstations inactive for 90 days or more to
    C:\Reports\workstationOUs.csv.

.NOTES
    Requires the ActiveDirectory module (RSAT) and network access to a domain controller,
    run as a domain user with read access to computer objects. Loading every property for
    every workstation can be slow in a large domain.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/ActiveDirectory/Get-AllWorkstationsOUs/
#>

[CmdletBinding()]
param(
    # CSV file to write. When blank, workstationOUs.csv in the support folder (SUPPORT_PATH, else temp).
    [string]$OutputPath,

    # How many days without a logon before a computer counts as inactive.
    [ValidateRange(1, 3650)]
    [int]$DaysInactive = 45
)

Set-StrictMode -Version 3.0
Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SupportPath/SupportPath.psd1') -ErrorAction Stop

function Get-AllWorkstationsOUs {
    <#
    .SYNOPSIS
        Lists stale enabled Windows workstations and their OUs.
    #>
    [CmdletBinding()]
    param(
        [string]$OutputPath,
        [ValidateRange(1, 3650)]
        [int]$DaysInactive = 45
    )

    $csvPath = if ([string]::IsNullOrWhiteSpace($OutputPath)) {
        # Combine, not Join-Path: Join-Path fails on a drive that does not exist. The support
        # folder may not exist yet, so it is created; TEMP always does.
        $folder = Resolve-SupportPath -Kind Support
        if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
            $null = New-Item -ItemType Directory -Path $folder -Force -ErrorAction Stop
        }
        [System.IO.Path]::Combine($folder, 'workstationOUs.csv')
    } else {
        $OutputPath
    }

    $cutoff = (Get-Date).AddDays(-$DaysInactive)
    $workstations = Get-ADComputer -Filter {
        OperatingSystem -notLike '*Windows Server*'
        -and OperatingSystem -like '*Windows*'
        -and Enabled -eq $true
        -and LastLogonDate -lt $cutoff } -Properties *

    $rows = foreach ($workstation in $workstations) {
        [pscustomobject]@{
            Computer          = $workstation.Name
            'Operating System' = $workstation.OperatingSystem
            OU                = $workstation.DistinguishedName -creplace '^[^,]*,', ''
        }
    }

    $rows | Export-Csv -LiteralPath $csvPath
}

Get-AllWorkstationsOUs -OutputPath $OutputPath -DaysInactive $DaysInactive
