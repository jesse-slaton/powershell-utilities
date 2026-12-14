Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    . (Get-ScriptFunctionDefinition -Path (Resolve-ScriptUnderTest -Name $PSCommandPath))
}
Describe 'Test-Command' {
    It 'returns true when Get-Command finds the command' {
        Mock Get-Command { [pscustomobject]@{ Name = $Name } }
        Test-Command -Name 'Get-Item' | Should -BeTrue
        Should -Invoke Get-Command -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'Get-Item' -and $ErrorAction -eq 'Stop'
        }
    }
    It 'warns and returns false when Get-Command throws' {
        $script:Warning = $null
        Mock Get-Command { throw 'not found' }
        Mock Write-Warning { $script:Warning = $Message }
        Test-Command -Name 'No-SuchCommand' | Should -BeFalse
        $script:Warning | Should -Be 'Unable to find command No-SuchCommand'
    }
}
