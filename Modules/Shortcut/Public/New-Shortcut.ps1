function New-Shortcut {
    <#
    .SYNOPSIS
        Creates a Windows shortcut (.lnk) file.

    .DESCRIPTION
        Saves the shortcut to a new file in the same folder, then moves it into place in one
        step. When anything fails, the new file is removed and an existing shortcut stays as it
        was. An existing file is refused without -Force; -Force replaces it with a new shortcut,
        so settings this command does not offer, such as "Run as administrator", are not kept.
        The target does not have to exist. Supports -WhatIf and -Confirm.

    .PARAMETER LiteralPath
        The shortcut to create. The name ends in .lnk and the folder exists. Wildcards are not
        expanded.
    .PARAMETER TargetPath
        What the shortcut opens. Environment variables such as %SYSTEMROOT% are stored as
        written; use single quotes so that PowerShell leaves them alone.
    .PARAMETER Arguments
        The command line arguments for the target.
    .PARAMETER WorkingDirectory
        The folder the target starts in.
    .PARAMETER Description
        The comment shown for the shortcut.
    .PARAMETER IconPath
        The file that holds the icon.
    .PARAMETER IconIndex
        The number of the icon in IconPath.
    .PARAMETER WindowStyle
        Normal (default), Maximized or Minimized.
    .PARAMETER Hotkey
        The shortcut key: any of Ctrl, Alt and Shift, then a letter, digit or key name,
        joined with +, such as Ctrl+Alt+F.
    .PARAMETER Force
        Replace an existing file.
    .PARAMETER PassThru
        Return the new shortcut, as Get-Shortcut does.

    .EXAMPLE
        New-Shortcut -LiteralPath "$env:PUBLIC\Desktop\Notepad.lnk" -TargetPath '%SYSTEMROOT%\notepad.exe'

        Puts a Notepad shortcut on the desktop of all users.

    .EXAMPLE
        New-Shortcut -LiteralPath C:\Temp\Tool.lnk -TargetPath C:\Tools\tool.exe -Hotkey Ctrl+Alt+T -Force

    .OUTPUTS
        None, or with -PassThru the object that Get-Shortcut returns.

    .NOTES
        Windows only. Part of the Shortcut module.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/Shortcut/New-Shortcut/
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$LiteralPath,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$TargetPath,
        [string]$Arguments,
        [string]$WorkingDirectory,
        [string]$Description,
        [string]$IconPath,
        [int]$IconIndex,
        [ValidateSet('Normal', 'Maximized', 'Minimized')]
        [string]$WindowStyle = 'Normal',
        [string]$Hotkey,
        [switch]$Force,
        [switch]$PassThru
    )

    $provider = $null
    $drive = $null
    try {
        $path = $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LiteralPath, [ref]$provider, [ref]$drive)
    } catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }
    $hotkeyCode = ConvertFrom-ShortcutHotkeyText -Text $Hotkey

    $refusal = if ($provider.Name -ne 'FileSystem') {
        'NotFileSystemPath', "'$LiteralPath' is not a file system path."
    } elseif ($path -notlike '*.lnk') {
        'NotLnkPath', "'$path' does not end in .lnk."
    } elseif ($null -eq $hotkeyCode) {
        'InvalidHotkey', "'$Hotkey' is not a hot key. Use Ctrl, Alt and Shift with one key, such as Ctrl+Alt+F."
    } elseif (-not [System.IO.Directory]::Exists([System.IO.Path]::GetDirectoryName($path))) {
        'FolderNotFound', "The folder of '$path' does not exist."
    } elseif ([System.IO.Directory]::Exists($path)) {
        'PathIsFolder', "'$path' is a folder."
    } elseif (-not $Force -and [System.IO.File]::Exists($path)) {
        'ShortcutExists', "'$path' already exists. Use -Force to replace it."
    }
    if ($refusal) {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                [System.ArgumentException]::new($refusal[1]), $refusal[0], 'InvalidArgument', $LiteralPath))
    }

    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($path, "Create a shortcut to $TargetPath")
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
    if (-not $approved) { return }

    $link = [pscustomobject]@{
        TargetPath       = $TargetPath
        Arguments        = $Arguments
        WorkingDirectory = $WorkingDirectory
        Description      = $Description
        IconPath         = $IconPath
        IconIndex        = $IconIndex
        ShowCommand      = @{ Normal = 1; Maximized = 3; Minimized = 7 }[$WindowStyle]
        HotkeyCode       = $hotkeyCode
    }
    $newPath = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($path), "~$([guid]::NewGuid().ToString('N')).lnk")
    try {
        Invoke-ShortcutShellLink -Operation Write -Path $newPath -Link $link
        # Without -Force the move fails when a file has appeared since the check above.
        [System.IO.File]::Move($newPath, $path, $Force.IsPresent)
    } catch {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                [System.IO.IOException]::new("Cannot save the shortcut '$path': $($_.Exception.GetBaseException().Message)", $_.Exception),
                'ShortcutSaveFailed', 'WriteError', $path))
    } finally {
        # Does nothing after a successful move.
        [System.IO.File]::Delete($newPath)
    }

    if ($PassThru) {
        Get-Shortcut -LiteralPath $path
    }
}
