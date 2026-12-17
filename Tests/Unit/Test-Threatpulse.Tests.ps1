Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

Describe 'Test-Threatpulse' {
    It 'returns True when the response contains the ThreatPulse text' {
        Mock Invoke-RestMethod { 'Threatpulse is currently protecting your browser from malicious content' }

        Test-Threatpulse | Should -BeTrue

        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
            $Uri -eq 'http://test.threatpulse.com' -and $TimeoutSec -eq 30
        }
    }

    It 'returns False when the response does not contain the ThreatPulse text' {
        Mock Invoke-RestMethod { 'some other page' }

        Test-Threatpulse | Should -BeFalse
    }

    It 'outputs the numeric HTTP status code and then False when the request fails with a response' {
        Mock Invoke-RestMethod {
            $response = [System.Net.Http.HttpResponseMessage]::new([System.Net.HttpStatusCode]::Forbidden)
            throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('forbidden', $response)
        }

        $result = @(Test-Threatpulse)

        $result.Count | Should -Be 2
        $result[0] | Should -BeOfType [int]
        $result[0] | Should -Be 403
        $result[1] | Should -BeFalse
    }

    It 'outputs only False for a connection failure with no Response, under strict mode' {
        Set-StrictMode -Version 3.0
        Mock Invoke-RestMethod { throw [System.Net.Http.HttpRequestException]::new('No such host is known.') }

        $result = @(Test-Threatpulse)

        $result.Count | Should -Be 1
        $result[0] | Should -BeFalse
    }
}

Describe 'Test-Threatpulse.ps1' {
    BeforeAll {
        Import-Module (Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
    }

    AfterAll {
        Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
    }

    BeforeEach {
        # Unqualified on purpose: in a mock called from the script under test, $script: is
        # that script's scope, not this file's.
        $targetSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        $opened = [System.Collections.Generic.List[string]]::new()
        $sent = [System.Collections.Generic.List[hashtable]]::new()
        Mock New-PSSession -ModuleName RemoteTarget {
            $opened.Add(@(foreach ($name in 'ComputerName', 'HostName', 'KeyFilePath', 'UseSSL', 'ConfigurationName') {
                        if ($PesterBoundParameters.ContainsKey($name)) { "$name=$($PesterBoundParameters[$name])" }
                    }) -join ';')
            $targetSession
        }
        Mock Get-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Remove-PSSession -ModuleName RemoteTarget {}
        Mock Test-SshRemotingSupport -ModuleName RemoteTarget { $true }
        Mock Invoke-Command -ModuleName RemoteTarget {
            $sent.Add(@{ Script = $ScriptBlock.ToString(); Session = $Session })
            'remote result'
        }
        Mock Invoke-RestMethod { 'Threatpulse is currently protecting your browser from x' }
    }

    It 'runs on this computer with no target, without a session or the RemoteTarget module' {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $result = @(& (Join-Path -Path $TestDrive -ChildPath 'Test-Threatpulse.ps1'))
        $result | Should -BeExactly @($true)
        $opened.Count | Should -Be 0
        $sent.Count | Should -Be 0
    }

    It 'opens a session for <Case>' -ForEach @(
        @{ Case = '-ComputerName'; Target = @{ ComputerName = 'PC01', 'PC02'; UseSSL = $true }; Expected = 'ComputerName=PC01 PC02;UseSSL=True;ConfigurationName=PowerShell.7' }
        @{ Case = '-ConfigurationName'; Target = @{ ComputerName = 'PC01'; ConfigurationName = 'JEA' }; Expected = 'ComputerName=PC01;ConfigurationName=JEA' }
        @{ Case = '-SSHTransport given as false'; Target = @{ ComputerName = 'PC01'; SSHTransport = $false }; Expected = 'ComputerName=PC01;ConfigurationName=PowerShell.7' }
        @{ Case = '-SSHTransport'; Target = @{ ComputerName = 'srv01'; SSHTransport = $true }; Expected = 'HostName=srv01' }
        @{ Case = '-HostName'; Target = @{ HostName = 'admin@srv01'; KeyFilePath = '/keys/id' }; Expected = 'HostName=admin@srv01;KeyFilePath=/keys/id' }
    ) {
        & $script:ScriptPath @Target | Should -Be 'remote result'
        $opened | Should -Be @($Expected)
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'runs in caller sessions and leaves them open' {
        $callerSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        & $script:ScriptPath -Session $callerSession | Should -Be 'remote result'
        [object]::ReferenceEquals($sent[0].Session[0], $callerSession) | Should -BeTrue
        $opened.Count | Should -Be 0
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'passes its error preference on, so an unreachable target stops the run only when asked' {
        Mock New-PSSession -ModuleName RemoteTarget { Write-Error -Message 'cannot connect to PC02' -ErrorAction $PesterBoundParameters['ErrorAction']; $targetSession }
        & $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction SilentlyContinue | Should -Be 'remote result' # the error is asserted below
        { & $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction Stop } | Should -Throw '*cannot connect to PC02*'
    }

    It 'sends a self-contained script block that gives the local output in a clean runspace' {
        $null = & $script:ScriptPath -ComputerName 'PC01'
        foreach ($page in 'Threatpulse is currently protecting your browser from x', 'some other page') {
            Mock Invoke-RestMethod { $page }
            $remote = @(Invoke-InCleanRunspace -Stub "function Invoke-RestMethod { '$page' }" -Script $sent[0].Script)
            $remote | Should -BeExactly @(& $script:ScriptPath)
            $remote | Should -BeExactly @($page -like 'Threatpulse*')
        }
    }
}
