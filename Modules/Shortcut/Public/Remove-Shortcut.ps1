function Remove-Shortcut {
    <#
    .SYNOPSIS
        Deletes Windows shortcut (.lnk) and Internet shortcut (.url) files.
    .DESCRIPTION
        Reads each file first and deletes it only when it can be read as a shortcut. A file that
        ends in .url needs an address. Any other file has to be a .lnk shortcut inside, whatever
        its name. The target of the shortcut is not touched, and the file does not go
        to the Recycle Bin. A missing file, a file that is not a shortcut, a symbolic link, or a
        file that cannot be deleted, such as a read-only one, writes a non-terminating error and
        the next file is handled. Use Remove-Item to delete a symbolic link or a damaged file.
        -WhatIf does not check whether Windows allows the deletion.
    .PARAMETER LiteralPath
        The shortcut files. Wildcards are not expanded. Accepts pipeline input.
    .EXAMPLE
        Remove-Shortcut -LiteralPath "$env:PUBLIC\Desktop\Tool.lnk"

        Deletes one shortcut.
    .EXAMPLE
        Get-ChildItem -Path "$env:PUBLIC\Desktop" -Filter *.lnk | Get-Shortcut |
            Where-Object -Property TargetPath -Like 'C:\OldTool\*' | Remove-Shortcut -WhatIf

        Shows which desktop shortcuts to an old program would be deleted.
    .OUTPUTS
        None.
    .NOTES
        Windows only. Part of the Shortcut module.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/Shortcut/Remove-Shortcut/
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([void])]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName', 'Path')]
        [string[]]$LiteralPath
    )

    begin {
        $cannotAsk = $false
    }

    process {
        foreach ($item in $LiteralPath) {
            # With -ErrorAction SilentlyContinue the throw below does not end the run; this does.
            if ($cannotAsk) { return }
            $path = Resolve-ShortcutPath -LiteralPath $item -Cmdlet $PSCmdlet
            if (-not $path) { continue }
            $approved = $false
            $held = $null
            try {
                try {
                    # Held open until the answer, so that no other program can replace the checked file.
                    $held = [System.IO.File]::Open($path, 'Open', 'Read', 'Read')
                    $null = Invoke-ShortcutShellLink -Operation Read -Path $path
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
                try {
                    $approved = $PSCmdlet.ShouldProcess($path, 'Delete the shortcut')
                } catch {
                    # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
                    $cannotAsk = $true
                    throw
                }
            } finally {
                if ($held) { $held.Dispose() }
            }
            if (-not $approved) { continue }

            try {
                [System.IO.File]::Delete($path)
            } catch {
                $failure = $_.Exception.GetBaseException()
                $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                        [System.IO.IOException]::new("Cannot delete the shortcut '$path': $($failure.Message)", $failure),
                        'ShortcutRemoveFailed', 'WriteError', $item))
            }
        }
    }
}
