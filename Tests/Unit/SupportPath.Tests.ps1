#Requires -Version 7.0
# Behavior tests for Modules/SupportPath. The module is imported (it only defines functions);
# every environment read and the SYSTEM check are mocked, so these run on any OS and never read
# the real machine environment.

Set-StrictMode -Version 3.0

BeforeAll {
    $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    Import-Module (Join-Path -Path $repoRoot -ChildPath 'Modules/SupportPath/SupportPath.psd1') -Force
}

AfterAll {
    Remove-Module -Name SupportPath -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
}

Describe 'Resolve-SupportPath' {
    BeforeEach {
        # The machine variables are unset, the user TEMP and the machine TEMP differ, and the
        # caller is an ordinary user.
        $script:Env = @{
            'Machine/TEMP'  = 'C:\Windows\TEMP'
            'Process/TEMP'  = 'C:\Users\bob\AppData\Local\Temp'
        }
        Mock Read-EnvironmentVariable -ModuleName SupportPath {
            $key = "$Target/$Name"
            if ($script:Env.ContainsKey($key)) { $script:Env[$key] } else { $null }
        }
        Mock Test-SystemIdentity -ModuleName SupportPath { $false }
    }

    It 'returns the parameter first for <Kind>, without reading the environment' -ForEach @(
        @{ Kind = 'Support' }
        @{ Kind = 'Logs' }
    ) {
        $script:Env['Machine/SUPPORT_PATH'] = 'D:\Machine'
        $script:Env['Machine/SUPPORT_LOGS_PATH'] = 'D:\MachineLogs'
        Resolve-SupportPath -Kind $Kind -Path 'E:\Given' | Should -Be 'E:\Given'
        Should -Invoke Read-EnvironmentVariable -ModuleName SupportPath -Times 0 -Exactly
    }

    It 'returns the machine <VariableName> variable for -Kind <Kind>, read from the Machine scope' -ForEach @(
        @{ Kind = 'Support'; VariableName = 'SUPPORT_PATH'; Expected = 'D:\Machine' }
        @{ Kind = 'Logs'; VariableName = 'SUPPORT_LOGS_PATH'; Expected = 'D:\MachineLogs' }
    ) {
        $script:Env['Machine/SUPPORT_PATH'] = 'D:\Machine'
        $script:Env['Machine/SUPPORT_LOGS_PATH'] = 'D:\MachineLogs'
        $script:Env['Process/SUPPORT_PATH'] = 'D:\StaleProcess'
        Resolve-SupportPath -Kind $Kind | Should -Be $Expected
        Should -Invoke Read-EnvironmentVariable -ModuleName SupportPath -Times 1 -Exactly -ParameterFilter {
            $Name -eq $VariableName -and $Target -eq 'Machine'
        }
    }

    It 'treats a blank parameter and a blank machine variable as not set' {
        $script:Env['Machine/SUPPORT_LOGS_PATH'] = '  '
        Resolve-SupportPath -Kind Logs -Path '' | Should -Be 'C:\Users\bob\AppData\Local\Temp'
    }

    It 'falls back to the current user TEMP for an ordinary user' {
        Resolve-SupportPath -Kind Logs | Should -Be 'C:\Users\bob\AppData\Local\Temp'
    }

    It 'falls back to the machine TEMP, never the process TEMP, under SYSTEM' {
        Mock Test-SystemIdentity -ModuleName SupportPath { $true }
        $script:Env['Process/TEMP'] = 'C:\Windows\system32\config\systemprofile\AppData\Local\Temp'
        Resolve-SupportPath -Kind Logs | Should -Be 'C:\Windows\TEMP'
    }

    It 'throws under SYSTEM when the machine TEMP is missing, instead of using the process TEMP' {
        Mock Test-SystemIdentity -ModuleName SupportPath { $true }
        $script:Env.Remove('Machine/TEMP')
        { Resolve-SupportPath -Kind Support } | Should -Throw '*machine TEMP*'
    }

    It 'throws for an ordinary user when TEMP is not defined' {
        $script:Env.Remove('Process/TEMP')
        { Resolve-SupportPath -Kind Support } | Should -Throw '*TEMP environment variable is not defined*'
    }

    It 'rejects a -Kind other than Support or Logs' {
        { Resolve-SupportPath -Kind Other } | Should -Throw
    }

    It 'returns exactly one string' {
        $result = @(Resolve-SupportPath -Kind Support)
        $result.Count | Should -Be 1
        $result[0] | Should -BeOfType [string]
    }
}

Describe 'Resolve-SupportPath inlined without the module' {
    # The help tells a sensor author to copy the three function definitions and nothing else.
    # Run exactly those three in a fresh process that never imports the module, so a new
    # dependency on another module function fails here. The environment and SYSTEM checks are
    # replaced after one real call each, so the result does not depend on the host.
    It 'resolves with only the three function definitions defined' {
        $moduleRoot = Join-Path -Path $repoRoot -ChildPath 'Modules/SupportPath'
        $files = @(
            (Join-Path -Path $moduleRoot -ChildPath 'Public/Resolve-SupportPath.ps1')
            (Join-Path -Path $moduleRoot -ChildPath 'Private/Read-EnvironmentVariable.ps1')
            (Join-Path -Path $moduleRoot -ChildPath 'Private/Test-SystemIdentity.ps1')
        )
        $definitions = foreach ($file in $files) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null)
            $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false).Extent.Text
        }
        $sensorPath = Join-Path -Path $TestDrive -ChildPath 'sensor.ps1'
        $sensorBody = @(
            'Set-StrictMode -Version 3.0'
            '$ErrorActionPreference = ''Stop'''
            $definitions
            # Run the real helpers once, so a dependency they lack fails here.
            '$null = Test-SystemIdentity'
            '$null = Read-EnvironmentVariable -Name ''TEMP'' -Target ''Process'''
            # Then replace them with fixed answers, so the machine variables and the account
            # the test runs under cannot change the folder the resolver picks.
            'function Test-SystemIdentity { $false }'
            'function Read-EnvironmentVariable { param($Name, $Target) if ($Name -eq ''TEMP'' -and $Target -eq ''Process'') { ''inlined-temp'' } }'
            'Resolve-SupportPath -Kind Logs -Path '''''
        )
        Set-Content -LiteralPath $sensorPath -Value $sensorBody
        $pwshPath = (Get-Process -Id $PID).Path
        # Continue, so a line the child writes to stderr is captured instead of stopping the test.
        $ErrorActionPreference = 'Continue'
        $output = & $pwshPath -NoProfile -NonInteractive -File $sensorPath 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($output -join [Environment]::NewLine)
        $output | Should -Be 'inlined-temp'
    }
}
