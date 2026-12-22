#Requires -Version 7.0
# Tests for Analyze-HelpCoverage.ps1. Fixture scripts are written to $TestDrive and only parsed
# by the analyzer; the fixtures with top-level code write a marker file so the tests can prove
# that no fixture is ever executed.

BeforeAll {
    $script:Analyzer = Join-Path -Path (Split-Path -Parent $PSScriptRoot) -ChildPath 'Analyze-HelpCoverage.ps1'
    $script:HostExecutable = (Get-Process -Id $PID).Path
    $script:FixtureRoot = Join-Path -Path $TestDrive -ChildPath 'repo'
    $script:Marker = Join-Path -Path $TestDrive -ChildPath 'executed.txt'
    $scriptsDir = Join-Path -Path $script:FixtureRoot -ChildPath 'Scripts/Fixture'
    New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null

    $functionHelp = @'
    <#
    .SYNOPSIS
        Returns a greeting.
    .DESCRIPTION
        Builds a greeting string for Name and writes it to the pipeline.
    .PARAMETER Name
        Who to greet.
    .EXAMPLE
        Get-Greeting -Name World
    .EXAMPLE
        'World' | ForEach-Object { Get-Greeting -Name $_ }
__NOTES__
    #>
'@
    $libraryTemplate = @'
function Get-Greeting {
__HELP__
    param([string]$Name)
    "Hello, $Name"
}
'@
    $notes = "    .NOTES`n        None."

    $runsCode = "Set-Content -Path '$($script:Marker)' -Value 'ran'"
    $complete = $libraryTemplate.Replace('__HELP__', $functionHelp.Replace('__NOTES__', $notes))
    $noNotes = $libraryTemplate.Replace('__HELP__', $functionHelp.Replace('__NOTES__', ''))
    $noHelp = "$runsCode`nGet-Date"
    # A documented function plus top-level code: running the script does something its function
    # help does not describe, so it must be graded at script level.
    $mixed = $complete + "`n$runsCode`nGet-Greeting -Name World`n"
    $namedBlocks = "begin { `$x = 1 }`nend {`n" + $complete + "}`n"
    $twoFunctions = $complete + "`n`nfunction Get-Farewell {`n    param([string]`$Name)`n    `"Bye, `$Name`"`n}`n"
    $scriptParams = "param([string]`$Path)`n`n" + $complete

    Set-Content -Path (Join-Path -Path $scriptsDir -ChildPath 'Library-Complete.ps1') -Value $complete
    Set-Content -Path (Join-Path -Path $scriptsDir -ChildPath 'Library-NoNotes.ps1') -Value $noNotes
    Set-Content -Path (Join-Path -Path $scriptsDir -ChildPath 'Script-NoHelp.ps1') -Value $noHelp
    Set-Content -Path (Join-Path -Path $scriptsDir -ChildPath 'Library-TwoFunctions.ps1') -Value $twoFunctions
    Set-Content -Path (Join-Path -Path $scriptsDir -ChildPath 'Script-ParamsNoHelp.ps1') -Value $scriptParams
    Set-Content -Path (Join-Path -Path $scriptsDir -ChildPath 'Script-FunctionAndCode.ps1') -Value $mixed
    Set-Content -Path (Join-Path -Path $scriptsDir -ChildPath 'Script-NamedBlocks.ps1') -Value $namedBlocks

    # Module function files (Modules/<Name>/Public and Private): one function per file, help inside the body.
    $publicDir = Join-Path -Path $script:FixtureRoot -ChildPath 'Modules/Foo/Public'
    $privateDir = Join-Path -Path $script:FixtureRoot -ChildPath 'Modules/Foo/Private'
    New-Item -ItemType Directory -Path $publicDir, $privateDir -Force | Out-Null
    Set-Content -Path (Join-Path -Path $publicDir -ChildPath 'Get-Foo.ps1') -Value $complete.Replace('Get-Greeting', 'Get-Foo')
    Set-Content -Path (Join-Path -Path $privateDir -ChildPath 'Get-FooHelper.ps1') -Value "function Get-FooHelper {`n    'helper'`n}`n"

    $reportPath = Join-Path -Path $TestDrive -ChildPath 'report.json'
    & $script:Analyzer -RepoRoot $script:FixtureRoot -OutputPath $reportPath 6>$null | Out-Null
    $script:Report = Get-Content -LiteralPath $reportPath -Raw | ConvertFrom-Json

    # Nested-helper fixtures live in their own repositories so the main fixture counts stay fixed.
    $script:NestedFixtureRoot = Join-Path -Path $TestDrive -ChildPath 'nested-repo'
    $script:CleanFixtureRoot = Join-Path -Path $TestDrive -ChildPath 'clean-repo'
    $nestedDir = Join-Path -Path $script:NestedFixtureRoot -ChildPath 'Scripts/Fixture'
    $cleanDir = Join-Path -Path $script:CleanFixtureRoot -ChildPath 'Scripts/Fixture'
    New-Item -ItemType Directory -Path $nestedDir, $cleanDir -Force | Out-Null

    $outerHelp = @'
<#
.SYNOPSIS
    Returns the value it is given.
.DESCRIPTION
    Writes the value to the pipeline without changing it.
.PARAMETER Name
    The value to return.
.EXAMPLE
    Get-Outer -Name World
.EXAMPLE
    Get-Outer -Name 'World'
.NOTES
    None.
#>
'@
    $nestedFunction = @'
function Get-Outer {
__HELP__
    param([string]$Name)
    function Get-Inner {
        param([string]$Value)
        $Value
    }
    Get-Inner -Value $Name
}
'@
    $cleanFunction = @'
function Get-Outer {
__HELP__
    param([string]$Name)
    $Name
}
'@
    Set-Content -Path (Join-Path -Path $nestedDir -ChildPath 'Library-Nested.ps1') -Value $nestedFunction.Replace('__HELP__', $outerHelp)
    Set-Content -Path (Join-Path -Path $cleanDir -ChildPath 'Library-Clean.ps1') -Value $cleanFunction.Replace('__HELP__', $outerHelp)

    $nestedReportPath = Join-Path -Path $TestDrive -ChildPath 'nested-report.json'
    $cleanReportPath = Join-Path -Path $TestDrive -ChildPath 'clean-report.json'
    & $script:Analyzer -RepoRoot $script:NestedFixtureRoot -OutputPath $nestedReportPath 6>$null | Out-Null
    & $script:Analyzer -RepoRoot $script:CleanFixtureRoot -OutputPath $cleanReportPath 6>$null | Out-Null
    $script:NestedReport = Get-Content -LiteralPath $nestedReportPath -Raw | ConvertFrom-Json
    $script:CleanReport = Get-Content -LiteralPath $cleanReportPath -Raw | ConvertFrom-Json

    # A baseline fixture: Get-Outer/Get-Inner is listed and covered; a second Get-Inner nested in
    # Get-Other is not; and Get-Gone/Get-Missing matches nothing, so it is stale.
    $script:BaselineFixtureRoot = Join-Path -Path $TestDrive -ChildPath 'baseline-repo'
    $baselineDir = Join-Path -Path $script:BaselineFixtureRoot -ChildPath 'Scripts/Fixture'
    $baselineTestsDir = Join-Path -Path $script:BaselineFixtureRoot -ChildPath 'Tests'
    New-Item -ItemType Directory -Path $baselineDir, $baselineTestsDir -Force | Out-Null
    $otherFunction = $nestedFunction.Replace('Get-Outer', 'Get-Other').Replace('__HELP__', $outerHelp.Replace('Get-Outer', 'Get-Other'))
    Set-Content -Path (Join-Path -Path $baselineDir -ChildPath 'Library-Nested.ps1') -Value ($nestedFunction.Replace('__HELP__', $outerHelp) + "`n" + $otherFunction)
    Set-Content -Path (Join-Path -Path $baselineTestsDir -ChildPath 'NestedHelpersBaseline.psd1') -Value @'
@{
    'Scripts/Fixture/Library-Nested.ps1' = @(
        'Get-Outer/Get-Inner'
        'Get-Gone/Get-Missing'
    )
}
'@
    $baselineReportPath = Join-Path -Path $TestDrive -ChildPath 'baseline-report.json'
    & $script:Analyzer -RepoRoot $script:BaselineFixtureRoot -OutputPath $baselineReportPath 6>$null | Out-Null
    $script:BaselineReport = Get-Content -LiteralPath $baselineReportPath -Raw | ConvertFrom-Json

    # Callers wrap this in @(): a function returning a one-item array unrolls it to a single
    # object, and on Windows PowerShell 5.1 a lone [pscustomobject] has no .Count.
    function Get-ReportItem([string]$Name) {
        $name = if ($Name -notlike '*/*') { "Scripts/Fixture/$Name" } else { $Name }
        @($script:Report.Items | Where-Object { $_.File -eq $name })
    }
}

