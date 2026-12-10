#Requires -Version 5.1
function Initialize-LogSession {
    <#
    .SYNOPSIS
        Starts a synchronous log session: one file, one minimum level, one source name.

    .DESCRIPTION
        Sets the session that Write-Log uses. There is no background runspace and nothing to wait
        for at exit, so the logger is safe in a Tanium package and in a scheduled task.

        With no Path, the log is written to `<Directory>/Logs/<Source>.log`; Directory defaults to
        the current location, so a script should pass its own folder to keep the log beside it. The
        folder is created when it does not exist. The file is written as plain ASCII, one entry per
        line, and rotates to `<path>.1` when it reaches MaxBytes, keeping one backup.

        A log that cannot be written warns once and never stops the caller.

    .PARAMETER Source
        Name of the script or function that owns the log, written in every entry.

    .PARAMETER Path
        Full path of the log file. Overrides Directory and the default name.

    .PARAMETER Directory
        Folder that holds the Logs folder when Path is not given. Defaults to the current location.

    .PARAMETER MinimumLevel
        Lowest level that is written. Debug, Verbose, Info (the default), Warn or Error.

    .PARAMETER MaxBytes
        Size at which the current file rotates to `<path>.1`. Zero disables rotation.

    .EXAMPLE
        $session = Initialize-LogSession -Source 'Get-Probe' -Directory $PSScriptRoot

        Logs to `<script folder>/Logs/Get-Probe.log` at Info and above.

    .EXAMPLE
        Initialize-LogSession -Source 'Deploy-Package' -Path 'C:\ProgramData\Logs\deploy.log' -MinimumLevel Debug -MaxBytes 1MB

        Logs to the given file at Debug and above, rotating at one megabyte.

    .NOTES
        Added by #194. Part of Modules/SearchableLog.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Source,

        [string]$Path,

        [string]$Directory,

        [ValidateSet('Debug', 'Verbose', 'Info', 'Warn', 'Error')]
        [string]$MinimumLevel = 'Info',

        [ValidateRange(0, 2147483647)]
        [int]$MaxBytes = 5MB
    )

    if ($Path) {
        $logPath = $Path
    } else {
        $base = if ($Directory) { $Directory } else { (Get-Location).ProviderPath }
        $logDirectory = Join-Path -Path $base -ChildPath 'Logs'
        $logPath = Join-Path -Path $logDirectory -ChildPath ('{0}.log' -f $Source)
    }

    $parent = Split-Path -Parent -Path $logPath
    if ($parent -and -not (Test-Path -LiteralPath $parent -PathType Container)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }

    $script:LogSession = [pscustomobject]@{
        Source            = $Source
        Path              = $logPath
        MinimumLevel      = $MinimumLevel
        MaxBytes          = $MaxBytes
        WriteWarningShown = $false
    }

    $script:LogSession
}
