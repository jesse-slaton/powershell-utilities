# Ungraded nested helpers that predate the nested-helper check (#265).
# Each entry is 'EnclosingFunction/NestedFunction' and covers exactly one such definition in
# that file (list it twice for two). Analyze-HelpCoverage.ps1 reports any nested function not
# covered here, and any entry that matches nothing as stale; both fail -FailOnIncomplete and
# the standards gate. Remove an entry when its function moves to Private/ or is unwrapped.
# The baseline only shrinks.
@{
    'Scripts/Network/Find-WMIPigs.ps1' = @(
        'Join-Object/AddItemProperties'
        'Join-Object/TranslateProperties'
        'Join-Object/WriteJoinObjectOutput'
    )
}
