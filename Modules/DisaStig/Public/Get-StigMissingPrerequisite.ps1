#Requires -Version 5.1

<#
.SYNOPSIS
    Lists every missing prerequisite of the PowerSTIG audit.
.DESCRIPTION
    DisaStig.psm1 dot-sources this file to define one exported function; the function body has the
    parameter help. Running the file on its own only defines the function.
.EXAMPLE
    Import-Module ./Modules/DisaStig/DisaStig.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Part of the DisaStig module. Windows PowerShell 5.1 (Desktop edition): the manifest
    declares Desktop, and Test-StigAuditHost enforces Windows PowerShell 5.1 at run time. Running
    the file changes nothing.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Get-StigMissingPrerequisite {
    <#
    .SYNOPSIS
        Lists every missing prerequisite of the PowerSTIG audit.

    .DESCRIPTION
        Returns one message per missing item: administrator elevation, a running WinRM service, a
        machine execution policy of RemoteSigned, Unrestricted or Bypass, and PowerSTIG 4.30.0 and each
        of its required modules at the exact version under $env:ProgramFiles\WindowsPowerShell\Modules.
        Another PowerSTIG 4.30.0 copy on PSModulePath is reported too, because it would load first.
        Returns an empty list when nothing is missing.

    .EXAMPLE
        Get-StigMissingPrerequisite

        Lists what is missing, for example 'WinRM service (status Stopped)'.

    .NOTES
        Part of the DisaStig module. Windows only. Reads only; installs and changes nothing.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/DisaStig/Get-StigMissingPrerequisite/
    #>
    $missing = @()
    if (-not (Test-StigAuditElevated)) { $missing += 'Administrator elevation (run Windows PowerShell 5.1 as Administrator)' }
    $winRm = $null
    try { $winRm = Get-Service -Name WinRM -ErrorAction Stop } catch { $missing += 'WinRM service (not installed)' }
    if ($null -ne $winRm -and $winRm.Status -ne 'Running') { $missing += "WinRM service (status $($winRm.Status))" }
    $machinePolicy = Get-StigMachineExecutionPolicy
    if (-not $machinePolicy.Policy) {
        $detail = $machinePolicy.Detail
        if (-not $detail) { $detail = 'no error detail from Get-ExecutionPolicy or Win32_OperatingSystem' }
        $missing += "Machine execution policy (could not be determined: $detail)"
    } elseif ($machinePolicy.Policy -notin @('RemoteSigned', 'Unrestricted', 'Bypass')) {
        if ($machinePolicy.Source -eq 'MachinePolicy') {
            $missing += "Machine execution policy $($machinePolicy.Policy) (MachinePolicy Group Policy); ask an administrator to set the computer execution policy GPO to RemoteSigned (Set-ExecutionPolicy -Scope LocalMachine cannot override Group Policy)"
        } else {
            $missing += "Machine execution policy $($machinePolicy.Policy) ($($machinePolicy.Source)); run Set-ExecutionPolicy -Scope LocalMachine RemoteSigned from an elevated 64-bit Windows PowerShell 5.1 session"
        }
    }
    $moduleRoot = Join-Path -Path $env:ProgramFiles -ChildPath 'WindowsPowerShell\Modules'
    $powerStig = @(Get-Module -ListAvailable -Name PowerSTIG)
    $exactPowerStig = @($powerStig | Where-Object { $_.Version -eq [version]'4.30.0' })
    if (@($exactPowerStig | Where-Object { Test-StigModuleBaseUnderRoot -ModuleBase $_.ModuleBase -Root $moduleRoot }).Count -eq 0) {
        if ($exactPowerStig.Count -gt 0) {
            $paths = @($exactPowerStig | ForEach-Object { [string]$_.ModuleBase }) -join ', '
            $missing += "PowerSTIG 4.30.0 (found outside ${moduleRoot}: $paths)"
        } else {
            $found = @($powerStig | ForEach-Object { $_.Version.ToString() }) -join ', '
            if ($found) { $missing += "PowerSTIG 4.30.0 (found: $found)" } else { $missing += 'PowerSTIG 4.30.0 (not installed)' }
        }
    } else {
        # Import-Module, Get-Stig and Import-DscResource resolve PowerSTIG by name, and a per-user
        # copy comes first on PSModulePath, so a second 4.30.0 copy would be loaded instead.
        $shadowing = @($exactPowerStig | Where-Object { -not (Test-StigModuleBaseUnderRoot -ModuleBase $_.ModuleBase -Root $moduleRoot) })
        if ($shadowing.Count -gt 0) {
            $paths = @($shadowing | ForEach-Object { [string]$_.ModuleBase }) -join ', '
            $missing += "PowerSTIG 4.30.0 only in ${moduleRoot} (another copy is at $paths; remove it so the audit cannot load it)"
        }
    }
    foreach ($required in Get-StigRequiredModule) {
        $installed = @(Get-Module -ListAvailable -Name $required.Name)
        $exact = @($installed | Where-Object { $_.Version -eq [version]$required.Version })
        if (@($exact | Where-Object { Test-StigModuleBaseUnderRoot -ModuleBase $_.ModuleBase -Root $moduleRoot }).Count -eq 0) {
            if ($exact.Count -gt 0) {
                $paths = @($exact | ForEach-Object { [string]$_.ModuleBase }) -join ', '
                $missing += "$($required.Name) $($required.Version) (found outside ${moduleRoot}: $paths)"
            } else {
                $found = @($installed | ForEach-Object { $_.Version.ToString() }) -join ', '
                if ($found) { $missing += "$($required.Name) $($required.Version) (found: $found)" } else { $missing += "$($required.Name) $($required.Version) (not installed)" }
            }
        }
    }
    return $missing
}
