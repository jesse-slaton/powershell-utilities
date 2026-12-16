# UpdatePSModules

<!-- Generated from the comment-based help in Scripts/System/UpdatePSModules.ps1. Edit the help there, not this page. -->

Defines Update-Modules, a function that updates installed PowerShell Gallery modules and removes older versions.

Script: [`Scripts/System/UpdatePSModules.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/UpdatePSModules.ps1)

## Description

Running the script only defines the Update-Modules function; dot-source it (. .\\UpdatePSModules.ps1) to make the function available, then call it.

Update-Modules returns with a warning unless the session is elevated. It lists the modules installed with Install-Module (Get-InstalledModule) that match -Name. For each one it compares the installed version with Find-Module and, when the gallery version is newer, runs Update-Module -Scope AllUsers -AcceptLicense -Force. It then uninstalls every installed version except the most recently published one. At the end it lists the modules whose version changed. Progress is written with Write-Host.

The function's parameters are described in its own help (Get-Help Update-Modules, after dot-sourcing).

## Syntax

```powershell
UpdatePSModules.ps1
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

## Notes

Update-Modules requires administrator rights, PowerShellGet (Get-InstalledModule, Find-Module, Update-Module) and internet access to the PowerShell Gallery. Only modules installed with Install-Module are processed.

Under pwsh, PowerShellGet works on the PowerShell 7 module folders, so it does not see or update modules installed for Windows PowerShell.

## Function Test-IsAdministrator

Returns whether the current session is elevated.

### Description (Test-IsAdministrator)

Wrapped in its own function so tests can mock it; the Windows principal check cannot run on a non-Windows host.

### Syntax (Test-IsAdministrator)

```powershell
Test-IsAdministrator [<CommonParameters>]
```

## Function Update-Modules

Updates installed PowerShell Gallery modules and removes their older versions.

### Description (Update-Modules)

Returns with a warning unless the session is elevated. Lists the modules installed with Install-Module that match -Name, runs Update-Module -Scope AllUsers when the gallery has a newer version, then uninstalls every installed version except the most recently published one. Ends by listing the modules whose version changed. Supports -WhatIf and -Confirm for each update and uninstall; the gallery version check still runs under -WhatIf.

### Syntax (Update-Modules)

```powershell
Update-Modules [[-Name] <string>] [-AllowPrerelease] [-WhatIf] [-Confirm] [<CommonParameters>]
```

### Parameters (Update-Modules)

#### -AllowPrerelease (Update-Modules)

Passed to Update-Module (Uninstall-Module always gets -AllowPrerelease). The version check uses Find-Module without -AllowPrerelease, so an update runs only when a newer stable version exists.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

#### -Name (Update-Modules)

Module name or wildcard to process. Default '\*'. Accepts pipeline input by value and by property name; each piped name is processed in turn.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: `'*'`
- Pipeline input: ByValue, ByPropertyName

### Examples (Update-Modules)

#### Example 1 (Update-Modules)

```powershell
Update-Modules -Name 'Az.*' -WhatIf
```

Shows what would be updated and uninstalled for the Az modules without changing them.
