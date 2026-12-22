# Install-StigPrerequisite

<!-- Generated from the comment-based help in Modules/DisaStig/Public/Install-StigPrerequisite.ps1. Edit the help there, not this page. -->

Installs PowerSTIG 4.30.0 and its required modules into the machine module folder.

Module: [DisaStig](index.md). Source: [`Modules/DisaStig/Public/Install-StigPrerequisite.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/DisaStig/Public/Install-StigPrerequisite.ps1)

## Description

Lists the missing PowerSTIG prerequisites with Get-StigMissingPrerequisite. When anything is missing, it installs PowerSTIG 4.30.0 first (its package metadata pulls the DSC dependency closure) and then each required module still missing after that, at the exact versions in the PowerSTIG 4.30.0 manifest. Modules go to -Scope AllUsers, under \$env:ProgramFiles\\WindowsPowerShell\\Modules, where the DSC Local Configuration Manager running as SYSTEM searches. The install uses Install-PSResource (PSResourceGet) and falls back to Install-Module (PowerShellGet v2) where PSResourceGet is absent; -Source picks the repository for both, and PSGallery is used when it is omitted. Before discovering what is missing, Test-StigAuditHost refuses a host other than 64-bit Windows PowerShell 5.1.

Install is opt-in and High impact: it asks once through \$PSCmdlet.ShouldProcess, so -WhatIf installs nothing and -Confirm:\$false installs without a prompt. A missing prerequisite that install cannot fix (administrator elevation, a stopped WinRM service, a machine execution policy, or a shadowing PowerSTIG copy) is refused before anything is installed. After installing, it checks again with Get-StigMissingPrerequisite and stops naming anything still missing.

## Syntax

```powershell
Install-StigPrerequisite [[-Source] <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -Source

Name of a registered PSResourceGet or PowerShellGet repository to install from, such as an offline repository. Empty (the default) uses PSGallery. The Install-Module fallback checks that this repository is registered; it never registers one.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Install-StigPrerequisite
```

Installs the missing PowerSTIG prerequisites, asking for confirmation first.

### Example 2

```powershell
Install-StigPrerequisite -Source LocalPsRepo -Confirm:$false
```

Installs the missing prerequisites from LocalPsRepo without a prompt.

### Example 3

```powershell
Install-StigPrerequisite -WhatIf
```

Previews the install and installs nothing.

## Notes

Part of the DisaStig module. Needs an elevated 64-bit Windows PowerShell 5.1 session and, for the default source, access to the PowerShell Gallery. Windows PowerShell 5.1 does not ship PSResourceGet, so the Install-Module fallback needs NuGet provider 2.8.5.201 or later and the named repository already installed; it never bootstraps NuGet or registers a repository. Logs what it installs to the support logs folder. Vmware.vSphereDsc is not in the PowerSTIG 4.30.0 manifest RequiredModules; it is a package-level dependency the repository resolves when PowerSTIG itself is installed, so this helper does not install it by name, and an offline repository must contain the full package dependency closure.
