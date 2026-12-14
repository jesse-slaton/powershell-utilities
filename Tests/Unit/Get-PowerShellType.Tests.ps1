Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    . (Get-ScriptFunctionDefinition -Path (Resolve-ScriptUnderTest -Name $PSCommandPath))
}
Describe 'Get-PowerShellType' {
    It 'reports the branch of the running platform' {
        $expected = if ($IsLinux) { 'CoreLinux' } elseif ($IsMacOS) { 'CoreMacOS' } else { 'CoreWindows' }
        Get-PowerShellType | Should -Be $expected
    }
    It 'writes the edition, version and OS with -Verbose' {
        $messages = Get-PowerShellType -Verbose 4>&1 |
            Where-Object { $_ -is [System.Management.Automation.VerboseRecord] } |
            ForEach-Object Message
        $messages | Should -Match 'Core'
        $messages | Should -Match ([regex]::Escape($PSVersionTable.PSVersion.ToString()))
        $messages | Should -Match ([regex]::Escape($PSVersionTable.OS))
    }
}
