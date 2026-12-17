# Get-WiredLANProfile

<!-- Generated from the comment-based help in Scripts/FileSystem/Get-WiredLANProfile.ps1. Edit the help there, not this page. -->

Outputs the 802.1X settings of the first wired LAN profile and the dot3svc status.

Script: [`Scripts/FileSystem/Get-WiredLANProfile.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/FileSystem/Get-WiredLANProfile.ps1)

## Description

Checks the Wired AutoConfig service (dot3svc). If it is not running, the script sets it to start automatically and starts it (Set-Service -StartupType Automatic -Status Running), and throws "Check that dot3svc is running." if that fails. Supports -WhatIf and -Confirm for that service change; when it is skipped, the script writes nothing further and returns because netsh needs the service.

It then runs 'netsh lan show profiles', parses the text output into one object per profile, and writes the first profile as one line:

```text
    <ProfileOnInterface>|<Type>|<Enabled802_1x>|<Enforced802_1x>|<EAPType>|<AuthCredential802_1x>|<ServiceStatus>
```

ServiceStatus is the dot3svc status read before any start attempt. If netsh returns no profile, the script writes one warning and outputs nothing.

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget) and writes one line per target, with PSComputerName set to the target. A target that cannot be reached writes an error and the others still run. An error that would stop a local run is written as an error for that target; -ErrorAction Stop makes it stop the run. -WhatIf and -Confirm apply to each target: the preview or question names the target's service, and a target whose change is skipped writes no line.

## Syntax

```powershell
Get-WiredLANProfile.ps1 [-WhatIf] [-Confirm] [<CommonParameters>]
Get-WiredLANProfile.ps1 -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Get-WiredLANProfile.ps1 [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Get-WiredLANProfile.ps1 -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Get-WiredLANProfile.ps1 -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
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
.\Get-WiredLANProfile.ps1
```

&lt;InterfaceName&gt;\|&lt;Type&gt;\|Enabled\|&lt;Enforcement&gt;\|&lt;EAPType&gt;\|&lt;AuthCredential&gt;\|Running

### Example 2

```powershell
.\Get-WiredLANProfile.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)
```

Checks PC01 and PC02 over WinRM.

### Example 3

```powershell
.\Get-WiredLANProfile.ps1 -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519
```

Checks server01 over SSH. Needs PowerShell 7 here and on server01.

### Example 4

```powershell
.\Get-WiredLANProfile.ps1 -ComputerName PC01, PC02 -WhatIf
```

Reads both targets and changes neither: where dot3svc is not running, it shows the service change instead of making it.

## Notes

Requires administrator rights when dot3svc is not running (it changes the service startup type and starts it). The parser reads English netsh output. PowerShell 7.0 or later.

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, and use an account that is an administrator on the target. SSH needs the powershell SSH subsystem configured on the target.
