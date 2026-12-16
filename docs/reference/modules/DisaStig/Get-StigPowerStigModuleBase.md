# Get-StigPowerStigModuleBase

<!-- Generated from the comment-based help in Modules/DisaStig/Public/Get-StigPowerStigModuleBase.ps1. Edit the help there, not this page. -->

Returns the folder of the PowerSTIG 4.30.0 copy under the machine module folder.

Module: [DisaStig](index.md). Source: [`Modules/DisaStig/Public/Get-StigPowerStigModuleBase.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/DisaStig/Public/Get-StigPowerStigModuleBase.ps1)

## Description

Finds PowerSTIG 4.30.0 with Get-Module -ListAvailable and returns the ModuleBase of the first copy under \$env:ProgramFiles\\WindowsPowerShell\\Modules. Throws when there is none.

## Syntax

```powershell
Get-StigPowerStigModuleBase
```

## Examples

### Example 1

```powershell
Get-StigPowerStigModuleBase
```

Returns, for example, C:\\Program Files\\WindowsPowerShell\\Modules\\PowerSTIG\\4.30.0.

## Notes

Part of the DisaStig module. Reads only.
