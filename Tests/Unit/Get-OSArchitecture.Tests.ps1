Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-CimInstance -Parameter Namespace, ClassName
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    $script:Definition = Get-ScriptFunctionDefinition -Path $script:ScriptPath
    . $script:Definition
}

AfterAll {
    Remove-CommandStub -Name Get-CimInstance
}

Describe 'Get-OSArchitecture' {
    It 'returns <Expected> for AddressWidth <Width>' -ForEach @(
        @{ Width = 64; Expected = 'AMD64' }
        @{ Width = 32; Expected = 'x86' }
        @{ Width = 16; Expected = 'Unknown' }
    ) {
        Mock Get-CimInstance {
            @([pscustomobject]@{ DeviceID = 'CPU1'; AddressWidth = 0 }, [pscustomobject]@{ DeviceID = 'CPU0'; AddressWidth = $Width })
        }
        Get-OSArchitecture | Should -Be $Expected
    }

    It 'returns Unknown when there is no CPU0' {
        Mock Get-CimInstance { [pscustomobject]@{ DeviceID = 'CPU1'; AddressWidth = 64 } }
        Get-OSArchitecture | Should -Be 'Unknown'
    }

    It 'throws on a failed CIM query instead of ending the PowerShell process' {
        # Run in a background job: if the function ends its process (the old
        # [Environment]::Exit), only the job's process dies, not this test run.
        $job = Start-Job -ScriptBlock {
            param ($Definition)
            . ([scriptblock]::Create($Definition))
            function Get-CimInstance { throw 'CIM is unavailable' }
            try {
                Get-OSArchitecture
                'no error'
            } catch {
                "caught: $($_.Exception.Message)"
            }
            'process still running'
        } -ArgumentList $script:Definition.ToString()
        try {
            $null = Wait-Job -Job $job -Timeout 120
            # The job's own errors are not under test; its output says whether it caught one.
            $output = @(Receive-Job -Job $job -ErrorAction SilentlyContinue)
        } finally {
            Remove-Job -Job $job -Force
        }
        $output | Should -Contain 'caught: CIM is unavailable'
        $output | Should -Contain 'process still running'
    }
}

Describe 'Get-OSArchitecture.ps1 targets' {
    BeforeAll {
        Import-Module (Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
        # The processors as text, so the Pester mock and the stub in the clean runspace match.
        $script:Processors = "[pscustomobject]@{ DeviceID = 'CPU1'; AddressWidth = 0 }, [pscustomobject]@{ DeviceID = 'CPU0'; AddressWidth = 32 }"
    }

    AfterAll {
        Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
    }

    BeforeEach {
        # Unqualified on purpose: in a mock called from the script under test, $script: is
        # that script's scope, not this file's.
        $targetSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        $sentScripts = [System.Collections.Generic.List[scriptblock]]::new()
        Mock Get-CimInstance ([scriptblock]::Create($script:Processors))
        Mock New-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Get-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Remove-PSSession -ModuleName RemoteTarget {}
        Mock Test-SshRemotingSupport -ModuleName RemoteTarget { $true }
        Mock Invoke-Command -ModuleName RemoteTarget { $sentScripts.Add($ScriptBlock); 'remote result' }
    }

    It 'runs on this computer with no target, without a session or the RemoteTarget module' {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $result = @(& (Join-Path -Path $TestDrive -ChildPath 'Get-OSArchitecture.ps1'))
        $result | Should -BeExactly @('x86')
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'runs on -ComputerName over WinRM with the WinRM parameters and no endpoint of its own' {
        & $script:ScriptPath -ComputerName 'PC01', 'PC02' -Port 5986 -UseSSL | Should -Be 'remote result'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
            ($ComputerName -join ',') -eq 'PC01,PC02' -and $Port -eq 5986 -and $UseSSL -and
            -not $PesterBoundParameters.ContainsKey('ConfigurationName')
        }
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'runs on -HostName over SSH with the SSH parameters' {
        & $script:ScriptPath -HostName 'admin@srv01' -KeyFilePath '/keys/id' -Subsystem 'pwsh' -ThrottleLimit 2 | Should -Be 'remote result'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
            $HostName -eq 'admin@srv01' -and $KeyFilePath -eq '/keys/id' -and $Subsystem -eq 'pwsh' -and
            -not $PesterBoundParameters.ContainsKey('ComputerName')
        }
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $ThrottleLimit -eq 2 }
    }

    It 'passes its error preference on, so an unreachable target stops the run only when asked' {
        Mock New-PSSession -ModuleName RemoteTarget { Write-Error -Message 'cannot connect to PC02' -ErrorAction $PesterBoundParameters['ErrorAction']; $targetSession }
        & $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction SilentlyContinue | Should -Be 'remote result' # the error is asserted below
        { & $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction Stop } | Should -Throw '*cannot connect to PC02*'
    }

    It 'sends a self-contained script block that gives the local output in a clean runspace' {
        $null = & $script:ScriptPath -ComputerName 'PC01'
        $shell = [powershell]::Create()
        try {
            $null = $shell.AddScript("function Get-CimInstance { $script:Processors }").AddStatement().AddScript($sentScripts[0].ToString())
            $remote = @($shell.Invoke())
            @($shell.Streams.Error) | Should -BeNullOrEmpty
        } finally {
            $shell.Dispose()
        }
        $remote | Should -BeExactly @(& $script:ScriptPath)
    }
}

Describe 'A refusal stops the whole script under SilentlyContinue (#346)' {
    BeforeAll {
        $script:Shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    }

    It 'stops at the refusal and reports it (SilentlyContinue by <_>)' -ForEach @('Parameter', 'Preference') {
        $mode = $_
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $root
        $copy = Join-Path -Path $root -ChildPath 'Get-OSArchitecture.ps1'
        [System.IO.File]::WriteAllText($copy, ([System.IO.File]::ReadAllText($script:ScriptPath) + "`n[Console]::Out.WriteLine('CARRIED-ON')`n"))
        $scriptPath = $copy -replace "'", "''"
        $call = if ($mode -eq 'Parameter') {
            "& '$scriptPath' -ErrorAction SilentlyContinue"
        } else {
            "`$ErrorActionPreference = 'SilentlyContinue'`n& '$scriptPath'"
        }
        $child = Join-Path -Path $root -ChildPath 'child.ps1'
        Set-Content -LiteralPath $child -Value @"
function global:Get-CimInstance { [CmdletBinding()] param([string]`$Namespace, [string]`$ClassName) throw 'Stand-in: CIM is unavailable.' }
`$Error.Clear()
$call
[Console]::Out.WriteLine("ERROR:`$(`$Error[0])")
"@
        $ErrorActionPreference = 'Continue'
        $output = @(& $script:Shell -NoProfile -NonInteractive -File $child 2>&1) -join "`n"

        $output | Should -Not -Match 'CARRIED-ON'
        $output | Should -Match '(?m)^ERROR:.*CIM is unavailable'
    }
}
