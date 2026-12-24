function New-Shortcut {
    <#
    .SYNOPSIS
        Creates a Windows shortcut (.lnk) or an Internet shortcut (.url) file.
    .DESCRIPTION
        Saves to a new file in the same folder, then moves it into place, so a failure keeps the
        old shortcut. An existing file needs -Force, which writes a new shortcut: settings not
        offered here, such as "Run as administrator", are lost. The target need not exist. A value
        that Windows would cut off is refused: over 260 characters, 32767 for Arguments, or 2083
        for the address of a .url file.

        A .url file opens an address, such as a web page. It holds only TargetPath, IconPath and
        IconIndex; giving another value is an error.
    .PARAMETER LiteralPath
        The shortcut to create, ending in .lnk or .url, in a folder that exists. No wildcards.
    .PARAMETER TargetPath
        What the shortcut opens. Environment variables such as %SYSTEMROOT% are stored as
        written; use single quotes. A bare name such as notepad.exe is stored as its full path.
        For a .url file, a whole address of at most 2083 characters, stored as written.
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
    .EXAMPLE
        New-Shortcut -LiteralPath "$env:PUBLIC\Desktop\Help desk.url" -TargetPath 'https://helpdesk.example.com/'

        Puts a link to a web page on the desktop of all users.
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
    $checked = ConvertTo-ShortcutData -Value @{
        TargetPath = $TargetPath; Arguments = $Arguments; WorkingDirectory = $WorkingDirectory; Description = $Description
        IconPath = $IconPath; IconIndex = $IconIndex; WindowStyle = $WindowStyle; Hotkey = $Hotkey
    }

    $isUrl = $path -like '*.url'
    $urlRefusal = if ($isUrl) { Get-ShortcutUrlRefusal -Value $PSBoundParameters }

    $refusal = if ($provider.Name -ne 'FileSystem') {
        'NotFileSystemPath', "'$LiteralPath' is not a file system path."
    } elseif (-not $isUrl -and $path -notlike '*.lnk') {
        'NotLnkPath', "'$path' does not end in .lnk or .url."
    } elseif ($urlRefusal) {
        $urlRefusal
    } elseif ($checked.Refusal) {
        $checked.Refusal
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

    $newPath = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($path), [System.IO.Path]::GetRandomFileName() + [System.IO.Path]::GetExtension($path))
    $failure = $null
    $leftover = ''
    try {
        Invoke-ShortcutShellLink -Operation Write -Path $newPath -Link $checked.Data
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
