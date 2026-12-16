#Requires -Version 7.0

<#
.SYNOPSIS
    Defines Update-Modules, a function that updates installed PowerShell Gallery modules and removes older versions.

.DESCRIPTION
    Running the script only defines the Update-Modules function; dot-source it
    (. .\UpdatePSModules.ps1) to make the function available, then call it.

    Update-Modules returns with a warning unless the session is elevated. It lists the
    modules installed with Install-Module (Get-InstalledModule) that match -Name. For
    each one it compares the installed version with Find-Module and, when the gallery
    version is newer, runs Update-Module -Scope AllUsers -AcceptLicense -Force. It then
    uninstalls every installed version except the most recently published one. At the
    end it lists the modules whose version changed. Progress is written with Write-Host.

    The function's parameters are described in its own help (Get-Help Update-Modules,
    after dot-sourcing).

.EXAMPLE
    . .\UpdatePSModules.ps1
    Update-Modules

    Defines the function, then updates all installed gallery modules.

.EXAMPLE
    . .\UpdatePSModules.ps1
    Update-Modules -Name 'Az.*' -WhatIf

    Shows what would be updated and uninstalled for the Az modules without changing them.

.NOTES
    Update-Modules requires administrator rights, PowerShellGet (Get-InstalledModule,
    Find-Module, Update-Module) and internet access to the PowerShell Gallery. Only
    modules installed with Install-Module are processed.

    Under pwsh, PowerShellGet works on the PowerShell 7 module folders, so it does not
    see or update modules installed for Windows PowerShell.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/UpdatePSModules/
#>

# The comment-based help above describes this script, not the function below.
function Test-IsAdministrator {
    <#
    .SYNOPSIS
        Returns whether the current session is elevated.

    .DESCRIPTION
        Wrapped in its own function so tests can mock it; the Windows principal check
        cannot run on a non-Windows host.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/UpdatePSModules/
    #>
    [CmdletBinding()]
    param ()

    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] 'Administrator')
}

function Update-Modules {
    <#
    .SYNOPSIS
        Updates installed PowerShell Gallery modules and removes their older versions.

    .DESCRIPTION
        Returns with a warning unless the session is elevated. Lists the modules installed
        with Install-Module that match -Name, runs Update-Module -Scope AllUsers when the
        gallery has a newer version, then uninstalls every installed version except the
        most recently published one. Ends by listing the modules whose version changed. Supports -WhatIf and -Confirm for
        each update and uninstall; the gallery version check still runs under -WhatIf.

    .PARAMETER AllowPrerelease
        Passed to Update-Module (Uninstall-Module always gets -AllowPrerelease). The
        version check uses Find-Module without -AllowPrerelease, so an update runs only
        when a newer stable version exists.

    .PARAMETER Name
        Module name or wildcard to process. Default '*'. Accepts pipeline input by value
        and by property name; each piped name is processed in turn.

    .EXAMPLE
        Update-Modules -Name 'Az.*' -WhatIf

        Shows what would be updated and uninstalled for the Az modules without changing them.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/UpdatePSModules/
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [switch]$AllowPrerelease,
        [Parameter(ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [string]$Name = '*'
    )

    process {
        # Test admin privileges without using -Requires RunAsAdministrator,
        # which causes a nasty error message, if trying to load the function within a PS profile but without admin privileges
        if (-not (Test-IsAdministrator)) {
            Write-Warning ("Function {0} needs admin privileges. Break now." -f $MyInvocation.MyCommand)
            return
        }

        # Get all installed modules
        Write-Host ("Retrieving all installed modules ...") -ForegroundColor Green
        $CurrentModules = Get-InstalledModule -Name $Name -ErrorAction SilentlyContinue | Select-Object Name, Version | Sort-Object Name

        if (-not $CurrentModules) {
            Write-Host ("No modules found.") -ForegroundColor Gray
            return
        } else {
            $ModulesCount = $CurrentModules.Name.Count
            $DigitsLength = $ModulesCount.ToString().Length
            Write-Host ("{0} modules found." -f $ModulesCount) -ForegroundColor Gray
        }

        # Show status of AllowPrerelease Switch
        ''
        if ($AllowPrerelease) {
            Write-Host ("Updating installed modules to the latest PreRelease version ...") -ForegroundColor Green
        } else {
            Write-Host ("Updating installed modules to the latest Production version ...") -ForegroundColor Green
        }

        # Loop through the installed modules and update them if a newer version is available
        $i = 0
        foreach ($Module in $CurrentModules) {
            $i++
            $Counter = ("[{0,$DigitsLength}/{1,$DigitsLength}]" -f $i, $ModulesCount)
            $CounterLength = $Counter.Length
            Write-Host ('{0} Checking for updated version of module {1} ...' -f $Counter, $Module.Name) -ForegroundColor Green
            try {
                $latest = Find-Module $Module.Name -ErrorAction Stop
                if ([version]$Module.Version -lt [version]$latest.version) {
                    if ($PSCmdlet.ShouldProcess($Module.Name, "Update to version $($latest.Version)")) {
                        Update-Module -Name $Module.Name -AllowPrerelease:$AllowPrerelease -AcceptLicense -Scope:AllUsers -Force:$True -ErrorAction Stop -WhatIf:$false -Confirm:$false
                    }
                }
            } catch {
                Write-Host ("{0,$CounterLength} Error updating module {1}!" -f ' ', $Module.Name) -ForegroundColor Red
            }

            # Retrieve newest version number and remove old(er) version(s) if any
            $AllVersions = Get-InstalledModule -Name $Module.Name -AllVersions | Sort-Object PublishedDate -Descending
            $MostRecentVersion = $AllVersions[0].Version
            if ($AllVersions.Count -gt 1 ) {
                Foreach ($Version in $AllVersions) {
                    if ($Version.Version -ne $MostRecentVersion) {
                        try {
                            if ($PSCmdlet.ShouldProcess($Module.Name, "Uninstall version $($Version.Version)")) {
                                Write-Host ("{0,$CounterLength} Uninstalling previous version {1} of module {2} ..." -f ' ', $Version.Version, $Module.Name) -ForegroundColor Gray
                                Uninstall-Module -Name $Module.Name -RequiredVersion $Version.Version -Force:$True -ErrorAction Stop -AllowPrerelease -WhatIf:$false -Confirm:$false
                            }
                        } catch {
                            Write-Warning ("{0,$CounterLength} Error uninstalling previous version {1} of module {2}!" -f ' ', $Version.Version, $Module.Name)
                        }
                    }
                }
            }
        }

        # Get the new module versions for comparing them to to previous one if updated
        $NewModules = Get-InstalledModule -Name $Name | Select-Object Name, Version | Sort-Object Name
        if ($NewModules) {
            ''
            Write-Host ("List of updated modules:") -ForegroundColor Green
            $NoUpdatesFound = $true
            foreach ($Module in $NewModules) {
                $CurrentVersion = $CurrentModules | Where-Object Name -EQ $Module.Name
                if ($CurrentVersion.Version -notlike $Module.Version) {
                    $NoUpdatesFound = $false
                    Write-Host ("- Updated module {0} from version {1} to {2}" -f $Module.Name, $CurrentVersion.Version, $Module.Version) -ForegroundColor Green
                }
            }

            if ($NoUpdatesFound) {
                Write-Host ("No modules were updated.") -ForegroundColor Gray
            }
        }
    }
}
