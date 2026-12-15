# Ungraded nested helpers that predate the nested-helper check (#265).
# Analyze-HelpCoverage.ps1 reports any nested function not listed here in its
# "ungraded nested helpers" list and fails -FailOnIncomplete; the standards gate
# also fails on it. Remove an entry when its function moves to Private/ or is unwrapped.
# The baseline only shrinks.
@{
    'Scripts/Network/Find-WMIPigs.ps1' = @(
        'AddItemProperties'
        'TranslateProperties'
        'WriteJoinObjectOutput'
    )
}
