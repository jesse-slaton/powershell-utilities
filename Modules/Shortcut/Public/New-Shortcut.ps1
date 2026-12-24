function New-Shortcut {
    <#
    .SYNOPSIS
        Creates a Windows shortcut (.lnk) file.
    .DESCRIPTION
        Saves to a new file in the same folder, then moves it into place, so a failure keeps the
        old shortcut. An existing file needs -Force, which writes a new shortcut: settings not
        offered here, such as "Run as administrator", are lost. The target need not exist. A value
        that Windows would cut off is refused: over 260 characters, or 32767 for Arguments.
    .PARAMETER LiteralPath
        The shortcut to create, ending in .lnk, in a folder that exists. No wildcards.
    .PARAMETER TargetPath
        What the shortcut opens. Environment variables such as %SYSTEMROOT% are stored as
        written; use single quotes. A bare name such as notepad.exe is stored as its full path.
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
        The shortcut key, such as Ctrl+Alt+F: modifiers and a letter, digit, key name or 0xNN
        code, joined with +. Only F1 to F24 may go without Ctrl or Alt.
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
        [ValidatePattern('\A[^\0]+\z', ErrorMessage = 'Give a target without a NUL character.')]
        [string]$TargetPath,
        [ValidatePattern('\A[^\0]{0,32767}\z', ErrorMessage = 'Use at most 32767 characters, without a NUL character: Windows cuts the rest off.')]
        [string]$Arguments,
        [ValidatePattern('\A[^\0]{0,260}\z', ErrorMessage = 'Use at most 260 characters, without a NUL character: Windows cuts the rest off.')]
        [string]$WorkingDirectory,
        [ValidatePattern('\A[^\0]{0,260}\z', ErrorMessage = 'Use at most 260 characters, without a NUL character: Windows cuts the rest off.')]
        [string]$Description,
        [ValidatePattern('\A[^\0]{0,260}\z', ErrorMessage = 'Use at most 260 characters, without a NUL character: Windows cuts the rest off.')]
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
        'InvalidHotkey', "'$Hotkey' is not a hot key. Use Ctrl or Alt with one key, such as Ctrl+Alt+F."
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
        $verb = if ([System.IO.File]::Exists($path)) { 'Replace the file with' } else { 'Create' }
        $approved = $PSCmdlet.ShouldProcess($path, "$verb a shortcut to $TargetPath")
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
    $newPath = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($path), [System.IO.Path]::GetRandomFileName() + '.lnk')
    $failure = $null
    $leftover = ''
    try {
        Invoke-ShortcutShellLink -Operation Write -Path $newPath -Link $link
        [System.IO.File]::Move($newPath, $path, $Force.IsPresent)
    } catch {
        $failure = $_.Exception
    } finally {
        try { [System.IO.File]::Delete($newPath) } catch { $leftover = " The temporary file '$newPath' could not be deleted." }
    }
    if ($failure) {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                [System.IO.IOException]::new("Cannot save the shortcut '$path': $($failure.GetBaseException().Message)$leftover", $failure),
                'ShortcutSaveFailed', 'WriteError', $path))
    }

    if ($PassThru) {
        Get-Shortcut -LiteralPath $path
    }
}
