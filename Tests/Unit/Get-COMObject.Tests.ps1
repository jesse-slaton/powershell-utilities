Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    # A registry key under HKLM:\Software\Classes, as the function sees it: a name and a provider path.
    function New-ClassKey {
        param ([string]$Name)
        [pscustomobject]@{ PSChildName = $Name; PSPath = "Registry::HKLM\Software\Classes\$Name" }
    }
}

Describe 'Get-ComObject' {
    BeforeEach {
        # The ProgID keys with a CLSID subkey are the ones that count. Everything is read from
        # these mocks; the registry is never touched.
        Mock Get-ChildItem {
            New-ClassKey -Name 'Word.Application'
            New-ClassKey -Name 'Excel.Application'
            New-ClassKey -Name 'WScript.Shell'
            New-ClassKey -Name 'Word.Application.16'
            New-ClassKey -Name '.docx'
            New-ClassKey -Name 'CLSID'
            New-ClassKey -Name 'Orphan.Object'
        } -ParameterFilter { $Path -eq 'HKLM:\Software\Classes' }
        Mock Test-Path { $Path -notlike '*Orphan.Object\CLSID' }
    }

    It 'lists every ProgID that has a CLSID subkey with -ListAll' {
        $result = @(Get-ComObject -ListAll)
        $result | Should -Be @('Word.Application', 'Excel.Application', 'WScript.Shell')
    }

    It 'reads HKLM:\Software\Classes, and only that key' {
        $null = Get-ComObject -ListAll
        Should -Invoke Get-ChildItem -Times 1 -Exactly -ParameterFilter { $Path -eq 'HKLM:\Software\Classes' }
    }

    It 'checks the CLSID subkey of each ProgID-shaped key' {
        $null = Get-ComObject -ListAll
        Should -Invoke Test-Path -Times 1 -Exactly -ParameterFilter { $Path -eq 'Registry::HKLM\Software\Classes\Word.Application\CLSID' }
    }

    It 'skips version-suffixed ProgIDs (more than one dot), extension keys and keys with no dot' {
        $result = @(Get-ComObject -ListAll)
        $result | Should -Not -Contain 'Word.Application.16'
        $result | Should -Not -Contain '.docx'
        $result | Should -Not -Contain 'CLSID'
    }

    It 'skips a ProgID that has no CLSID subkey' {
        @(Get-ComObject -ListAll) | Should -Not -Contain 'Orphan.Object'
    }

    It 'returns strings, not registry key objects' {
        @(Get-ComObject -ListAll)[0] | Should -BeOfType [string]
    }

    It 'keeps only the ProgIDs that match a -Filter wildcard' {
        @(Get-ComObject -Filter '*.Application') | Should -Be @('Word.Application', 'Excel.Application')
    }

    It 'matches a -Filter without wildcards against the whole ProgID' {
        @(Get-ComObject -Filter 'WScript.Shell') | Should -Be @('WScript.Shell')
        @(Get-ComObject -Filter 'WScript') | Should -BeNullOrEmpty
    }

    It 'matches case-insensitively, as -like does' {
        @(Get-ComObject -Filter 'wscript.*') | Should -Be @('WScript.Shell')
    }

    It 'returns nothing when no ProgID matches the filter' {
        @(Get-ComObject -Filter 'Nothing.*') | Should -BeNullOrEmpty
    }

    It 'returns nothing when the registry key lists nothing' {
        Mock Get-ChildItem { } -ParameterFilter { $Path -eq 'HKLM:\Software\Classes' }
        @(Get-ComObject -ListAll) | Should -BeNullOrEmpty
    }

    It 'needs either -Filter or -ListAll, and not both' {
        { Get-ComObject } | Should -Throw
        { Get-ComObject -Filter 'a' -ListAll } | Should -Throw
    }
}

Describe 'Get-COMObject.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] -and "$_" -ne 'Set-StrictMode -Version 3.0' })
    }

    It 'stores the full list of ProgIDs in $ComObjects as an array' {
        $script:Top.Count | Should -Be 1
        "$($script:Top[0])" | Should -BeExactly '$script:ComObjects = @(Get-ComObject -ListAll)'
    }
}
