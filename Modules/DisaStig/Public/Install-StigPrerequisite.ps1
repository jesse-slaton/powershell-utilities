#Requires -Version 5.1

<#
.SYNOPSIS
    Defines Install-StigPrerequisite, the DisaStig helper that installs the PowerSTIG prerequisites.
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

function Install-StigPrerequisite {
    <#
    .SYNOPSIS
        Installs PowerSTIG 4.30.0 and its required modules into the machine module folder.

    .DESCRIPTION
        Lists the missing PowerSTIG prerequisites with Get-StigMissingPrerequisite. When anything is
        missing, it installs PowerSTIG 4.30.0 first (its package metadata pulls the DSC dependency
        closure) and then each required module still missing after that, at the exact versions in the
        PowerSTIG 4.30.0 manifest. Modules go to -Scope AllUsers, under
        $env:ProgramFiles\WindowsPowerShell\Modules, where the DSC Local Configuration Manager running
        as SYSTEM searches. The install uses Install-PSResource (PSResourceGet) and falls back to
        Install-Module (PowerShellGet v2) where PSResourceGet is absent; -Source picks the
        repository for both, and PSGallery is used when it is omitted. Before discovering what is
        missing, Test-StigAuditHost refuses a host other than 64-bit Windows PowerShell 5.1.

        Install is opt-in and High impact: it asks once through $PSCmdlet.ShouldProcess, so -WhatIf
        installs nothing and -Confirm:$false installs without a prompt. A missing prerequisite that
        install cannot fix (administrator elevation, a stopped WinRM service, a machine execution
        policy, or a shadowing PowerSTIG copy) is refused before anything is installed. After
        installing, it checks again with Get-StigMissingPrerequisite and stops naming anything still
        missing.

    .PARAMETER Source
        Name of a registered PSResourceGet or PowerShellGet repository to install from, such as an
        offline repository. Empty (the default) uses PSGallery. The Install-Module fallback
        checks that this repository is registered; it never registers one.

    .EXAMPLE
        Install-StigPrerequisite

        Installs the missing PowerSTIG prerequisites, asking for confirmation first.

    .EXAMPLE
        Install-StigPrerequisite -Source LocalPsRepo -Confirm:$false

        Installs the missing prerequisites from LocalPsRepo without a prompt.

    .EXAMPLE
        Install-StigPrerequisite -WhatIf

        Previews the install and installs nothing.

    .NOTES
        Part of the DisaStig module. Needs an elevated 64-bit Windows PowerShell 5.1 session and, for
        the default source, access to the PowerShell Gallery. Windows PowerShell 5.1 does not ship
        PSResourceGet, so the Install-Module fallback needs NuGet provider 2.8.5.201 or later and the
        named repository already installed; it never bootstraps NuGet or registers a repository.
        Logs what it installs to the support logs folder. Vmware.vSphereDsc is not in the PowerSTIG
        4.30.0 manifest RequiredModules; it is a package-level dependency the repository resolves
        when PowerSTIG itself is installed, so this helper does not install it by name, and an
        offline repository must contain the full package dependency closure.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/DisaStig/Install-StigPrerequisite/
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [string]$Source
    )

    Test-StigAuditHost
    $missing = @(Get-StigMissingPrerequisite)
    # Elevation, WinRM, the machine execution policy and a shadowing PowerSTIG copy are conditions
    # installing a module cannot fix; refuse them before changing anything.
    $blockers = @($missing | Where-Object {
            $_ -like 'Administrator elevation*' -or
            $_ -like 'WinRM service*' -or
            $_ -like 'Machine execution policy*' -or
            $_ -like 'PowerSTIG 4.30.0 only in*' -or
            $_ -like 'PowerSTIG 4.30.0 (found outside*'
        })
    if ($blockers.Count -gt 0) {
        $message = 'Cannot install the missing prerequisites because this needs a change install cannot make: ' + ($blockers -join '; ')
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'StigPrerequisiteBlocker', [System.Management.Automation.ErrorCategory]::InvalidOperation, $null))
    }

    $toInstall = @(Get-StigMissingModule)
    if ($toInstall.Count -eq 0) { return }

    $target = 'PowerSTIG 4.30.0 and its required modules'
    if ($toInstall.Count -eq 1) { $target = "$($toInstall[0].Name) $($toInstall[0].Version)" }
    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($target, 'Install the missing PowerSTIG prerequisites')
    } catch {
        $message = "The prerequisites were not installed because the confirmation prompt failed: $($_.Exception.Message)"
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'StigPrerequisiteConfirmationFailed', [System.Management.Automation.ErrorCategory]::InvalidOperation, $_.Exception))
    }
    if (-not $approved) { return }

    $powerStig = @($toInstall | Where-Object { $_.Name -eq 'PowerSTIG' })
    if ($powerStig.Count -gt 0) {
        # Install PowerSTIG first so the repository resolves its package-level dependencies.
        Invoke-StigModuleInstall -Name 'PowerSTIG' -Version '4.30.0' -Source $Source
    }
    # Re-read: PowerSTIG's install may have satisfied some of the fixed module versions. PowerSTIG
    # itself is not retried here; if it is still missing, the final check reports it.
    foreach ($required in @(Get-StigMissingModule | Where-Object { $_.Name -ne 'PowerSTIG' })) {
        Invoke-StigModuleInstall -Name $required.Name -Version $required.Version -Source $Source
    }

    $remaining = @(Get-StigMissingPrerequisite)
    if ($remaining.Count -gt 0) {
        $message = 'PowerSTIG prerequisites were installed, but these are still missing: ' + ($remaining -join '; ')
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'StigPrerequisiteIncomplete', [System.Management.Automation.ErrorCategory]::InvalidOperation, $null))
    }
}
