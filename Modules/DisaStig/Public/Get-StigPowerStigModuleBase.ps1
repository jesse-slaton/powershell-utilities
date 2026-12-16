#Requires -Version 5.1

<#
.SYNOPSIS
    Returns the folder of the PowerSTIG 4.30.0 copy under the machine module folder.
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

function Get-StigPowerStigModuleBase {
    <#
    .SYNOPSIS
        Returns the folder of the PowerSTIG 4.30.0 copy under the machine module folder.

    .DESCRIPTION
        Finds PowerSTIG 4.30.0 with Get-Module -ListAvailable and returns the ModuleBase of the first
        copy under $env:ProgramFiles\WindowsPowerShell\Modules. Throws when there is none.

    .EXAMPLE
        Get-StigPowerStigModuleBase

        Returns, for example, C:\Program Files\WindowsPowerShell\Modules\PowerSTIG\4.30.0.

    .NOTES
        Part of the DisaStig module. Reads only.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/DisaStig/Get-StigPowerStigModuleBase/
    #>
    $moduleRoot = Join-Path -Path $env:ProgramFiles -ChildPath 'WindowsPowerShell\Modules'
    $module = @(Get-Module -ListAvailable -Name PowerSTIG | Where-Object { $_.Version -eq [version]'4.30.0' -and (Test-StigModuleBaseUnderRoot -ModuleBase $_.ModuleBase -Root $moduleRoot) }) | Select-Object -First 1
    if ($null -eq $module) { throw "PowerSTIG 4.30.0 is not installed in $moduleRoot." }
    return [string]$module.ModuleBase
}
