#Requires -Version 7.0

<#
.SYNOPSIS
    Restarts the DLO (Desktop and Laptop Option) backup client and clears the current user's DLO settings.

.DESCRIPTION
    In order, the script:

    1. Stops the DLOChangeJournalSvc service with -Force. If that fails, it terminates
       every DLOChangeLogSvcu.exe process through Win32_Process.
    2. Terminates every DLOClientu.exe process (for all users) through Win32_Process.
    3. Deletes every DLO folder one level under the current user's
       $env:LOCALAPPDATA (the path $env:LOCALAPPDATA\*\DLO), recursively and with
       -Force.
    4. Starts DLOChangeJournalSvc.
    5. Starts DloClientu.exe with the argument -u, from the first match of
       $env:SystemDrive\Program Files*\*\*DLO\DLO\DloClientu.exe after sorting by
       VersionInfo.

    Terminate calls write their result objects to the output.

    Supports -WhatIf and -Confirm: the whole restart is one confirmed operation.

.EXAMPLE
    .\Restart-DLO.ps1

    Run from an elevated prompt in the affected user's session: resets that user's
    DLO settings and restarts DLO.

.NOTES
    Requires administrator rights (stops a service and other users' processes) and the
    DLO client installed (Get-Service writes an error if DLOChangeJournalSvc does not
    exist).
    Deletes user settings, so run it as the user whose DLO profile should be reset.
    Uses the CIM cmdlets; requires PowerShell 7.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Restart-DLO/
#>

[CmdletBinding(SupportsShouldProcess)]
param ()

Set-StrictMode -Version 3.0

function Invoke-DloProcessTerminate {
    <#
    .SYNOPSIS
        Terminates one process through Win32_Process.Terminate.

    .DESCRIPTION
        The CIM call lives in its own function so tests can replace it: on Windows the real
        Invoke-CimMethod requires a CimInstance, which cannot be mocked with a plain object,
        while this wrapper takes the process untyped.
    #>
    [cmdletbinding()]
    param(
        $Process
    )
    Invoke-CimMethod -InputObject $Process -MethodName Terminate -Confirm:$false
}

function Invoke-DloProcessStop {
    <#
    .SYNOPSIS
        Terminates every process with the given image name.
    #>
    [cmdletbinding()]
    param(
        $ProcessName
    )
    $processes = Get-CimInstance -ClassName Win32_Process -Filter "name='$ProcessName'"
    foreach ($process in $processes) {
        Invoke-DloProcessTerminate -Process $process
    }
}

function Invoke-DloRestart {
    <#
    .SYNOPSIS
        Stops DLO, deletes the current user's DLO settings and starts DLO again.

    .DESCRIPTION
        Does the five steps listed in the help of the script, in that order.
        Supports -WhatIf and -Confirm: the whole restart is one confirmed operation.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param ()

    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess('DLO', 'stop the service, end its processes, delete this user''s DLO settings and start it again')
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
    if (-not $approved) { return }

    $dloClientExe = 'DLOClientu.exe'
    # Only for its error, which says that the service does not exist. The restart goes on.
    $null = Get-Service -Name DLOChangeJournalSvc
    $dloServiceExe = 'DLOChangeLogSvcu.exe'
    $dloClient = Get-Item "$env:Systemdrive\Program Files*\*\*DLO\DLO\DloClientu.exe" | `
            Sort-Object VersionInfo -Descending | Select-Object -First 1
    $dloClientArguments = '-u'

    #Stop DLO Service
    try {
        Stop-Service -Name 'DLOChangeJournalSvc' -Force -ErrorAction Stop -Confirm:$false
    } catch {
        Invoke-DloProcessStop -ProcessName $dloServiceExe
    }

    #Stop DLO Client
    Invoke-DloProcessStop -ProcessName $dloClientExe

    #Clean Out DLO User Settings
    # pattern-ok: nested-confirm the whole restart is gated by the ShouldProcess at the top of Invoke-DloRestart
    Get-Item -Path "\\?\$Env:LOCALAPPDATA\*\DLO" | Remove-Item -Recurse -Force -Confirm:$false

    #Start DLO Service
    Start-Service -Name 'DLOChangeJournalSvc' -Confirm:$false

    #Start DLO Client
    Start-Process -FilePath $dloClient -ArgumentList $dloClientArguments -Confirm:$false
}

# In a try, so that a refusal in the function ends the run: outside a try, a throw does not
# stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
try { Invoke-DloRestart } catch { $PSCmdlet.ThrowTerminatingError($_) }
