<#
.SYNOPSIS
    Creates "Manage Distribution Lists" shortcuts that open the Active Directory Find dialog.

.DESCRIPTION
    Deletes any existing "Manage Distribution Lists.lnk" and "DSQuery.lnk" from the Public
    desktop ($env:PUBLIC\Desktop) and the all-users Start Menu
    ($env:ProgramData\Microsoft\Windows\Start Menu\Programs), then creates
    "Manage Distribution Lists.lnk" in both places. Each shortcut runs
    %SYSTEMROOT%\System32\rundll32.exe with the arguments "dsquery,OpenQueryWindow"
    (the Find Users, Contacts, and Groups dialog) and uses icon 74 of
    c:\windows\system32\imageres.dll. The name, target, arguments and icon are the defaults of
    the parameters of Install-DistributionListShortcut, the function that does the work. If saving a
    shortcut fails, the error record is written to the output; otherwise the script produces no
    output.

.EXAMPLE
    & '.\DSQuery Shortcut.ps1'

    Replaces the old DSQuery shortcuts with "Manage Distribution Lists" shortcuts for all
    users.

.NOTES
    Requires administrator rights (writes to the Public desktop and the all-users Start
    Menu). The dialog is only useful on a domain-joined computer. Uses the WScript.Shell
    COM object, so Windows only. The shortcut dependency is the Windows Script Host COM
    object model (WScript.Shell), not the VBScript engine; verified with the VBScript
    feature removed on Windows Server 2025, build 26100.33828.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/DSQuery-Shortcut/
#>

[CmdletBinding()]
param ()

function Install-DistributionListShortcut {
    <#
    .SYNOPSIS
        Replaces the old DSQuery shortcuts with all-users shortcuts that open the Active Directory Find dialog.

    .DESCRIPTION
        Deletes the old shortcuts from the Public desktop and the all-users Start Menu, then
        creates the shortcut in both places. A shortcut that fails to save is written to the
        output as an error record; otherwise nothing is output.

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
    [CmdletBinding()]
    param (
        [string]$Program = '%SYSTEMROOT%\System32\rundll32.exe',
        [string]$Arguments = ' dsquery,OpenQueryWindow',
        [string]$Icon = 'c:\windows\system32\imageres.dll,74',
        [string]$ShortcutName = 'Manage Distribution Lists'
    )

    $pubDesktop = "$env:PUBLIC" + '\Desktop'
    $startMenuPath = "$env:ProgramData" + '\Microsoft\Windows\Start Menu\Programs'
    $oldIcons = @("$pubDesktop\$ShortcutName.lnk", "$startMenuPath\$ShortcutName.lnk",
        "$startMenuPath\DSQuery.lnk", "$pubDesktop\DSQuery.lnk")

    #Remove Existing Icons
    # An old icon that is not there is the normal case, so a failed delete is not an error.
    ForEach ($oldIcon in $oldIcons) { Remove-Item -Force -LiteralPath $oldIcon -ErrorAction SilentlyContinue }

    $wshShell = New-Object -ComObject WScript.Shell

    #Create All User Desktop Shortcut
    $dShortcut = $wshShell.CreateShortcut("$pubDesktop\$ShortcutName.lnk")
    $dShortcut.TargetPath = "$Program"
    $dShortcut.Arguments = "$Arguments"
    $dShortcut.IconLocation = "$Icon"
    Try { $dShortcut.Save() }
    Catch { $_ }

    #Create All User Start Menu Shortcut
    $sShortcut = $wshShell.CreateShortcut("$startMenuPath\$ShortcutName.lnk")
    $sShortcut.TargetPath = "$Program"
    $sShortcut.Arguments = "$Arguments"
    $sShortcut.IconLocation = "$Icon"
    Try { $sShortcut.Save() }
    Catch { $_ }
}

Install-DistributionListShortcut
