# Update-PSModule

<!-- Generated from the comment-based help in Scripts/System/Update-PSModule.ps1. Edit the help there, not this page. -->

Defines Update-PSModule, a function that updates installed PowerShell Gallery modules and removes older versions, on this computer or on remote targets.

Script: [`Scripts/System/Update-PSModule.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Update-PSModule.ps1)

## Description

Running the script only defines the Update-PSModule function (and the helpers it uses); dot-source it (. .\\Update-PSModule.ps1) to make the function available, then call it. Dot-sourcing changes nothing else in the calling scope: strict mode is set inside the function.

Update-PSModule returns with a warning unless the session is elevated. It lists the modules installed with PSResourceGet (Get-InstalledPSResource) that match -Name. For each one it compares the installed version with Find-PSResource and, when the gallery version is newer, runs Update-PSResource -Scope AllUsers -TrustRepository -AcceptLicense -Force. It then uninstalls every installed version except the most recently published one. At the end it lists the modules whose version changed. Progress goes to the information stream, which the console shows as it shows Write-Host output.

Update-PSModule takes -Name (default '\*', also by position and from the pipeline) and -AllowPrerelease, and the target parameters of Invoke-Command: -ComputerName (WinRM, or SSH with -SSHTransport), -HostName (SSH) and -Session, with -Credential, -Port, -UseSSL, -ConfigurationName, -UserName, -KeyFilePath, -Subsystem and -ThrottleLimit. With a target it sends itself to each one through Invoke-ScriptOnTarget (Modules/RemoteTarget) and runs there, elevation check included, with the names piped or given sent together. Its full help is shown by Get-Help Update-PSModule after dot-sourcing. The old name Update-Modules still works as an alias.

## Syntax

```powershell
Update-PSModule.ps1
```

## Examples

### Example 1

```powershell
. .\Update-PSModule.ps1
Update-PSModule
```

Defines the function, then updates all installed gallery modules.

### Example 2

```powershell
. .\Update-PSModule.ps1
Update-PSModule -Name 'Az.*' -WhatIf
```

Shows what would be updated and uninstalled for the Az modules without changing them.

### Example 3

```powershell
. .\Update-PSModule.ps1
Update-PSModule -ComputerName PC01, PC02 -WhatIf
```

Shows what would be updated and uninstalled on PC01 and PC02, over WinRM.

## Notes

Update-PSModule requires administrator rights, Microsoft.PowerShell.PSResourceGet (built into PowerShell 7.4 and later; Get-InstalledPSResource, Find-PSResource, Update-PSResource, Uninstall-PSResource) and internet access to the PowerShell Gallery. Only modules installed with PSResourceGet are processed.

Under pwsh, PSResourceGet works on the PowerShell 7 module folders, so it does not see or update modules installed for Windows PowerShell.

## Function Test-IsAdministrator

Returns whether the current session is elevated.

### Description (Test-IsAdministrator)

Wrapped in its own function so tests can mock it; the Windows principal check cannot run on a non-Windows host.

### Syntax (Test-IsAdministrator)

```powershell
Test-IsAdministrator [<CommonParameters>]
```

## Function Write-ColoredInformation

Writes a line in a color to the information stream, which the console shows as it shows Write-Host output.

### Description (Write-ColoredInformation)

Write-Host is banned by STANDARDS.md rule 3. This writes the kind of record Write-Host writes (a HostInformationMessage, shown even when \$InformationPreference is SilentlyContinue), so the progress lines still reach the console in color, also from a remote target, and a caller can still capture them with 6&gt;. Like Write-Host it keeps the console's background color, and -InformationAction Ignore silences it.

### Syntax (Write-ColoredInformation)

```powershell
Write-ColoredInformation [-Message] <string> [-ForegroundColor] <System.ConsoleColor> [<CommonParameters>]
```

### Parameters (Write-ColoredInformation)

#### -Message (Write-ColoredInformation)

The text to write.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

#### -ForegroundColor (Write-ColoredInformation)

The text color.

- Type: `System.ConsoleColor`
- Mandatory: Yes
- Position: 1
- Default value: None
- Pipeline input: No

### Examples (Write-ColoredInformation)

#### Example 1 (Write-ColoredInformation)

```powershell
Write-ColoredInformation -Message 'No modules found.' -ForegroundColor Gray
```

Writes the line in gray.

### Notes (Write-ColoredInformation)

Internal helper for Update-PSModule.

## Function Update-PSModule

Updates installed PowerShell Gallery modules and removes their older versions.

### Description (Update-PSModule)

Returns with a warning unless the session is elevated. Lists the modules installed with PSResourceGet that match -Name, runs Update-PSResource -Scope AllUsers when the gallery has a newer version, then uninstalls every installed version except the most recently published one. Ends by listing the modules whose version changed. Supports -WhatIf and -Confirm for each update and uninstall; the gallery version check still runs under -WhatIf.

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget), so the elevation check, the gallery lookups and the changes all happen on the target. Names piped in are collected and sent together, so every target is reached once (with -ComputerName and -SSHTransport, PowerShell does not accept piped names: use -HostName for that). A target that cannot be reached writes an error and the others still run. An error that would stop a local run is written as an error for that target; -ErrorAction Stop makes it stop the run. -WhatIf and -Confirm apply to each target: the preview or question names the target.

### Syntax (Update-PSModule)

```powershell
Update-PSModule [[-Name] <string>] [-AllowPrerelease] [-WhatIf] [-Confirm] [<CommonParameters>]
Update-PSModule [[-Name] <string>] [-AllowPrerelease] -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Update-PSModule [[-Name] <string>] [-AllowPrerelease] [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Update-PSModule [[-Name] <string>] [-AllowPrerelease] -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Update-PSModule [[-Name] <string>] [-AllowPrerelease] -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

### Parameters (Update-PSModule)

#### -AllowPrerelease (Update-PSModule)

Passed to Update-PSResource as -Prerelease. Uninstall-PSResource receives -Prerelease only when the removed version is itself a prerelease. The version check uses Find-PSResource without -Prerelease, so an update runs only when a newer stable version exists.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

#### -Name (Update-PSModule)

Module name or wildcard to process. Default '\*'. Accepts pipeline input by value and by property name; each piped name is processed in turn. With -ComputerName and -SSHTransport, give one name with -Name: to pipe names over SSH, use -HostName.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: `'*'`
- Pipeline input: ByValue, ByPropertyName in Local, ByValue, ByPropertyName in ComputerName, No in SSHComputerName, ByValue, ByPropertyName in HostName, ByValue, ByPropertyName in Session
- Parameter sets: Local, ComputerName, SSHComputerName, HostName, Session

#### -ComputerName (Update-PSModule)

The computers to change over WinRM, or over SSH with -SSHTransport.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName

#### -Credential (Update-PSModule)

The account for the WinRM connection. Defaults to the current user.

- Type: `pscredential`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

#### -Port (Update-PSModule)

The port for the WinRM or SSH connection. Defaults to the transport's default port.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName

#### -UseSSL (Update-PSModule)

Connects over WinRM with HTTPS.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

#### -ConfigurationName (Update-PSModule)

The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7, the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7, because this function needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

#### -HostName (Update-PSModule)

The computers to change over SSH. Each may be written user@host.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: HostName

#### -SSHTransport (Update-PSModule)

With -ComputerName, connects over SSH instead of WinRM.

- Type: `switch`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName

#### -UserName (Update-PSModule)

The account for the SSH connection. Defaults to the current user.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

#### -KeyFilePath (Update-PSModule)

The private key file for the SSH connection.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

#### -Subsystem (Update-PSModule)

The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

#### -Session (Update-PSModule)

Sessions you opened with New-PSSession. They are used as they are and left open.

- Type: `System.Management.Automation.Runspaces.PSSession[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Session

#### -ThrottleLimit (Update-PSModule)

The most targets to connect to and run on at once. Defaults to 32.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName, Session

### Examples (Update-PSModule)

#### Example 1 (Update-PSModule)

```powershell
Update-PSModule -Name 'Az.*' -WhatIf
```

Shows what would be updated and uninstalled for the Az modules without changing them.

#### Example 2 (Update-PSModule)

```powershell
'Pester', 'PSScriptAnalyzer' | Update-PSModule -ComputerName PC01, PC02 -Credential (Get-Credential)
```

Updates the two modules on PC01 and PC02 over WinRM, one connection to each.

#### Example 3 (Update-PSModule)

```powershell
Update-PSModule -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf
```

Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7 here and on PC01.

### Notes (Update-PSModule)

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, and use an account that is an administrator on the target. SSH needs the powershell SSH subsystem configured on the target. Each target needs internet access to the PowerShell Gallery.
