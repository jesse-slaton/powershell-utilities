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
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'ends by running Test-Threatpulse with no arguments' {
        "$($script:Top[-1])" | Should -BeExactly 'Test-Threatpulse'
    }
}
