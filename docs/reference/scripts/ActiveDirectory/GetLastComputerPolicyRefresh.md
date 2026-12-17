# GetLastComputerPolicyRefresh

<!-- Generated from the comment-based help in Scripts/ActiveDirectory/GetLastComputerPolicyRefresh.ps1. Edit the help there, not this page. -->

Reports how long ago Group Policy last finished processing for this computer or remote computers.

Script: [`Scripts/ActiveDirectory/GetLastComputerPolicyRefresh.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/ActiveDirectory/GetLastComputerPolicyRefresh.ps1)

## Description

Reads the endTimeHi and endTimeLo values of the core Group Policy extension state key (HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Group Policy\\State\\Machine\\ Extension-List\\\{00000000-0000-0000-0000-000000000000\}), combines them into a file time, and writes the time elapsed since then as text:

```text
- "Less than 1 hour", "1 hour" or "<n> hours" when it was under a day ago
- "1 day" or "<n> days" when it was 1 to 364 days ago
- "Over 1 year" when it was 365 days or more ago
- "Could not get last GPUpdate datetime" if the registry values are missing or
  cannot be read or converted
```

With no target parameter it runs in-process in the current PowerShell and needs no PowerShell remoting. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget), measured against the target's clock, and writes one line per target with PSComputerName set to the target. A target that cannot be reached writes an error and the others still run. Read-only.

The key is read through the 64-bit registry view (\[Microsoft.Win32.RegistryView\]::Registry64), so a 32-bit host on 64-bit Windows reads the same values as a 64-bit host whether or not WOW64 redirects this key.

## Syntax

```powershell
GetLastComputerPolicyRefresh.ps1 [<CommonParameters>]
GetLastComputerPolicyRefresh.ps1 -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [<CommonParameters>]
GetLastComputerPolicyRefresh.ps1 [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
GetLastComputerPolicyRefresh.ps1 -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [<CommonParameters>]
GetLastComputerPolicyRefresh.ps1 -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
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
.\GetLastComputerPolicyRefresh.ps1
```

3 hours

### Example 2

```powershell
.\GetLastComputerPolicyRefresh.ps1 -ComputerName PC01, PC02
```

Checks PC01 and PC02 over WinRM as the current user. Each line has PSComputerName set to the target.

### Example 3

```powershell
.\GetLastComputerPolicyRefresh.ps1 -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519
```

Checks server01 over SSH. Needs PowerShell 7 here and on server01.

## Notes

Windows PowerShell 5.1 or PowerShell 7 on Windows. Reading the key needs no administrator rights.

Remote targets need the repository's Modules folder next to Scripts on this computer. Over WinRM, each target needs PowerShell remoting enabled (Enable-PSRemoting) and an account allowed to use it; the default endpoint (Windows PowerShell 5.1) is enough. SSH needs PowerShell 7 on both ends, with the powershell SSH subsystem configured on the target.
