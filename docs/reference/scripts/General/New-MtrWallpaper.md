# New-MtrWallpaper

<!-- Generated from the comment-based help in Scripts/General/New-MtrWallpaper.ps1. Edit the help there, not this page. -->

Sets a random custom wallpaper on a Microsoft Teams Room (MTR) system by running New-MtrWallpaper once against the default LocalState folder, on this computer or on remote computers.

Script: [`Scripts/General/New-MtrWallpaper.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/New-MtrWallpaper.ps1)

## Description

Defines New-MtrWallpaper and then calls it with no arguments, so running (or dot-sourcing) the script acts straight away on the LocalState folder of the Skype account's Microsoft.SkypeRoomSystem package (the ThisRoot default). In that folder it deletes any existing wallpaper.jpg and SkypeSettings.xml, picks a random .jpg from the Wallpapers subfolder, copies it to wallpaper.jpg and writes a SkypeSettings.xml that selects the Custom theme with that image. If Wallpapers holds no .jpg, the two files are still deleted and nothing new is written. If the image cannot be copied, the run ends with that error and no SkypeSettings.xml is written. The script writes no output.

With no target parameter it runs on this computer and the default folder is the one on this computer. With -ComputerName, -HostName or -Session it runs the same function on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget), against the default folder on that target. A target that cannot be reached writes an error and the others still run. An error that would stop a local run is written as an error for that target; -ErrorAction Stop makes it stop the run. Errors from targets do not set the exit code. -WhatIf and -Confirm apply to each target: the preview or question names the target.

## Syntax

```powershell
New-MtrWallpaper.ps1 [-WhatIf] [-Confirm] [<CommonParameters>]
New-MtrWallpaper.ps1 -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
New-MtrWallpaper.ps1 [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
New-MtrWallpaper.ps1 -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
New-MtrWallpaper.ps1 -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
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
.\New-MtrWallpaper.ps1
```

Replaces the wallpaper files in the default LocalState folder; the MTR app applies the new theme at its next restart.

### Example 2

```powershell
.\New-MtrWallpaper.ps1 -ComputerName MTR01, MTR02 -Credential (Get-Credential)
```

Replaces the wallpaper files in the default LocalState folder on MTR01 and MTR02 over WinRM.

### Example 3

```powershell
.\New-MtrWallpaper.ps1 -HostName admin@MTR01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf
```

Shows what would change on MTR01, over SSH, and changes nothing. Needs PowerShell 7 here and on MTR01.

## Notes

Changes files on the MTR system: run it on the MTR itself as the Skype account or an administrator (write access to the LocalState folder is required), or give a remote target; the default LocalState folder is the one on the machine the function runs on. Images in Wallpapers must be exactly 3840x1080. To target another folder, paste the function into a session and call New-MtrWallpaper -ThisRoot &lt;folder&gt;; dot-sourcing the script first runs it against the default folder, turns on strict mode in the session and leaves the script's parameters there as variables.

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, and use an account that is an administrator on the target. SSH needs the powershell SSH subsystem configured on the target.
