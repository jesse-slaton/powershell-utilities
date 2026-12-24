#Requires -Version 7.0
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
    $script:FixturePath = Join-Path -Path $PSScriptRoot -ChildPath 'Fixtures/Standards'
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Test-PowerShellStandards.ps1')

    $script:HostExecutable = (Get-Process -Id $PID).Path

    function Invoke-StandardsEntryPoint {
        param(
            [Parameter(Mandatory)]
            [string] $Repository
        )

        $script = Join-Path -Path $script:RepositoryRoot -ChildPath 'Tests/Test-PowerShellStandards.ps1'

        # Windows PowerShell 5.1 turns a native command's merged stderr into an ErrorRecord, and
        # Pester runs tests with ErrorActionPreference Stop, so the child's own Write-Error would
        # abort the test before its exit code is read. Capture with the preference relaxed.
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $output = & $script:HostExecutable -NoProfile -File $script -Path $Repository 2>&1
            $exitCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $previous
        }

        [pscustomobject]@{
            ExitCode = $exitCode
            Output   = ($output | Out-String)
        }
    }

    function Write-LfFile {
        param(
            [Parameter(Mandatory)]
            [string] $Path,

            [Parameter(Mandatory)]
            [string] $Text
        )

        # LF explicitly: Set-Content uses the platform newline, and on a Windows runner that is
        # CRLF, which the gate reports as a violation and would fail these tests for the wrong
        # reason.
        [System.IO.File]::WriteAllText($Path, $Text, ([System.Text.UTF8Encoding]::new($false)))
    }

    function New-StandardsRepository {
        param(
            [Parameter(Mandatory)]
            [string] $Name,

            [Parameter(Mandatory)]
            [string] $Baseline,

            [string[]] $Files = @()
        )

        $repository = Join-Path -Path $TestDrive -ChildPath $Name
        New-Item -ItemType Directory -Path $repository, (Join-Path -Path $repository -ChildPath 'Tests') -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path -Path $script:RepositoryRoot -ChildPath 'PSScriptAnalyzerSettings.psd1') -Destination $repository
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Tests/StandardsBaseline.psd1') -Text ($Baseline + "`n")
        foreach ($file in $Files) {
            Write-LfFile -Path (Join-Path -Path $repository -ChildPath $file) -Text "function Test-Probe {`n  `$probe = 1`n}"
        }
        & git -C $repository init --quiet
        & git -C $repository add --all
        $repository
    }

    function Get-RepositoryFromFixture {
        param(
            [Parameter(Mandatory)]
            [string] $Name,

            [Parameter(Mandatory)]
            [string] $Fixture
        )

        $repository = Join-Path -Path $TestDrive -ChildPath $Name
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        $destination = Join-Path -Path $repository -ChildPath $Fixture
        $null = New-Item -ItemType Directory -Path (Split-Path -Path $destination -Parent) -Force
        Copy-Item -LiteralPath (Join-Path -Path $script:FixturePath -ChildPath $Fixture) -Destination $destination
        & git -C $repository init --quiet
        & git -C $repository add --all

        # A global excludes file can silently skip the fixture, which would make the check under
        # test pass vacuously.
        $staged = & git -C $repository ls-files
        if ($staged -notcontains $Fixture) {
            throw "fixture '$Fixture' was not staged in the disposable repository"
        }
        $repository
    }

    function Get-RuleFromFixture {
        param(
            [Parameter(Mandatory)]
            [string] $Fixture,

            [Parameter(Mandatory)]
            [string] $Check
        )

        $repository = Get-RepositoryFromFixture -Name ("rule-" + [guid]::NewGuid()) -Fixture $Fixture
        $rule = @(& $Check -RepositoryRoot $repository | ForEach-Object { $_.Rule })
        # Best effort: the fixture may already be gone after a failed assertion.
        Remove-Item -LiteralPath $repository -Recurse -Force -ErrorAction SilentlyContinue
        $rule
    }

    function Get-StandardFixtureFinding {
        param(
            [Parameter(Mandatory)]
            [string] $File,

            [Parameter(Mandatory)]
            [string[]] $Rule
        )

        $settings = Join-Path -Path $script:RepositoryRoot -ChildPath 'PSScriptAnalyzerSettings.psd1'
        Invoke-ScriptAnalyzer -Path (Join-Path -Path $script:FixturePath -ChildPath $File) -Settings $settings -IncludeRule $Rule
    }
}

Describe 'PowerShell standards: the tree' {
    It 'passes, with no violation outside the baseline' {
        $run = Invoke-StandardsEntryPoint -Repository $script:RepositoryRoot

        $run.ExitCode | Should -Be 0
        $run.Output | Should -Match '0 new\.'
        $run.Output | Should -Not -Match '(?m)^(VIOLATION|STALE) '
    }
}

Describe 'PowerShell standards: analyzer rules outside the tests (#396)' {
    BeforeAll {
        $repository = New-StandardsRepository -Name 'analyzer-rules' -Baseline '@{ }' -Files @()
        $bad = @'
function Get-Probes {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$Event)
    $unused = 1
    $global:probe = $Event
    Get-Process -ComputerName 'server01'
}
'@
        $reason = "    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'It is an example.')]`n"
        foreach ($path in 'Scripts/Bad.ps1', 'Tools/Bad.psm1', 'Tests/Bad.ps1') {
            $null = New-Item -ItemType Directory -Path (Split-Path -Path (Join-Path -Path $repository -ChildPath $path)) -Force
            Write-LfFile -Path (Join-Path -Path $repository -ChildPath $path) -Text ($bad + "`n")
        }
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Scripts/Reason.ps1') -Text ($bad.Insert($bad.IndexOf('    [Cmdlet'), $reason) + "`n")
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Scripts/Noun.ps1') -Text "function Get-ProbeBytes { 1 }`n"
        & git -C $repository add --all
        $script:AnalyzerFinding = @(Get-LayoutViolation -RepositoryRoot $repository | ForEach-Object { '{0}|{1}' -f $_.Path, $_.Rule })
    }

    It 'flags <Rule> in Scripts/ and Tools/, and not in Tests/' -ForEach @(
        @{ Rule = 'PSUseDeclaredVarsMoreThanAssignments' }, @{ Rule = 'PSAvoidAssignmentToAutomaticVariable' }, @{ Rule = 'PSShouldProcess' }
        @{ Rule = 'PSUseSingularNouns' }, @{ Rule = 'PSAvoidUsingComputerNameHardcoded' }, @{ Rule = 'PSAvoidGlobalVars' }
    ) {
        $script:AnalyzerFinding | Should -Contain "Scripts/Bad.ps1|$Rule"
        $script:AnalyzerFinding | Should -Contain "Tools/Bad.psm1|$Rule"
        $script:AnalyzerFinding | Should -Not -Contain "Tests/Bad.ps1|$Rule"
    }

    It 'accepts a SuppressMessage attribute, for its rule only' {
        $script:AnalyzerFinding | Should -Not -Contain 'Scripts/Reason.ps1|PSShouldProcess'
        $script:AnalyzerFinding | Should -Contain 'Scripts/Reason.ps1|PSAvoidGlobalVars'
    }

    It 'accepts a noun from the allow list' {
        $script:AnalyzerFinding | Should -Not -Contain 'Scripts/Noun.ps1|PSUseSingularNouns'
    }

    It 'leaves <_> turned off' -ForEach 'PSReviewUnusedParameter', 'PSUseOutputTypeCorrectly' {
        (Import-PowerShellDataFile -LiteralPath (Join-Path -Path $script:RepositoryRoot -ChildPath 'PSScriptAnalyzerSettings.psd1')).ExcludeRules | Should -Contain $_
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
        $repository = Join-Path -Path $TestDrive -ChildPath 'blank-run'
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path -Path $script:FixturePath -ChildPath $File) -Destination $repository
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
        $settings = Join-Path -Path $script:RepositoryRoot -ChildPath 'PSScriptAnalyzerSettings.psd1'
        $rules = 'PSAvoidTrailingWhitespace', 'PSUseConsistentIndentation', 'PSUseConsistentWhitespace',
        'PSPlaceOpenBrace', 'PSPlaceCloseBrace', 'PSUseApprovedVerbs'
        @(Invoke-ScriptAnalyzer -Path (Join-Path -Path $script:FixturePath -ChildPath $File) -Settings $settings -IncludeRule $rules) |
            Should -BeNullOrEmpty
    }

    It 'accepts <File>' -ForEach @(
        @{ File = 'BlankLineRun.Good.ps1' }
    ) {
        $repository = Join-Path -Path $TestDrive -ChildPath 'blank-run-good'
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path -Path $script:FixturePath -ChildPath $File) -Destination $repository
        & git -C $repository init --quiet
        & git -C $repository add --all

        @(Get-WhitespaceViolation -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }
}

