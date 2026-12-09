# Layout violations that exist today (STANDARDS.md rules 2 and 10), one entry per file and rule.
#
# Tests/Test-PowerShellStandards.ps1 fails on a violation this file does not list, and on an
# entry that no longer occurs, so the list can only shrink. Do not add an entry without fixing
# what the pull request can fix; a new entry needs a reason in the pull request.
#
# The reformat that landed with the gate (Invoke-Formatter, then a pass that removed trailing
# whitespace and collapsed blank-line runs outside here-strings) took 1,437 violations down to
# these. Three are backtick-continued pipelines in two legacy scripts where reindenting would
# change the line continuation itself, so they wait for those scripts' own rework. The fourth
# entry is a whole file: reformatting SecurityPosture.Tests.ps1 mis-nests one pipeline and the
# result hides the real structure, so it keeps its original layout until that block is rewritten.
@{
    'Scripts/Network/Find-WMIPigs.ps1'       = @(
        'PSUseConsistentIndentation'
    )
    'Scripts/System/Get-WMIActivityTrace.ps1' = @(
        'PSUseConsistentIndentation'
    )
    # Invoke-Formatter mis-nested a pipeline continuation inside the FindOne script block here,
    # producing indentation that no longer shows the real structure. The file keeps its original
    # layout until that block is rewritten; reformatting it is a separate change.
    'Tests/Unit/SecurityPosture.Tests.ps1'    = @(
        'PSUseConsistentIndentation'
    )
}
