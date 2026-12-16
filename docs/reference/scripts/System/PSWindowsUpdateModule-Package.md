# PSWindowsUpdateModule-Package

<!-- Generated from the comment-based help in Scripts/System/PSWindowsUpdateModule-Package.ps1. Edit the help there, not this page. -->

Installs the PSWindowsUpdate module from the PowerShell Gallery if it is not already installed.

Script: [`Scripts/System/PSWindowsUpdateModule-Package.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/PSWindowsUpdateModule-Package.ps1)

## Description

If Get-Module -ListAvailable finds PSWindowsUpdate, writes "PSWindowsUpdate Module is Already Installed." and does nothing else.

Otherwise it installs PSWindowsUpdate for all users from the PSGallery repository with Install-PSResource (PSResourceGet, built into PowerShell 7.4 and later), trusting PSGallery for this install only, and writes which command it used. A host without PSResourceGet stops with an error that names the module.

It changes no registry values, repository registrations or TLS settings.

## Syntax

```powershell
PSWindowsUpdateModule-Package.ps1
```

## Examples

### Example 1

```powershell
.\PSWindowsUpdateModule-Package.ps1
```

Installs PSWindowsUpdate, or reports that it is already installed.

## Notes

Requires administrator rights (an all-users module install) and internet access to [www.powershellgallery.com](https://www.powershellgallery.com). PowerShell 7.x; PowerShell 7.0 to 7.3 need the Microsoft.PowerShell.PSResourceGet module installed first.

Install location (-Scope AllUsers) is \$env:ProgramFiles\\PowerShell\\Modules under PowerShell 7. Run the package under the host whose scripts will use PSWindowsUpdate.
