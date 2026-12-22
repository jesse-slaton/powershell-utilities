#Requires -Version 7.0
# Self-tests for TestHelpers.psm1. They load Fixtures/CoverageSample.ps1 through the AST
# only (its top-level code throws) and never run any script under Scripts/ or Modules/.

BeforeAll {
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
    $script:Fixture = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Fixtures/CoverageSample.ps1')).ProviderPath
    . (Get-ScriptFunctionDefinition -Path $script:Fixture)
}

Describe 'Get-ScriptFunctionDefinition' {
    It 'defines the functions without running top-level code' {
        Get-CoverageSampleSign -Number 2 | Should -Be 'positive'
        Get-CoverageSampleSign -Number 0 | Should -Be 'not positive'
        Get-CoverageSampleGreeting 'there' | Should -Be 'hello there'
    }

    It 'keeps the original file and start line on each function' {
        $sign = (Get-Command Get-CoverageSampleSign).ScriptBlock
        $sign.File | Should -Be $script:Fixture
        $sign.StartPosition.StartLine | Should -Be 12
        (Get-Command Get-CoverageSampleGreeting).ScriptBlock.StartPosition.StartLine | Should -Be 33
    }

    It 'loads only the named functions when -Name is given' {
        $definition = Get-ScriptFunctionDefinition -Path $script:Fixture -Name Get-CoverageSampleGreeting
        $definition.Ast.EndBlock.Statements.Count | Should -Be 1
        $definition.Ast.EndBlock.Statements[0].Name | Should -Be 'Get-CoverageSampleGreeting'
    }

    It 'leaves loaded functions mockable' {
        Mock Get-CoverageSampleGreeting { 'mocked' }
        Get-CoverageSampleGreeting 'x' | Should -Be 'mocked'
    }

    It 'lets a loaded function see a mock of the command it calls' {
        Mock Get-CoverageSampleGreeting { 'mocked' }
        Get-CoverageSampleReport | Should -Be 'report: mocked'
        Should -Invoke Get-CoverageSampleGreeting -Times 1 -Exactly
    }

    It 'returns only function text, so re-parsing it never runs top-level code' {
        $text = (Get-ScriptFunctionDefinition -Path $script:Fixture).ToString()
        $text | Should -Not -BeLike '*top-level code ran*'
        $text | Should -Not -BeLike '*.SYNOPSIS*Fixture for*'
        { & ([scriptblock]::Create($text)) } | Should -Not -Throw
    }

    It 'reports Pester code coverage against the original path and lines' {
        # Run a nested Pester in a child process, so its coverage breakpoints do not
        # interfere with this run, and read back which fixture lines it saw execute.
        $inner = Join-Path -Path $TestDrive -ChildPath 'Inner.Tests.ps1'
        $helpers = Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1'
        Set-Content -LiteralPath $inner -Value @"
BeforeAll {
    Import-Module '$helpers' -Force
    . (Get-ScriptFunctionDefinition -Path '$script:Fixture')
}
Describe 'inner' {
    It 'covers the positive branch only' { Get-CoverageSampleSign -Number 1 | Should -Be 'positive' }
}
"@
        $runner = Join-Path -Path $TestDrive -ChildPath 'run.ps1'
        Set-Content -LiteralPath $runner -Value @"
Import-Module '$(Join-Path -Path (Get-Module Pester | Select-Object -First 1).ModuleBase -ChildPath 'Pester.psd1')' -Force
`$config = New-PesterConfiguration
`$config.Run.Path = '$inner'
`$config.Run.PassThru = `$true
`$config.Output.Verbosity = 'None'
`$config.CodeCoverage.Enabled = `$true
`$config.CodeCoverage.Path = '$script:Fixture'
`$config.CodeCoverage.OutputPath = '$(Join-Path -Path $TestDrive -ChildPath 'coverage.xml')'
`$result = Invoke-Pester -Configuration `$config
@(
    @(`$result.CodeCoverage.CommandsExecuted | ForEach-Object { "hit `$(`$_.File)|`$(`$_.Line)" })
    @(`$result.CodeCoverage.CommandsMissed | ForEach-Object { "miss `$(`$_.File)|`$(`$_.Line)" })
) | Set-Content -LiteralPath '$(Join-Path -Path $TestDrive -ChildPath 'lines.txt')'
"@
        $shell = (Get-Process -Id $PID).Path
        & $shell -NoProfile -NonInteractive -File $runner
        $LASTEXITCODE | Should -Be 0

        $lines = @(Get-Content -LiteralPath (Join-Path -Path $TestDrive -ChildPath 'lines.txt'))
        $lines | Should -Contain "hit $script:Fixture|25"
        $lines | Should -Contain "hit $script:Fixture|26"
        $lines | Should -Contain "miss $script:Fixture|29"
        $lines | Should -Contain "miss $script:Fixture|34"
        Join-Path -Path $TestDrive -ChildPath 'coverage.xml' | Should -Exist
    }
}

Describe 'Register-CommandStub' {
    AfterAll {
        Remove-CommandStub -Name Get-TestHelperStubSample, Get-TestHelperStubPipe
    }

    It 'does not replace a command that exists' {
        Register-CommandStub -Name Get-Date -Parameter Format
        (Get-Command Get-Date).CommandType | Should -Be 'Cmdlet'
    }

    It 'defines a missing command with the given parameters' {
        Register-CommandStub -Name Get-TestHelperStubSample -Parameter ClassName, Filter -Switch Force
        $command = Get-Command Get-TestHelperStubSample
        $command.CommandType | Should -Be 'Function'
        $command.Parameters.Keys | Should -Contain 'ClassName'
        $command.Parameters['Force'].ParameterType | Should -Be ([switch])
    }

    It 'throws when called without a mock' {
        { Get-TestHelperStubSample -ClassName X } | Should -Throw '*test stub*'
    }

    It 'works with Mock and -ParameterFilter, by name and by position' {
        Mock Get-TestHelperStubSample { 'adapters' } -ParameterFilter { $ClassName -eq 'Win32_NetworkAdapter' }
        Mock Get-TestHelperStubSample { 'other' }
        Get-TestHelperStubSample -ClassName Win32_NetworkAdapter -Force | Should -Be 'adapters'
        Get-TestHelperStubSample Win32_NetworkAdapter | Should -Be 'adapters'
        Get-TestHelperStubSample -ClassName Win32_Service -Unknown 1 | Should -Be 'other'
    }

    It 'replaces its own earlier stub with a new parameter list' {
        Register-CommandStub -Name Get-TestHelperStubSample -Parameter ComputerName
        $parameters = (Get-Command Get-TestHelperStubSample).Parameters.Keys
        $parameters | Should -Contain 'ComputerName'
        $parameters | Should -Not -Contain 'ClassName'
    }

    It 'rejects a parameter name that is not an identifier' {
        { Register-CommandStub -Name Get-TestHelperStubSample -Parameter 'bad name' } | Should -Throw '*Invalid parameter name*'
    }

    It 'rejects a common parameter name at registration' {
        { Register-CommandStub -Name Get-TestHelperStubSample -Switch Verbose } | Should -Throw '*common parameter*'
        { Register-CommandStub -Name Get-TestHelperStubSample -Parameter ErrorAction } | Should -Throw '*common parameter*'
    }

    It 'binds piped input to -PipelineParameter' {
        Register-CommandStub -Name Get-TestHelperStubPipe -Parameter Identity -PipelineParameter Identity
        Mock Get-TestHelperStubPipe { "got $Identity" }
        'bob', 'ann' | Get-TestHelperStubPipe | Should -Be 'got bob', 'got ann'
        Should -Invoke Get-TestHelperStubPipe -Times 1 -Exactly -ParameterFilter { $Identity -eq 'bob' }
    }

    It 'requires -PipelineParameter to be one of -Parameter' {
        { Register-CommandStub -Name Get-TestHelperStubPipe -Parameter Identity -PipelineParameter Name } | Should -Throw '*must also be listed*'
    }

    It 'Remove-CommandStub removes a stub and leaves other functions alone' {
        function global:Get-TestHelperNotAStub { 'real' }
        try {
            Register-CommandStub -Name Get-TestHelperStubGone
            Remove-CommandStub -Name Get-TestHelperStubGone, Get-TestHelperNotAStub, Get-Date
            Get-Command Get-TestHelperStubGone -ErrorAction SilentlyContinue | Should -BeNullOrEmpty # the stub was just removed
            Get-TestHelperNotAStub | Should -Be 'real'
            (Get-Command Get-Date).CommandType | Should -Be 'Cmdlet'
        } finally {
            Remove-Item -LiteralPath 'Function:\Get-TestHelperNotAStub', 'Function:\Get-TestHelperStubGone' -ErrorAction SilentlyContinue # nothing to remove when an earlier step failed
        }
    }
}

Describe 'Get-PowerShellEncodingProblem' {
    BeforeAll {
        $script:Bom = [byte[]](0xEF, 0xBB, 0xBF)
        # 'caf' + U+00E9 + newline, as UTF-8 bytes: non-ASCII text.
        $script:NonAscii = [byte[]](0x63, 0x61, 0x66, 0xC3, 0xA9, 0x0A)
        $script:Ascii = [System.Text.Encoding]::ASCII.GetBytes("Write-Output 'hi'`r`n`t`f")
    }

    It 'passes <Case>' -TestCases @(
        @{ Case = 'pure ASCII without a BOM'; Make = { $script:Ascii } }
        @{ Case = 'pure ASCII with a BOM'; Make = { [byte[]]($script:Bom + $script:Ascii) } }
        @{ Case = 'non-ASCII UTF-8 with a BOM'; Make = { [byte[]]($script:Bom + $script:NonAscii) } }
        @{ Case = 'non-ASCII UTF-8 without a BOM'; Make = { $script:NonAscii } }
        @{ Case = 'a file that is only a BOM'; Make = { $script:Bom } }
        @{ Case = 'an empty file'; Make = { [byte[]]@() } }
    ) {
        # @() then [byte[]]: an empty array returned from a scriptblock would otherwise unroll to $null.
        $bytes = [byte[]]@(& $Make)
        Get-PowerShellEncodingProblem -Bytes $bytes | Should -BeNullOrEmpty
    }

    It 'rejects <Case>' -TestCases @(
        @{ Case = 'UTF-16LE with a BOM'; Expected = 'UTF-16LE byte order mark'; Make = { [byte[]](0xFF, 0xFE, 0x41, 0x00) } }
        @{ Case = 'UTF-16BE with a BOM'; Expected = 'UTF-16BE byte order mark'; Make = { [byte[]](0xFE, 0xFF, 0x00, 0x41) } }
        @{ Case = 'BOM-less UTF-16LE ASCII text'; Expected = 'control character other than tab, LF, FF or CR*'; Make = { [System.Text.Encoding]::Unicode.GetBytes('param()') } }
        @{ Case = 'BOM-less UTF-16BE ASCII text'; Expected = 'control character other than tab, LF, FF or CR*'; Make = { [System.Text.Encoding]::BigEndianUnicode.GetBytes('param()') } }
        @{ Case = 'invalid UTF-8'; Expected = 'not valid UTF-8*'; Make = { [byte[]](0x41, 0xC3, 0x28) } }
        @{ Case = 'a DEL byte (U+007F) in ASCII text'; Expected = 'control character other than tab, LF, FF or CR*'; Make = { [byte[]](0x41, 0x7F, 0x42) } }
        @{ Case = 'a C1 control (U+0085) in BOM-prefixed UTF-8'; Expected = 'control character other than tab, LF, FF or CR*'; Make = { [byte[]](0xEF, 0xBB, 0xBF, 0x41, 0xC2, 0x85, 0x42) } }
        @{ Case = 'a control byte in ASCII text'; Expected = 'control character other than tab, LF, FF or CR*'; Make = { [byte[]](0x41, 0x01, 0x42) } }
    ) {
        $bytes = [byte[]]@(& $Make)
        Get-PowerShellEncodingProblem -Bytes $bytes | Should -BeLike $Expected
    }
}

Describe 'Get-Utf16ByteOrderMark' {
    It 'classifies <Case> as <Expected>' -TestCases @(
        @{ Case = 'a UTF-16LE BOM'; Expected = 'UTF-16LE'; Make = { [byte[]](0xFF, 0xFE, 0x41, 0x00) } }
        @{ Case = 'a UTF-16BE BOM'; Expected = 'UTF-16BE'; Make = { [byte[]](0xFE, 0xFF, 0x00, 0x41) } }
        @{ Case = 'just the two LE BOM bytes'; Expected = 'UTF-16LE'; Make = { [byte[]](0xFF, 0xFE) } }
        @{ Case = 'a UTF-8 BOM'; Expected = ''; Make = { [byte[]](0xEF, 0xBB, 0xBF, 0x41) } }
        @{ Case = 'an empty file'; Expected = ''; Make = { [byte[]]@() } }
        @{ Case = 'a one-byte file starting FF'; Expected = ''; Make = { [byte[]](0xFF) } }
        @{ Case = 'plain ASCII'; Expected = ''; Make = { [byte[]](0x68, 0x69) } }
    ) {
        $bytes = [byte[]]@(& $Make)
        $result = Get-Utf16ByteOrderMark -Bytes $bytes
        if ($Expected) { $result | Should -Be $Expected } else { $result | Should -BeNullOrEmpty }
    }
}

Describe 'Test-CultureData' {
    It 'returns $true for the invariant culture, which every host has' {
        Test-CultureData -Name '' | Should -BeTrue
    }

    It 'returns $false, without throwing, for a culture this host cannot create' {
        Test-CultureData -Name 'not a culture!' | Should -BeFalse
    }

    It 'returns $false for a named culture in invariant mode, even when it can be created there' {
        # A child process, because the globalization mode is fixed when the runtime starts.
        $helpers = Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1'
        $command = "Import-Module '$helpers'; [cultureinfo]::GetCultureInfo('tr-TR').Name; Test-CultureData -Name 'tr-TR'; Test-CultureData -Name ''"
        $saved = @{
            Invariant = $env:DOTNET_SYSTEM_GLOBALIZATION_INVARIANT
            Predefined = $env:DOTNET_SYSTEM_GLOBALIZATION_PREDEFINED_CULTURES_ONLY
        }
        try {
            $env:DOTNET_SYSTEM_GLOBALIZATION_INVARIANT = '1'
            $env:DOTNET_SYSTEM_GLOBALIZATION_PREDEFINED_CULTURES_ONLY = '0'
            $output = @(& (Get-Process -Id $PID).Path -NoProfile -NonInteractive -Command $command)
        } finally {
            $env:DOTNET_SYSTEM_GLOBALIZATION_INVARIANT = $saved.Invariant
            $env:DOTNET_SYSTEM_GLOBALIZATION_PREDEFINED_CULTURES_ONLY = $saved.Predefined
        }
        $output | Should -Be @('tr-TR', 'False', 'True')
    }
}