Describe 'PowerShell standards: line endings and final newline' {
    It 'rejects CRLF and a missing final newline' {
        $repository = Join-Path -Path $TestDrive -ChildPath 'endings'
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        $bad = Join-Path -Path $repository -ChildPath 'Bad.ps1'
        [System.IO.File]::WriteAllText($bad, "`$value = 1`r`n`$value")
        & git -C $repository init --quiet
        & git -C $repository add --all

        $rules = @(Get-WhitespaceViolation -RepositoryRoot $repository).Rule
        $rules | Should -Contain 'LineEnding'
        $rules | Should -Contain 'FinalNewline'
    }

    It 'accepts LF with a final newline' {
        $repository = Join-Path -Path $TestDrive -ChildPath 'endings-good'
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path -Path $repository -ChildPath 'Good.ps1'), "`$value = 1`n")
        & git -C $repository init --quiet
        & git -C $repository add --all

        @(Get-WhitespaceViolation -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }
}

Describe 'PowerShell standards: the entry point fails and says why' {
    It 'exits 1 and names a violation the baseline does not list' {
        $repository = New-StandardsRepository -Name 'unknown' -Baseline '@{ }' -Files 'Probe.ps1'

        $run = Invoke-StandardsEntryPoint -Repository $repository

        $run.ExitCode | Should -Be 1
        $run.Output | Should -Match 'VIOLATION Probe\.ps1:'
    }

    It 'exits 1 and names a baseline entry that no longer occurs' {
        $repository = New-StandardsRepository -Name 'stale' `
            -Baseline "@{ 'Get-CleanProbe.ps1' = @{ 'PSAvoidTrailingWhitespace' = 1 } }" -Files @()
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Get-CleanProbe.ps1') -Text "#Requires -Version 7.0`n`n[CmdletBinding()]`nparam()`n`nSet-StrictMode -Version 3.0`n`nfunction Test-Probe {`n    `$probe = 1`n}`n"
        & git -C $repository add --all

        $run = Invoke-StandardsEntryPoint -Repository $repository

        $run.ExitCode | Should -Be 1
        $run.Output | Should -Match 'STALE Get-CleanProbe\.ps1 PSAvoidTrailingWhitespace'
    }

    It 'exits 0 when the tree matches the baseline' {
        $repository = New-StandardsRepository -Name 'clean' -Baseline '@{ }' -Files @()
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Get-CleanProbe.ps1') -Text "#Requires -Version 7.0`n`n[CmdletBinding()]`nparam()`n`nSet-StrictMode -Version 3.0`n`nfunction Test-Probe {`n    `$probe = 1`n}`n"
        & git -C $repository add --all

        $run = Invoke-StandardsEntryPoint -Repository $repository

        $run.ExitCode | Should -Be 0
        $run.Output | Should -Match 'Standards: \d+ file\(s\) checked, 0 known violation\(s\), 0 new\.'
    }
}

Describe 'PowerShell standards: the checks leave no escape route' {
    It 'tracks a PowerShell file whose extension case differs' {
        $repository = New-StandardsRepository -Name 'upper-extension' -Baseline '@{ }' -Files @()
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Probe.PS1') -Text "function Test-Probe {`n  `$probe = 1`n}"
        & git -C $repository add --all

        $run = Invoke-StandardsEntryPoint -Repository $repository

        $run.ExitCode | Should -Be 1
        $run.Output | Should -Match 'VIOLATION Probe\.PS1:'
    }

    It 'checks line endings inside a fixture, which rule 12 still applies to' {
        $repository = Join-Path -Path $TestDrive -ChildPath 'fixture-endings'
        New-Item -ItemType Directory -Path (Join-Path -Path $repository -ChildPath 'Tests/Fixtures') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path -Path $repository -ChildPath 'Tests/Fixtures/Sample.ps1'), "`$value = 1`r`n")
        & git -C $repository init --quiet
        & git -C $repository add --all

        @(Get-WhitespaceViolation -RepositoryRoot $repository | ForEach-Object { $_.Rule }) | Should -Contain 'LineEnding'
    }

    It 'does not mistake a comment ending in a here-string opener for a here-string' {
        $repository = Join-Path -Path $TestDrive -ChildPath 'comment-opener'
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Comment.ps1') -Text "# sample @'`n`n`n`$value = 1`n"
        & git -C $repository init --quiet
        & git -C $repository add --all

        @(Get-WhitespaceViolation -RepositoryRoot $repository | ForEach-Object { $_.Rule }) |
            Should -Contain 'BlankLineRun'
    }

    It 'does not end a single-quoted here-string at a content line that looks like a delimiter' {
        $repository = Join-Path -Path $TestDrive -ChildPath 'here-string-lookalike'
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        $body = "`$text = @'`nline`n`"@`n`n`nline two`n'@`n`n`$text`n"
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Lookalike.ps1') -Text $body
        & git -C $repository init --quiet
        & git -C $repository add --all

        @(Get-WhitespaceViolation -RepositoryRoot $repository | ForEach-Object { $_.Rule }) |
            Should -Not -Contain 'BlankLineRun'
    }

    It 'accepts blank lines inside a here-string, which are content rather than layout' {
        $repository = Join-Path -Path $TestDrive -ChildPath 'here-string'
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        $body = "`$text = @'`nline one`n`n`nline two`n'@`n`n`$text`n"
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Here.ps1') -Text $body
        & git -C $repository init --quiet
        & git -C $repository add --all

        @(Get-WhitespaceViolation -RepositoryRoot $repository | ForEach-Object { $_.Rule }) | Should -Not -Contain 'BlankLineRun'
    }
}

