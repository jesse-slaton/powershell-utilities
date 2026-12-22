# UpdatePSModules

<!-- Generated from the comment-based help in Scripts/System/UpdatePSModules.ps1. Edit the help there, not this page. -->

Defines Update-Modules, a function that updates installed PowerShell Gallery modules and removes older versions, on this computer or on remote targets.

Script: [`Scripts/System/UpdatePSModules.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/UpdatePSModules.ps1)

## Description

Running the script only defines the Update-Modules function (and the helpers it uses); dot-source it (. .\\UpdatePSModules.ps1) to make the function available, then call it. Dot-sourcing sets strict mode -Version 3.0 in the caller's session.

Update-Modules returns with a warning unless the session is elevated. It lists the modules installed with PSResourceGet (Get-InstalledPSResource) that match -Name. For each one it compares the installed version with Find-PSResource and, when the gallery version is newer, runs Update-PSResource -Scope AllUsers -TrustRepository -AcceptLicense -Force. It then uninstalls every installed version except the most recently published one. At the end it lists the modules whose version changed. Progress goes to the information stream, which the console shows as it shows Write-Host output.

Update-Modules takes -Name (default '\*', also by position and from the pipeline) and -AllowPrerelease, and the target parameters of Invoke-Command: -ComputerName (WinRM, or SSH with -SSHTransport), -HostName (SSH) and -Session, with -Credential, -Port, -UseSSL, -ConfigurationName, -UserName, -KeyFilePath, -Subsystem and -ThrottleLimit. With a target it sends itself to each one through Invoke-ScriptOnTarget (Modules/RemoteTarget) and runs there, elevation check included, with the names piped or given sent together. Its full help is shown by Get-Help Update-Modules after dot-sourcing.

## Syntax

```powershell
UpdatePSModules.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
. .\UpdatePSModules.ps1
Update-Modules
```

Defines the function, then updates all installed gallery modules.

### Example 2

```powershell
. .\UpdatePSModules.ps1
Update-Modules -Name 'Az.*' -WhatIf
```

Shows what would be updated and uninstalled for the Az modules without changing them.

### Example 3

```powershell
. .\UpdatePSModules.ps1
Update-Modules -ComputerName PC01, PC02 -WhatIf
```

Shows what would be updated and uninstalled on PC01 and PC02, over WinRM.

## Notes

Update-Modules requires administrator rights, Microsoft.PowerShell.PSResourceGet (built into PowerShell 7.4 and later; Get-InstalledPSResource, Find-PSResource, Update-PSResource, Uninstall-PSResource) and internet access to the PowerShell Gallery. Only modules installed with PSResourceGet are processed.

Under pwsh, PSResourceGet works on the PowerShell 7 module folders, so it does not see or update modules installed for Windows PowerShell.