Describe 'Analyze-HelpCoverage.ps1' {
    It 'never executes a fixture script' {
        Test-Path -LiteralPath $script:Marker | Should -BeFalse
    }

    It 'grades a compliant function-only script per function as Complete' {
        $items = @(Get-ReportItem 'Library-Complete.ps1')
        $items.Count | Should -Be 1
        $items[0].Function | Should -Be 'Get-Greeting'
        $items[0].Grade | Should -Be 'Complete'
    }

    It 'grades a function-only script missing .NOTES as Partial' {
        $items = @(Get-ReportItem 'Library-NoNotes.ps1')
        $items.Count | Should -Be 1
        $items[0].Function | Should -Be 'Get-Greeting'
        $items[0].Grade | Should -Be 'Partial'
        @($items[0].Missing) | Should -Be @('NOTES')
    }

    It 'grades a script with no help and no functions as None at script level' {
        $items = @(Get-ReportItem 'Script-NoHelp.ps1')
        $items.Count | Should -Be 1
        $items[0].Function | Should -BeNullOrEmpty
        $items[0].Grade | Should -Be 'None'
    }

    It 'grades every top-level function of a library separately' {
        $items = @(Get-ReportItem 'Library-TwoFunctions.ps1')
        ($items | Sort-Object Function | ForEach-Object { "$($_.Function)=$($_.Grade)" }) -join ',' |
            Should -Be 'Get-Farewell=None,Get-Greeting=Complete'
    }

    It 'grades a script with its own param() block at script level even when it defines functions' {
        $items = @(Get-ReportItem 'Script-ParamsNoHelp.ps1')
        $items.Count | Should -Be 1
        $items[0].Function | Should -BeNullOrEmpty
        $items[0].Grade | Should -Be 'None'
        @($items[0].Missing) | Should -Contain 'PARAMETER Path'
    }

    It 'grades a documented function plus top-level code as None at script level' {
        $items = @(Get-ReportItem 'Script-FunctionAndCode.ps1')
        $items.Count | Should -Be 1
        $items[0].Function | Should -BeNullOrEmpty
        $items[0].Grade | Should -Be 'None'
    }

    It 'says why a documented function plus top-level code is graded at script level' {
        $items = @(Get-ReportItem 'Script-FunctionAndCode.ps1')
        @($items[0].Missing)[0] | Should -Be 'top-level code outside functions; graded at script level'
    }

    It 'does not add the script-level reason for a plain script with no functions' {
        $items = @(Get-ReportItem 'Script-NoHelp.ps1')
        @($items[0].Missing) | Should -Not -Contain 'top-level code outside functions; graded at script level'
        @($items[0].Missing) | Should -Contain 'SYNOPSIS'
    }

    It 'grades a script with begin/end blocks at script level' {
        $items = @(Get-ReportItem 'Script-NamedBlocks.ps1')
        $items.Count | Should -Be 1
        $items[0].Function | Should -BeNullOrEmpty
        $items[0].Grade | Should -Be 'None'
    }

    It 'grades a Modules/Foo/Public function file per function as Complete' {
        $items = @(Get-ReportItem 'Modules/Foo/Public/Get-Foo.ps1')
        $items.Count | Should -Be 1
        $items[0].Function | Should -Be 'Get-Foo'
        $items[0].Grade | Should -Be 'Complete'
    }

    It 'grades a Modules/Foo/Private helper file too' {
        $items = @(Get-ReportItem 'Modules/Foo/Private/Get-FooHelper.ps1')
        $items.Count | Should -Be 1
        $items[0].Function | Should -Be 'Get-FooHelper'
        $items[0].Grade | Should -Be 'None'
    }

    It 'keeps the report shape' {
        $script:Report.PSObject.Properties.Name | Should -Be @('Standard', 'FilesScanned', 'ItemsGraded', 'Complete', 'Partial', 'None', 'UngradedNestedHelpers', 'StaleNestedHelperEntries', 'Items')
        $script:Report.FilesScanned | Should -Be 9
        $script:Report.ItemsGraded | Should -Be 10
    }

    It 'reports a function nested inside another function as an ungraded nested helper' {
        $nested = @($script:NestedReport.UngradedNestedHelpers)
        $nested.Count | Should -Be 1
        $nested[0].File | Should -Be 'Scripts/Fixture/Library-Nested.ps1'
        $nested[0].Function | Should -Be 'Get-Inner'
        $nested[0].EnclosingFunction | Should -Be 'Get-Outer'
    }

    It 'covers only the baselined helper inside its own enclosing function' {
        $nested = @($script:BaselineReport.UngradedNestedHelpers)
        $nested.Count | Should -Be 1
        $nested[0].Function | Should -Be 'Get-Inner'
        $nested[0].EnclosingFunction | Should -Be 'Get-Other'
    }

    It 'reports a baseline entry that matches no nested helper as stale' {
        $stale = @($script:BaselineReport.StaleNestedHelperEntries)
        $stale.Count | Should -Be 1
        $stale[0].File | Should -Be 'Scripts/Fixture/Library-Nested.ps1'
        $stale[0].Entry | Should -Be 'Get-Gone/Get-Missing'
    }

    It 'fails -FailOnIncomplete when only a stale baseline entry remains' {
        $staleRoot = Join-Path -Path $TestDrive -ChildPath 'stale-repo'
        Copy-Item -LiteralPath $script:CleanFixtureRoot -Destination $staleRoot -Recurse
        $null = New-Item -ItemType Directory -Path (Join-Path -Path $staleRoot -ChildPath 'Tests') -Force
        Set-Content -Path (Join-Path -Path $staleRoot -ChildPath 'Tests/NestedHelpersBaseline.psd1') -Value "@{ 'Scripts/Fixture/Library-Clean.ps1' = @('Get-Outer/Get-Inner') }"
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $output = & $script:HostExecutable -NoProfile -File $script:Analyzer -RepoRoot $staleRoot -OutputPath '' -FailOnIncomplete 2>&1
            $exitCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $previous
        }
        $exitCode | Should -Not -Be 0
        ($output -join "`n") | Should -Match 'stale nested-helper baseline'
    }

    It 'reports no ungraded nested helpers for a file with only top-level functions' {
        @($script:CleanReport.UngradedNestedHelpers).Count | Should -Be 0
    }

    It 'fails -FailOnIncomplete when a nested helper is reported' {
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $null = & $script:HostExecutable -NoProfile -File $script:Analyzer -RepoRoot $script:NestedFixtureRoot -OutputPath '' -FailOnIncomplete 2>&1
            $exitCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $previous
        }
        $exitCode | Should -Not -Be 0
    }

    It 'passes -FailOnIncomplete when no nested helper is reported' {
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $null = & $script:HostExecutable -NoProfile -File $script:Analyzer -RepoRoot $script:CleanFixtureRoot -OutputPath '' -FailOnIncomplete 2>&1
            $exitCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $previous
        }
        $exitCode | Should -Be 0
    }

    It 'skips writing the report without crashing under -WhatIf and -Confirm' -ForEach @('WhatIf', 'Confirm') {
        $reportPath = Join-Path -Path $TestDrive -ChildPath "skip-$_.json"
        $switch = if ($_ -eq 'WhatIf') { '-WhatIf' } else { '-Confirm' }
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $null = & $script:HostExecutable -NoProfile -NonInteractive -File $script:Analyzer -RepoRoot $script:CleanFixtureRoot -OutputPath $reportPath $switch 2>&1
            $exitCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $previous
        }
        $exitCode | Should -Be 0
        Test-Path -LiteralPath $reportPath | Should -BeFalse
    }
}
