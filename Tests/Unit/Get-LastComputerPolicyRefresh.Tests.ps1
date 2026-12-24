Set-StrictMode -Version 3.0
BeforeDiscovery {
    $script:OnWindows = [System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT
}

BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    $script:Now = [datetime]'2026-06-15T12:00:00'

    # Splits a file time into endTimeHi/endTimeLo as the registry returns them: two signed
    # REG_DWORD (Int32) values.
    function ConvertTo-GpEndTime {
        param([Int64]$FileTime)
        $low = $FileTime -band [Int64]4294967295
        if ($low -ge [Int64]2147483648) { $low -= [Int64]4294967296 }
        [pscustomobject]@{
            endTimeHi = [Int32]($FileTime -shr 32)
            endTimeLo = [Int32]$low
        }
    }

    function Set-LastRefresh {
        param([timespan]$Ago)
        $script:State = ConvertTo-GpEndTime -FileTime ($script:Now - $Ago).ToFileTime()
    }
}

Describe 'Get-LastComputerPolicyRefresh' {
    BeforeEach {
        Mock Get-LocalMachineRegistryValue { $script:State.$Name } -ParameterFilter { $SubKey -eq 'SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\State\Machine\Extension-List\{00000000-0000-0000-0000-000000000000}' }
        Mock Get-ItemProperty { throw 'Get-ItemProperty must not be called' }
        Mock Invoke-Command { throw 'Invoke-Command must not be called' }
    }

    It 'reports <Expected> for a refresh <Ago> ago' -TestCases @(
        @{ Ago = [timespan]'00:30:00'; Expected = 'Less than 1 hour' }
        @{ Ago = [timespan]'01:10:00'; Expected = '1 hour' }
        @{ Ago = [timespan]'05:00:00'; Expected = '5 hours' }
        @{ Ago = [timespan]'23:59:00'; Expected = '23 hours' }
        @{ Ago = [timespan]'1.00:00:00'; Expected = '1 day' }
        @{ Ago = [timespan]'1.23:59:00'; Expected = '1 day' }
        @{ Ago = [timespan]'2.00:00:00'; Expected = '2 days' }
        @{ Ago = [timespan]'3.04:00:00'; Expected = '3 days' }
        @{ Ago = [timespan]'364.00:00:00'; Expected = '364 days' }
        @{ Ago = [timespan]'400.00:00:00'; Expected = 'Over 1 year' }
    ) {
        Set-LastRefresh -Ago $Ago

        Get-LastComputerPolicyRefresh -Now $script:Now | Should -Be $Expected
    }

    It 'combines a low DWORD that has its top bit set without sign-extending it' {
        # Force bit 31 of the low half on: the registry hands this back as a negative Int32.
        $fileTime = (($script:Now - [timespan]'3.12:00:00').ToFileTime()) -bor [Int64]2147483648
        $script:State = ConvertTo-GpEndTime -FileTime $fileTime
        $script:State.endTimeLo | Should -BeLessThan 0

        Get-LastComputerPolicyRefresh -Now $script:Now | Should -Be '3 days'
    }

    It 'reports the failure text when the values are missing' {
        $script:State = [pscustomobject]@{ endTimeHi = 1; endTimeLo = $null }

        Get-LastComputerPolicyRefresh -Now $script:Now | Should -Be 'Could not get last GPUpdate datetime'
    }

    It 'reports the failure text when the key cannot be read' {
        # Valid values, so only the read failure can produce the failure text. The filter
        # makes this mock outrank the filtered one from BeforeEach.
        Set-LastRefresh -Ago ([timespan]'02:00:00')
        Mock Get-LocalMachineRegistryValue { throw 'Requested registry access is not allowed.' } -ParameterFilter { $true }

        Get-LastComputerPolicyRefresh -Now $script:Now | Should -Be 'Could not get last GPUpdate datetime'
    }

    It 'reads the registry in-process, with no loopback remoting' {
        Set-LastRefresh -Ago ([timespan]'02:00:00')

        Get-LastComputerPolicyRefresh -Now $script:Now | Should -Be '2 hours'
        Should -Invoke Get-LocalMachineRegistryValue -Times 2 -Exactly
        Should -Invoke Get-ItemProperty -Times 0 -Exactly
        Should -Invoke Invoke-Command -Times 0 -Exactly
    }
}

Describe 'Get-LocalMachineRegistryValue' {
    # Read-only reads of the real registry, so these run only on Windows.
    It 'reads a value from the 64-bit HKLM view' -Skip:(-not $script:OnWindows) {
        Get-LocalMachineRegistryValue -SubKey 'SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name 'CurrentBuild' | Should -Match '^\d+$'
    }

    It 'returns $null for a missing key' -Skip:(-not $script:OnWindows) {
        Get-LocalMachineRegistryValue -SubKey 'SOFTWARE\PesterMissingKey-0f3c0738' -Name 'Anything' | Should -BeNullOrEmpty
    }
}

