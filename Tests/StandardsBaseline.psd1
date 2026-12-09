# Layout violations that exist today (STANDARDS.md rules 2 and 10), one entry per file and rule
# with the number of occurrences. Tests/Test-PowerShellStandards.ps1 fails on an occurrence
# beyond that number, and on an entry that records more than the tree has, so the baseline only
# shrinks and a second violation of an already-baselined rule still fails.
#
# Three entries are backtick-continued pipelines in two legacy scripts where reindenting would
# change the line continuation itself, so they wait for those scripts' own rework. The fourth is
# a whole file: reformatting SecurityPosture.Tests.ps1 mis-nests one pipeline and the result
# hides the real structure, so it keeps its original layout until that block is rewritten.
#
# The reformat that landed with the gate (Invoke-Formatter, then a pass that removed trailing
# whitespace and collapsed blank-line runs outside here-strings) took 1,437 violations to these.
@{
    'Scripts/Network/Find-WMIPigs.ps1'        = @{
        'PSUseConsistentIndentation' = 2
    }
    'Scripts/System/Get-WMIActivityTrace.ps1' = @{
        'PSUseConsistentIndentation' = 1
    }
    'Tests/Unit/SecurityPosture.Tests.ps1'    = @{
        'PSUseConsistentIndentation' = 99
    }
}
