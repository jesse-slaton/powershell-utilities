#Requires -Version 7.0

<#
.SYNOPSIS
    Removes the Windows Update (WSUS) policy settings and restarts the Windows Update service.

.DESCRIPTION
    The script defines the Remove-WSUSSettings function and then calls it, so running the
    file applies the change directly.

    Remove-WSUSSettings stops the wuauserv service (it stops if this fails), removes the
    WUServer and WUStatusServer values, then deletes the whole
    HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate key recursively. That also
    removes every other Windows Update policy under it, including the AU subkey. It then
    sets wuauserv to Automatic startup and starts it. Produces no output on success.

    Supports -WhatIf and -Confirm: the whole change is one confirmed operation.

    If the settings come from Group Policy, the next policy refresh writes them back.

.EXAMPLE
    .\RemoveWSUSSettings.ps1

    Points the computer back at Windows Update instead of the configured WSUS server.

.NOTES
    Requires administrator rights. Changes system configuration.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/RemoveWSUSSettings/
#>

[CmdletBinding(SupportsShouldProcess)]
param ()

Set-StrictMode -Version 3.0

function Remove-WSUSSettings {
    <#
    .SYNOPSIS
        Removes the Windows Update (WSUS) policy settings and restarts the Windows Update service.

    .DESCRIPTION
        Does the steps listed in the help of the script, in that order.
        Supports -WhatIf and -Confirm: the whole change is one confirmed operation.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param ()

    try {
        if (-not $PSCmdlet.ShouldProcess('wuauserv', 'stop the Windows Update service, remove the WSUS policy settings and start it again')) {
            return
        }
    } catch {
        # A non-interactive -Confirm cannot prompt; report it and change nothing.
        Write-Error -ErrorRecord $_
        return
    }

    # -Confirm was answered above, so every command below passes -Confirm:$false. Otherwise each
    # would prompt again, and declining one would leave the change half done.

    # Stop the Windows Update service
    Stop-Service -Name wuauserv -Confirm:$false -ErrorAction Stop

    # Delete the registry keys. Each value and the key are absent when the WSUS policy was
    # never set, which is not an error.
    $policyKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    Remove-ItemProperty -Path $policyKey -Name 'WUServer' -Confirm:$false -ErrorAction SilentlyContinue # absent when the policy was never set
    Remove-ItemProperty -Path $policyKey -Name 'WUStatusServer' -Confirm:$false -ErrorAction SilentlyContinue # absent when the policy was never set
    # pattern-ok: nested-confirm the whole change is gated by the ShouldProcess at the top of Remove-WSUSSettings
    Remove-Item -LiteralPath $policyKey -Recurse -Confirm:$false -ErrorAction SilentlyContinue # absent when the policy was never set

    # Reset the Windows Update service
    Set-Service -Name wuauserv -StartupType Automatic -Confirm:$false -ErrorAction SilentlyContinue # best effort: the start below reports a service that cannot run
    Start-Service -Name wuauserv -Confirm:$false -ErrorAction Stop
}

Remove-WSUSSettings
