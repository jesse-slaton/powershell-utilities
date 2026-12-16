# Get-AllWorkstationsOUs

<!-- Generated from the comment-based help in Scripts/ActiveDirectory/Get-AllWorkstationsOUs.ps1. Edit the help there, not this page. -->

Exports stale enabled Windows workstation computer accounts and their OUs to a CSV file.

Script: [`Scripts/ActiveDirectory/Get-AllWorkstationsOUs.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/ActiveDirectory/Get-AllWorkstationsOUs.ps1)

## Description

Queries Active Directory with Get-ADComputer for enabled computer accounts whose OperatingSystem contains 'Windows' but not 'Windows Server' and whose LastLogonDate is older than the cutoff, loading all properties (-Properties \*). The cutoff is DaysInactive days in the past, so only computers that have been inactive that long are listed. A computer with no LastLogonDate (it never logged on) is not listed.

LastLogonDate comes from lastLogonTimestamp, which is replicated to every domain controller but updated only when it is older than the domain's sync interval (14 days by default). It can therefore be up to about 14 days behind, so a computer close to the cutoff may be listed although it logged on more recently. lastLogon is not used, because each domain controller keeps its own value and an active computer can look inactive on a controller that did not authenticate it.

For each computer it writes a row with the columns Computer, Operating System, and OU (the distinguished name with its first component (the computer CN) removed) to OutputPath with Export-Csv, overwriting an existing file. Produces no console output.

## Syntax

```powershell
Get-AllWorkstationsOUs.ps1 [[-OutputPath] <string>] [[-DaysInactive] <int>] [<CommonParameters>]
```

## Parameters

### -OutputPath

Path of the CSV file to write. The folder must already exist. When blank, writes workstationOUs.csv to the machine SUPPORT\_PATH folder, else the user's temp folder (the machine TEMP when running as SYSTEM).

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -DaysInactive

How many days without a logon before a computer counts as inactive. A computer is listed when its LastLogonDate is older than this many days in the past. Defaults to 45.

- Type: `int`
- Mandatory: No
- Position: 1
- Default value: `45`
- Pipeline input: No

## Examples

### Example 1

```powershell
.\Get-AllWorkstationsOUs.ps1
```

Writes the list of workstations inactive for 45 days or more to workstationOUs.csv in the machine SUPPORT\_PATH folder, or the temp folder when that is not set.

### Example 2

```powershell
.\Get-AllWorkstationsOUs.ps1 -OutputPath 'C:\Reports\workstationOUs.csv' -DaysInactive 90
```

Writes the list of workstations inactive for 90 days or more to C:\\Reports\\workstationOUs.csv.

## Notes

Requires the ActiveDirectory module (RSAT) and network access to a domain controller, run as a domain user with read access to computer objects. Loading every property for every workstation can be slow in a large domain.
