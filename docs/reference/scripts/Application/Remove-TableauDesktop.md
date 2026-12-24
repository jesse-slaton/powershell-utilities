# Remove-TableauDesktop

<!-- Generated from the comment-based help in Scripts/Application/Remove-TableauDesktop.ps1. Edit the help there, not this page. -->

Runs the Tableau Desktop uninstaller passed as the first argument, silently, on this computer or on remote computers.

Script: [`Scripts/Application/Remove-TableauDesktop.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Application/Remove-TableauDesktop.ps1)

## Description

URL-decodes the first positional argument (the uninstaller path, optionally followed by ' /modify'), removes ' /modify' from it, and starts that file with the arguments '/uninstall /quiet' in a hidden window, waiting for it to finish. The path names the uninstaller on the machine it runs on.

Exit codes 0, 1605 and 3010 mean the uninstall succeeded; the script writes a success line. Any other exit code, or a start that failed before a process ran, writes an error. The script exits 0, or 1 when the local run or any target reported an error.

Supports -WhatIf and -Confirm: the whole uninstall is one confirmed operation.

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same function on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget). A target that cannot be reached writes an error and the others still run. An error that would stop a local run is written as an error for that target; -ErrorAction Stop makes it stop the run. -WhatIf and -Confirm apply to each target: the preview or question names the target.

## Syntax

```powershell
Remove-TableauDesktop.ps1 [-UninstallString] <string> [-WhatIf] [-Confirm] [<CommonParameters>]
Remove-TableauDesktop.ps1 [-UninstallString] <string> -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Remove-TableauDesktop.ps1 [-UninstallString] <string> [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Remove-TableauDesktop.ps1 [-UninstallString] <string> -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Remove-TableauDesktop.ps1 [-UninstallString] <string> -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -UninstallString

The uninstaller path on this computer, or on the target, optionally followed by ' /modify'. Passed positionally, as in .\\Remove-TableauDesktop.ps1 '&lt;UninstallString&gt;'.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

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
.\Remove-TableauDesktop.ps1 '<UninstallString>'
```

Runs the given uninstaller with '/uninstall /quiet' after removing a trailing ' /modify'.

### Example 2

```powershell
.\Remove-TableauDesktop.ps1 -UninstallString '<UninstallString>' -WhatIf
```

Shows which uninstaller would run without starting it.

### Example 3

```powershell
.\Remove-TableauDesktop.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential) -UninstallString '<UninstallString>'
```

Runs the uninstaller on PC01 and PC02 over WinRM; the path names the uninstaller on each target.

### Example 4

```powershell
.\Remove-TableauDesktop.ps1 -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -UninstallString '<UninstallString>' -WhatIf
```

Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7 here and on PC01.

## Notes

Requires administrator rights. The argument must be only the uninstaller path, optionally followed by ' /modify'; any quotes or other arguments in it become part of the path passed to Start-Process.

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, and use an account that is an administrator on the target. SSH needs the powershell SSH subsystem configured on the target.
