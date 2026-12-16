# Get-StigMissingPrerequisite

<!-- Generated from the comment-based help in Modules/DisaStig/Public/Get-StigMissingPrerequisite.ps1. Edit the help there, not this page. -->

Lists every missing prerequisite of the PowerSTIG audit.

Module: [DisaStig](index.md). Source: [`Modules/DisaStig/Public/Get-StigMissingPrerequisite.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/DisaStig/Public/Get-StigMissingPrerequisite.ps1)

## Description

Returns one message per missing item: administrator elevation, a running WinRM service, a machine execution policy of RemoteSigned, Unrestricted or Bypass, and PowerSTIG 4.30.0 and each of its required modules at the exact version under \$env:ProgramFiles\\WindowsPowerShell\\Modules. Another PowerSTIG 4.30.0 copy on PSModulePath is reported too, because it would load first. Returns an empty list when nothing is missing.

## Syntax

```powershell
Get-StigMissingPrerequisite
```

## Examples

### Example 1

```powershell
Get-StigMissingPrerequisite
```

Lists what is missing, for example 'WinRM service (status Stopped)'.

## Notes

Part of the DisaStig module. Windows only. Reads only; installs and changes nothing.
