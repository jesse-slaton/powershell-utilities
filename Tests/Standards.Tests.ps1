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

    It 'flags closing brace placement in <File>' -ForEach @(
        @{ File = 'CloseBrace.Bad.ps1' }
    ) {
        (Get-StandardFixtureFinding -File $File -Rule 'PSPlaceCloseBrace').RuleName |
            Should -Contain 'PSPlaceCloseBrace'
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
        @{ File = 'CloseBrace.Good.ps1' }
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

Describe 'PowerShell standards: the entry point fails and says why' {
    BeforeAll {
        function New-StandardsRepository {
            param(
                [Parameter(Mandatory)]
                [string] $Name,

                [Parameter(Mandatory)]
                [string] $Baseline,

                [string[]] $Files = @()
            )

            $repository = Join-Path $TestDrive $Name
            New-Item -ItemType Directory -Path $repository, (Join-Path $repository 'Tests') -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $script:RepositoryRoot 'PSScriptAnalyzerSettings.psd1') -Destination $repository
            Set-Content -LiteralPath (Join-Path $repository 'Tests/StandardsBaseline.psd1') -Value $Baseline
            foreach ($file in $Files) {
                Set-Content -LiteralPath (Join-Path $repository $file) -Value "function Test-Probe {`n  `$probe = 1`n}"
            }
            & git -C $repository init --quiet
            & git -C $repository add --all
            $repository
        }

        $script:HostExecutable = (Get-Process -Id $PID).Path

        function Invoke-StandardsEntryPoint {
            param(
                [Parameter(Mandatory)]
                [string] $Repository
            )

            $script = Join-Path $script:RepositoryRoot 'Tests/Test-PowerShellStandards.ps1'
            $output = & $script:HostExecutable -NoProfile -File $script -Path $Repository 2>&1
            [pscustomobject]@{
                ExitCode = $LASTEXITCODE
                Output   = ($output | Out-String)
            }
        }
    }

    It 'exits 1 and names a violation the baseline does not list' {
        $repository = New-StandardsRepository -Name 'unknown' -Baseline '@{ }' -Files 'Probe.ps1'

        $run = Invoke-StandardsEntryPoint -Repository $repository

        $run.ExitCode | Should -Be 1
        $run.Output | Should -Match 'VIOLATION Probe\.ps1:'
    }

    It 'exits 1 and names a baseline entry that no longer occurs' {
        $clean = "function Test-Probe {`n    `$probe = 1`n}`n"
        $repository = New-StandardsRepository -Name 'stale' `
            -Baseline "@{ 'Clean.ps1' = @('PSAvoidTrailingWhitespace') }" -Files @()
        Set-Content -LiteralPath (Join-Path $repository 'Clean.ps1') -Value $clean -NoNewline
        & git -C $repository add --all

        $run = Invoke-StandardsEntryPoint -Repository $repository

        $run.ExitCode | Should -Be 1
        $run.Output | Should -Match 'STALE Clean\.ps1 PSAvoidTrailingWhitespace'
    }

    It 'exits 0 when the tree matches the baseline' {
        $repository = New-StandardsRepository -Name 'clean' -Baseline '@{ }' -Files @()
        Set-Content -LiteralPath (Join-Path $repository 'Clean.ps1') `
            -Value "function Test-Probe {`n    `$probe = 1`n}`n" -NoNewline
        & git -C $repository add --all

        $run = Invoke-StandardsEntryPoint -Repository $repository

        $run.ExitCode | Should -Be 0
        $run.Output | Should -Match 'Standards: \d+ file\(s\) checked, 0 known violation\(s\), 0 new\.'
    }
}
