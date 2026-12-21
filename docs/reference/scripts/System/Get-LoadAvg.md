# Get-LoadAvg

<!-- Generated from the comment-based help in Scripts/System/Get-LoadAvg.ps1. Edit the help there, not this page. -->

Samples CPU load on a set of Active Directory computers and outputs an average per computer.

Script: [`Scripts/System/Get-LoadAvg.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Get-LoadAvg.ps1)

## Description

Picks the target computers, then measures each one on the target itself through Invoke-ScriptOnTarget (Modules/RemoteTarget): it reads the average Win32\_Processor LoadPercentage 10 times, 10 seconds apart, and divides the total by 10.

The targets come from one of these:

```text
- -ComputerNameFilter (the default): gets the AD computers whose name matches the
  wildcard, resolves each DNSHostName with Resolve-DnsName, and keeps the names that
  answer one ping (Test-Connection), as before. A computer that does not answer the ping
  is skipped without an error, as before; -Verbose names it. The reachable names go to
  the helper as -ComputerName over WinRM, with -Credential, -Port, -UseSSL and
  -ConfigurationName if given.
- -ComputerName (WinRM, or SSH with -SSHTransport), -HostName (SSH) or -Session: those
  targets, with no AD lookup and no ping.
```

For each computer it outputs two objects, as before: the string "&lt;ComputerName&gt;," and the numeric average, so piping to Out-File writes the same file. The name is the one the session was opened with (PSComputerName): the resolved DNS name for -ComputerNameFilter, the given name for -ComputerName and -HostName, and the session's computer for -Session. The pairs come in the order the targets finish, as before.

A target that cannot be connected to, or whose measurement fails, writes an error and the others still run; it outputs no pair. Before, a computer that answered the ping but failed the CIM query wrote errors and still output its name. -ErrorAction Stop makes the first such error stop the run.

Read-only. Every target is measured at the same time, up to -ThrottleLimit (default 32; the previous fan-out ran 5 at once), so a run takes about two minutes per batch of -ThrottleLimit computers.

## Syntax

```powershell
Get-LoadAvg.ps1 [-ComputerNameFilter] <string> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Get-LoadAvg.ps1 -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Get-LoadAvg.ps1 [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Get-LoadAvg.ps1 -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [<CommonParameters>]
Get-LoadAvg.ps1 -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
```

## Parameters

### -ComputerNameFilter

Wildcard pattern the computer Name is matched against, passed to Get-ADComputer -Filter as "Name -like '&lt;pattern&gt;'". A single quote in the pattern is escaped.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerNameFilter

### -ComputerName

The computers to measure over WinRM, or over SSH with -SSHTransport, instead of the AD lookup.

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
- Parameter sets: ComputerNameFilter, ComputerName

### -Port

The port for the WinRM or SSH connection. Defaults to the transport's default port.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerNameFilter, ComputerName, SSHComputerName, HostName

### -UseSSL

Connects over WinRM with HTTPS.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerNameFilter, ComputerName

### -ConfigurationName

The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7, the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7. The measurement also runs on Windows PowerShell 5.1, so Microsoft.PowerShell (the WinRM default) works on a target without PowerShell 7.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerNameFilter, ComputerName

### -HostName

The computers to measure over SSH. Each may be written user@host.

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

The most targets to connect to and measure at once. Defaults to 32.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

## Outputs

System.String, System.Double

For each computer, the string "&lt;ComputerName&gt;," followed by its average load.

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

### Example 3

```powershell
.\Get-LoadAvg.ps1 -ComputerNameFilter 'server*' -Credential (Get-Credential) -ThrottleLimit 10
```

Measures the matching computers with another account, at most 10 at a time.

### Example 4

```powershell
.\Get-LoadAvg.ps1 -ComputerName PC01, PC02
```

Measures PC01 and PC02 over WinRM on their PowerShell.7 endpoint, without an AD lookup.

### Example 5

```powershell
.\Get-LoadAvg.ps1 -HostName admin@srv01 -KeyFilePath ~/.ssh/id_ed25519
```

Measures srv01 over SSH.

## Notes

Requires PowerShell 7 (\#Requires -Version 7.0) and the repository's Modules folder next to Scripts on this computer. -ComputerNameFilter also needs the ActiveDirectory module (RSAT) and the DnsClient module here, network access to a domain controller, and ICMP allowed to the targets. Each target needs PowerShell remoting and an account allowed to use it with rights to query Win32\_Processor (normally administrator). Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, or pass -ConfigurationName Microsoft.PowerShell. Before, the script queried CIM over WinRM from this computer, which needed no PowerShell remoting endpoint. SSH needs PowerShell 7 here and the powershell SSH subsystem on the target.
