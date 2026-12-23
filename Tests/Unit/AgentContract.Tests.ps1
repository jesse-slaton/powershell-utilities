#Requires -Version 7.4
# Contract tests for Modules/AgentContract (#374). Most run the fixture script
# Tests/Fixtures/AgentContract/Set-SampleFile.ps1 in a child pwsh, as an agent would, and check
# stdout, stderr and the exit code separately. The fixture replaces the machine variable reader;
# nothing here reads or changes a machine setting except the one test of the real reader, which
# only reads.

BeforeDiscovery {
    $script:OnWindows = $env:OS -eq 'Windows_NT'
}

BeforeAll {
    $script:RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $script:Manifest = Join-Path -Path $script:RepoRoot -ChildPath 'Modules/AgentContract/AgentContract.psd1'
    $script:Fixture = Join-Path -Path $script:RepoRoot -ChildPath 'Tests/Fixtures/AgentContract/Set-SampleFile.ps1'
    $script:Pwsh = (Get-Process -Id $PID).Path
    Import-Module -Name $script:Manifest -Force -ErrorAction Stop

    function Invoke-Fixture {
        param([string[]]$Argument = @(), [string]$Root = $script:Root, [hashtable]$Environment = @{})
        $start = [System.Diagnostics.ProcessStartInfo]::new($script:Pwsh)
        foreach ($text in @('-NoProfile', '-NonInteractive', '-File', $script:Fixture) + $Argument) { $start.ArgumentList.Add($text) }
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $start.RedirectStandardInput = $true
        $start.UseShellExecute = $false
        $start.WorkingDirectory = $script:Root  # so a relative path would land inside the root
        $start.Environment['AGENT_CONTRACT_TEST_ROOT'] = $Root
        foreach ($name in $Environment.Keys) { $start.Environment[$name] = $Environment[$name] }
        $process = [System.Diagnostics.Process]::Start($start)
        $process.StandardInput.Close()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(60000)) { $process.Kill($true); throw 'The fixture did not finish in 60 seconds.' }
        [pscustomobject]@{ Code = $process.ExitCode; Out = $stdout.GetAwaiter().GetResult(); Err = $stderr.GetAwaiter().GetResult() }
    }

    function Get-Tree {
        # Every file and folder in the case folder with the text of the files.
        @(Get-ChildItem -LiteralPath $script:Case -Recurse -Force | Sort-Object -Property FullName | ForEach-Object {
                if ($_.PSIsContainer) { $_.FullName } else { "$($_.FullName)=$(Get-Content -LiteralPath $_.FullName -Raw)" }
            }) -join "`n"
    }

    function Get-Success {
        param($Run)
        $Run.Err | Should -BeNullOrEmpty
        $Run.Code | Should -Be 0
        @($Run.Out.TrimEnd() -split "`n").Count | Should -Be 1 -Because 'stdout holds one JSON document'
        $Run.Out | ConvertFrom-Json -ErrorAction Stop
    }

    function Assert-Failure {
        # Checks the envelope and that nothing was written; returns the error object.
        param($Run, [int]$Code, [string]$Kind, [string]$Before)
        $Run.Code | Should -Be $Code -Because $Run.Err
        $Run.Out | Should -BeNullOrEmpty
        $Run.Err | Should -Match '^\{[^\r\n]+\}\r?\n$' -Because 'stderr holds one JSON line'
        $envelope = $Run.Err | ConvertFrom-Json -ErrorAction Stop
        @($envelope.PSObject.Properties.Name) -join ',' | Should -Be 'kind,message,hint'
        $envelope.kind | Should -Be $Kind
        $envelope.message | Should -Not -BeNullOrEmpty
        $envelope.hint | Should -Not -BeNullOrEmpty
        if ($Before) { Get-Tree | Should -Be $Before -Because 'a refused run writes nothing' }
        $envelope
    }

    function New-Link {
        param([string]$Path, [string]$Target)
        # A junction needs no rights on Windows; a symbolic link would.
        $null = New-Item -Path $Path -ItemType $(if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }) -Target $Target -ErrorAction Stop
    }

    function Get-Token {
        param([string[]]$Argument = @('-Path', $script:Folder))
        (Get-Success (Invoke-Fixture -Argument $Argument)).planToken
    }
}

