#Requires -Version 5.1
Set-StrictMode -Version 3.0

<#
.SYNOPSIS
    Enforces the layout half of STANDARDS.md (rules 2, 10 and 12).

.DESCRIPTION
    The tree check and the fixture checks call Tests/Test-PowerShellStandards.ps1, which is also
    the script the CI analyzer job runs, so the standard has one implementation. The fixtures
    under Tests/Fixtures/Standards are exempt from the tree check and exist to prove each rule
    still flags what it should and does not flag clean code.
#>

BeforeAll {
    $script:RepositoryRoot = Split-Path -Parent $PSScriptRoot
    $script:FixturePath = Join-Path $PSScriptRoot 'Fixtures/Standards'
    . (Join-Path $PSScriptRoot 'Test-PowerShellStandards.ps1')

    function Get-StandardFixtureFinding {
        param(
            [Parameter(Mandatory)]
            [string] $File,

            [Parameter(Mandatory)]
            [string[]] $Rule
        )

        $settings = Join-Path $script:RepositoryRoot 'PSScriptAnalyzerSettings.psd1'
        Invoke-ScriptAnalyzer -Path (Join-Path $script:FixturePath $File) -Settings $settings -IncludeRule $Rule
    }
}

Describe 'PowerShell standards: the tree' {
    It 'has no layout violation outside the baseline' {
        $violation = @(Get-LayoutViolation -RepositoryRoot $script:RepositoryRoot)
        $baseline = Get-StandardsBaseline -RepositoryRoot $script:RepositoryRoot

        $unknown = @($violation | Where-Object {
                -not ($baseline.ContainsKey($_.Path) -and ($baseline[$_.Path] -contains $_.Rule))
            })

        $unknown | Should -BeNullOrEmpty -Because (
            ($unknown | ForEach-Object { '{0}:{1} {2}' -f $_.Path, $_.Line, $_.Rule }) -join '; ')
    }

    It 'has no stale baseline entry' {
        $violation = @(Get-LayoutViolation -RepositoryRoot $script:RepositoryRoot)
        $baseline = Get-StandardsBaseline -RepositoryRoot $script:RepositoryRoot

        $stale = @(foreach ($file in $baseline.Keys) {
                foreach ($rule in $baseline[$file]) {
                    if (-not ($violation | Where-Object { $_.Path -eq $file -and $_.Rule -eq $rule })) {
                        "$file $rule"
                    }
                }
            })

        $stale | Should -BeNullOrEmpty -Because 'the baseline only shrinks'
    }
}

Describe 'PowerShell standards: fixtures are flagged' {
    It 'flags indentation in <File>' -ForEach @(
        @{ File = 'Indentation.Bad.ps1' }
    ) {
        (Get-StandardFixtureFinding -File $File -Rule 'PSUseConsistentIndentation').RuleName |
            Should -Contain 'PSUseConsistentIndentation'
    }

    It 'flags brace placement in <File>' -ForEach @(
        @{ File = 'Brace.Bad.ps1' }
    ) {
        (Get-StandardFixtureFinding -File $File -Rule 'PSPlaceOpenBrace').RuleName |
            Should -Contain 'PSPlaceOpenBrace'
    }

    It 'flags operator spacing in <File>' -ForEach @(
        @{ File = 'Whitespace.Bad.ps1' }
    ) {
        (Get-StandardFixtureFinding -File $File -Rule 'PSUseConsistentWhitespace').RuleName |
            Should -Contain 'PSUseConsistentWhitespace'
    }

    It 'flags an unapproved verb in <File>' -ForEach @(
        @{ File = 'ApprovedVerb.Bad.ps1' }
    ) {
        (Get-StandardFixtureFinding -File $File -Rule 'PSUseApprovedVerbs').RuleName |
            Should -Contain 'PSUseApprovedVerbs'
    }

    It 'flags trailing whitespace in <File>' -ForEach @(
        @{ File = 'TrailingWhitespace.Bad.ps1' }
    ) {
        (Get-StandardFixtureFinding -File $File -Rule 'PSAvoidTrailingWhitespace').RuleName |
            Should -Contain 'PSAvoidTrailingWhitespace'
    }

    It 'flags a blank-line run in <File>' -ForEach @(
        @{ File = 'BlankLineRun.Bad.ps1' }
    ) {
        $repository = Join-Path $TestDrive 'blank-run'
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:FixturePath $File) -Destination $repository
        & git -C $repository init --quiet
        & git -C $repository add --all

        $finding = @(Get-WhitespaceViolation -RepositoryRoot $repository)
        $finding.Rule | Should -Contain 'BlankLineRun'
    }
}

Describe 'PowerShell standards: clean fixtures are not flagged' {
    It 'accepts <File>' -ForEach @(
        @{ File = 'Indentation.Good.ps1' }
        @{ File = 'Brace.Good.ps1' }
        @{ File = 'Whitespace.Good.ps1' }
        @{ File = 'TrailingWhitespace.Good.ps1' }
    ) {
        $settings = Join-Path $script:RepositoryRoot 'PSScriptAnalyzerSettings.psd1'
        $rules = 'PSAvoidTrailingWhitespace', 'PSUseConsistentIndentation', 'PSUseConsistentWhitespace',
        'PSPlaceOpenBrace', 'PSPlaceCloseBrace', 'PSUseApprovedVerbs'
        @(Invoke-ScriptAnalyzer -Path (Join-Path $script:FixturePath $File) -Settings $settings -IncludeRule $rules) |
            Should -BeNullOrEmpty
    }

    It 'accepts <File>' -ForEach @(
        @{ File = 'BlankLineRun.Good.ps1' }
    ) {
        $repository = Join-Path $TestDrive 'blank-run-good'
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:FixturePath $File) -Destination $repository
        & git -C $repository init --quiet
        & git -C $repository add --all

        @(Get-WhitespaceViolation -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }
}

Describe 'PowerShell standards: line endings and final newline' {
    It 'rejects CRLF and a missing final newline' {
        $repository = Join-Path $TestDrive 'endings'
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        $bad = Join-Path $repository 'Bad.ps1'
        [System.IO.File]::WriteAllText($bad, "`$value = 1`r`n`$value")
        & git -C $repository init --quiet
        & git -C $repository add --all

        $rules = @(Get-WhitespaceViolation -RepositoryRoot $repository).Rule
        $rules | Should -Contain 'LineEnding'
        $rules | Should -Contain 'FinalNewline'
    }

    It 'accepts LF with a final newline' {
        $repository = Join-Path $TestDrive 'endings-good'
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $repository 'Good.ps1'), "`$value = 1`n")
        & git -C $repository init --quiet
        & git -C $repository add --all

        @(Get-WhitespaceViolation -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }
}
