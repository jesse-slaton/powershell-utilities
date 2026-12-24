function Get-Shortcut {
    <#
    .SYNOPSIS
        Reads Windows shortcut (.lnk) and Internet shortcut (.url) files.
    .DESCRIPTION
        Returns one object per file with the values stored in the shortcut. The target is not
        resolved: a moved or missing target is not searched for, and environment variables such
        as %SYSTEMROOT% stay as they are. A missing file, or a file that is not a shortcut,
        writes a non-terminating error and the next file is read. Description is null when it
        names a text resource that does not exist.

        A file that ends in .url gives its address as TargetPath, and IconPath and IconIndex. The
        other values are null. A .url file without an address is not a shortcut.
    .PARAMETER LiteralPath
        The shortcut files. Wildcards are not expanded. Accepts pipeline input.
    .EXAMPLE
        Get-Shortcut -LiteralPath "$env:PUBLIC\Desktop\Tool.lnk"

        Reads one shortcut.
    .EXAMPLE
        Get-ChildItem -Path "$env:ProgramData\Microsoft\Windows\Start Menu" -Filter *.lnk -Recurse | Get-Shortcut

        Reads every shortcut in the all-users Start menu.
    .OUTPUTS
        PSCustomObject with Path, TargetPath, Arguments, WorkingDirectory, Description, IconPath,
        IconIndex, WindowStyle (Normal, Maximized or Minimized) and Hotkey (such as Ctrl+Alt+F).
    .NOTES
        Windows only. Part of the Shortcut module.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/Shortcut/Get-Shortcut/
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName', 'Path')]
        [string[]]$LiteralPath
    )

    process {
        foreach ($item in $LiteralPath) {
            try {
                $path = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($item)
                $problem = if (-not [System.IO.File]::Exists($path)) { "No shortcut file at '$path'." }
            } catch {
                $problem = $_.Exception.Message
            }
            if ($problem) {
                $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                        [System.IO.FileNotFoundException]::new($problem), 'ShortcutNotFound', 'ObjectNotFound', $item))
                continue
            }
            try {
                $link = Invoke-ShortcutShellLink -Operation Read -Path $path
            } catch {
                $failure = $_.Exception.GetBaseException()
                $reason = if ($failure -is [System.FormatException]) {
                    "'$path' is not a shortcut, or it is damaged: $($failure.Message)"
                } else {
                    "Cannot read the shortcut '$path': $($failure.Message)"
                }
                $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                        [System.IO.IOException]::new($reason, $failure), 'ShortcutReadFailed', 'ReadError', $item))
                continue
            }
            [pscustomobject]@{
                Path             = $path
                TargetPath       = $link.TargetPath
                Arguments        = $link.Arguments
                WorkingDirectory = $link.WorkingDirectory
                Description      = $link.Description
                IconPath         = $link.IconPath
                IconIndex        = $link.IconIndex
                WindowStyle      = switch ($link.ShowCommand) {
                    3 { 'Maximized' }
                    7 { 'Minimized' }
                    $null { $null }
                    default { 'Normal' }
                }
                Hotkey           = if ($null -ne $link.HotkeyCode) { ConvertTo-ShortcutHotkeyText -Code $link.HotkeyCode }
            }
        }
    }
}
