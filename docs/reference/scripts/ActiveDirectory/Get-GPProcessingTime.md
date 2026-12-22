# Get-GPProcessingTime

<!-- Generated from the comment-based help in Scripts/ActiveDirectory/Get-GPProcessingTime.ps1. Edit the help there, not this page. -->

A function library: dot-source it to define `Get-GPProcessingTime`.

Script: [`Scripts/ActiveDirectory/Get-GPProcessingTime.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/ActiveDirectory/Get-GPProcessingTime.ps1)

## Function Get-GPProcessingTime

Get Group Policy Processing time from the Group Policy event log on local and remote computers

### Description (Get-GPProcessingTime)

The Get-GPProcessingTime cmdlet gets Group Policy processing time for the user and computer related Group Policies that are processed on the specified computer(s).

The last user and computer Group Policy processing event is used.

With no target parameter it reads this computer's log, without remoting. With -ComputerName (WinRM, or SSH with -SSHTransport), -HostName (SSH) or -Session it sends itself to each target through Invoke-ScriptOnTarget (Modules/RemoteTarget), reads and parses the target's own log there, and returns one row per target with PSComputerName set. Over WinRM it uses the PowerShell.7 endpoint unless -ConfigurationName names another.

Remote reads used to go over the Event Log RPC service (Get-WinEvent -ComputerName) after a ping; they now go over PowerShell remoting, so a target needs WinRM (TCP 5985, or 5986 with -UseSSL) or SSH (TCP 22) open instead of the Event Log RPC ports, and need not answer ping. A target that cannot be reached is now an error for that target, not the old "Client &lt;name&gt; is NOT reachable, skipping" line on the output stream, and the other targets still run; -ErrorAction Stop makes it stop the run.

### Syntax (Get-GPProcessingTime)

```powershell
Get-GPProcessingTime [-ShowDetails] [<CommonParameters>]
Get-GPProcessingTime [-ComputerName] <String[]> [-ShowDetails] [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Get-GPProcessingTime [-ShowDetails] [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Get-GPProcessingTime [-ShowDetails] -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [<CommonParameters>]
Get-GPProcessingTime [-ComputerName] <String[]> [-ShowDetails] [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
```

### Parameters (Get-GPProcessingTime)

#### -ComputerName (Get-GPProcessingTime)

The computers to read over WinRM, or over SSH with -SSHTransport: a NetBIOS name, an IP address or a fully qualified domain name. Without it (and without -HostName or -Session) this computer is read, without remoting. Accepts pipeline input by value and by property name (ComputerName, Name or DNSHostName, so Get-ADComputer output binds); every piped name is read in one call. The old names -Computer, -host and -ipaddress still work as aliases.

This now uses PowerShell remoting, not the Event Log RPC service: the target must accept a WinRM session (or SSH with -SSHTransport), and need not answer ping.

- Type: `String[]`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `Computer`, `ipaddress`, `host`, `Name`, `DNSHostName`
- Parameter sets: ComputerName, SSHComputerName

#### -ShowDetails (Get-GPProcessingTime)

The ShowDetails switch is optional, when set, additional Group Policy processing information is listed such as the type of the Group Policy processing event (periodic, manual) the Activity ID Network Bandwidth and the domain controller being contacted.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

#### -Credential (Get-GPProcessingTime)

The account for the WinRM connection. Defaults to the current user.

- Type: `pscredential`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

#### -Port (Get-GPProcessingTime)

The port for the WinRM or SSH connection. Defaults to the transport's default port.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName

#### -UseSSL (Get-GPProcessingTime)

Connects over WinRM with HTTPS.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

#### -ConfigurationName (Get-GPProcessingTime)

The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7, the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7, because this function needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

#### -HostName (Get-GPProcessingTime)

The computers to read over SSH. Each may be written user@host.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: HostName

#### -SSHTransport (Get-GPProcessingTime)

With -ComputerName, connects over SSH instead of WinRM.

- Type: `switch`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName

#### -UserName (Get-GPProcessingTime)

The account for the SSH connection. Defaults to the current user.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

#### -KeyFilePath (Get-GPProcessingTime)

The private key file for the SSH connection.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

#### -Subsystem (Get-GPProcessingTime)

The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

#### -Session (Get-GPProcessingTime)

Sessions you opened with New-PSSession. They are used as they are and left open.

- Type: `System.Management.Automation.Runspaces.PSSession[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Session

#### -ThrottleLimit (Get-GPProcessingTime)

The most targets to connect to and run on at once. Defaults to 32.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName, Session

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

#### Example 3 (Get-GPProcessingTime)

```powershell
Get-GPProcessingTime
```

Reads this computer's log, without remoting.

#### Example 4 (Get-GPProcessingTime)

```powershell
Get-ADComputer -Filter 'Name -like "TestClient*"' | Get-GPProcessingTime -Credential (Get-Credential)
```

Reads every matching computer over WinRM, one session each, and returns one row per computer. Piped objects bind by their ComputerName, Name or DNSHostName property.

#### Example 5 (Get-GPProcessingTime)

```powershell
Get-GPProcessingTime -HostName admin@TestClient1 -KeyFilePath ~/.ssh/id_ed25519 -ShowDetails
```

Reads TestClient1 over SSH. Needs PowerShell 7 here and on TestClient1.

#### Example 6 (Get-GPProcessingTime)

```powershell
$session = New-PSSession -ComputerName TestClient1 -ConfigurationName PowerShell.7
Get-GPProcessingTime -Session $session
```

Reads TestClient1 in a session you opened, and leaves it open.

### Notes (Get-GPProcessingTime)

Requires Windows and read access to the Microsoft-Windows-GroupPolicy/Operational event log on each target (local admin or Event Log Readers on remote computers). The current thread culture is set to en-US while events are read and is not restored. On a remote target it changes the session's thread culture, so a session passed with -Session keeps it.

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, and allow WinRM through its firewall. SSH needs the powershell SSH subsystem configured on the target. A target that cannot be reached writes an error; it is no longer reported on the output stream.

### Related links (Get-GPProcessingTime)

- <http://technet.microsoft.com/library/cc749336.aspx>
