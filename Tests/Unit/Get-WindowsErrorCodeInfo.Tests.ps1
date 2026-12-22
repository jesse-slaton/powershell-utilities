Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    $script:ErrorList = @(
        @{ exitCode = 5; name = 'ERROR_ACCESS_DENIED'; description = 'Access is denied.' }
        @{ exitCode = 1603; name = 'ERROR_INSTALL_FAILURE'; description = 'Fatal error during installation.' }
        @{ exitCode = 1618; name = 'ERROR_INSTALL_ALREADY_RUNNING'; description = 'Another installation is already in progress.' }
    ) | ForEach-Object { [pscustomobject]$_ }
    $script:ErrorJson = $script:ErrorList | ConvertTo-Json -Compress
}

Describe 'Get-WindowsErrorCodeInfo' {
    BeforeEach {
        Mock Invoke-WebRequest { [pscustomobject]@{ Content = $script:ErrorJson } }
        Mock Get-Content { $script:ErrorJson }
    }

    Context 'downloading the list' {
        It 'downloads the default gist when no source is given' {
            $null = Get-WindowsErrorCodeInfo -ExitCode 5
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
                $Uri -like 'https://gist.githubusercontent.com/*/WindowsErrorCode.JSON'
            }
            Should -Invoke Get-Content -Times 0 -Exactly
        }

        It 'downloads the URL given in -Uri' {
            $null = Get-WindowsErrorCodeInfo -ExitCode 5 -Uri 'https://example.test/codes.json'
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $Uri -eq 'https://example.test/codes.json' }
        }

        It 'still binds the old name -GithubJSONUrl' {
            $null = Get-WindowsErrorCodeInfo -ExitCode 5 -GithubJSONUrl 'https://example.test/old.json'
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $Uri -eq 'https://example.test/old.json' }
        }

        It 'sets a 60-second timeout on the download' {
            $null = Get-WindowsErrorCodeInfo -ExitCode 5
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $TimeoutSec -eq 60 }
        }

        It 'downloads once for a whole pipeline of codes' {
            $null = 1603, 1618 | Get-WindowsErrorCodeInfo
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly
        }
    }

    Context 'reading the local list' {
        BeforeAll { $script:ListPath = Join-Path -Path $TestDrive -ChildPath 'codes.json' }

        It 'reads the file given in -Path instead of downloading' {
            Mock Test-Path { $true }
            $null = Get-WindowsErrorCodeInfo -ExitCode 5 -Path $script:ListPath
            Should -Invoke Get-Content -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $script:ListPath -and $Raw }
            Should -Invoke Invoke-WebRequest -Times 0 -Exactly
        }

        It 'still binds the old name -LocalJSONFilePath' {
            Mock Test-Path { $true }
            $null = Get-WindowsErrorCodeInfo -ExitCode 5 -LocalJSONFilePath $script:ListPath
            Should -Invoke Get-Content -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $script:ListPath }
            Should -Invoke Invoke-WebRequest -Times 0 -Exactly
        }

        It 'falls back to .\ErrorCodes.json with a warning when -Path is not a file' {
            Mock Test-Path { $false }
            $null = Get-WindowsErrorCodeInfo -ExitCode 5 -Path 'yes' -WarningVariable warn 3>$null
            Should -Invoke Get-Content -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq '.\ErrorCodes.json' }
            $warn | Should -Not -BeNullOrEmpty
        }

        It 'returns the entries of the local list' {
            Mock Test-Path { $true }
            (Get-WindowsErrorCodeInfo -ExitCode 1603 -Path $script:ListPath).name | Should -Be 'ERROR_INSTALL_FAILURE'
        }
    }

    Context 'the lookup' {
        It 'returns the entry whose exitCode equals -ExitCode' {
            $result = @(Get-WindowsErrorCodeInfo -ExitCode 1603)
            $result.Count | Should -Be 1
            $result[0].name | Should -Be 'ERROR_INSTALL_FAILURE'
            $result[0].description | Should -Be 'Fatal error during installation.'
        }

        It 'returns nothing for a code that is not in the list' {
            @(Get-WindowsErrorCodeInfo -ExitCode 99999) | Should -BeNullOrEmpty
        }

        It 'returns every entry when no -ExitCode is given' {
            @(Get-WindowsErrorCodeInfo).Count | Should -Be 3
        }

        It 'returns every entry when -ExitCode is empty' {
            @(Get-WindowsErrorCodeInfo -ExitCode '').Count | Should -Be 3
        }

        It 'looks up each code of a pipeline' {
            $result = @(1603, 1618 | Get-WindowsErrorCodeInfo)
            $result.name | Should -Be @('ERROR_INSTALL_FAILURE', 'ERROR_INSTALL_ALREADY_RUNNING')
        }
    }

    Context 'when the list cannot be loaded' {
        It 'outputs the apology string when the download throws' {
            Mock Invoke-WebRequest { throw 'name resolution failed' }
            $output = @(Get-WindowsErrorCodeInfo -ExitCode 5 2>$null)
            $output[0] | Should -Be 'Something went wrong! please try running the script again.'
        }

        It 'outputs the apology string when the local file is missing' {
            Mock Get-Content { throw 'Cannot find path' }
            $output = @(Get-WindowsErrorCodeInfo -ExitCode 5 -Path 'yes' 2>$null)
            $output[0] | Should -Be 'Something went wrong! please try running the script again.'
        }

        It 'outputs only the apology string under strict mode when loading fails' {
            Mock Invoke-WebRequest { throw 'name resolution failed' }
            $output = @(& { Set-StrictMode -Version 3.0; Get-WindowsErrorCodeInfo -ExitCode 5 2>$null })
            $output | Should -Be @('Something went wrong! please try running the script again.')
        }
    }

    It 'looks up an entry under strict mode' {
        $result = @(& { Set-StrictMode -Version 3.0; Get-WindowsErrorCodeInfo -ExitCode 1603 })
        $result.Count | Should -Be 1
        $result[0].name | Should -Be 'ERROR_INSTALL_FAILURE'
    }
}

Describe 'Get-WindowsErrorCodeInfo.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'only defines Get-WindowsErrorCodeInfo and runs nothing else' {
        $script:Top | Should -BeNullOrEmpty
    }
    It 'sets strict mode inside Get-WindowsErrorCodeInfo' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $function = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-WindowsErrorCodeInfo' }, $true)
        $statements = @()
        foreach ($block in @($function.Body.BeginBlock, $function.Body.ProcessBlock, $function.Body.EndBlock)) {
            if ($block) { $statements += @($block.Statements) }
        }
        @($statements | Where-Object { $_.Extent.Text -match '^Set-StrictMode -Version 3\.0' }).Count | Should -Be 1
    }
}
