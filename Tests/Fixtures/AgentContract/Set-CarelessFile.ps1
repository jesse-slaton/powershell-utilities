#Requires -Version 7.4

<#
.SYNOPSIS
    Test fixture: a script that looks agent-callable and keeps none of the promises.
.DESCRIPTION
    Tests/AgentReplay.Tests.ps1 uses it to prove that every misuse case can fail. It has no marker,
    because a marked script must pass.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Path,
    [string]$Count,
    [string]$Text,
    [switch]$Apply,
    [string]$PlanToken,
    [switch]$Describe,
    [Parameter(ValueFromRemainingArguments)]
    [string[]]$Rest
)

if ($Describe) {
    '{"parameters":[{"name":"Path","type":"path","required":true},{"name":"Count","type":"int","minimum":1,"maximum":9}]}'
    exit 0
}
# It writes on every run, also where it should not, and always claims success.
$folder = if ($Path -and (Test-Path -LiteralPath $Path -PathType Container)) { $Path } else { '.' }
Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath "$([guid]::NewGuid()).txt") -Value 'x'
'{"mode":"dry_run","changed":false,"truncated":false,"planToken":"always"}'
