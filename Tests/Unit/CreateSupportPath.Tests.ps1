Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Invoke-CimMethod -Parameter Query, Namespace, MethodName
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-CommandStub -Name Invoke-CimMethod
}

Describe 'CreateLogsPath' {
    BeforeEach {
        Mock New-Item { }
        Mock Invoke-CimMethod { }
    }

    It 'creates the Logs folder under the support path' {
        CreateLogsPath -SupportPath 'C:\Support'
        Should -Invoke New-Item -Times 1 -Exactly -ParameterFilter {
            $ItemType -eq 'Directory' -and $Path -eq 'C:\Support\Logs'
        }
    }

    It 'compresses the folder through the root/CIMV2 Compress method' {
        CreateLogsPath -SupportPath 'C:\Support'
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter {
            $Namespace -eq 'root/CIMV2' -and $MethodName -eq 'Compress'
        }
    }

    It 'doubles every backslash in the WQL query, as WQL string escaping requires' {
        CreateLogsPath -SupportPath 'C:\Support'
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter {
            $Query -eq "Select * from Win32_Directory WHERE Name = 'C:\\Support\\Logs'"
        }
    }

    It 'writes nothing to the output' {
        $output = CreateLogsPath -SupportPath 'C:\Support'
        $output | Should -BeNullOrEmpty
    }
}

Describe 'Initialize-SupportPath' {
    BeforeEach {
        Mock New-Item { }
        Mock Invoke-CimMethod { }
    }

    It 'defaults to C:\Support' {
        Mock Test-Path { $true }
        Initialize-SupportPath
        Should -Invoke Test-Path -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\Support' }
    }

    It 'creates the support folder, then the compressed Logs folder, when neither exists' {
        Mock Test-Path { $false }
        Initialize-SupportPath -SupportPath 'C:\Support'
        Should -Invoke New-Item -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\Support' }
        Should -Invoke New-Item -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\Support\Logs' }
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly
    }

    It 'creates only the Logs folder when the support folder already exists' {
        Mock Test-Path { $Path -eq 'C:\Support' }
        Initialize-SupportPath -SupportPath 'C:\Support'
        Should -Invoke New-Item -Times 0 -Exactly -ParameterFilter { $Path -eq 'C:\Support' }
        Should -Invoke New-Item -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\Support\Logs' }
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly
    }

    It 'changes nothing when both folders already exist' {
        Mock Test-Path { $true }
        Initialize-SupportPath -SupportPath 'C:\Support'
        Should -Invoke New-Item -Times 0 -Exactly
        Should -Invoke Invoke-CimMethod -Times 0 -Exactly
    }
}

Describe 'CreateSupportPath.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'ends by running Initialize-SupportPath with no arguments, so the default folder is C:\Support' {
        "$($script:Top[-1])" | Should -BeExactly 'Initialize-SupportPath'
    }
}
