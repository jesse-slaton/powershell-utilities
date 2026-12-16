# Get-GPProcessingTime

<!-- Generated from the comment-based help in Scripts/ActiveDirectory/Get-GPProcessingTime.ps1. Edit the help there, not this page. -->

A function library: dot-source it to define `Get-GPProcessingTime`.

Script: [`Scripts/ActiveDirectory/Get-GPProcessingTime.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/ActiveDirectory/Get-GPProcessingTime.ps1)

## Function Get-GPProcessingTime

Get Group Policy Processing time from the Group Policy event log on local and remote computers

### Description (Get-GPProcessingTime)

The Get-GPProcessingTime cmdlet gets Group Policy processing time for the user and computer related Group Policies that are processed on the specified computer(s).

The last user and computer Group Policy processing event is used.

### Syntax (Get-GPProcessingTime)

```powershell
Get-GPProcessingTime [[-ComputerName] <String[]>] [-ShowDetails] [<CommonParameters>]
```

### Parameters (Get-GPProcessingTime)

#### -ComputerName (Get-GPProcessingTime)

Type the NetBIOS name, an Internet Protocol (IP) address, or the fully qualified domain name of the computer. The default value is the local computer. Accepts pipeline input by value and by property name (ComputerName, Name or DNSHostName, so Get-ADComputer output binds); the old name -Computer still works as an alias.

To get Group Policy processing information from remote computers, the firewall port for the event log service must be configured to allow remote access.

This cmdlet does not rely on Windows PowerShell remoting. You can use the ComputerName parameter even if your computer is not configured to run remote commands.

- Type: `String[]`
- Mandatory: No
- Position: 0
- Default value: `"localhost"`
- Pipeline input: ByValue, ByPropertyName
- Aliases: `Computer`, `ipaddress`, `host`, `Name`, `DNSHostName`

#### -ShowDetails (Get-GPProcessingTime)

The ShowDetails switch is optional, when set, additional Group Policy processing information is listed such as the type of the Group Policy processing event (periodic, manual) the Activity ID Network Bandwidth and the domain controller being contacted.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### Examples (Get-GPProcessingTime)

#### Example 1 (Get-GPProcessingTime)

```powershell
Get-GPProcessingTime -ComputerName TestClient1,TestClient2,TestClient3
```

Lists additional details of the Group Policy processing duration information

```text
 Cmp_PrincipalSamName         Cmp_PolicyElaspedTimeInSeconds      Usr_PolicyElaspedTimeInSeconds
 --------------------         ------------------------------      ------------------------------
 CORP\TestClient1$               1                                   2
 CORP\TestClient2$               2                                   2
 CORP\TestClient3$               12                                  49
```

#### Example 2 (Get-GPProcessingTime)

```powershell
Get-GPProcessingTime -ComputerName TestClient1 -ShowDetails
```

```text
Cmp_ID                         : 8004
Cmp_EventTypeDescription       : Successful computer manual refresh event
Cmp_Message                    : Completed manual processing of policy for computer CORP\TestClient1$ in 1
                                 seconds.
Cmp_TimeCreated                : 8/1/2014 8:13:40 PM
Cmp_ActivityID                 : e872d44e-1b89-434a-bf79-b1875ec810cf
Cmp_PolicyElaspedTimeInSeconds : 1
Cmp_PrincipalSamName           : CORP\TestClient1$
Cmp_BandwidthInkbps            : 185508
Cmp_IsSlowLink                 : false
Cmp_DomainController           : dc01.corp.com
Usr_ID                         : 8001
Usr_EventTypeDescription       : Successful user end event
Usr_Message                    : Completed user logon policy processing for CORP\User1 in 2 seconds.
Usr_TimeCreated                : 7/30/2014 4:55:42 PM
Usr_ActivityID                 : 43ca8a03-2b98-4e92-8613-aad67990bca3
Usr_PolicyElaspedTimeInSeconds : 2
Usr_PrincipalSamName           : CORP\User1
Usr_BandwidthInkbps            : 1200750
Usr_IsSlowLink                 : false
Usr_DomainController           : dc01.corp.com
```

### Notes (Get-GPProcessingTime)

Requires Windows and read access to the Microsoft-Windows-GroupPolicy/Operational event log on each target (local admin or Event Log Readers on remote computers). Remote targets must answer ping (Test-Connection) and allow remote event log access through the firewall. Unreachable computers are reported with a text line on the output stream and skipped. The current thread culture is set to en-US while events are read and is not restored.

### Related links (Get-GPProcessingTime)

- <http://technet.microsoft.com/library/cc749336.aspx>
