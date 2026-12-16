#Requires -Version 7.0
function Initialize-LogSession {
    <#
    .SYNOPSIS
        Starts a synchronous log session: one file, one minimum level, one source name.

    .DESCRIPTION
        Sets the session that Write-Log uses. There is no background runspace and nothing to wait
        for at exit, so the logger is safe in a Tanium package and in a scheduled task.

        With no Path and no Directory, the log is written to `<logs folder>/<Source>.log`, where the
        logs folder is the machine SUPPORT_LOGS_PATH variable, else the user's temp folder (the
        machine TEMP when running as SYSTEM), as Resolve-SupportPath decides. With a Directory, the
        log is written to `<Directory>/Logs/<Source>.log`. The folder is created when it does not
        exist. The file is written as plain ASCII, one entry per
        line, and rotates to `<path>.1` when it reaches MaxBytes, keeping one backup.

        A log that cannot be written warns once and never stops the caller. When no logs folder
        can be found at all (no machine variable and no temp folder), the session warns once and
        writes to the PowerShell streams only; its Path is then empty.

    .PARAMETER Source
        Name of the script or function that owns the log, written in every entry and used as the
        default file name. It must be a leaf name: letters, digits, dot, underscore or hyphen, up
        to 100 characters, not ending in a dot, and not a Windows device name, including a name
        such as CON.txt that Windows still treats as the device.

    .PARAMETER Path
        Full path of the log file. Overrides Directory and the default name.

    .PARAMETER Directory
        Folder that holds a Logs folder for the log, when Path is not given. When blank, the log goes
        to the support logs folder described above, not to the current location.

    .PARAMETER MinimumLevel
        Lowest level that is written. Debug, Verbose, Info (the default), Warn or Error.

    .PARAMETER MaxBytes
        Size at which the current file rotates to `<path>.1`. Zero disables rotation.

    .EXAMPLE
        $session = Initialize-LogSession -Source 'Get-Probe' -Directory $PSScriptRoot

        Logs to `<script folder>/Logs/Get-Probe.log` at Info and above.

    .EXAMPLE
        $session = Initialize-LogSession -Source 'Get-Probe'

        Logs to `<SUPPORT_LOGS_PATH>/Get-Probe.log`, or to `<temp folder>/Get-Probe.log` when the
        machine variable is not set.

    .EXAMPLE
        Initialize-LogSession -Source 'Deploy-Package' -Path 'C:\ProgramData\Logs\deploy.log' -MinimumLevel Debug -MaxBytes 1MB

        Logs to the given file at Debug and above, rotating at one megabyte.

    .NOTES
        Added by #194. Part of Modules/SearchableLog.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/SearchableLog/Initialize-LogSession/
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

    if ($Source -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$' -or $Source -match '\.$') {
        throw ('Source must be a leaf name of letters, digits, dot, underscore or hyphen, up to 100 characters, and not end in a dot: {0}' -f $Source)
    }
    $reserved = 'CON', 'PRN', 'AUX', 'NUL', 'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9',
    'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9'
    # Windows reserves the device name in any extension: CON.txt still opens the console device.
    $baseName = ($Source -split '\.')[0]
    if ($reserved -contains $baseName) {
        throw ('Source must not be a Windows device name: {0}' -f $Source)
    }

    $logPath = $null
    $resolveError = $null
    if ($Path) {
        $logPath = $Path
    } else {
        $logDirectory = if ($Directory) {
            [System.IO.Path]::Combine($Directory, 'Logs')
        } else {
            # No logs folder at all (no machine variable and no TEMP) must not stop the caller:
            # the session then writes to its PowerShell streams only.
            try {
                Resolve-SupportPath -Kind Logs
            } catch {
                $resolveError = $_
                $null
            }
        }
        if ($logDirectory) {
            # Combine, not Join-Path: Join-Path fails on a drive that does not exist (a removed
            # D:), and that folder must reach the create-and-warn path below instead.
            $logPath = [System.IO.Path]::Combine($logDirectory, ('{0}.log' -f $Source))
        }
    }

    # Establish the session first, so a folder that cannot be created still warns once through
    # the same path as a failed write instead of failing before logging starts.
    $session = [pscustomobject]@{
        Source            = $Source
        Path              = $logPath
        MinimumLevel      = $MinimumLevel
        MaxBytes          = $MaxBytes
        WriteWarningShown = $false
    }
    $script:LogSession = $session

    if (-not $logPath) {
        $session.WriteWarningShown = $true
        Write-Warning ('SearchableLog has no log folder, so it writes to the PowerShell streams only: {0}' -f $resolveError.Exception.Message)
        return $session
    }

    $parent = Split-Path -Parent -Path $logPath
    if ($parent -and -not (Test-Path -LiteralPath $parent -PathType Container)) {
        try {
            New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop | Out-Null
        } catch {
            $session.WriteWarningShown = $true
            Write-Warning ('SearchableLog could not create {0}: {1}' -f $parent, $_.Exception.Message)
        }
    }

    $session
}
