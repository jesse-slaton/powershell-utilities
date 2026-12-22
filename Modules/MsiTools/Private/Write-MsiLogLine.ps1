function Write-MsiLogLine {
    <#
    .SYNOPSIS
        Writes one MSI log line to the information stream, colored when a level color is given.

    .DESCRIPTION
        Write-Host is banned by STANDARDS.md rule 3. This writes the kind of record Write-Host
        writes (a HostInformationMessage, shown even when $InformationPreference is
        SilentlyContinue), so Format-MsiLog still colors the console and a caller can still
        capture the lines with 6>. Like Write-Host it keeps the console's background color, and
        -InformationAction Ignore silences it. Private to MsiTools.

    .PARAMETER Message
        The line to write.

    .PARAMETER ForegroundColor
        The text color. Omit it to write the line in the console's current color.

    .EXAMPLE
        Write-MsiLogLine -Message 'Error 1603 fatal error' -ForegroundColor Red

        Writes the line in red.

    .EXAMPLE
        Write-MsiLogLine -Message 'MSI (s) (A4:B8): Action start'

        Writes the line in the console's current color.

    .NOTES
        Windows and non-Windows. The console shows the record as the host writes it. Private to MsiTools.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Message,

        [System.ConsoleColor]$ForegroundColor
    )

    if ($InformationPreference -eq 'Ignore') { return }
    $data = [System.Management.Automation.HostInformationMessage]@{ Message = $Message }
    if ($PSBoundParameters.ContainsKey('ForegroundColor')) {
        $data.ForegroundColor = $ForegroundColor
        # Without a background the record is drawn on black. Copy the console's, as Write-Host does.
        $data.BackgroundColor = $Host.UI.RawUI.BackgroundColor
    }
    # Write-Host shows under SilentlyContinue, but -InformationAction Stop must still stop.
    $informationAction = if ($InformationPreference -in 'Stop', 'Inquire') { $InformationPreference } else { 'Continue' }
    Write-Information -MessageData $data -InformationAction $informationAction
}