Describe 'PowerShell standards: script help stays on the script' {
    BeforeAll {
        $script:StandardsNote = '# The comment-based help above describes this script, not the function below.'

        function Get-StandardsTrackedFile {
            Get-TrackedPowerShellFile -RepositoryRoot $script:RepositoryRoot
        }
    }

    It 'never separates a help block from a function with a blank line only' {
        $offenders = foreach ($relative in Get-StandardsTrackedFile) {
            if (($relative -replace '\\', '/') -like 'Tests/Fixtures/*') { continue }
            $text = [System.IO.File]::ReadAllText((Join-Path -Path $script:RepositoryRoot -ChildPath $relative))
            if ($text -match '(?m)^#>\r?\n\r?\n(?:function|Function) ') { $relative -replace '\\', '/' }
        }

        $offenders | Should -BeNullOrEmpty -Because (
            'a blank line alone makes PowerShell attach the help to the function, so the script loses it; ' +
            'add the separator comment instead')
    }

    It 'keeps script-level help wherever the separator comment is used' {
        $offenders = foreach ($relative in Get-StandardsTrackedFile) {
            if (($relative -replace '\\', '/') -like 'Tests/Fixtures/*') { continue }
            $full = Join-Path -Path $script:RepositoryRoot -ChildPath $relative
            $text = [System.IO.File]::ReadAllText($full)
            if ($text -notmatch ('(?m)^' + [regex]::Escape($script:StandardsNote) + '$')) {
                continue
            }

            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($full, [ref]$tokens, [ref]$errors)
            if ($null -eq $ast.GetHelpContent()) {
                $relative -replace '\\', '/'
            }
        }

        $offenders | Should -BeNullOrEmpty -Because 'the separator comment exists to keep Get-Help on the script path working'
    }
}

