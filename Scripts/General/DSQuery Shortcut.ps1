<#
.SYNOPSIS
    Creates "Manage Distribution Lists" shortcuts that open the Active Directory Find dialog.

.DESCRIPTION
    Creates "Manage Distribution Lists.lnk" on the Public desktop ($env:PUBLIC\Desktop) and in
    the all-users Start Menu ($env:ProgramData\Microsoft\Windows\Start Menu\Programs), over an
    existing one, and then deletes "DSQuery.lnk" from both places. Each shortcut runs
    %SYSTEMROOT%\System32\rundll32.exe with the arguments "dsquery,OpenQueryWindow"
    (the Find Users, Contacts, and Groups dialog) and uses icon 74 of
    c:\windows\system32\imageres.dll. The name, target, arguments and icon are the defaults of
    the parameters of Install-DistributionListShortcut, the function that does the work. If
    saving or deleting a shortcut fails, the script writes an error and goes on with the others.
    The old shortcuts in a folder stay when the new one cannot be saved there.
    With -ErrorAction Stop a local run stops there; a target finishes its work first, and then the
    error stops the run here. An old shortcut that is not there is not an error. The script
    produces no output.

    Supports -WhatIf and -Confirm: the whole change is one confirmed operation, and nothing
    is deleted or written when the answer is no.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same function on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget). The Public desktop and Start Menu paths are read from
    $env:PUBLIC and $env:ProgramData on the target, not on this computer. A target that
    cannot be reached writes an error and the others still run.
    An error that would stop a local run is written as an error for that target;
    -ErrorAction Stop makes it stop the run.
    -WhatIf and -Confirm apply to each target: the preview or question names the target.

.PARAMETER ComputerName
    The computers to change over WinRM, or over SSH with -SSHTransport.

.PARAMETER Credential
    The account for the WinRM connection. Defaults to the current user.

.PARAMETER Port
    The port for the WinRM or SSH connection. Defaults to the transport's default port.

.PARAMETER UseSSL
    Connects over WinRM with HTTPS.

.PARAMETER ConfigurationName
    The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7,
    the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7, because
    this script needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

.PARAMETER HostName
    The computers to change over SSH. Each may be written user@host.

.PARAMETER SSHTransport
    With -ComputerName, connects over SSH instead of WinRM.

.PARAMETER UserName
    The account for the SSH connection. Defaults to the current user.

.PARAMETER KeyFilePath
    The private key file for the SSH connection.

.PARAMETER Subsystem
    The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

.PARAMETER Session
    Sessions you opened with New-PSSession. They are used as they are and left open.

.PARAMETER ThrottleLimit
    The most targets to connect to and run on at once. Defaults to 32.

.EXAMPLE
    & '.\DSQuery Shortcut.ps1'

    Replaces the old DSQuery shortcuts with "Manage Distribution Lists" shortcuts for all
    users.

.EXAMPLE
    & '.\DSQuery Shortcut.ps1' -ComputerName PC01, PC02 -Credential (Get-Credential)

    Creates the shortcuts on PC01 and PC02 over WinRM.

.EXAMPLE
    & '.\DSQuery Shortcut.ps1' -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf

    Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7
    here and on PC01.

.NOTES
    Requires administrator rights (writes to the Public desktop and the all-users Start
    Menu). The dialog is only useful on a domain-joined computer. Uses the WScript.Shell
    COM object, so Windows only. The shortcut dependency is the Windows Script Host COM
    object model (WScript.Shell), not the VBScript engine; verified with the VBScript
    feature removed on Windows Server 2025, build 26100.33828.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/DSQuery-Shortcut/
#>

