#Requires -Version 7.0

<#
.SYNOPSIS
    Session state and internal helpers for the SearchableLog module.

.DESCRIPTION
    Holds the current log session and the two helpers the public functions use: the
    interactive-console test behind Format-StatusMark, and the file and stream writer behind
    Write-Log. The module loader dot-sources this file; nothing here is exported.

.EXAMPLE
    Import-Module ./Modules/SearchableLog/SearchableLog.psd1

    Loads this state through the module loader, so Initialize-LogSession and Write-Log work.

.NOTES
    Added by #194. Internal to Modules/SearchableLog; callers use the public functions.
#>

$script:LogSession = $null
$script:LogLevelOrder = @{ Debug = 0; Verbose = 1; Info = 2; Warn = 3; Error = 4 }
$script:LogLevelTag = @{ Debug = 'DEBUG'; Verbose = 'VERBOSE'; Info = 'INFO'; Warn = 'WARN'; Error = 'ERROR' }

function Test-InteractiveConsole {
    <#
    .SYNOPSIS
        True when a status mark may be shown as a glyph instead of an ASCII word.

    .DESCRIPTION
        A glyph is safe only when a person is looking at the output. Redirection, a pipe, Out-File,
        Tee-Object and a transcript all pass characters through unchanged, and nothing downstream
        can strip them, so the decision is made before the string is built.

        The answer is no when NO_GLYPHS is set, when the host has no UI, or when standard output
        is redirected. A host that does not expose the check, including one in Constrained
        Language Mode, also gets the ASCII form: the safe direction, never a glyph in a log.

    .EXAMPLE
        if (Test-InteractiveConsole) { 'interactive' }

        Reports whether the current host may show a glyph.
    #>
    [CmdletBinding()]
    param()

    if ($env:NO_GLYPHS) { return $false }
    if ($null -eq $Host.UI) { return $false }

    try {
        return (-not [Console]::IsOutputRedirected)
    } catch {
        # No console, or a host that blocks the property: use the ASCII form.
        return $false
    }
}

function Write-LogEntry {
    <#
    .SYNOPSIS
        Appends one built entry to the session log file and writes it to its PowerShell stream.

    .DESCRIPTION
        The file write is best effort: a log that cannot be written warns once and never stops the
        caller. Rotation moves the current file to `<path>.1` when it reaches the session size cap,
        keeping one backup. The entry is written to the file before the stream, so an Error entry
        that terminates under -ErrorAction Stop is still recorded.

    .PARAMETER Entry
        The finished line: timestamp, level tag, source and sanitized message.

    .PARAMETER Session
        The session object Initialize-LogSession returns.

    .PARAMETER Level
        The level whose stream receives the entry.

    .EXAMPLE
        Write-LogEntry -Entry '2026-11-26T21:28:05-08:00 [INFO] Get-Probe started' -Session $session -Level 'Info'

        Writes one Info entry to the session file and the information stream.

    .EXAMPLE
        Write-LogEntry -Entry $line -Session $script:LogSession -Level 'Error'

        Writes an Error entry and raises it on the error stream.

    .NOTES
        Internal to Modules/SearchableLog; callers use Write-Log.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Entry,

        [Parameter(Mandatory)]
        [psobject]$Session,

        [Parameter(Mandatory)]
        [ValidateSet('Debug', 'Verbose', 'Info', 'Warn', 'Error')]
        [string]$Level
    )

    # A session with no Path (no logs folder could be found) writes to its stream only.
    $hasFile = -not [string]::IsNullOrEmpty($Session.Path)
    if ($hasFile -and $Session.MaxBytes -gt 0 -and (Test-Path -LiteralPath $Session.Path -PathType Leaf)) {
        try {
            $item = Get-Item -LiteralPath $Session.Path -ErrorAction Stop
            if ($item.Length -ge $Session.MaxBytes) {
                $backup = '{0}.1' -f $Session.Path
                if (Test-Path -LiteralPath $backup) {
                    Remove-Item -LiteralPath $backup -Force -ErrorAction Stop
                }
                Move-Item -LiteralPath $Session.Path -Destination $backup -ErrorAction Stop
            }
        } catch {
            if (-not $Session.WriteWarningShown) {
                $Session.WriteWarningShown = $true
                Write-Warning ('SearchableLog could not rotate {0}: {1}' -f $Session.Path, $_.Exception.Message)
            }
        }
    }

    if ($hasFile) {
        try {
            Add-Content -LiteralPath $Session.Path -Value $Entry -Encoding Ascii -ErrorAction Stop
        } catch {
            if (-not $Session.WriteWarningShown) {
                $Session.WriteWarningShown = $true
                Write-Warning ('SearchableLog could not write {0}: {1}' -f $Session.Path, $_.Exception.Message)
            }
        }
    }

    switch ($Level) {
        'Debug' { Write-Debug -Message $Entry }
        'Verbose' { Write-Verbose -Message $Entry }
        'Info' { Write-Information -MessageData $Entry }
        'Warn' { Write-Warning -Message $Entry }
        'Error' { Write-Error -Message $Entry }
        default { throw ('Unknown log level: {0}' -f $Level) }
    }
}
