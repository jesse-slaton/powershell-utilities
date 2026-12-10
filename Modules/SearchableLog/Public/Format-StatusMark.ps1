#Requires -Version 5.1
function Format-StatusMark {
    <#
    .SYNOPSIS
        Returns a status mark for a person at a console, or an ASCII word for a log or a pipe.

    .DESCRIPTION
        A glyph is shown only when a person is watching: an interactive console, with NO_GLYPHS
        unset. Every other case, including redirection, a pipe, a scheduled task, a transcript and
        a host in Constrained Language Mode, gets the ASCII word, because nothing downstream can
        strip a glyph once the string is built.

        The glyphs are built from code points, never written as literals, so the emoji and
        character check (#193) needs no allowlist for them.

        Ok returns a check mark or [OK], Fail a ballot X or [FAIL], and Warn an exclamation mark or
        [WARN].

    .PARAMETER Status
        Ok, Fail or Warn.

    .PARAMETER Ascii
        Return the ASCII word even at an interactive console. Tests and log output use this.

    .PARAMETER Glyph
        Return the glyph even when the console check says otherwise. Tests use this; a script that
        logs should not.

    .EXAMPLE
        $mark = Format-StatusMark -Status Ok

        Returns a check mark at an interactive console and [OK] everywhere else.

    .EXAMPLE
        Write-Output ('{0} Disk check' -f (Format-StatusMark -Status Fail -Ascii))

        Returns [FAIL] and writes it as data, never as a glyph.

    .NOTES
        Added by #194. Part of Modules/SearchableLog.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Ok', 'Fail', 'Warn')]
        [string]$Status,

        [switch]$Ascii,

        [switch]$Glyph
    )

    $useGlyph = if ($Glyph) {
        $true
    } elseif ($Ascii) {
        $false
    } else {
        Test-InteractiveConsole
    }

    if ($useGlyph) {
        switch ($Status) {
            'Ok' { return [string][char]0x2713 }
            'Fail' { return [string][char]0x2717 }
            'Warn' { return '!' }
            default { throw ('Unknown status: {0}' -f $Status) }
        }
    }

    switch ($Status) {
        'Ok' { return '[OK]' }
        'Fail' { return '[FAIL]' }
        'Warn' { return '[WARN]' }
        default { throw ('Unknown status: {0}' -f $Status) }
    }
}
