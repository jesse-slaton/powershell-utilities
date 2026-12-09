# Layout violations that exist today (STANDARDS.md rules 2 and 10), one entry per file and rule.
#
# Tests/Test-PowerShellStandards.ps1 fails on a violation this file does not list, and on an
# entry that no longer occurs, so the list can only shrink. Do not add an entry without fixing
# what the pull request can fix; a new entry needs a reason in the pull request.
#
# The reformat that landed with the gate (Invoke-Formatter, then a pass that removed trailing
# whitespace and collapsed blank-line runs outside here-strings) took 1,437 violations down to
# the three below. Each is a backtick-continued pipeline in a legacy script where reindenting
# would change the line continuation itself, so they wait for the script's own rework.
@{
    'Scripts/Network/Find-WMIPigs.ps1'       = @(
        'PSUseConsistentIndentation'
    )
    'Scripts/System/Get-WMIActivityTrace.ps1' = @(
        'PSUseConsistentIndentation'
    )
}