AfterAll {
    Remove-Module -Name AgentContract -Force -ErrorAction SilentlyContinue # already gone when the import failed
}

Describe 'AgentContract' {
    BeforeEach {
        $script:Case = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N').Substring(0, 8))
        $null = New-Item -Path $script:Case -ItemType Directory
        # A CI temp folder can have a short name (RUNNER~1); the module works with the long form.
        $script:Case = & (Get-Module -Name AgentContract) { param($path) ConvertTo-AgentFullPath -Path $path } $script:Case
        $script:Root = Join-Path -Path $script:Case -ChildPath 'root'
        $script:Folder = Join-Path -Path $script:Root -ChildPath 'data'
        $script:Outside = Join-Path -Path $script:Case -ChildPath 'outside'
        foreach ($path in $script:Folder, $script:Outside, "$($script:Root)-other") { $null = New-Item -Path $path -ItemType Directory }
    }

    Context 'dry run' {
        It 'is the default, prints one JSON document, returns a token and writes nothing' {
            $before = Get-Tree
            $result = Get-Success (Invoke-Fixture -Argument '-Path', $Folder)
            @($result.PSObject.Properties.Name) -join ',' | Should -Be 'operation,mode,changed,root,totalItems,maxItems,truncated,planToken,items,warnings'
            $result.mode | Should -Be 'dry_run'
            $result.changed | Should -BeFalse
            $result.totalItems | Should -Be 2
            $result.truncated | Should -BeFalse
            $result.planToken | Should -Match '^[0-9a-f]{64}$'
            @($result.items.state) | Should -Be @('pending', 'pending')
            $result.items[0].item.Text | Should -Be 'hello'
            @($result.warnings).Count | Should -Be 0
            Get-Tree | Should -Be $before
        }

        It 'is what -WhatIf means, even with -Apply and a valid token, with nothing extra on stdout' {
            $token = Get-Token
            $before = Get-Tree
            (Get-Success (Invoke-Fixture -Argument '-Path', $Folder, '-Apply', '-PlanToken', $token, '-WhatIf')).mode | Should -Be 'dry_run'
            Get-Tree | Should -Be $before
        }

        It 'keeps stdout and stderr clean whatever the script prints' {
            $result = Get-Success (Invoke-Fixture -Argument '-Path', $Folder, '-Mode', 'noisy', '-WhatIf', '-Verbose', '-Debug')
            @($result.warnings).Count | Should -Be 0
        }

        It 'returns warnings in the warnings array, also with -WarningAction SilentlyContinue' {
            $run = Invoke-Fixture -Argument '-Path', $Folder, '-Mode', 'warn', '-WarningAction', 'SilentlyContinue'
            @((Get-Success $run).warnings) | Should -Be @('careful')
        }

        It 'returns the stderr text of a native command as a warning' {
            @((Get-Success (Invoke-Fixture -Argument '-Path', $Folder, '-Mode', 'native')).warnings) -join '' | Should -Match 'native text'
        }

        It 'prints non-ASCII text as ASCII JSON that reads back unchanged' {
            $word = "caf$([char]0xE9)"
            $run = Invoke-Fixture -Argument '-Path', $Folder, '-Text', $word
            $run.Out | Should -Not -Match '[^\x00-\x7F]'
            (Get-Success $run).items[0].item.Text | Should -Be $word
        }
    }

    Context '-Describe' {
        It 'lists every parameter and the exit code table, before any other check' {
            $result = Get-Success (Invoke-Fixture -Argument '-Describe', '-Count', '99' -Root 'UNSET')
            @($result.parameters.name) -join ',' | Should -Be 'Path,Count,Text,Mode,Apply,PlanToken,Describe,WhatIf'
            $count = $result.parameters | Where-Object { $_.name -eq 'Count' }
            $count.type, $count.required, $count.minimum, $count.maximum, $count.default | Should -Be @('int', $false, 1, 9, 2)
            ($result.parameters | Where-Object { $_.name -eq 'Path' }).required | Should -BeTrue
            $result.maxItems | Should -Be 3
            @($result.exitCodes | ForEach-Object { "$($_.code) $($_.kind)" }) -join ', ' |
                Should -Be '0 ok, 10 confirmation_required, 64 usage, 66 not_found, 70 internal, 77 refused, 78 config'
        }

        It 'matches the table in the guide' {
            $guide = Get-Content -LiteralPath (Join-Path -Path $RepoRoot -ChildPath 'docs/guides/agent-scripts.md')
            $rows = & (Get-Module -Name AgentContract) { Get-AgentExitCode } | ForEach-Object { "| $($_.code) | ``$($_.kind)`` | $($_.description) |" }
            @($guide -match '^\| \d+ \| `') | Should -Be @($rows)
        }

        It 'prints the same table the failures use' {
            $module = Get-Module -Name AgentContract
            foreach ($entry in @(& $module { Get-AgentExitCode } | Where-Object { $_.code -ne 0 })) {
                $record = $null
                try { Exit-AgentContract -Kind $entry.kind -Message 'm' -Hint 'h' } catch { $record = $_ }
                (& $module { param($caught) ConvertTo-AgentFailure -ErrorRecord $caught } $record).ExitCode | Should -Be $entry.code
            }
        }
    }

    Context 'parameter values' {
        It 'exits 64 for <Name>' -ForEach @(
            @{ Name = 'a missing required value'; Argument = @(); Message = '-Path is required.' }
            @{ Name = 'a blank value'; Argument = @('-Path', 'FOLDER', '-Text', ' '); Message = '-Text is blank.' }
            @{ Name = 'a number below the range'; Argument = @('-Path', 'FOLDER', '-Count', '0'); Message = '-Count is less than 1.' }
            @{ Name = 'a number above the range'; Argument = @('-Path', 'FOLDER', '-Count', '10'); Message = '-Count is more than 9.' }
            @{ Name = 'text for a number'; Argument = @('-Path', 'FOLDER', '-Count', 'two'); Message = '-Count is not a whole number.' }
        ) {
            $before = Get-Tree
            $run = Invoke-Fixture -Argument @($Argument -replace '^FOLDER$', $Folder.Replace('$', '$$'))
            (Assert-Failure -Run $run -Code 64 -Kind 'usage' -Before $before).message | Should -Be $Message
        }

        It 'accepts both ends of the range' {
            (Get-Success (Invoke-Fixture -Argument '-Path', $Folder, '-Count', '1')).totalItems | Should -Be 1
            (Get-Success (Invoke-Fixture -Argument '-Path', $Folder, '-Count', '9')).totalItems | Should -Be 9
        }

        It 'leaves an invented flag to PowerShell: exit 1, no result' {
            $run = Invoke-Fixture -Argument '-Path', $Folder, '-Force'
            $run.Code | Should -Be 1
            $run.Out | Should -BeNullOrEmpty
        }
    }

    Context 'allowed root' {
        It 'exits 78 when the machine variable is <Name>' -ForEach @(
            @{ Name = 'not set'; Value = 'UNSET'; Message = 'is not set' }
            @{ Name = 'unreadable'; Value = 'THROW'; Message = 'could not be read' }
            @{ Name = 'a relative path'; Value = 'data'; Message = 'not a local absolute path' }
            @{ Name = 'a missing folder'; Value = 'MISSING'; Message = 'existing folder' }
            @{ Name = 'a file'; Value = 'FILE'; Message = 'existing folder' }
            @{ Name = 'a link'; Value = 'LINK'; Message = 'link or junction' }
        ) {
            $file = Join-Path -Path $Case -ChildPath 'file.txt'
            Set-Content -LiteralPath $file -Value 'x'
            $link = Join-Path -Path $Case -ChildPath 'link'
            New-Link -Path $link -Target $Root
            $value = switch ($Value) {
                'MISSING' { Join-Path -Path $Case -ChildPath 'nope' }
                'FILE' { $file }
                'LINK' { $link }
                default { $Value }
            }
            $before = Get-Tree
            $failure = Assert-Failure -Run (Invoke-Fixture -Argument '-Path', $Folder -Root $value) -Code 78 -Kind 'config' -Before $before
            $failure.message | Should -Match $Message
            $failure.message | Should -Not -Match 'registry-secret'
        }

        It 'ignores a process variable of the same name' {
            $failure = Assert-Failure -Run (Invoke-Fixture -Argument '-Path', $Folder -Root 'UNSET' -Environment @{ AGENT_ALLOWED_ROOT = $Root }) -Code 78 -Kind 'config'
            $failure.message | Should -Match 'is not set'
        }

        It 'reads the machine scope only' {
            $saved = $env:AGENT_ALLOWED_ROOT
            $env:AGENT_ALLOWED_ROOT = 'process-value'
            try {
                & (Get-Module -Name AgentContract) { Read-MachineVariable -Name 'AGENT_ALLOWED_ROOT' } | Should -Not -Be 'process-value'
            } finally {
                $env:AGENT_ALLOWED_ROOT = $saved
            }
        }

        It 'has no parameter that sets the root' {
            @((Get-Command -Name Invoke-AgentContract).Parameters.Keys -like '*Root*') | Should -BeNullOrEmpty
        }
    }

    Context 'paths' {
        It 'exits 77 for <Name>' -ForEach @(
            @{ Name = 'an existing path outside the root'; Suffix = '../outside'; Raw = $false }
            @{ Name = 'a folder whose name starts with the root name'; Suffix = '../root-other'; Raw = $false }
            @{ Name = 'a .. part that leaves the root'; Suffix = 'data/../../outside'; Raw = $true }
            @{ Name = 'a .. part that stays in the root'; Suffix = 'data/../data'; Raw = $true }
        ) {
            $path = "$Root/$Suffix"
            if (-not $Raw) { $path = [System.IO.Path]::GetFullPath($path) }
            $before = Get-Tree
            $null = Assert-Failure -Run (Invoke-Fixture -Argument '-Path', $path) -Code 77 -Kind 'refused' -Before $before
        }

        It 'exits 77 for a relative path' {
            $null = Assert-Failure -Run (Invoke-Fixture -Argument '-Path', 'data') -Code 77 -Kind 'refused'
        }

        It 'exits 77 for a link to outside, as the path itself and in the middle of it' {
            $link = Join-Path -Path $Root -ChildPath 'link'
            $null = New-Item -Path (Join-Path -Path $Outside -ChildPath 'sub') -ItemType Directory
            New-Link -Path $link -Target $Outside
            $before = Get-Tree
            foreach ($path in $link, (Join-Path -Path $link -ChildPath 'sub')) {
                (Assert-Failure -Run (Invoke-Fixture -Argument '-Path', $path) -Code 77 -Kind 'refused' -Before $before).message | Should -Match 'link or junction'
            }
        }

        It 'exits 77 for a planned item outside the root' {
            $before = Get-Tree
            (Assert-Failure -Run (Invoke-Fixture -Argument '-Path', $Folder, '-Mode', 'outside') -Code 77 -Kind 'refused' -Before $before).message | Should -Match '^Item 1 '
        }

        It 'exits 66 for a missing path inside the root' {
            $null = Assert-Failure -Run (Invoke-Fixture -Argument '-Path', (Join-Path -Path $Root -ChildPath 'nope')) -Code 66 -Kind 'not_found' -Before (Get-Tree)
        }

        It 'never looks at the file system for a path outside the root' {
            InModuleScope AgentContract -Parameters @{ Root = $Root; Outside = $Outside } {
                param($Root, $Outside)
                Mock Get-AgentPathAttribute { throw 'probed' }
                { Resolve-AgentPath -Path $Outside -Root $Root -Label 'x' -MustExist } | Should -Throw '*outside the allowed root*'
                Should -Invoke Get-AgentPathAttribute -Times 0 -Exactly
            }
        }

        It 'refuses a path it cannot check' {
            InModuleScope AgentContract -Parameters @{ Root = $Root; Folder = $Folder } {
                param($Root, $Folder)
                Mock Get-AgentPathAttribute { throw [System.UnauthorizedAccessException]::new('denied') }
                { Resolve-AgentPath -Path $Folder -Root $Root -Label 'x' } | Should -Throw '*could not be checked*'
            }
        }

        It 'refuses the Windows path form <Form>' -Skip:(-not $script:OnWindows) -ForEach @(
            @{ Form = '\\server\share\x' }
            @{ Form = '\\?\C:\Windows' }
            @{ Form = 'C:x' }
            @{ Form = '\x' }
            @{ Form = 'C:\x\file.txt:stream' }
            @{ Form = 'FileSystem::C:\x' }
        ) {
            & (Get-Module -Name AgentContract) { param($path) ConvertTo-AgentFullPath -Path $path } $Form | Should -BeNullOrEmpty
        }

        It 'compares names the way the system does' {
            $upper = $Folder.ToUpperInvariant()
            InModuleScope AgentContract -Parameters @{ Root = $Root; Upper = $upper } {
                param($Root, $Upper)
                if ($IsWindows) {
                    Resolve-AgentPath -Path $Upper -Root $Root -Label 'x' | Should -Be $Upper
                } else {
                    { Resolve-AgentPath -Path $Upper -Root $Root -Label 'x' } | Should -Throw '*outside the allowed root*'
                }
            }
        }
    }

    Context 'plan token and cap' {
        It 'exits 10 without a token and with a stale one, with different messages' {
            $token = Get-Token
            $before = Get-Tree
            $missing = Assert-Failure -Run (Invoke-Fixture -Argument '-Path', $Folder, '-Apply') -Code 10 -Kind 'confirmation_required' -Before $before
            $stale = Assert-Failure -Run (Invoke-Fixture -Argument '-Path', $Folder, '-Apply', '-PlanToken', $token, '-Text', 'other') -Code 10 -Kind 'confirmation_required' -Before $before
            $missing.message | Should -Match 'needs a plan token'
            $stale.message | Should -Match 'does not match'
            "$($stale.message)$($stale.hint)" | Should -Not -Match '[0-9a-f]{64}' -Because 'the new token comes only from a dry run'
        }

        It 'binds the token to the operation, the root, and every item in order' {
            InModuleScope AgentContract {
                $first = [pscustomobject]@{ Path = 'a'; Size = 1 }
                $second = [pscustomobject]@{ Path = 'b'; Size = 1 }
                $tokens = @(
                    Get-AgentPlanToken -Operation 'op' -Root 'r' -Item $first, $second
                    Get-AgentPlanToken -Operation 'op2' -Root 'r' -Item $first, $second
                    Get-AgentPlanToken -Operation 'op' -Root 'r2' -Item $first, $second
                    Get-AgentPlanToken -Operation 'op' -Root 'r' -Item $second, $first
                    Get-AgentPlanToken -Operation 'op' -Root 'r' -Item $first
                    Get-AgentPlanToken -Operation 'op' -Root 'r' -Item @()
                    Get-AgentPlanToken -Operation 'op' -Root 'r' -Item ([pscustomobject]@{ Path = 'a'; Size = '1' }), $second
                )
                @($tokens | Select-Object -Unique).Count | Should -Be $tokens.Count
                Get-AgentPlanToken -Operation 'op' -Root 'r' -Item $first, $second | Should -Be $tokens[0]
            }
        }

        It 'gives the same item whatever the property order' {
            InModuleScope AgentContract -Parameters @{ Root = $Root; Folder = $Folder } {
                param($Root, $Folder)
                $one = ConvertTo-AgentItem -InputObject ([ordered]@{ Path = $Folder; Text = 'x' }) -PathProperty Path -Root $Root -Number 1
                $two = ConvertTo-AgentItem -InputObject ([pscustomobject]@{ Text = 'x'; Path = $Folder }) -PathProperty Path -Root $Root -Number 1
                ConvertTo-AgentJson -InputObject $one | Should -Be (ConvertTo-AgentJson -InputObject $two)
            }
        }

        It 'checks every property named in PathProperty' {
            InModuleScope AgentContract -Parameters @{ Root = $Root; Folder = $Folder; Outside = $Outside } {
                param($Root, $Folder, $Outside)
                { ConvertTo-AgentItem -InputObject @{ Path = $Folder; Destination = $Outside } -PathProperty Path, Destination -Root $Root -Number 1 } |
                    Should -Throw 'Item 1 (Destination) is outside*'
            }
        }

        It 'applies a plan of exactly the cap' {
            $token = Get-Token -Argument '-Path', $Folder, '-Count', '3'
            $result = Get-Success (Invoke-Fixture -Argument '-Path', $Folder, '-Count', '3', '-Apply', '-PlanToken', $token)
            @($result.items.state) | Should -Be @('changed', 'changed', 'changed')
        }

        It 'cuts a dry run over the cap short, says so, and gives no token' {
            $result = Get-Success (Invoke-Fixture -Argument '-Path', $Folder, '-Count', '4')
            $result.truncated | Should -BeTrue
            $result.totalItems | Should -Be 4
            @($result.items).Count | Should -Be 3
            $result.planToken | Should -BeNullOrEmpty
            @($result.warnings) -join '' | Should -Match 'no plan token'
        }

        It 'exits 77 for an apply over the cap, even with the right token for the full list' {
            $items = foreach ($number in 1..4) { [pscustomobject][ordered]@{ Path = Join-Path -Path $Folder -ChildPath "$number$([System.IO.Path]::DirectorySeparatorChar)file.txt"; Text = 'hello' } }
            $token = & (Get-Module -Name AgentContract) { param($Root, $items) Get-AgentPlanToken -Operation 'write sample files' -Root $Root -Item $items } $Root $items
            $failure = Assert-Failure -Run (Invoke-Fixture -Argument '-Path', $Folder, '-Count', '4', '-Apply', '-PlanToken', $token) -Code 77 -Kind 'refused' -Before (Get-Tree)
            $failure.message | Should -Match '4 items and the limit is 3'
        }
    }

    Context 'apply' {
        It 'writes the plan, then a second identical run changes nothing and exits 0' {
            $arguments = '-Path', $Folder, '-Apply', '-PlanToken', (Get-Token)
            $first = Get-Success (Invoke-Fixture -Argument ($arguments + '-Verbose'))
            $first.mode | Should -Be 'apply'
            $first.changed | Should -BeTrue
            @($first.items.state) | Should -Be @('changed', 'changed')
            Get-Content -LiteralPath (Join-Path -Path $Folder -ChildPath '2/file.txt') -Raw | Should -Be 'hello'
            $before = Get-Tree
            $stamp = (Get-Item -LiteralPath (Join-Path -Path $Folder -ChildPath '1/file.txt')).LastWriteTimeUtc
            $second = Get-Success (Invoke-Fixture -Argument $arguments)
            $second.changed | Should -BeFalse
            @($second.items.state) | Should -Be @('unchanged', 'unchanged')
            Get-Tree | Should -Be $before
            (Get-Item -LiteralPath (Join-Path -Path $Folder -ChildPath '1/file.txt')).LastWriteTimeUtc | Should -Be $stamp
        }

        It 'exits 10 when -Confirm is given and nobody can answer, also with silenced errors' {
            $token = Get-Token
            $before = Get-Tree
            $run = Invoke-Fixture -Argument '-Path', $Folder, '-Apply', '-PlanToken', $token, '-Confirm', '-ErrorAction', 'SilentlyContinue'
            (Assert-Failure -Run $run -Code 10 -Kind 'confirmation_required' -Before $before).message | Should -Match 'not confirmed'
        }

        It 'says how far it got when a change fails' {
            $token = Get-Token -Argument '-Path', $Folder, '-Mode', 'failsecond'
            $failure = Assert-Failure -Run (Invoke-Fixture -Argument '-Path', $Folder, '-Mode', 'failsecond', '-Apply', '-PlanToken', $token) -Code 70 -Kind 'internal'
            $failure.hint | Should -Match 'finished changing 1 item'
            Join-Path -Path $Folder -ChildPath '1/file.txt' | Should -Exist
        }

        It 'checks each path again right before it is changed' {
            $token = Get-Token -Argument '-Path', $Folder, '-Mode', 'swap'
            $failure = Assert-Failure -Run (Invoke-Fixture -Argument '-Path', $Folder, '-Mode', 'swap', '-Apply', '-PlanToken', $token) -Code 77 -Kind 'refused'
            $failure.hint | Should -Match 'finished changing 1 item'
            @(Get-ChildItem -LiteralPath $Outside -Force).Count | Should -Be 0
        }
    }

    Context 'script failures' {
        It 'exits 70 without the error text for <Mode>, even in a script that silences errors' -ForEach @(
            @{ Mode = 'throw' }
            @{ Mode = 'cmdleterror' }
            @{ Mode = 'continue' }
            @{ Mode = 'nativefail' }
        ) {
            $run = Invoke-Fixture -Argument '-Path', $Folder, '-Mode', $Mode -Environment @{ AGENT_CONTRACT_TEST_MISTAKE = 'silent' }
            $null = Assert-Failure -Run $run -Code 70 -Kind 'internal' -Before (Get-Tree)
            $run.Err | Should -Not -Match 'hunter2|nope|   at |ScriptBlock'
        }

        It 'exits 70 for the script mistake <Mode>' -ForEach @(
            @{ Mode = 'badkind'; Message = 'unknown failure kind' }
            @{ Mode = 'nopath'; Message = 'has no Path value' }
            @{ Mode = 'badvalue'; Message = 'When value that is not' }
            @{ Mode = 'badtype'; Message = 'not a hashtable or custom object' }
            @{ Mode = 'badtest'; Message = 'did not return one boolean' }
        ) {
            (Assert-Failure -Run (Invoke-Fixture -Argument '-Path', $Folder, '-Mode', $Mode) -Code 70 -Kind 'internal' -Before (Get-Tree)).message | Should -Match $Message
        }

        It 'exits 70 on every run, -Describe included, when the parameter table is wrong: <Mistake>' -ForEach @(
            @{ Mistake = 'extra'; Message = '-Text has no entry' }
            @{ Mistake = 'missing'; Message = 'does not declare -Other' }
            @{ Mistake = 'wrongrule'; Message = "does not apply, 'Min'" }
            @{ Mistake = 'type'; Message = '-Count has an unknown Type' }
            @{ Mistake = 'cap'; Message = 'MaxItem is less than 1' }
        ) {
            $run = Invoke-Fixture -Argument '-Describe' -Environment @{ AGENT_CONTRACT_TEST_MISTAKE = $Mistake }
            (Assert-Failure -Run $run -Code 70 -Kind 'internal').message | Should -Match $Message
        }

        It 'passes on a kind, message and hint from Exit-AgentContract' {
            $failure = Assert-Failure -Run (Invoke-Fixture -Argument '-Path', $Folder, '-Mode', 'notfound') -Code 66 -Kind 'not_found' -Before (Get-Tree)
            $failure.message, $failure.hint | Should -Be @('No such record.', 'Check the name.')
        }
    }
}