#Requires -Version 7.0
[CmdletBinding(DefaultParameterSetName = 'Local', SupportsShouldProcess)]
param (
    [Parameter(Mandatory, ParameterSetName = 'ComputerName')]
    [Parameter(Mandatory, ParameterSetName = 'SSHComputerName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$ComputerName,

    [Parameter(ParameterSetName = 'ComputerName')]
    [pscredential]$Credential,

    [Parameter(ParameterSetName = 'ComputerName')]
    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateRange(1, 65535)]
    [int]$Port,

    [Parameter(ParameterSetName = 'ComputerName')]
    [switch]$UseSSL,

    [Parameter(ParameterSetName = 'ComputerName')]
    [ValidateNotNullOrEmpty()]
    [string]$ConfigurationName,

    [Parameter(Mandatory, ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$HostName,

    [Parameter(Mandatory, ParameterSetName = 'SSHComputerName')]
    [switch]$SSHTransport,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$UserName,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$KeyFilePath,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$Subsystem,

    [Parameter(Mandatory, ParameterSetName = 'Session')]
    [ValidateNotNullOrEmpty()]
    [System.Management.Automation.Runspaces.PSSession[]]$Session,

    [Parameter(ParameterSetName = 'ComputerName')]
    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [Parameter(ParameterSetName = 'Session')]
    [ValidateRange(1, 2147483647)]
    [int]$ThrottleLimit
)

Set-StrictMode -Version 3.0

function Move-Shortcut {
    <#
    .SYNOPSIS
        Moves a file over another one in a single step, so the old file is never missing.
    #>
    param (
        [string]$Path,
        [string]$Destination
    )
    [IO.File]::Move($Path, $Destination, $true)
}

function Install-DistributionListShortcut {
    <#
    .SYNOPSIS
        Replaces the old DSQuery shortcuts with all-users shortcuts that open the Active Directory Find dialog.

    .DESCRIPTION
        Creates the shortcut on the Public desktop and in the all-users Start Menu, over an
        existing one, and then deletes DSQuery.lnk from each folder that has the new shortcut.
        A shortcut that cannot be saved or deleted writes an error and the others are still
        handled. Nothing is output. Supports -WhatIf and -Confirm: the whole change is one
        confirmed operation.

    .PARAMETER Program
        Shortcut program path. Environment variables are allowed.

    .PARAMETER Arguments
        Shortcut arguments. Use an empty string when none are needed.

    .PARAMETER Icon
        Shortcut icon: a .ico, .icl, .exe or .dll that is on the PATH or given by full path,
        and an icon index.

    .PARAMETER ShortcutName
        Name of the shortcut, without .lnk. Spaces are allowed.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [string]$Program = '%SYSTEMROOT%\System32\rundll32.exe',
        [string]$Arguments = ' dsquery,OpenQueryWindow',
        [string]$Icon = 'c:\windows\system32\imageres.dll,74',
        [string]$ShortcutName = 'Manage Distribution Lists'
    )

    # With several remote targets, the preview and the question have to say which one they mean.
    $changeTarget = 'the Public desktop and the all-users Start Menu'
    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget = "the Public desktop and the all-users Start Menu on $([Environment]::MachineName)" }
    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($changeTarget, 'replace the DSQuery shortcuts with Manage Distribution Lists shortcuts')
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end the function.
    if (-not $approved) { return }

    $pubDesktop = "$env:PUBLIC" + '\Desktop'
    $startMenuPath = "$env:ProgramData" + '\Microsoft\Windows\Start Menu\Programs'

    # Created before anything is changed, so a computer without it keeps its old shortcuts.
    $wshShell = New-Object -ComObject WScript.Shell -ErrorAction Stop

    $replacedIn = @(
        foreach ($folder in $pubDesktop, $startMenuPath) {
            # Saved beside the old shortcut and then moved over it, so a failure leaves the old one.
            # The same folder, because a file moved from elsewhere would keep the permissions it had there.
            $newPath = "$folder\$([guid]::NewGuid()).lnk"
            try {
                $shortcut = $wshShell.CreateShortcut($newPath)
                $shortcut.TargetPath = "$Program"
                $shortcut.Arguments = "$Arguments"
                $shortcut.IconLocation = "$Icon"
                $null = $shortcut.Save()
                Move-Shortcut -Path $newPath -Destination "$folder\$ShortcutName.lnk"
                $folder
            } catch {
                # The error of a failed move does not name the file.
                Write-Error -Message "The shortcut '$folder\$ShortcutName.lnk' could not be replaced. $($_.Exception.Message)"
            } finally {
                # Still there only when the move did not happen.
                # pattern-ok: nested-confirm the whole change is gated by the ShouldProcess at the top of Install-DistributionListShortcut
                if (Test-Path -LiteralPath $newPath) { Remove-Item -Force -LiteralPath $newPath -ErrorAction Continue -Confirm:$false }
            }
        }
    )

    # The DSQuery shortcuts go last, and only where the new shortcut is in place.
    if ($ShortcutName -eq 'DSQuery') { return }
    foreach ($folder in $replacedIn) {
        try {
            # pattern-ok: nested-confirm the whole change is gated by the ShouldProcess at the top of Install-DistributionListShortcut
            Remove-Item -Force -LiteralPath "$folder\DSQuery.lnk" -ErrorAction Stop -Confirm:$false
        } catch [System.Management.Automation.ItemNotFoundException] {
            Write-Verbose "There is no old shortcut $folder\DSQuery.lnk."
        } catch {
            Write-Error -ErrorRecord $_
        }
    }
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # In a try, so that a refusal in the function ends the run: outside a try, a throw does not
    # stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
    try { Install-DistributionListShortcut } catch { $PSCmdlet.ThrowTerminatingError($_) }
} else {
    if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
        # This script requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
        # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
        $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
    }
    # The target receives the functions as text, so it needs nothing that exists only here.
    $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments)
Set-StrictMode -Version 3.0
function Move-Shortcut {${function:Move-Shortcut}}
function Install-DistributionListShortcut {${function:Install-DistributionListShortcut}}
Install-DistributionListShortcut @Arguments
"@)
    # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
    # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
    $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium' }
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
