#Requires -Version 7.0
function Close-LogSession {
    <#
    .SYNOPSIS
        Ends the current log session.

    .DESCRIPTION
        Clears the session Initialize-LogSession set, so a later Write-Log fails instead of writing to
        a log the caller thought was closed. There is no background writer, so there is nothing to
        flush or wait for.

    .EXAMPLE
        Close-LogSession

        Ends the session; a following Write-Log throws until Initialize-LogSession runs again.

    .NOTES
        Added by #194. Part of Modules/SearchableLog.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/SearchableLog/Close-LogSession/
    #>
    [CmdletBinding()]
    param()

    $script:LogSession = $null
}
