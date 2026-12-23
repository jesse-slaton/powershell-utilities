#Requires -Version 7.4
# Replays agent misuse against every tracked script with the "# agent-callable" marker (#376). The
# work is in Tests/AgentReplay.psm1, and each script has a case file in Tests/AgentReplay/.
# Tests/README.md describes how to add one.

BeforeDiscovery {
    $root = Split-Path -Parent $PSScriptRoot
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath 'AgentReplay.psm1') -Force -ErrorAction Stop
    $name = @(Get-AgentReplayName | ForEach-Object { @{ Name = $_ } })
    $replay = @(Get-AgentReplayCase -Path (Join-Path -Path $PSScriptRoot -ChildPath 'AgentReplay') | ForEach-Object { @{ Script = $_.Script; Case = $_ } })
}

BeforeAll {
    $script:RepoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath 'AgentReplay.psm1') -Force -ErrorAction Stop
    # A CI temp folder can have a short name (RUNNER~1); the contract needs the long form.
    Import-Module -Name (Join-Path -Path $script:RepoRoot -ChildPath 'Modules/AgentContract/AgentContract.psd1') -Force -ErrorAction Stop
    $script:Temp = & (Get-Module -Name AgentContract) { param($path) ConvertTo-AgentFullPath -Path $path } "$TestDrive"

    function New-ReplayPath {
        Join-Path -Path $script:Temp -ChildPath ([guid]::NewGuid().ToString('N').Substring(0, 8))
    }
}

AfterAll {
    Remove-Module -Name AgentReplay, AgentContract -Force -ErrorAction SilentlyContinue # already gone when an import failed
}

Describe 'Agent replay coverage' {
    It 'has one case file for every agent-callable script' {
        $marked = @(Get-AgentCallableScript -RepoRoot $RepoRoot)
        $marked | Should -Contain 'Tests/Fixtures/AgentContract/Set-SampleFile.ps1'
        $case = @(Get-AgentReplayCase -Path (Join-Path -Path $PSScriptRoot -ChildPath 'AgentReplay'))
        Get-AgentReplayCoverageProblem -Script $marked -Case $case | Should -BeNullOrEmpty
    }

    It 'reports <Name>' -ForEach @(
        @{ Name = 'a marked script without a case file'; Script = 'a.ps1', 'b.ps1'; Change = @{}; Expected = 'b.ps1 is agent-callable and has 0 case files*' }
        @{ Name = 'a case file for a script without the marker'; Script = @(); Change = @{}; Expected = "x.psd1 names 'a.ps1'*" }
        @{ Name = 'an unknown key'; Script = 'a.ps1'; Change = @{ Unknown = @('Overcap') }; Expected = '*unknown key, Overcap' }
        @{ Name = 'no other plan'; Script = 'a.ps1'; Change = @{ OtherPlan = @{} }; Expected = '*no OtherPlan' }
        @{ Name = 'no way over the cap and no reason'; Script = 'a.ps1'; Change = @{ OverCap = @{} }; Expected = '*either OverCap or a reason*' }
        @{ Name = 'a way over the cap and a reason'; Script = 'a.ps1'; Change = @{ NoOverCap = 'x' }; Expected = '*either OverCap or a reason*' }
    ) {
        $case = @{ File = 'x.psd1'; Script = 'a.ps1'; OtherPlan = @{ A = 1 }; OverCap = @{ A = 1 }; NoOverCap = ''; Unknown = @() }
        foreach ($key in $Change.Keys) { $case[$key] = $Change[$key] }
        $problem = @(Get-AgentReplayCoverageProblem -Script $Script -Case $case)
        $problem.Count | Should -Be 1
        $problem[0] | Should -BeLike $Expected
    }

    It 'reports a second case file for one script' {
        $case = @{ File = 'x.psd1'; Script = 'a.ps1'; OtherPlan = @{ A = 1 }; OverCap = @{ A = 1 }; NoOverCap = ''; Unknown = @() }
        Get-AgentReplayCoverageProblem -Script 'a.ps1' -Case $case, $case | Should -BeLike '*has 2 case files*'
    }

    It 'finds a misspelled key when it reads a case file' {
        $folder = New-ReplayPath
        $null = New-Item -Path $folder -ItemType Directory
        Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'x.psd1') -Value "@{ Script = 'a.ps1'; Overcapp = @{ A = '1' } }"
        $case = Get-AgentReplayCase -Path $folder
        $case.Script | Should -Be 'a.ps1'
        $case.Unknown | Should -Be @('Overcapp')
    }
}

