#Requires -Version 7.0
function Write-Log {
    <#
    .SYNOPSIS
        Writes one sanitized entry per message line to the session log and its stream.

    .DESCRIPTION
        Each line of Message becomes one entry in the layout
        `2026-11-26T21:28:05-08:00 [INFO] <source> <message>`, so a multi-line message never leaves
        a continuation line that grep misses. The message is sanitized with Format-LogText before
        it is written, and blank lines are skipped.

        The entry goes to the file first, then to the stream that matches the level: Debug,
        Verbose, Information, Warning or Error. Nothing is written to the success stream, which is
        data. Levels below the session minimum are dropped.

        Write-Log needs a session: call Initialize-LogSession first.

    .PARAMETER Message
        The text to log. A newline starts a new entry.

    .PARAMETER Level
        Debug, Verbose, Info (the default), Warn or Error. The level filters against the session
        minimum and picks the PowerShell stream.

    .EXAMPLE
        Write-Log -Message 'Starting the disk check' -Level Info

        Writes one Info entry to the file and the information stream.

    .EXAMPLE
        Write-Log -Message "Checked 4 disks`nOne disk failed" -Level Error

        Writes two entries; the second is also raised on the error stream.

    .NOTES
        Added by #194. Part of Modules/SearchableLog.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/SearchableLog/Write-Log/
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Message,

        [ValidateSet('Debug', 'Verbose', 'Info', 'Warn', 'Error')]
        [string]$Level = 'Info'
    )

    if ($null -eq $script:LogSession) {
        throw 'Write-Log needs a session: call Initialize-LogSession first.'
    }

    $session = $script:LogSession
    if ($script:LogLevelOrder[$Level] -lt $script:LogLevelOrder[$session.MinimumLevel]) {
        return
    }

    $timestamp = Get-Date -Format 'yyyy-MM-ddTHH:mm:sszzz'
    $tag = $script:LogLevelTag[$Level]
    # Source is validated as a leaf name, but the entry is sanitized too: one bad caller value
    # must not put a non-ASCII or control character into the log.
    $source = Format-LogText -Text $session.Source

    foreach ($line in ($Message -split "\r?\n")) {
        if ($line -match '^\s*$') { continue }

        $text = Format-LogText -Text $line
        $entry = '{0} [{1}] {2} {3}' -f $timestamp, $tag, $source, $text

        Write-LogEntry -Entry $entry -Session $session -Level $Level
    }
}