Describe 'Get-LastComputerPolicyRefresh.ps1' {
    It 'never calls Invoke-Command' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $names = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
        $names | Should -Not -Contain 'Invoke-Command'
    }

    It 'opens HKLM through the 64-bit registry view so a 32-bit host is not redirected' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $calls = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $n.Member.Value -eq 'OpenBaseKey' }, $true))
        $calls.Count | Should -Be 1
        $calls[0].Arguments.Count | Should -Be 2
        $calls[0].Arguments[0].Extent.Text | Should -Be '[Microsoft.Win32.RegistryHive]::LocalMachine'
        $calls[0].Arguments[1].Extent.Text | Should -Be '[Microsoft.Win32.RegistryView]::Registry64'
    }
}

Describe 'Get-LastComputerPolicyRefresh.ps1 targets' {
    BeforeAll {
        Import-Module (Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
        # A refresh 30 hours ago (1 day, even across a daylight saving change), as a registry stub in text, so the Pester mock
        # and the stub in the clean runspace return the same values.
        $state = ConvertTo-GpEndTime -FileTime (Get-Date).AddHours(-30).ToFileTime()
        $script:RegistryStub = "function Get-RegistryStub { param (`$SubKey, `$Name) if (`$SubKey -like '*Extension-List\{00000000-0000-0000-0000-000000000000}') { @{ endTimeHi = $($state.endTimeHi); endTimeLo = $($state.endTimeLo) }[`$Name] } }"
        . ([scriptblock]::Create($script:RegistryStub))
    }

    AfterAll {
        Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
    }

    BeforeEach {
        # Unqualified on purpose: in a mock called from the script under test, $script: is
        # that script's scope, not this file's.
        $targetSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        $sentScripts = [System.Collections.Generic.List[scriptblock]]::new()
        Mock Get-LocalMachineRegistryValue { Get-RegistryStub -SubKey $SubKey -Name $Name }
        Mock New-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Get-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Remove-PSSession -ModuleName RemoteTarget {}
        Mock Test-SshRemotingSupport -ModuleName RemoteTarget { $true }
        Mock Invoke-Command -ModuleName RemoteTarget { $sentScripts.Add($ScriptBlock); 'remote result' }
    }

    It 'runs on this computer with no target, without a session or the RemoteTarget module' {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $result = @(& (Join-Path -Path $TestDrive -ChildPath 'Get-LastComputerPolicyRefresh.ps1'))
        $result | Should -BeExactly @('1 day')
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'runs on -ComputerName over WinRM with the WinRM parameters and no endpoint of its own' {
        & $script:ScriptPath -ComputerName 'PC01', 'PC02' -Credential ([pscredential]::new('user', [securestring]::new())) | Should -Be 'remote result'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
            ($ComputerName -join ',') -eq 'PC01,PC02' -and $Credential.UserName -eq 'user' -and
            -not $PesterBoundParameters.ContainsKey('ConfigurationName')
        }
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'runs on -HostName over SSH with the SSH parameters' {
        & $script:ScriptPath -HostName 'srv01' -UserName 'admin' -Port 2222 | Should -Be 'remote result'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
            $HostName -eq 'srv01' -and $UserName -eq 'admin' -and $Port -eq 2222 -and
            -not $PesterBoundParameters.ContainsKey('ComputerName')
        }
    }

    It 'passes its error preference on, so an unreachable target stops the run only when asked' {
        Mock New-PSSession -ModuleName RemoteTarget { Write-Error -Message 'cannot connect to PC02' -ErrorAction $PesterBoundParameters['ErrorAction']; $targetSession }
        & $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction SilentlyContinue | Should -Be 'remote result' # the error is asserted below
        { & $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction Stop } | Should -Throw '*cannot connect to PC02*'
    }

    It 'sends a self-contained script block that gives the local output in a clean runspace' {
        $null = & $script:ScriptPath -ComputerName 'PC01'
        # The stub below replaces the registry wrapper, so check that the block defines it.
        $defined = @($sentScripts[0].Ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true).Name)
        $defined | Should -Be @('Get-LocalMachineRegistryValue', 'Get-LastComputerPolicyRefresh')
        $shell = [powershell]::Create()
        try {
            # The alias stands in for the registry wrapper: an alias wins over the function the
            # script block defines, as it does for a Pester mock.
            $null = $shell.AddScript("$script:RegistryStub; Set-Alias -Name Get-LocalMachineRegistryValue -Value Get-RegistryStub").AddStatement().AddScript($sentScripts[0].ToString())
            $remote = @($shell.Invoke())
            @($shell.Streams.Error) | Should -BeNullOrEmpty
        } finally {
            $shell.Dispose()
        }
        $remote | Should -BeExactly @(& $script:ScriptPath)
        $remote | Should -BeExactly @('1 day')
    }
}
