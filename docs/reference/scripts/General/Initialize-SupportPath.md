# Initialize-SupportPath

<!-- Generated from the comment-based help in Scripts/General/Initialize-SupportPath.ps1. Edit the help there, not this page. -->

Creates the support folder and its compressed logs folder and publishes both as machine environment variables.

Script: [`Scripts/General/Initialize-SupportPath.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Initialize-SupportPath.ps1)

## Description

Creates the support folder and the logs folder, compresses the logs folder with NTFS compression, and sets two machine-scope environment variables: SUPPORT\_PATH (the support folder) and SUPPORT\_LOGS\_PATH (the logs folder). Other scripts read them with Resolve-SupportPath (Modules/SupportPath) instead of hardcoding an output folder.

Support folder: -Path, else the existing machine SUPPORT\_PATH, else %ProgramData%\\Support (normally C:\\ProgramData\\Support).

Logs folder: -LogsPath, else the existing machine SUPPORT\_LOGS\_PATH when neither -Path nor -LogsPath is given, else Logs under the support folder. So running the script again with no arguments keeps the location it set earlier. Running it with -Path alone puts the logs folder back at &lt;Path&gt;\\Logs; an old custom logs folder is neither moved nor deleted.

Relative paths are resolved against the current location; with a remote target, -Path and -LogsPath name folders on the target and must be full paths such as D:\\Support. A path that is not a file system path, is blank, or names an existing file is refused. A folder that already exists is kept and its contents are not touched. The logs folder is compressed even when it already exists, unless it is already compressed.

Setting machine variables needs an elevated session. The script checks that before it changes anything and stops with an error when the session is not elevated, so it never leaves the folders half set up. The variables are written only after both folders are ready; if the second write fails, the first is put back.

Programs that are already running keep the environment they started with. A long-running service such as the Tanium client sees the new variables after it restarts.

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget). A target that cannot be reached writes an error and the others still run. An error that would stop a local run is written as an error for that target; -ErrorAction Stop makes it stop the run. -WhatIf and -Confirm apply to each target: the preview or question names the target.

## Syntax

```powershell
Initialize-SupportPath.ps1 [[-Path] <string>] [[-LogsPath] <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
Initialize-SupportPath.ps1 [[-Path] <string>] [[-LogsPath] <string>] -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Initialize-SupportPath.ps1 [[-Path] <string>] [[-LogsPath] <string>] [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Initialize-SupportPath.ps1 [[-Path] <string>] [[-LogsPath] <string>] -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Initialize-SupportPath.ps1 [[-Path] <string>] [[-LogsPath] <string>] -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -Path

The support folder. Defaults to the existing machine SUPPORT\_PATH, else %ProgramData%\\Support.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -LogsPath

The logs folder. Defaults to the existing machine SUPPORT\_LOGS\_PATH when -Path is also omitted, else Logs under the support folder.

- Type: `string`
- Mandatory: No
- Position: 1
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
.\Initialize-SupportPath.ps1
```

Sets up %ProgramData%\\Support (or the folder the machine SUPPORT\_PATH already names) and its Logs folder, and publishes both variables. Run it from an elevated console.

### Example 2

```powershell
.\Initialize-SupportPath.ps1 -Path D:\Support -LogsPath D:\SupportLogs
```

Uses D:\\Support and D:\\SupportLogs and sets SUPPORT\_PATH and SUPPORT\_LOGS\_PATH to them.

### Example 3

```powershell
.\Initialize-SupportPath.ps1 -Path D:\Support -WhatIf
```

Shows what would be created, compressed and set without changing anything.

### Example 4

```powershell
.\Initialize-SupportPath.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)
```

Sets up the folders and variables on PC01 and PC02 over WinRM.

### Example 5

```powershell
.\Initialize-SupportPath.ps1 -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf
```

Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7 here and on PC01.

## Notes

Author: Jesse Slaton Date: 2023-04-20

Windows only, and the logs folder must be on an NTFS volume. The contract for the two variables and the temp folder fallback is in STANDARDS.md ("Output folders").

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, and use an account that is an administrator on the target. SSH needs the powershell SSH subsystem configured on the target.
