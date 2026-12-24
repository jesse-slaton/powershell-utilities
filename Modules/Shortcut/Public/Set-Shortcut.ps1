function Set-Shortcut {
    <#
    .SYNOPSIS
        Changes Windows shortcut (.lnk) files.
    .DESCRIPTION
        Changes only the values of the parameters you give. Everything else in the file stays,
        also settings not offered here, such as "Run as administrator". The changed shortcut is
        saved to a new file in the same folder, which then replaces the old one and keeps its
        permissions, attributes and creation time. A failure keeps the old shortcut, unless
        Windows had already removed it. Then the changed shortcut is kept and the error names
        its path. A missing file, a file that is not a shortcut, a symbolic link, or a failed
        save writes a non-terminating error and the next file is changed. A value
        that Windows would cut off is refused: over 260 characters, or 32767 for Arguments.
        $null counts as given: it clears a text and sets IconIndex to 0.
    .PARAMETER LiteralPath
        The shortcut files. Wildcards are not expanded. Accepts pipeline input.
    .PARAMETER TargetPath
        What the shortcut opens. It cannot be empty. Environment variables such as %SYSTEMROOT%
        are stored as written; use single quotes.
    .PARAMETER Arguments
        The command line arguments for the target. An empty string removes them.
    .PARAMETER WorkingDirectory
        The folder the target starts in. An empty string removes it.
    .PARAMETER Description
        The comment shown for the shortcut. An empty string removes it.
    .PARAMETER IconPath
        The file that holds the icon. An empty string removes it.
    .PARAMETER IconIndex
        The number of the icon in IconPath.
    .PARAMETER WindowStyle
        Normal, Maximized or Minimized.
    .PARAMETER Hotkey
        The shortcut key, such as Ctrl+Alt+F: modifiers and a letter, digit, key name or 0xNN
        code, joined with +. Only F1 to F24 may go without Ctrl or Alt. An empty string removes it.
    .PARAMETER PassThru
        Return each changed shortcut, as Get-Shortcut does.
    .EXAMPLE
        Set-Shortcut -LiteralPath "$env:PUBLIC\Desktop\Tool.lnk" -TargetPath C:\Tools\tool2.exe

        Points the shortcut at another program and leaves the rest as it was.
    .EXAMPLE
        Get-ChildItem -Path C:\Shortcuts -Filter *.lnk | Set-Shortcut -Hotkey '' -WhatIf

        Shows which shortcuts would lose their hot key.
    .OUTPUTS
        None, or with -PassThru the objects that Get-Shortcut returns.
    .NOTES
        Windows only. Part of the Shortcut module.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/Shortcut/Set-Shortcut/
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName', 'Path')]
        [string[]]$LiteralPath,

        [string]$TargetPath,
        [string]$Arguments,
        [string]$WorkingDirectory,
        [string]$Description,
        [string]$IconPath,
        [int]$IconIndex,
        [ValidateSet('Normal', 'Maximized', 'Minimized')]
        [string]$WindowStyle,
        [string]$Hotkey,
        [switch]$PassThru
    )

    begin {
        # Only LiteralPath binds from the pipeline, so every value is known here.
        $checked = ConvertTo-ShortcutData -Value $PSBoundParameters
        $refusal = if ($checked.Data.Count -eq 0) {
            'NothingToChange', 'Give at least one value to change, such as -TargetPath or -Description.'
        } else {
            $checked.Refusal
        }
        if ($refusal) {
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                    [System.ArgumentException]::new($refusal[1]), $refusal[0], 'InvalidArgument', $null))
        }
        $names = @('TargetPath', 'Arguments', 'WorkingDirectory', 'Description', 'IconPath', 'IconIndex', 'WindowStyle', 'Hotkey') |
            Where-Object { $PSBoundParameters.ContainsKey($_) }
        $action = "Change $($names -join ', ') of the shortcut"
        $cannotAsk = $false
    }

    process {
        foreach ($item in $LiteralPath) {
            # With -ErrorAction SilentlyContinue the throw below does not end the run; this does.
            if ($cannotAsk) { return }
            $provider = $null
            $drive = $null
            $isLink = $false
            try {
                $path = $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($item, [ref]$provider, [ref]$drive)
                $problem = if ($provider.Name -ne 'FileSystem') {
                    "'$item' is not a file system path."
                } elseif (-not [System.IO.File]::Exists($path)) {
                    "No shortcut file at '$path'."
                } else {
                    $isLink = (Get-Item -LiteralPath "Microsoft.PowerShell.Core\FileSystem::$path" -Force -ErrorAction Stop).LinkType -eq 'SymbolicLink'
                }
            } catch {
                $problem = "Cannot resolve '$item': $($_.Exception.Message)"
            }
            if ($problem) {
                $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                        [System.IO.FileNotFoundException]::new($problem), 'ShortcutNotFound', 'ObjectNotFound', $item))
                continue
            }
            if ($isLink) {
                $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                        [System.IO.IOException]::new("'$path' is a symbolic link. Give the path of the shortcut it points to."), 'ShortcutIsLink', 'InvalidArgument', $item))
                continue
            }

            $approved = $false
            try {
                $approved = $PSCmdlet.ShouldProcess($path, $action)
            } catch {
                # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
                $cannotAsk = $true
                throw
            }
            if (-not $approved) { continue }

            $newPath = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($path), [System.IO.Path]::GetRandomFileName() + '.lnk')
            $failure = $null
            $leftover = ''
            try {
                Invoke-ShortcutShellLink -Operation Change -Path $path -NewPath $newPath -Link $checked.Data
                # Keeps the permissions, attributes and creation time of the old file.
                [System.IO.File]::Replace($newPath, $path, [System.Management.Automation.Language.NullString]::Value)
            } catch {
                $failure = $_.Exception.GetBaseException()
            } finally {
                if ($failure -and -not [System.IO.File]::Exists($path) -and [System.IO.File]::Exists($newPath)) {
                    # Windows can fail after it removed the old file. The new one is then the only copy.
                    $leftover = " The old file is gone. The changed shortcut is in '$newPath'."
                } else {
                    try { [System.IO.File]::Delete($newPath) } catch { $leftover = " The temporary file '$newPath' could not be deleted." }
                }
            }
            if ($failure) {
                $id, $category, $reason = if ($failure -is [System.FormatException]) {
                    'ShortcutReadFailed', 'ReadError', "'$path' is not a shortcut, or it is damaged: $($failure.Message)"
                } else {
                    'ShortcutSaveFailed', 'WriteError', "Cannot change the shortcut '$path': $($failure.Message)"
                }
                $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                        [System.IO.IOException]::new("$reason$leftover", $failure), $id, $category, $item))
                continue
            }

            if ($PassThru) {
                Get-Shortcut -LiteralPath $path
            }
        }
    }
}
