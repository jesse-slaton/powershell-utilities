# Test-DomainSecureChannel

<!-- Generated from the comment-based help in Scripts/Network/Test-DomainSecureChannel.ps1. Edit the help there, not this page. -->

Tests the computer's secure channel to its domain when domain controller SRV records resolve.

Script: [`Scripts/Network/Test-DomainSecureChannel.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/Test-DomainSecureChannel.ps1)

## Description

Looks up the \_ldap.\_tcp.dc.\_msdcs SRV records for the domain named by -DomainName, or for the domain the computer is joined to when -DomainName is not given. If any record resolves, runs nltest /sc\_verify:&lt;domain&gt; and outputs True when the secure channel and trust verification both succeed, False when nltest runs but reports any error status (such as ERROR\_ACCESS\_DENIED from the domain controller), or False when nltest fails with a broken trust (ERROR\_NO\_LOGON\_SERVERS, ERROR\_NO\_TRUST\_LSA\_SECRET, ERROR\_NO\_TRUST\_SAM\_ACCOUNT, ERROR\_TRUSTED\_DOMAIN\_FAILURE or ERROR\_TRUSTED\_RELATIONSHIP\_FAILURE). If nothing resolves, outputs the string "Unable to resolve domain controller addresses."

Any other nltest result (for example access denied when not run as administrator, or an unknown domain) is a terminating error that quotes the nltest output, so a failure to check is never reported as True or False.

Never repairs the channel (no /sc\_reset). Changes nothing.

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget) and writes one result per target, with PSComputerName set to the target. A target that cannot be reached writes an error and the others still run. An error that would stop a local run is written as an error for that target; -ErrorAction Stop makes it stop the run.

## Syntax

```powershell
Test-DomainSecureChannel.ps1 [[-DomainName] <string>] [<CommonParameters>]
Test-DomainSecureChannel.ps1 [[-DomainName] <string>] -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Test-DomainSecureChannel.ps1 [[-DomainName] <string>] [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Test-DomainSecureChannel.ps1 [[-DomainName] <string>] -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [<CommonParameters>]
Test-DomainSecureChannel.ps1 [[-DomainName] <string>] -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
```

## Parameters

### -DomainName

DNS name of the domain to check, such as corp.contoso.com. Defaults to the domain the checked computer is joined to, so each remote target uses its own; without -DomainName a computer that is not joined to a domain gives an error.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -ComputerName

The computers to check over WinRM, or over SSH with -SSHTransport.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName

### -Credential

The account for the WinRM connection. Defaults to the current user.

- Type: `pscredential`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -Port

The port for the WinRM or SSH connection. Defaults to the transport's default port.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName

### -UseSSL

Connects over WinRM with HTTPS.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -ConfigurationName

The WinRM session configuration (endpoint) on the target. Defaults to the WinRM default, which is Windows PowerShell 5.1.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -HostName

The computers to check over SSH. Each may be written user@host.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: HostName

### -SSHTransport

With -ComputerName, connects over SSH instead of WinRM.

- Type: `switch`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName

### -UserName

The account for the SSH connection. Defaults to the current user.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

### -KeyFilePath

The private key file for the SSH connection.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

### -Subsystem

The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

### -Session

Sessions you opened with New-PSSession. They are used as they are and left open.

- Type: `System.Management.Automation.Runspaces.PSSession[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Session

### -ThrottleLimit

The most targets to connect to and run on at once. Defaults to 32.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName, Session

## Examples

### Example 1

```powershell
.\Test-DomainSecureChannel.ps1
```

Checks the secure channel to the domain this computer is joined to.

### Example 2

```powershell
.\Test-DomainSecureChannel.ps1 -DomainName corp.contoso.com
```

Outputs True when the secure channel is healthy, False when it is broken, or the resolution message when no domain controller is found.

### Example 3

```powershell
.\Test-DomainSecureChannel.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)
```

Checks PC01 and PC02 over WinRM.

### Example 4

```powershell
.\Test-DomainSecureChannel.ps1 -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519
```

Checks server01 over SSH. Needs PowerShell 7 here and on server01.

## Notes

Runs on PowerShell 7 on the initiating computer. Requires a domain-joined computer, DNS access to the domain and administrator rights (nltest /sc\_verify needs them). Uses nltest.exe instead of Test-ComputerSecureChannel, which PowerShell 7 does not have. Resolve-DnsName needs the DnsClient module (Windows 8 / Server 2012 or later).

Remote targets need Windows PowerShell 5.1 or PowerShell 7, with the repository's Modules folder next to Scripts. Over WinRM, each target needs PowerShell remoting enabled (Enable-PSRemoting); the default endpoint (Windows PowerShell 5.1) is enough. Use an account that is an administrator on the target, because nltest /sc\_verify needs it. SSH needs PowerShell 7 on both ends, with the powershell SSH subsystem configured on the target.