Describe 'PowerShell standards: output, aliases, errors and headers' {
    It 'flags <Fixture> with <Rule>' -ForEach @(
        @{ Fixture = 'WriteHost.Bad.ps1'; Rule = 'PSAvoidUsingWriteHost' }
        @{ Fixture = 'Alias.Bad.ps1'; Rule = 'PSAvoidUsingCmdletAliases' }
        @{ Fixture = 'Positional.Three.Bad.ps1'; Rule = 'PSAvoidUsingPositionalParameters' }
        @{ Fixture = 'EmptyCatch.Bad.ps1'; Rule = 'PSAvoidUsingEmptyCatchBlock' }
        @{ Fixture = 'ShouldProcess.Function.Bad.ps1'; Rule = 'PSUseShouldProcessForStateChangingFunctions' }
    ) {
        (Get-StandardFixtureFinding -File $Fixture -Rule $Rule).RuleName | Should -Contain $Rule
    }

    It 'flags a second positional argument in <Fixture>' -ForEach @(
        @{ Fixture = 'Positional.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'PositionalArgument'
    }

    It 'accepts a named second argument in <Fixture>' -ForEach @(
        @{ Fixture = 'Positional.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'PositionalArgument'
    }

    It 'flags an uncommented SilentlyContinue in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentPreference.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'SilentPreference'
    }

    It 'accepts a commented SilentlyContinue in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentPreference.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'SilentPreference'
    }

    It 'flags an uncommented SilentlyContinue through a splat in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentSplat.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'SilentPreference'
    }

    It 'accepts a commented splat in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentSplat.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'SilentPreference'
    }

    It 'flags an uncommented PSDefaultParameterValues entry in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentDefault.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'SilentPreference'
    }

    It 'accepts a commented PSDefaultParameterValues entry in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentDefault.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'SilentPreference'
    }

    It 'does not treat New-Object or Start-Sleep as a state change in <Fixture>' -ForEach @(
        @{ Fixture = 'StateChange.Exception.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'ScriptShouldProcess'
    }

    It 'counts a positional argument after a switch in <Fixture>' -ForEach @(
        @{ Fixture = 'Positional.Switch.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'PositionalArgument'
    }

    It 'does not count a splat as positional in <Fixture>' -ForEach @(
        @{ Fixture = 'Positional.Splat.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'PositionalArgument'
    }

    It 'rejects a version other than 7.0 in <Fixture>' -ForEach @(
        @{ Fixture = 'WrongRequires.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-HeaderViolation' | Should -Contain 'MissingRequires'
    }

    It 'resolves a switch prefix before counting positionals in <Fixture>' -ForEach @(
        @{ Fixture = 'Positional.AliasPrefix.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'PositionalArgument'
    }

    It 'counts positionals for an alias in <Fixture>' -ForEach @(
        @{ Fixture = 'Positional.Alias.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'PositionalArgument'
    }

    It 'flags a whole-variable defaults hashtable in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentDefault.Hashtable.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'SilentPreference'
    }

    It 'ignores a state change inside a nested function in <Fixture>' -ForEach @(
        @{ Fixture = 'NestedFunction.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'ScriptShouldProcess'
    }

    It 'accepts a comment on a multiline defaults entry in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentDefault.Multiline.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'SilentPreference'
    }

    It 'rejects an opening-line comment for a multiline defaults entry in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentDefault.Multiline.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'SilentPreference'
    }

    It 'flags a state change in a process block in <Fixture>' -ForEach @(
        @{ Fixture = 'ProcessBlock.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'ScriptShouldProcess'
    }

    It 'requires the version directive before the first statement in <Fixture>' -ForEach @(
        @{ Fixture = 'RequiresAfterCode.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-HeaderViolation' | Should -Contain 'MissingRequires'
    }

    It 'exempts Tests/ from the header rules' {
        $repository = Join-Path -Path $TestDrive -ChildPath 'tests-exempt'
        New-Item -ItemType Directory -Path (Join-Path -Path $repository -ChildPath 'Tests') -Force | Out-Null
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Tests/Sample.Tests.ps1') -Text "'x'`n"
        & git -C $repository init --quiet
        & git -C $repository add --all

        @(Get-HeaderViolation -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }

    It 'rejects a bare exit in <Fixture>' -ForEach @(
        @{ Fixture = 'BareExit-Sensor.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'MissingExit'
    }

    It 'does not throw on a begin-only script in <Fixture>' -ForEach @(
        @{ Fixture = 'BeginOnly-Sensor.ps1' }
    ) {
        { Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' } | Should -Not -Throw
    }

    It 'flags a numeric Ignore in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentNumeric.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'SilentPreference'
    }

    It 'flags an abbreviated preference parameter in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentPrefix.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'SilentPreference'
    }

    It 'flags a scoped defaults variable in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentScoped.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'SilentPreference'
    }

    It 'resolves a switch from a script-local function in <Fixture>' -ForEach @(
        @{ Fixture = 'LocalSwitch.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'PositionalArgument'
    }

    It 'counts an array splat as positional in <Fixture>' -ForEach @(
        @{ Fixture = 'ArraySplat.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'PositionalArgument'
    }

    It 'accepts a hyphenated native tool in <Fixture>' -ForEach @(
        @{ Fixture = 'NativeHyphen.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'PositionalArgument'
    }

    It 'flags a module-qualified state change in <Fixture>' -ForEach @(
        @{ Fixture = 'ModuleQualified.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'ScriptShouldProcess'
    }

    It 'accepts a comment on a splatted entry in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentSplat.Multiline.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'SilentPreference'
    }

    It 'flags an enum-valued preference in <Fixture>' -ForEach @(
        @{ Fixture = 'SilentEnum.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'SilentPreference'
    }

    It 'handles a command inside an array subexpression in <Fixture>' -ForEach @(
        @{ Fixture = 'ArraySubexpression.Good.ps1' }
    ) {
        { Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' } | Should -Not -Throw
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'PositionalArgument'
    }

    It 'handles a statement inside an array subexpression in <Fixture>' -ForEach @(
        @{ Fixture = 'IfSubexpression.Good.ps1' }
    ) {
        { Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' } | Should -Not -Throw
    }

    It 'counts a same-line array splat in <Fixture>' -ForEach @(
        @{ Fixture = 'SameLineSplat.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'PositionalArgument'
    }

    It 'flags a same-line splatted suppression in <Fixture>' -ForEach @(
        @{ Fixture = 'SameLineSilent.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'SilentPreference'
    }

    It 'flags a prefixed key in a splatted hashtable in <Fixture>' -ForEach @(
        @{ Fixture = 'SplatPrefix.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'SilentPreference'
    }

    It 'flags a WarningPreference assignment in <Fixture>' -ForEach @(
        @{ Fixture = 'WarningPreference.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'SilentPreference'
    }

    It 'exempts Tests/ from the ShouldProcess analyzer rule' {
        $repository = Join-Path -Path $TestDrive -ChildPath 'tests-analyzer'
        New-Item -ItemType Directory -Path (Join-Path -Path $repository -ChildPath 'Tests') -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path -Path $script:RepositoryRoot -ChildPath 'PSScriptAnalyzerSettings.psd1') -Destination $repository
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Tests/Sample.Tests.ps1') -Text "Set-StrictMode -Version 3.0`nfunction Remove-Sample {`n    param()`n    Remove-Item -LiteralPath 'x'`n}`n"
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Tests/StandardsBaseline.psd1') -Text "@{ }`n"
        & git -C $repository init --quiet
        & git -C $repository add --all

        # A fresh process, because the analyzer rule is only visible through the entry point.
        $run = Invoke-StandardsEntryPoint -Repository $repository

        $run.ExitCode | Should -Be 0 -Because $run.Output
    }

    It 'exempts Tests/ from the ShouldProcess check' {
        $repository = Join-Path -Path $TestDrive -ChildPath 'tests-shouldprocess'
        New-Item -ItemType Directory -Path (Join-Path -Path $repository -ChildPath 'Tests') -Force | Out-Null
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'Tests/Sample.Tests.ps1') -Text "Remove-Item -LiteralPath 'x'`n"
        & git -C $repository init --quiet
        & git -C $repository add --all

        @(Get-AstViolation -RepositoryRoot $repository | ForEach-Object { $_.Rule }) | Should -Not -Contain 'ScriptShouldProcess'
    }

    It 'does not carry a switch from one file into another' {
        $repository = Join-Path -Path $TestDrive -ChildPath 'switch-cache'
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'A.ps1') -Text "function Copy-Probe {`n    param([switch] `$Force)`n}`n"
        Write-LfFile -Path (Join-Path -Path $repository -ChildPath 'B.ps1') -Text "Copy-Probe -Force 'a' 'b'`n"
        & git -C $repository init --quiet
        & git -C $repository add --all

        $finding = @(Get-AstViolation -RepositoryRoot $repository | Where-Object { $_.Path -eq 'B.ps1' })
        $finding.Rule | Should -Not -Contain 'PositionalArgument'
    }

    It 'flags <Fixture> with <Rule>' -ForEach @(
        @{ Fixture = 'LegacyApi.Bad.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'InvokeExpression.Bad.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'PowerShellGetV2.Bad.ps1'; Rule = 'PowerShellGetV2'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'Bootstrap.Bad.ps1'; Rule = 'PowerShellGetV2'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'Tls.Bad.ps1'; Rule = 'TlsAssignment'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'PowerShellGetV2.DesktopGuard.Bad.ps1'; Rule = 'PowerShellGetV2'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'PowerShellGetV2.WrongBranch.Bad.ps1'; Rule = 'PowerShellGetV2'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'IfChain.Bad.ps1'; Rule = 'IfChain'; Check = 'Get-BranchingViolation' }
        @{ Fixture = 'SwitchNoDefault.Bad.ps1'; Rule = 'SwitchNoDefault'; Check = 'Get-BranchingViolation' }
        @{ Fixture = 'SwitchFallthrough.Bad.ps1'; Rule = 'SwitchCaseFallthrough'; Check = 'Get-BranchingViolation' }
        @{ Fixture = 'SwitchDuplicate.Bad.ps1'; Rule = 'SwitchDuplicateLabel'; Check = 'Get-BranchingViolation' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check $Check | Should -Contain $Rule
    }

    It 'accepts <Fixture>' -ForEach @(
        @{ Fixture = 'LegacyApi.Good.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'InvokeExpression.Good.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'PowerShellGetV2.Good.ps1'; Rule = 'PowerShellGetV2'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'Modules/DisaStig/Private/Install-StigModule.ps1'; Rule = 'PowerShellGetV2'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'IfChain.Good.ps1'; Rule = 'IfChain'; Check = 'Get-BranchingViolation' }
        @{ Fixture = 'SwitchNoDefault.Good.ps1'; Rule = 'SwitchNoDefault'; Check = 'Get-BranchingViolation' }
        @{ Fixture = 'SwitchFallthrough.Good.ps1'; Rule = 'SwitchCaseFallthrough'; Check = 'Get-BranchingViolation' }
        @{ Fixture = 'SwitchFallthroughComment.Good.ps1'; Rule = 'SwitchCaseFallthrough'; Check = 'Get-BranchingViolation' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check $Check | Should -Not -Contain $Rule
    }

    It 'exempts only a positive Install-PSResource check inside Invoke-StigModuleInstall (<Case>)' -ForEach @(
        @{
            Case = 'direct fallback'
            File = 'Modules/DisaStig/Private/Install-StigModule.ps1'
            Flagged = $false
            Body = @'
function Invoke-StigModuleInstall {
    if (Get-Command -Name 'Install-PSResource' -ErrorAction SilentlyContinue) {
        Install-PSResource -Name Pester
    } else {
        Install-Module -Name Pester
    }
}
'@
        }
        @{
            Case = 'inner unrelated branch'
            File = 'Modules/DisaStig/Private/Install-StigModule.ps1'
            Flagged = $false
            Body = @'
function Invoke-StigModuleInstall {
    if (Get-Command -Name 'Install-PSResource' -ErrorAction SilentlyContinue) {
        Install-PSResource -Name Pester
    } else {
        if ($allUsers) {
            Install-PSResource -Name Pester
        } else {
            Install-Module -Name Pester
        }
    }
}
'@
        }
        @{
            Case = 'nested elseif fallback'
            File = 'Modules/DisaStig/Private/Install-StigModule.ps1'
            Flagged = $false
            Body = @'
function Invoke-StigModuleInstall {
    if (Get-Command -Name 'Install-PSResource' -ErrorAction SilentlyContinue) {
        Install-PSResource -Name Pester
    } elseif (Get-Command -Name 'Install-Module' -ErrorAction SilentlyContinue) {
        if ($allUsers) {
            Install-Module -Name Pester
        }
    }
}
'@
        }
        @{
            Case = 'negated condition'
            File = 'Modules/DisaStig/Private/Install-StigModule.ps1'
            Flagged = $true
            Body = @'
function Invoke-StigModuleInstall {
    if (-not (Get-Command -Name 'Install-PSResource' -ErrorAction SilentlyContinue)) {
        throw 'missing'
    } else {
        Install-Module -Name Pester
    }
}
'@
        }
        @{
            Case = 'compound condition'
            File = 'Modules/DisaStig/Private/Install-StigModule.ps1'
            Flagged = $true
            Body = @'
function Invoke-StigModuleInstall {
    if ((Get-Command -Name 'Install-PSResource' -ErrorAction SilentlyContinue) -or $true) {
        Install-PSResource -Name Pester
    } else {
        Install-Module -Name Pester
    }
}
'@
        }
        @{
            Case = 'wrong helper'
            File = 'Modules/DisaStig/Private/Install-StigModule.ps1'
            Flagged = $true
            Body = @'
function Install-Other {
    if (Get-Command -Name 'Install-PSResource' -ErrorAction SilentlyContinue) {
        Install-PSResource -Name Pester
    } else {
        Install-Module -Name Pester
    }
}
'@
        }
        @{
            Case = 'wrong file'
            File = 'Modules/DisaStig/Private/Install-Other.ps1'
            Flagged = $true
            Body = @'
function Invoke-StigModuleInstall {
    if (Get-Command -Name 'Install-PSResource' -ErrorAction SilentlyContinue) {
        Install-PSResource -Name Pester
    } else {
        Install-Module -Name Pester
    }
}
'@
        }
    ) {
        $repository = Join-Path -Path $TestDrive -ChildPath ('fallback-' + [guid]::NewGuid().ToString('N'))
        $path = Join-Path -Path $repository -ChildPath $File
        $null = New-Item -ItemType Directory -Path (Split-Path -Path $path -Parent) -Force
        Write-LfFile -Path $path -Text $Body
        & git -C $repository init --quiet
        & git -C $repository add --all
        $rules = @(Get-LegacyViolation -RepositoryRoot $repository | ForEach-Object { $_.Rule })
        if ($Flagged) { $rules | Should -Contain 'PowerShellGetV2' } else { $rules | Should -Not -Contain 'PowerShellGetV2' }
        # Best effort cleanup of the disposable test repository.
        Remove-Item -LiteralPath $repository -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'flags <Fixture> with <Rule>' -ForEach @(
        @{ Fixture = 'InvokeExpression.Function.Bad.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'PSObject.Bad.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'Tls.Else.Bad.ps1'; Rule = 'TlsAssignment'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'SwitchDuplicate.Case.Bad.ps1'; Rule = 'SwitchDuplicateLabel'; Check = 'Get-BranchingViolation' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check $Check | Should -Contain $Rule
    }

    It 'accepts <Fixture>' -ForEach @(
        @{ Fixture = 'PSObject.Good.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'IfChain.Or.Good.ps1'; Rule = 'IfChain'; Check = 'Get-BranchingViolation' }
        @{ Fixture = 'SwitchCaseSensitive.Good.ps1'; Rule = 'SwitchDuplicateLabel'; Check = 'Get-BranchingViolation' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check $Check | Should -Not -Contain $Rule
    }

    It 'flags <Fixture> with <Rule>' -ForEach @(
        @{ Fixture = 'Tls.DesktopGuard.Bad.ps1'; Rule = 'TlsAssignment'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'Tls.DoubleParen.Bad.ps1'; Rule = 'TlsAssignment'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'Tls.NotGuard.Bad.ps1'; Rule = 'TlsAssignment'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'Tls.OrGuard.Bad.ps1'; Rule = 'TlsAssignment'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'PSObject.Inline.Bad.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'WebClient.NewObject.Bad.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'WmiCast.Bad.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'Suppression.WrongRule.Bad.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'Suppression.Empty.Bad.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check $Check | Should -Contain $Rule
    }

    It 'accepts <Fixture>' -ForEach @(
        @{ Fixture = 'DynamicMember.Good.ps1'; Rule = 'LegacyApi'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'IfChain.Variable.Good.ps1'; Rule = 'IfChain'; Check = 'Get-BranchingViolation' }
        @{ Fixture = 'SwitchRegex.Case.Good.ps1'; Rule = 'SwitchDuplicateLabel'; Check = 'Get-BranchingViolation' }
        @{ Fixture = 'Fallthrough.Label.Good.ps1'; Rule = 'SwitchCaseFallthrough'; Check = 'Get-BranchingViolation' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check $Check | Should -Not -Contain $Rule
    }

    It 'does not throw on a dynamic member name' {
        { Get-RuleFromFixture -Fixture 'DynamicMember.Good.ps1' -Check 'Get-LegacyViolation' } | Should -Not -Throw
    }

    It 'accepts <Fixture>' -ForEach @(
        @{ Fixture = 'Fallthrough.FirstCase.Good.ps1'; Rule = 'SwitchCaseFallthrough'; Check = 'Get-BranchingViolation' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check $Check | Should -Not -Contain $Rule
    }

    It 'flags <Fixture> with <Rule>' -ForEach @(
        @{ Fixture = 'Tls.WrongReceiver.Bad.ps1'; Rule = 'TlsAssignment'; Check = 'Get-LegacyViolation' }
        @{ Fixture = 'Fallthrough.LastCase.Bad.ps1'; Rule = 'SwitchCaseFallthrough'; Check = 'Get-BranchingViolation' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check $Check | Should -Contain $Rule
    }

    It 'flags <Fixture> with <Rule>' -ForEach @(
        @{ Fixture = 'Badname.ps1'; Rule = 'FileName' }
        @{ Fixture = 'NoStrict.ps1'; Rule = 'MissingStrictMode' }
        @{ Fixture = 'Keyword.Bad.ps1'; Rule = 'KeywordCase' }
        @{ Fixture = 'Param.Bad.ps1'; Rule = 'ParameterCasing' }
        @{ Fixture = 'Local.Bad.ps1'; Rule = 'LocalCasing' }
        @{ Fixture = 'Shadow.Bad.ps1'; Rule = 'ParameterShadow' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-NamingViolation' | Should -Contain $Rule
    }

    It 'accepts <Fixture>' -ForEach @(
        @{ Fixture = 'Get-SampleName.ps1'; Rule = 'FileName' }
        @{ Fixture = 'Get-SampleStrict.ps1'; Rule = 'MissingStrictMode' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-NamingViolation' | Should -Not -Contain $Rule
    }

    It 'flags <Fixture> with <Rule>' -ForEach @(
        @{ Fixture = 'Get--Sensor.ps1'; Rule = 'FileName' }
        @{ Fixture = 'Get-foo-Sensor.ps1'; Rule = 'FileName' }
        @{ Fixture = 'ParamFull.Bad.ps1'; Rule = 'ParameterCasing' }
        @{ Fixture = 'ForeachCase.Bad.ps1'; Rule = 'LocalCasing' }
        @{ Fixture = 'ScriptScope.Bad.ps1'; Rule = 'LocalCasing' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-NamingViolation' | Should -Contain $Rule
    }

    It 'accepts a shadow in another function in <Fixture>' -ForEach @(
        @{ Fixture = 'ShadowScope.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-NamingViolation' | Should -Not -Contain 'ParameterShadow'
    }

    It 'reports no casing finding in the clean fixture' -ForEach @(
        @{ Rule = 'KeywordCase' }
        @{ Rule = 'ParameterCasing' }
        @{ Rule = 'LocalCasing' }
        @{ Rule = 'ParameterShadow' }
    ) {
        Get-RuleFromFixture -Fixture 'Get-SampleStrict.ps1' -Check 'Get-NamingViolation' | Should -Not -Contain $Rule
    }

    It 'flags <Fixture> with <Rule>' -ForEach @(
        @{ Fixture = 'Keyword.Exit.Bad.ps1'; Rule = 'KeywordCase' }
        @{ Fixture = 'Get-foo-Sensor.ps1'; Rule = 'FileName' }
        @{ Fixture = 'BlockParamScope.Bad.ps1'; Rule = 'LocalCasing' }
        @{ Fixture = 'ScriptScopeFull.Bad.ps1'; Rule = 'LocalCasing' }
        @{ Fixture = 'LocalFull.Bad.ps1'; Rule = 'LocalCasing' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-NamingViolation' | Should -Contain $Rule
    }

    It 'accepts a scoped variable beside a parameter of the same name in <Fixture>' -ForEach @(
        @{ Fixture = 'ScopedShadow.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-NamingViolation' | Should -Not -Contain 'ParameterShadow'
    }

    It 'does not treat an identifier as a keyword in <Fixture>' -ForEach @(
        @{ Fixture = 'Keyword.Identifier.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-NamingViolation' | Should -Not -Contain 'KeywordCase'
    }

    It 'ignores a provider-qualified assignment in <Fixture>' -ForEach @(
        @{ Fixture = 'Provider.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-NamingViolation' | Should -Not -Contain 'LocalCasing'
    }

    It 'does not throw on a script without an end block in <Fixture>' -ForEach @(
        @{ Fixture = 'BeginOnly-Sensor.ps1' }
    ) {
        { Get-RuleFromFixture -Fixture $Fixture -Check 'Get-NamingViolation' } | Should -Not -Throw
    }

    It 'flags <Fixture> with <Rule>' -ForEach @(
        @{ Fixture = 'ShadowLocal.Bad.ps1'; Rule = 'ParameterShadow' }
        @{ Fixture = 'LocalScope.Bad.ps1'; Rule = 'LocalCasing' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-NamingViolation' | Should -Contain $Rule
    }

    It 'flags <Fixture> without a top-level exit' -ForEach @(
        @{ Fixture = 'NoExit-Sensor.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'MissingExit'
    }

    It 'accepts <Fixture> with a top-level exit' -ForEach @(
        @{ Fixture = 'WithExit-Sensor.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'MissingExit'
    }

    It 'flags a top-level state change without ShouldProcess in <Fixture>' -ForEach @(
        @{ Fixture = 'ScriptShouldProcess.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Contain 'ScriptShouldProcess'
    }

    It 'accepts SupportsShouldProcess in <Fixture>' -ForEach @(
        @{ Fixture = 'ScriptShouldProcess.Good.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-AstViolation' | Should -Not -Contain 'ScriptShouldProcess'
    }

    It 'flags a missing header in <Fixture>' -ForEach @(
        @{ Fixture = 'MissingRequires.Bad.ps1' }
    ) {
        Get-RuleFromFixture -Fixture $Fixture -Check 'Get-HeaderViolation' | Should -Contain 'MissingRequires'
    }

    It 'accepts a complete header in <Fixture>' -ForEach @(
        @{ Fixture = 'Header.Good.ps1' }
    ) {
        @(Get-RuleFromFixture -Fixture $Fixture -Check 'Get-HeaderViolation') | Should -BeNullOrEmpty
    }
}

Describe 'PowerShell standards: header allowances' {
    BeforeAll {
        function Get-HeaderAllowanceViolation {
            param([string] $Name, [string] $RelativePath, [string] $Header, [string] $Body)
            $repository = New-StandardsRepository -Name $Name -Baseline '@{ }' -Files @()
            $target = Join-Path -Path $repository -ChildPath $RelativePath
            New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
            Write-LfFile -Path $target -Text ($Header + "`n`n" + $Body)
            & git -C $repository add --all
            @(Get-HeaderViolation -RepositoryRoot $repository | Where-Object { $_.Rule -eq 'MissingRequires' } | ForEach-Object { $_.Message })
        }
    }
    It 'accepts <Name> with its recorded header' -ForEach @(
        @{ Name = 'ps51-desktop'; RelativePath = 'Scripts/System/Invoke-PowerStigAudit.ps1'; Header = "#Requires -Version 5.1`n#Requires -PSEdition Desktop"; Body = "[CmdletBinding()]`nparam()`n" }
        @{ Name = 'helper-51'; RelativePath = 'Tests/TestHelpers.psm1'; Header = '#Requires -Version 5.1'; Body = "`$script:Probe = 1`n" }
        @{ Name = 'agent-74'; RelativePath = 'Scripts/System/Set-Agent.ps1'; Header = "#Requires -Version 7.4`n# agent-callable"; Body = "[CmdletBinding()]`nparam()`n" }
    ) {
        Get-HeaderAllowanceViolation -Name $Name -RelativePath $RelativePath -Header $Header -Body $Body | Should -BeNullOrEmpty
    }
    It 'rejects <Name> with an insufficient header' -ForEach @(
        @{ Name = 'ps51-half'; RelativePath = 'Scripts/System/Invoke-PowerStigAudit.ps1'; Header = '#Requires -Version 5.1'; Body = "[CmdletBinding()]`nparam()`n"; Pattern = 'PSEdition Desktop' }
        @{ Name = 'helper-7'; RelativePath = 'Tests/TestHelpers.psm1'; Header = '#Requires -Version 7.0'; Body = "`$script:Probe = 1`n"; Pattern = '5\.1' }
        @{ Name = 'other-51'; RelativePath = 'Scripts/System/Get-Other.ps1'; Header = "#Requires -Version 5.1`n#Requires -PSEdition Desktop"; Body = "[CmdletBinding()]`nparam()`n"; Pattern = '7\.0' }
        @{ Name = 'agent-70'; RelativePath = 'Scripts/System/Set-Agent.ps1'; Header = "#Requires -Version 7.0`n# agent-callable"; Body = "[CmdletBinding()]`nparam()`n"; Pattern = '7\.4' }
        @{ Name = 'after-code-74'; RelativePath = 'Scripts/System/Set-Agent.ps1'; Header = '#Requires -Version 7.4'; Body = "[CmdletBinding()]`nparam() # agent-callable`n"; Pattern = '7\.0' }
        @{ Name = 'unmarked-74'; RelativePath = 'Scripts/System/Set-Agent.ps1'; Header = '#Requires -Version 7.4'; Body = "[CmdletBinding()]`nparam()`n"; Pattern = '7\.0' }
    ) {
        Get-HeaderAllowanceViolation -Name $Name -RelativePath $RelativePath -Header $Header -Body $Body | Should -Match $Pattern
    }
}

Describe 'PowerShell standards: test files and module function files' {
    BeforeAll {
        function Get-ExemptionRule {
            param([string] $Name, [hashtable] $File, [string] $Check)
            $repository = New-StandardsRepository -Name $Name -Baseline '@{ }' -Files @()
            foreach ($relative in $File.Keys) {
                $target = Join-Path -Path $repository -ChildPath $relative
                New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
                Write-LfFile -Path $target -Text $File[$relative]
            }
            & git -C $repository add --all
            @(& $Check -RepositoryRoot $repository | ForEach-Object { '{0}|{1}' -f $_.Path, $_.Rule })
        }

        $script:FunctionBody = "function Get-Probe {`n    [CmdletBinding()]`n    param()`n    'probe'`n}`n"
        $script:StrictLoader = "#Requires -Version 7.0`n`nSet-StrictMode -Version 3.0`n"
    }

    # A top-level Set-StrictMode in a Pester file does not reach BeforeAll or It (#281).
    It 'does not flag a Pester test file without strict mode' {
        $found = Get-ExemptionRule -Name 'pester-strict' -Check 'Get-NamingViolation' -File @{
            'Tests/Sample.Tests.ps1'       = "Describe 'x' {`n    It 'y' { 1 | Should -Be 1 }`n}`n"
            'Tests/Unit/Nested.Tests.ps1'  = "Describe 'x' { }`n"
            'Tests/Install-Helper.ps1'     = "'helper'`n"
        }
        $found | Should -Not -Contain 'Tests/Sample.Tests.ps1|MissingStrictMode'
        $found | Should -Not -Contain 'Tests/Unit/Nested.Tests.ps1|MissingStrictMode'
        $found | Should -Contain 'Tests/Install-Helper.ps1|MissingStrictMode'
    }

    It 'exempts a module function file from the header and strict-mode rules when its loader sets strict mode' {
        $files = @{
            'Modules/Probe/Probe.psm1'                   = $script:StrictLoader
            'Modules/Probe/Public/Get-Probe.ps1'         = $script:FunctionBody
            'Modules/Probe/Private/Get-ProbeHelper.ps1'  = $script:FunctionBody
        }
        $found = @(Get-ExemptionRule -Name 'function-header' -Check 'Get-HeaderViolation' -File $files)
        $found += @(Get-ExemptionRule -Name 'function-naming' -Check 'Get-NamingViolation' -File $files)
        $found | Where-Object { $_ -match '\|(MissingRequires|MissingParamBlock|MissingStrictMode)$' } | Should -BeNullOrEmpty
    }

    It 'keeps MissingStrictMode on a function file when its loader <Case>' -ForEach @(
        @{ Case = 'does not set strict mode'; Loader = "#Requires -Version 7.0`n" }
        @{ Case = 'is missing'; Loader = $null }
    ) {
        $files = @{ 'Modules/Probe/Public/Get-Probe.ps1' = $script:FunctionBody }
        if ($null -ne $Loader) { $files['Modules/Probe/Probe.psm1'] = $Loader }
        $found = Get-ExemptionRule -Name ('function-strict-' + [guid]::NewGuid()) -Check 'Get-NamingViolation' -File $files
        $found | Should -Contain 'Modules/Probe/Public/Get-Probe.ps1|MissingStrictMode'
    }

    It 'still checks a module file that is not a direct Public or Private function file' -ForEach @(
        @{ Path = 'Modules/Probe/Other/Get-Probe.ps1' }
        @{ Path = 'Modules/Probe/Public/Sub/Get-Probe.ps1' }
    ) {
        $found = Get-ExemptionRule -Name ('non-function-' + [guid]::NewGuid()) -Check 'Get-HeaderViolation' -File @{
            $Path = $script:FunctionBody
        }
        $found | Should -Contain "$Path|MissingRequires"
        $found | Should -Contain "$Path|MissingParamBlock"
    }

    # A script that only defines functions has no top-level param() or strict mode (#395).
    It 'accepts a function library whose functions set strict mode <Where>' -ForEach @(
        @{ Where = 'first'; Body = "    param()`n    Set-StrictMode -Version 3.0`n    'x'" }
        @{ Where = 'in begin'; Body = "    param()`n    begin {`n        Set-StrictMode -Version 3.0`n    }`n    process { 'x' }" }
        @{ Where = 'in dynamicparam and in begin'; Body = "    [CmdletBinding()]`n    param()`n    dynamicparam { Set-StrictMode -Version 3.0 }`n    begin { Set-StrictMode -Version 3.0 }`n    end { 'x' }" }
    ) {
        $files = @{ 'Scripts/General/Get-Probe.ps1' = "#Requires -Version 7.0`n`nfunction Get-Probe {`n$Body`n}`n`nfunction Get-Other {`n$Body`n}`n" }
        $found = foreach ($check in 'Get-HeaderViolation', 'Get-NamingViolation') { Get-ExemptionRule -Name ('library-' + [guid]::NewGuid()) -Check $check -File $files }
        $found | Should -BeNullOrEmpty
    }

    It 'flags a function library with a function that <Case>' -ForEach @(
        @{ Case = 'does not set strict mode'; Body = "'x'" }
        @{ Case = 'sets another version'; Body = 'Set-StrictMode -Version Latest' }
        @{ Case = 'sets it only in a nested function'; Body = "function Get-Inner { Set-StrictMode -Version 3.0 }" }
        @{ Case = 'sets it only in a condition'; Body = 'if ($true) { Set-StrictMode -Version 3.0 }' }
        @{ Case = 'sets it only in process'; Body = "process { Set-StrictMode -Version 3.0 }`nend { 'x' }" }
        @{ Case = 'does work before it'; Body = "return 1`nSet-StrictMode -Version 3.0" }
        @{ Case = 'does work before it in begin'; Body = "begin {`n'x'`nSet-StrictMode -Version 3.0`n}`nend { 'x' }" }
        @{ Case = 'has a dynamicparam block without it'; Body = "dynamicparam { 'x' }`nbegin { Set-StrictMode -Version 3.0 }`nend { 'x' }" }
        @{ Case = 'sets it only in end, after begin'; Body = "begin { 'x' }`nend { Set-StrictMode -Version 3.0 }" }
    ) {
        $files = @{ 'Scripts/General/Get-Probe.ps1' = "#Requires -Version 7.0`nfunction Get-Probe { Set-StrictMode -Version 3.0 }`nfunction Get-Other {`n$Body`n}`n" }
        Get-ExemptionRule -Name ('library-' + [guid]::NewGuid()) -Check 'Get-NamingViolation' -File $files | Should -Be 'Scripts/General/Get-Probe.ps1|MissingStrictMode'
    }

    It 'still needs both in a script that also <Case>' -ForEach @(
        @{ Case = 'runs a statement'; Tail = 'Get-Probe' }, @{ Case = 'sets a variable'; Tail = '$probe = 1' }
    ) {
        $files = @{ 'Scripts/General/Get-Probe.ps1' = "#Requires -Version 7.0`nfunction Get-Probe { Set-StrictMode -Version 3.0 }`n$Tail`n" }
        $found = foreach ($check in 'Get-HeaderViolation', 'Get-NamingViolation') { Get-ExemptionRule -Name ('library-' + [guid]::NewGuid()) -Check $check -File $files }
        $found | Should -Be @('Scripts/General/Get-Probe.ps1|MissingParamBlock', 'Scripts/General/Get-Probe.ps1|MissingStrictMode')
    }

    # Only PowerShell 7.3 and later know the clean block.
    It 'still needs both in a script with a clean block' -Skip:($PSVersionTable.PSVersion -lt [version]'7.3') {
        $files = @{ 'Scripts/General/Get-Probe.ps1' = "#Requires -Version 7.0`nend {`nfunction Get-Probe { Set-StrictMode -Version 3.0 }`n}`nclean { 'x' }`n" }
        $found = foreach ($check in 'Get-HeaderViolation', 'Get-NamingViolation') { Get-ExemptionRule -Name ('library-' + [guid]::NewGuid()) -Check $check -File $files }
        $found | Should -Be @('Scripts/General/Get-Probe.ps1|MissingParamBlock', 'Scripts/General/Get-Probe.ps1|MissingStrictMode')
    }

    It 'still needs [CmdletBinding()] on the param() block of a script that only defines functions' {
        $files = @{ 'Scripts/General/Get-Probe.ps1' = "#Requires -Version 7.0`nparam()`nfunction Get-Probe { Set-StrictMode -Version 3.0 }`n" }
        Get-ExemptionRule -Name 'library-param' -Check 'Get-HeaderViolation' -File $files | Should -Be 'Scripts/General/Get-Probe.ps1|MissingCmdletBinding'
    }

    It 'accepts the file name <Path> with <Count> function(s)' -ForEach @(
        @{ Path = 'Modules/Probe/Private/ProbeHelpers.ps1'; Count = 2; Function = 'Get-Probe' }
        @{ Path = 'Modules/Probe/Private/Get-Probe.ps1'; Count = 2; Function = 'Get-Probe' }
        @{ Path = 'Modules/Probe/Private/Get-Probe.ps1'; Count = 1; Function = 'Get-Probe' }
        @{ Path = '.build.ps1'; Count = 0; Function = '' }
    ) {
        $text = (@(1..2 | Select-Object -First $Count | ForEach-Object { "function $Function$(if ($_ -eq 2) { 'Two' }) { }" }) -join "`n") + "`n"
        Get-ExemptionRule -Name ('name-' + [guid]::NewGuid()) -Check 'Get-NamingViolation' -File @{ $Path = $text } | Should -Not -Contain "$Path|FileName"
    }

    It 'flags the file name <Path> with <Count> function(s)' -ForEach @(
        @{ Path = 'Modules/Probe/Private/ProbeHelpers.ps1'; Count = 1 }
        @{ Path = 'Modules/Probe/Private/Get-Other.ps1'; Count = 1 }
        @{ Path = 'Modules/Probe/Private/ProbeHelpers.ps1'; Count = 0 }
        @{ Path = 'Modules/Probe/Private/probeHelpers.ps1'; Count = 2 }
        @{ Path = 'Modules/Probe/Private/Probe_Helpers.ps1'; Count = 2 }
        @{ Path = 'Modules/Probe/Private/Fetch-Probe.ps1'; Count = 2 }
        @{ Path = 'Modules/Probe/Public/ProbeHelpers.ps1'; Count = 2 }
        @{ Path = 'Scripts/General/ProbeHelpers.ps1'; Count = 2 }
        @{ Path = 'Scripts/.build.ps1'; Count = 0 }
    ) {
        $text = (@('function Get-Probe { }', 'function Get-ProbeTwo { }' | Select-Object -First $Count) -join "`n") + "`n"
        Get-ExemptionRule -Name ('name-' + [guid]::NewGuid()) -Check 'Get-NamingViolation' -File @{ $Path = $text } | Should -Contain "$Path|FileName"
    }
}

Describe 'PowerShell standards: comment-based help' {
    BeforeAll {
        function New-HelpRepository {
            param(
                [Parameter(Mandatory)]
                [string] $Name,

                [Parameter(Mandatory)]
                [string] $RelativePath,

                [Parameter(Mandatory)]
                [string] $Text
            )

            $repository = Join-Path -Path $TestDrive -ChildPath $Name
            $target = Join-Path -Path $repository -ChildPath $RelativePath
            New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
            Write-LfFile -Path $target -Text $Text
            & git -C $repository init --quiet
            & git -C $repository add --all
            $repository
        }

        # No parameters, so one example is enough; this is the clean case the grade must accept.
        $script:CompleteScriptHelp = @'
#Requires -Version 7.0

<#
.SYNOPSIS
    Writes a probe value.

.DESCRIPTION
    Writes a probe value to the pipeline and changes nothing.

.EXAMPLE
    ./Get-Probe.ps1

.NOTES
    None
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

'probe'
'@

        # One parameter needs two examples, so one example grades Partial.
        $script:PartialScriptHelp = @'
#Requires -Version 7.0

<#
.SYNOPSIS
    Writes a probe value.

.DESCRIPTION
    Writes a probe value to the pipeline and changes nothing.

.PARAMETER Value
    The value to write.

.EXAMPLE
    ./Get-Probe.ps1 -Value 1

.NOTES
    None
#>
[CmdletBinding()]
param(
    [int] $Value
)

Set-StrictMode -Version 3.0

$Value
'@

        $script:PartialModule = @'
function Get-Probe {
    <#
    .SYNOPSIS
        Returns a probe value.

    .DESCRIPTION
        Returns the value it was given and changes nothing.

    .PARAMETER Value
        The value to return.

    .EXAMPLE
        Get-Probe -Value 1

    .NOTES
        None
    #>
    param(
        [int] $Value
    )

    $Value
}

Export-ModuleMember -Function Get-Probe
'@
    }

    It 'flags a script graded below Complete' {
        $repository = New-HelpRepository -Name 'help-partial' -RelativePath 'Scripts/Get-Probe.ps1' -Text $script:PartialScriptHelp

        $finding = @(Get-HelpViolation -RepositoryRoot $repository)

        $finding.Rule | Should -Contain 'HelpGrade'
        $finding[0].Message | Should -Match 'script help graded Partial'
        $finding[0].Message | Should -Match 'EXAMPLE'
    }

    It 'accepts a script graded Complete' {
        $repository = New-HelpRepository -Name 'help-complete' -RelativePath 'Scripts/Get-Probe.ps1' -Text $script:CompleteScriptHelp

        @(Get-HelpViolation -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }

    It 'flags an exported module function graded below Complete' {
        $repository = New-HelpRepository -Name 'help-module' -RelativePath 'Modules/Probe/Probe.psm1' -Text $script:PartialModule

        $finding = @(Get-HelpViolation -RepositoryRoot $repository)

        $finding.Rule | Should -Contain 'HelpGrade'
        $finding[0].Message | Should -Match 'function Get-Probe'
    }

    It 'exempts Tests/ from the help standard' {
        $repository = New-HelpRepository -Name 'help-tests' -RelativePath 'Tests/Sample.Tests.ps1' -Text "'x'`n"

        @(Get-HelpViolation -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }

    It 'does not grade a script that is not tracked' {
        $repository = New-HelpRepository -Name 'help-untracked' -RelativePath 'Scripts/Get-Probe.ps1' -Text $script:PartialScriptHelp
        & git -C $repository rm --cached --quiet 'Scripts/Get-Probe.ps1'

        @(Get-HelpViolation -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }
}
