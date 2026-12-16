#Requires -Version 7.0

<#
.SYNOPSIS
    Runs the Tableau Desktop uninstaller passed as the first argument, silently.

.DESCRIPTION
    URL-decodes the first positional argument (the uninstaller path, optionally followed
    by ' /modify'), removes ' /modify' from it, and starts that file with the arguments
    '/uninstall /quiet' in a hidden window, waiting for it to finish.

    Exit codes 0, 1605 and 3010 mean the uninstall succeeded; the script writes a success
    line. Any other exit code, or a start that failed before a process ran, writes an
    error and calls $Host.SetShouldExit(1) so the host exits with code 1.

    Supports -WhatIf and -Confirm: the whole uninstall is one confirmed operation.

.PARAMETER UninstallString
    The uninstaller path, optionally followed by ' /modify'. Passed positionally, as in
    .\RemoveTableauDesktop.ps1 '<UninstallString>'.

.EXAMPLE
    .\RemoveTableauDesktop.ps1 '<UninstallString>'

    Runs the given uninstaller with '/uninstall /quiet' after removing a trailing
    ' /modify'.

.EXAMPLE
    .\RemoveTableauDesktop.ps1 -UninstallString '<UninstallString>' -WhatIf

    Shows which uninstaller would run without starting it.

.NOTES
    Requires administrator rights. The argument must be only the uninstaller path,
    optionally followed by ' /modify'; any quotes or other arguments in it become part of
    the path passed to Start-Process.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Application/RemoveTableauDesktop/
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Position = 0, Mandatory)]
    [string]$UninstallString
)

Set-StrictMode -Version 3.0

function Invoke-TableauDesktopFailure {
    <#
    .SYNOPSIS
        Tells the host to exit with code 1 after a failed uninstall.
    #>
    $Host.SetShouldExit(1)
}

function Remove-TableauDesktop {
    <#
    .SYNOPSIS
        Runs the Tableau Desktop uninstaller, silently.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Position = 0, Mandatory)]
        [string]$UninstallString
    )

    try {
        if (-not $PSCmdlet.ShouldProcess($UninstallString, 'run the Tableau Desktop uninstaller silently')) {
            return
        }
    } catch {
        # A non-interactive -Confirm cannot prompt; report it and change nothing.
        Write-Error -ErrorRecord $_
        return
    }

    $uninstallerPath = [System.Uri]::UnescapeDataString($UninstallString).Replace(' /modify', '')
    $arguments = '/uninstall /quiet'

    # The errors below use -ErrorAction Continue so that a caller with $ErrorActionPreference = 'Stop'
    # still reaches the failure exit code.
    $uninstaller = $null
    $startError = ''
    try {
        $uninstaller = Start-Process -FilePath $uninstallerPath -ArgumentList $arguments -WindowStyle Hidden -Wait -ErrorAction Stop -PassThru -Confirm:$false
    } catch {
        $startError = " $($_.Exception.Message)"
    }

    if ($null -eq $uninstaller) {
        Write-Error -Message "The Tableau Desktop uninstaller could not be started.$startError" -ErrorAction Continue
        Invoke-TableauDesktopFailure
        return
    }

    if ($uninstaller.ExitCode -in 0, 1605, 3010) {
        Write-Output 'Removed Tableau Desktop'
    } else {
        Write-Error -Message "The Tableau Desktop uninstaller failed with exit code $($uninstaller.ExitCode)." -ErrorAction Continue
        Invoke-TableauDesktopFailure
    }
}

Remove-TableauDesktop -UninstallString $UninstallString