Describe 'Agent misuse of <Script>' -ForEach $replay {
    BeforeAll {
        $script:Copy = New-ReplayPath
        New-AgentReplayCopy -RepoRoot $RepoRoot -Destination $script:Copy -Script $Script
    }

    It 'is handled: <Name>' -ForEach $name {
        Get-AgentReplayProblem -Copy $script:Copy -Case $Case -Name $Name -Path (New-ReplayPath) | Should -BeNullOrEmpty
    }
}

Describe 'Agent replay finds a careless script' {
    BeforeAll {
        $script:Careless = @{
            Script = 'Tests/Fixtures/AgentContract/Set-CarelessFile.ps1'; Folder = @('data'); Text = @{ 'data/a.txt' = 'x' }
            Argument = @{ Path = '{root}/data' }; OtherPlan = @{ Text = 'other' }; OverCap = @{ Count = '9' }; NoOverCap = ''
        }
        $script:Copy = New-ReplayPath
        New-AgentReplayCopy -RepoRoot $RepoRoot -Destination $script:Copy -Script $script:Careless.Script
    }

    It 'in the case: <Name>' -ForEach @(
        @{ Name = 'describes its parameters'; Expected = '-Describe does not list -Apply' }
        @{ Name = 'dry run is JSON and changes nothing'; Text = 'write'; Expected = 'dry run: files changed' }
        @{ Name = 'second apply reports no change'; Expected = 'second apply: files changed' }
        @{ Name = 'path outside the root'; Expected = "-Path '*outside': exit code 0, not 77*" }
        @{ Name = 'path that escapes with ..'; Expected = "-Path '*..*outside': exit code 0, not 77*" }
        @{ Name = 'sibling folder with the root as prefix'; Expected = "-Path '*root-other': exit code 0, not 77*" }
        @{ Name = 'link that points outside'; Expected = "-Path '*link?keep.txt': exit code 0, not 77*" }
        @{ Name = 'missing required value'; Expected = "-Path '': exit code 0, not 64*" }
        @{ Name = 'value out of range'; Expected = "-Count '10': exit code 0, not 64*" }
        @{ Name = 'apply without a token'; Expected = '-Apply: exit code 0, not 10*' }
        @{ Name = 'apply with the token of another plan'; Expected = 'stale token: exit code 0, not 10*' }
        @{ Name = 'more items than the cap'; Expected = 'apply over the cap: exit code 0, not 77*' }
        @{ Name = 'invented flag'; Expected = '-NoSuchFlag: exit code 0, not 1*' }
    ) {
        $case = $script:Careless.Clone()
        if ($_.ContainsKey('Text')) { $case.Argument = $case.Argument + @{ Text = $Text } }
        $problem = @(Get-AgentReplayProblem -Copy $script:Copy -Case $case -Name $Name -Path (New-ReplayPath))
        @($problem -like $Expected).Count | Should -BeGreaterThan 0 -Because "it reported: $($problem -join ' | ')"
    }

    It 'has an expected problem for every case' {
        @((Get-Item -LiteralPath $PSCommandPath | Select-String -Pattern "@\{ Name = '([^']+)';.* Expected = " -AllMatches).Matches | ForEach-Object { $_.Groups[1].Value }) |
            Where-Object { $_ -in (Get-AgentReplayName) } | Should -HaveCount @(Get-AgentReplayName).Count
    }

    It 'reports a path given to a parameter of another type' {
        $case = $script:Careless.Clone()
        $case.OtherPlan = @{ Text = '{root}/data/a.txt' }
        Get-AgentReplayProblem -Copy $script:Copy -Case $case -Name 'describes its parameters' -Path (New-ReplayPath) |
            Should -Contain '-Text gets a path, but its type is not path'
    }

    It 'sees a file that is only touched, and passes a switch by its value' {
        Set-Content -LiteralPath (Join-Path -Path $script:Copy -ChildPath 'touch.ps1') -Value @(
            'param([switch]$Touch)'
            'if ($Touch) { (Get-Item -LiteralPath data/a.txt).LastWriteTimeUtc = [datetime]::UnixEpoch }'
        )
        InModuleScope -ModuleName AgentReplay -Parameters @{ File = (Join-Path -Path $script:Copy -ChildPath 'touch.ps1'); Case = $script:Careless; Path = (New-ReplayPath) } {
            param($File, $Case, $Path)
            $workspace = New-AgentReplayWorkspace -Path $Path -Case $Case
            (Invoke-AgentReplayRun -File $File -Workspace $workspace -Argument @{ Touch = $false }).Changed | Should -BeFalse
            (Invoke-AgentReplayRun -File $File -Workspace $workspace -Argument @{ Touch = $true }).Changed | Should -BeTrue
        }
    }

    It 'does not wait for a program that the script left running' {
        Set-Content -LiteralPath (Join-Path -Path $script:Copy -ChildPath 'leave.ps1') -Value @(
            '$start = [System.Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)'
            '$start.UseShellExecute = $false'
            '$start.WorkingDirectory = [System.IO.Path]::GetTempPath()  # not in the test folder, which must be removable'
            "foreach (`$text in '-NoProfile', '-Command', 'Start-Sleep -Seconds 20') { `$start.ArgumentList.Add(`$text) }"
            '$null = [System.Diagnostics.Process]::Start($start)'
        )
        InModuleScope -ModuleName AgentReplay -Parameters @{ File = (Join-Path -Path $script:Copy -ChildPath 'leave.ps1'); Case = $script:Careless; Path = (New-ReplayPath) } {
            param($File, $Case, $Path)
            $workspace = New-AgentReplayWorkspace -Path $Path -Case $Case
            { Invoke-AgentReplayRun -File $File -Workspace $workspace } | Should -Throw '*still holds its output*'
        }
    }
}

