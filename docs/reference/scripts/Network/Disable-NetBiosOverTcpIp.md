# Disable-NetBiosOverTcpIp

<!-- Generated from the comment-based help in Scripts/Network/Disable-NetBiosOverTcpIp.ps1. Edit the help there, not this page. -->

Disables NetBIOS over TCP/IP on every IP-enabled network adapter of this computer or of remote computers.

Script: [`Scripts/Network/Disable-NetBiosOverTcpIp.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/Disable-NetBiosOverTcpIp.ps1)

## Description

Queries Win32\_NetworkAdapterConfiguration for adapters with IPEnabled \= TRUE and calls SetTcpipNetbios(2) on each one, which sets the adapter's NetBIOS setting to Disabled. Outputs the CIM method result object for each adapter; check its ReturnValue property for the outcome (0 means success).

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget) and writes the results with PSComputerName set to the target. A target that cannot be reached writes an error and the others still run. An error that would stop a local run is written as an error for that target; -ErrorAction Stop makes it stop the run. -WhatIf and -Confirm apply to each target: the preview or question names the target.

## Syntax

```powershell
Disable-NetBiosOverTcpIp.ps1 [-WhatIf] [-Confirm] [<CommonParameters>]
Disable-NetBiosOverTcpIp.ps1 -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Disable-NetBiosOverTcpIp.ps1 [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Disable-NetBiosOverTcpIp.ps1 -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Disable-NetBiosOverTcpIp.ps1 -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -ComputerName

The computers to change over WinRM, or over SSH with -SSHTransport.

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

The computers to change over SSH. Each may be written user@host.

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
.\Disable-NetBiosOverTcpIp.ps1
```

Disables NetBIOS over TCP/IP on all IP-enabled adapters.

### Example 2

```powershell
.\Disable-NetBiosOverTcpIp.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)
```

Disables NetBIOS over TCP/IP on PC01 and PC02 over WinRM.

### Example 3

```powershell
.\Disable-NetBiosOverTcpIp.ps1 -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf
```

Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7 here and on PC01.

## Notes

Requires administrator rights. Uses the CIM cmdlets, so it runs on PowerShell 7.

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, and use an account that is an administrator on the target. SSH needs the powershell SSH subsystem configured on the target.
