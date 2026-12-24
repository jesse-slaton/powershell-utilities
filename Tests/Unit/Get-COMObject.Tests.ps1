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
        Mock Test-Path { $LiteralPath -notlike '*Orphan.Object\CLSID' }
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
        Should -Invoke Test-Path -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq 'Registry::HKLM\Software\Classes\Word.Application\CLSID' }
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

Describe 'Get-ComObject CLSID test' {
    # The real Test-Path, against a provider path that has wildcard characters in it. The file
    # system provider stands in for the registry, which not every test platform has.
    It 'takes the provider path literally' {
        $key = [System.IO.Path]::Combine("$TestDrive", '[a]', 'Word.Application')
        $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::Combine($key, 'CLSID'))
        Mock Get-ChildItem {
            [pscustomobject]@{ PSChildName = 'Word.Application'; PSPath = "Microsoft.PowerShell.Core\FileSystem::$key" }
        } -ParameterFilter { $Path -eq 'HKLM:\Software\Classes' }
        @(Get-ComObject -ListAll) | Should -Be @('Word.Application')
    }
}

Describe 'Get-COMObject.ps1' {
    BeforeEach {
        Mock Get-ChildItem {
            New-ClassKey -Name 'Word.Application'
            New-ClassKey -Name 'WScript.Shell'
        } -ParameterFilter { $Path -eq 'HKLM:\Software\Classes' }
        Mock Test-Path { $true }
    }

    It 'writes the ProgIDs to the pipeline when called with & and a full path' {
        $result = @(& $script:ScriptPath)
        $result | Should -Be @('Word.Application', 'WScript.Shell')
    }

    It 'writes the ProgIDs when called by a relative path, which also starts with a dot' {
        Push-Location -LiteralPath (Split-Path -Parent $script:ScriptPath)
        try {
            $result = @(& ([scriptblock]::Create('./Get-COMObject.ps1')))
        } finally {
            Pop-Location
        }
        $result | Should -Be @('Word.Application', 'WScript.Shell')
    }

    It 'writes nothing when no ProgID is found' {
        Mock Get-ChildItem { } -ParameterFilter { $Path -eq 'HKLM:\Software\Classes' }
        @(& $script:ScriptPath).Count | Should -Be 0
    }

    It 'writes nothing when dot-sourced, and leaves the array in $comObjects' {
        $run = & {
            $written = @(. $script:ScriptPath)
            [pscustomobject]@{ Written = $written; Kept = $comObjects }
        }
        $run.Written.Count | Should -Be 0
        , $run.Kept | Should -BeOfType [object[]]
        $run.Kept | Should -Be @('Word.Application', 'WScript.Shell')
    }
}
