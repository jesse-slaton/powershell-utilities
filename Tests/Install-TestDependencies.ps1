<#
.SYNOPSIS
    Installs the pinned Pester, PSScriptAnalyzer and InvokeBuild versions used by this test suite.

.DESCRIPTION
    Installs Pester, PSScriptAnalyzer and InvokeBuild for the current user from the PowerShell
    Gallery unless the pinned versions are already present. CI runs this before it calls the
    Invoke-Build tasks in .build.ps1, so local and CI runs use the same versions. The build file
    reads the Pester and PSScriptAnalyzer pins from the parameter defaults below.

    Installs with Install-PSResource (PSResourceGet), which ships with PowerShell 7.4 and
    later. A host without it stops with an error naming the module; there is no
    Install-Module fallback (Windows PowerShell 5.1 is no longer supported, #145).

.PARAMETER PesterVersion
    Pester version to install. The suite uses Pester 5 syntax.

.PARAMETER ScriptAnalyzerVersion
    PSScriptAnalyzer version to install.

.PARAMETER InvokeBuildVersion
    InvokeBuild version to install. It runs the tasks in .build.ps1.

.EXAMPLE
    ./Tests/Install-TestDependencies.ps1

    Installs the pinned versions if they are missing.

.EXAMPLE
    ./Tests/Install-TestDependencies.ps1 -PesterVersion 5.7.1

    Installs a different Pester 5 release, for example to try an upgrade.

.NOTES
    Needs network access to the PowerShell Gallery. Installs to the CurrentUser scope,
    so no admin rights are required. PowerShell 7.0 to 7.3 need the
    Microsoft.PowerShell.PSResourceGet module installed first, or an upgrade to 7.4+.
#>
[CmdletBinding()]
param(
    [version]$PesterVersion = '5.6.1',
    [version]$ScriptAnalyzerVersion = '1.23.0',
    [version]$InvokeBuildVersion = '5.14.23'
)

Set-StrictMode -Version 3.0

# No session-wide $ErrorActionPreference: the script is also dot-sourced, and a Stop set
# here would leak into the caller's Pester run (CI runs the suite with the default
# Continue). Each call that must stop on failure says so with -ErrorAction Stop.

# PSResourceGet only. It arrives with PowerShell 7.4; a host without it stops with an error
# naming the module, rather than silently using a different installer. Resolved only when a
# pinned module is actually missing, so an up-to-date host needs neither.
function Get-TestDependencyInstaller {
    # A missing Install-PSResource is the expected case, reported by the else below.
    if (Get-Command -Name Install-PSResource -ErrorAction SilentlyContinue) {
        'Install-PSResource'
    } else {
        throw "Install-PSResource is not available in PowerShell $($PSVersionTable.PSVersion). Install the Microsoft.PowerShell.PSResourceGet module or upgrade to PowerShell 7.4 or later."
    }
}
$testDependencyInstaller = $null

foreach ($module in @(
        @{ Name = 'Pester'; Version = $PesterVersion }
        @{ Name = 'PSScriptAnalyzer'; Version = $ScriptAnalyzerVersion }
        @{ Name = 'InvokeBuild'; Version = $InvokeBuildVersion }
    )) {
    if (Get-Module -ListAvailable -Name $module.Name | Where-Object { $_.Version -eq $module.Version }) {
        Write-Information -MessageData "$($module.Name) $($module.Version) already installed" -InformationAction Continue
        continue
    }
    if (-not $testDependencyInstaller) {
        $testDependencyInstaller = Get-TestDependencyInstaller
    }
    Write-Information -MessageData "Installing $($module.Name) $($module.Version) with $testDependencyInstaller" -InformationAction Continue
    # -Repository PSGallery: without it the command takes the first match from any registered
    # repository, so a pinned version could come from a different source.
    # An exact -Version installs that version only.
    Install-PSResource -Name $module.Name -Version $module.Version.ToString() -Repository PSGallery -Scope CurrentUser -TrustRepository -AcceptLicense -Quiet -ErrorAction Stop
}

# Load the pinned versions into this session so a dot-sourced run (. ./Tests/Install-TestDependencies.ps1)
# uses them instead of whichever version autoloads first. The Test task in .build.ps1 imports them again.
foreach ($module in @(
        @{ Name = 'Pester'; Version = $PesterVersion }
        @{ Name = 'PSScriptAnalyzer'; Version = $ScriptAnalyzerVersion }
        @{ Name = 'InvokeBuild'; Version = $InvokeBuildVersion }
    )) {
    Get-Module -Name $module.Name | Where-Object { $_.Version -ne $module.Version } | Remove-Module -Force -ErrorAction Stop
    Import-Module -Name $module.Name -RequiredVersion $module.Version -Force -Global -ErrorAction Stop
}
