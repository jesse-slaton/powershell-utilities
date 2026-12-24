# Install-PSWindowsUpdateModule-Package

<!-- Generated from the comment-based help in Scripts/System/Install-PSWindowsUpdateModule-Package.ps1. Edit the help there, not this page. -->

Installs the PSWindowsUpdate module from the PowerShell Gallery if it is not already installed.

Script: [`Scripts/System/Install-PSWindowsUpdateModule-Package.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Install-PSWindowsUpdateModule-Package.ps1)

## Description

If Get-Module -ListAvailable finds PSWindowsUpdate, writes "PSWindowsUpdate Module is Already Installed." and does nothing else.

Otherwise it installs PSWindowsUpdate for all users from the PSGallery repository with Install-PSResource (PSResourceGet, built into PowerShell 7.4 and later), trusting PSGallery for this install only, and writes which command it used. A host without PSResourceGet stops with an error that names the module.

It changes no registry values, repository registrations or TLS settings. Supports -WhatIf and -Confirm. The exit code is 0, or 1 when any target reported an error or a local run failed.

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget) and writes its output with PSComputerName set to the target. A target that cannot be reached writes an error and the others still run. An error that would stop a local run is written as an error for that target; -ErrorAction Stop makes it stop the run. -WhatIf and -Confirm apply to each target: the preview or question names the target.

## Syntax

```powershell
Install-PSWindowsUpdateModule-Package.ps1 [-WhatIf] [-Confirm] [<CommonParameters>]
Install-PSWindowsUpdateModule-Package.ps1 -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Install-PSWindowsUpdateModule-Package.ps1 [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Install-PSWindowsUpdateModule-Package.ps1 -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Install-PSWindowsUpdateModule-Package.ps1 -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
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
.\Install-PSWindowsUpdateModule-Package.ps1
```

Installs PSWindowsUpdate, or reports that it is already installed.

### Example 2

```powershell
.\Install-PSWindowsUpdateModule-Package.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)
```

Installs PSWindowsUpdate on PC01 and PC02 over WinRM.

### Example 3

```powershell
.\Install-PSWindowsUpdateModule-Package.ps1 -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf
```

Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7 here and on PC01.

## Notes

Requires administrator rights (an all-users module install) and internet access to [www.powershellgallery.com](https://www.powershellgallery.com). PowerShell 7.x; PowerShell 7.0 to 7.3 need the Microsoft.PowerShell.PSResourceGet module installed first.

Install location (-Scope AllUsers) is \$env:ProgramFiles\\PowerShell\\Modules under PowerShell 7. Run the package under the host whose scripts will use PSWindowsUpdate. Each remote target downloads the module itself, so it needs the internet access.

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, and use an account that is an administrator on the target. SSH needs the powershell SSH subsystem configured on the target.
