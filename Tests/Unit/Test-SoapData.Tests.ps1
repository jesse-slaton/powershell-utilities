Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    . (Get-ScriptFunctionDefinition -Path (Resolve-ScriptUnderTest -Name $PSCommandPath))
}
Describe 'Test-SoapData' {
    It 'returns true when the response has an Envelope Body' {
        Test-SoapData -SoapData ([pscustomobject]@{ Content = '<Envelope><Body><Ok/></Body></Envelope>' }) | Should -BeTrue
    }
    It 'returns false when the response has no Body' {
        Test-SoapData -SoapData ([pscustomobject]@{ Content = '<Envelope><Header /></Envelope>' }) | Should -BeFalse
    }
    It 'returns false when the content is not a SOAP envelope' {
        Test-SoapData -SoapData ([pscustomobject]@{ Content = '<Other><Body /></Other>' }) | Should -BeFalse
    }
    It 'throws on content that is not valid XML' {
        { Test-SoapData -SoapData ([pscustomobject]@{ Content = '<not-closed>' }) } | Should -Throw
    }
}