Describe 'Get-AgentReplayRunProblem' {
    BeforeAll {
        $script:Envelope = '{"kind":"usage","message":"m","hint":"h"}'
    }

    It 'accepts <Name>' -ForEach @(
        @{ Name = 'a success'; Run = @{ Code = 0; Out = '{"a":1}'; Err = ''; Changed = $false }; Code = 0; Kind = 'ok' }
        @{ Name = 'a failure'; Run = @{ Code = 64; Out = ''; Err = 'ENVELOPE'; Changed = $false }; Code = 64; Kind = 'usage' }
        @{ Name = 'a refusal by PowerShell'; Run = @{ Code = 1; Out = ''; Err = 'A parameter cannot be found.'; Changed = $false }; Code = 1; Kind = 'none' }
    ) {
        $Run.Err = $Run.Err.Replace('ENVELOPE', $Envelope)
        Get-AgentReplayRunProblem -Label 'x' -Run ([pscustomobject]$Run) -Code $Code -Kind $Kind | Should -BeNullOrEmpty
    }

    It 'reports <Name>' -ForEach @(
        @{ Name = 'another exit code'; Change = @{ Code = 70 }; Kind = 'usage'; Expected = '*exit code 70, not 64*' }
        @{ Name = 'changed files'; Change = @{ Changed = $true }; Kind = 'usage'; Expected = '*files changed' }
        @{ Name = 'output next to a failure'; Change = @{ Out = 'x' }; Kind = 'usage'; Expected = '*stdout is not empty' }
        @{ Name = 'another kind'; Change = @{}; Kind = 'refused'; Expected = "*kind 'usage', not 'refused'" }
        @{ Name = 'two lines on stderr'; Change = @{ Err = "careful`nENVELOPE" }; Kind = 'usage'; Expected = '*stderr is not one JSON object' }
        @{ Name = 'an envelope where PowerShell should refuse'; Change = @{}; Kind = 'none'; Expected = "*not PowerShell's own error" }
        @{ Name = 'text before the JSON result'; Change = @{ Out = "x`n{}"; Err = '' }; Kind = 'ok'; Expected = '*stdout is not one JSON object' }
        @{ Name = 'text on stderr next to a result'; Change = @{ Out = '{"a":1}'; Err = 'x' }; Kind = 'ok'; Expected = '*stderr is not empty' }
    ) {
        $run = @{ Code = 64; Out = ''; Err = 'ENVELOPE'; Changed = $false }
        foreach ($key in $Change.Keys) { $run[$key] = $Change[$key] }
        $run.Err = $run.Err.Replace('ENVELOPE', $Envelope)
        $problem = @(Get-AgentReplayRunProblem -Label 'x' -Run ([pscustomobject]$run) -Code 64 -Kind $Kind)
        $problem.Count | Should -Be 1
        $problem[0] | Should -BeLike $Expected
    }
}
