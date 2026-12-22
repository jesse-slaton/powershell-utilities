function Format-MsiLog {
    <#
    .SYNOPSIS
        Writes text to the console, coloring each line by its leading level word.

    .DESCRIPTION
        Splits each input string on line breaks (LF or CRLF) and writes every line to the
        information stream, which the console shows as it shows Write-Host output. A line whose
        first word (letters, digits or underscore, followed by whitespace) is Verbose, Debug,
        Info, Warning or Error is written in Gray, DarkGray, White, Yellow or Red respectively;
        any other line is written in the console's current color. Outputs nothing to the pipeline.

        Standard Windows Installer log lines start with text such as "MSI (s)" or
        "Action", not with these level words, so most lines of a normal MSI log are
        written uncolored.

        Formerly Colorize-MsiLog; that name is kept as an alias.

    .PARAMETER InputObject
        Text to write. Accepts pipeline input by value or by property name; each string may contain
        several lines. Formerly -Log; that name is kept as an alias.

    .EXAMPLE
        Get-Content -Path 'C:\Temp\install.log' | Format-MsiLog

        Writes install.log to the console, one line at a time.

    .EXAMPLE
        Format-MsiLog -InputObject "Error something failed`nInfo done"

        Writes "Error something failed" in red and "Info done" in white.

    .NOTES
        None. Part of the MsiTools module.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/MsiTools/Format-MsiLog/
    #>
    [CmdletBinding()]
    [Alias('Colorize-MsiLog')]
    param (
        [Parameter(ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('Log')]
        [string[]]$InputObject
    )

    begin {
        $colorMap = @{
            "Verbose" = "Gray"
            "Debug" = "DarkGray"
            "Info" = "White"
            "Warning" = "Yellow"
            "Error" = "Red"
        }
    }

    process {
        $InputObject | ForEach-Object { $_ -split "\r?\n" } | ForEach-Object {
            if ($_ -match '^(?<level>\w+)\s+') {
                $level = $Matches['level']
                $color = $colorMap[$level]
                if ($color) {
                    Write-MsiLogLine -Message $_ -ForegroundColor $color
                } else {
                    Write-MsiLogLine -Message $_
                }
            } else {
                Write-MsiLogLine -Message $_
            }
        }
    }

    end {}
}
