# Get-TimeZoneConfiguration

<!-- Generated from the comment-based help in Scripts/Network/Get-TimeZoneConfiguration.ps1. Edit the help there, not this page. -->

Reports the automatic time zone and NTP settings of this or remote computers as one pipe-delimited line.

Script: [`Scripts/Network/Get-TimeZoneConfiguration.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/Get-TimeZoneConfiguration.ps1)

## Description

```text
Reads, from the 64-bit view of HKLM:
- CapabilityAccessManager\ConsentStore\location Value (True when it is "Allow");
- W32Time\Parameters Type (True when it is "NTP");
- W32Time\Parameters NtpServer (True when it is exactly "time.windows.com,0x9");
and the StartType and Status of the tzautoupdate service.
```

Outputs one line in this form: &lt;StartType&gt;\|&lt;Status&gt;\|&lt;LocationAllowed&gt;\|&lt;TypeIsNTP&gt;\|&lt;NtpServerMatches&gt; where the last three fields are True or False. Changes nothing.

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget) and writes one line per target, with PSComputerName set to the target. A target that cannot be reached writes an error and the others still run.

## Syntax

```powershell
Get-TimeZoneConfiguration.ps1 [<CommonParameters>]
Get-TimeZoneConfiguration.ps1 -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Get-TimeZoneConfiguration.ps1 [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Get-TimeZoneConfiguration.ps1 -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [<CommonParameters>]
Get-TimeZoneConfiguration.ps1 -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
```

## Parameters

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

The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7, the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7, because this script needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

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
.\Get-TimeZoneConfiguration.ps1
```

Outputs a line such as &lt;StartType&gt;\|&lt;Status&gt;\|True\|True\|False.

### Example 2

```powershell
.\Get-TimeZoneConfiguration.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)
```

Checks PC01 and PC02 over WinRM, on their PowerShell.7 endpoint. Each line has PSComputerName set to the target.

### Example 3

```powershell
.\Get-TimeZoneConfiguration.ps1 -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519
```

Checks server01 over SSH. Needs PowerShell 7 here and on server01.

## Notes

No admin rights needed on this computer. If one of the registry keys is missing, OpenSubKey returns nothing and the GetValue call on it fails with a "null-valued expression" error. That error stops only that statement, so the script continues: the matching field is empty and the line is still written. Works in PowerShell 7. Enable-TimeZoneUpdate.ps1 and Enable-NtpClient.ps1 change the settings it checks.

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, and use an account that is an administrator on the target; in testing, membership in Remote Management Users was not enough to open a session on that endpoint. SSH needs PowerShell 7 on both ends, with the powershell SSH subsystem configured on the target.
