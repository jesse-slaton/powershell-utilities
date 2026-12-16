Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-InstalledModule -Parameter Name -Switch AllVersions
    Register-CommandStub -Name Find-Module -Parameter Name
    Register-CommandStub -Name Update-Module -Parameter Name, Scope -Switch AllowPrerelease, AcceptLicense, Force, WhatIf, Confirm
    Register-CommandStub -Name Uninstall-Module -Parameter Name, RequiredVersion -Switch Force, AllowPrerelease, WhatIf, Confirm
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-CommandStub -Name Get-InstalledModule, Find-Module, Update-Module, Uninstall-Module
}

Describe 'Update-Modules' {
    BeforeEach {
        $script:HostLines = [System.Collections.Generic.List[string]]::new()
        $script:WarningLines = [System.Collections.Generic.List[string]]::new()
        Mock Write-Host {
            $script:HostLines.Add([string]$Object)
        }
        Mock Write-Warning {
            $script:WarningLines.Add([string]$Message)
        }
        Mock Test-IsAdministrator { $true }
        Mock Get-InstalledModule { }
        Mock Find-Module { }
        Mock Update-Module { }
        Mock Uninstall-Module { }
    }

    It 'returns with a warning and touches nothing when the session is not elevated' {
        Mock Test-IsAdministrator { $false }

        Update-Modules

        $script:WarningLines | Should -Contain 'Function Update-Modules needs admin privileges. Break now.'
        Should -Invoke Get-InstalledModule -Times 0 -Exactly
        Should -Invoke Find-Module -Times 0 -Exactly
        Should -Invoke Update-Module -Times 0 -Exactly
        Should -Invoke Uninstall-Module -Times 0 -Exactly
    }

    It 'reports no modules and stops when nothing is installed' {
        Update-Modules

        $script:HostLines | Should -Contain 'No modules found.'
        Should -Invoke Find-Module -Times 0 -Exactly
        Should -Invoke Update-Module -Times 0 -Exactly
    }

    It 'updates a module only when the gallery version is newer' {
        Mock Get-InstalledModule { [pscustomobject]@{ Name = 'Foo'; Version = [version]'1.0.0' } }
        Mock Find-Module { [pscustomobject]@{ Name = $Name; Version = [version]'2.0.0' } }

        Update-Modules

        Should -Invoke Update-Module -Times 1 -Exactly -ParameterFilter { $Name -eq 'Foo' }
    }

    It 'does not update a module when the gallery version is not newer' {
        Mock Get-InstalledModule { [pscustomobject]@{ Name = 'Foo'; Version = [version]'1.0.0' } }
        Mock Find-Module { [pscustomobject]@{ Name = $Name; Version = [version]'1.0.0' } }

        Update-Modules

        Should -Invoke Update-Module -Times 0 -Exactly
    }

    It 'uninstalls older versions and keeps the most recently published one' {
        $script:AllVersions = @(
            [pscustomobject]@{ Name = 'Foo'; Version = [version]'2.0.0'; PublishedDate = [datetime]'2024-03-01' },
            [pscustomobject]@{ Name = 'Foo'; Version = [version]'1.1.0'; PublishedDate = [datetime]'2024-02-01' },
            [pscustomobject]@{ Name = 'Foo'; Version = [version]'1.0.0'; PublishedDate = [datetime]'2024-01-01' }
        )
        Mock Get-InstalledModule {
            if ($AllVersions) { return $script:AllVersions }
            [pscustomobject]@{ Name = 'Foo'; Version = [version]'1.0.0' }
        }
        Mock Find-Module { [pscustomobject]@{ Name = $Name; Version = [version]'1.0.0' } }

        Update-Modules

        Should -Invoke Uninstall-Module -Times 2 -Exactly
        Should -Invoke Uninstall-Module -Times 1 -Exactly -ParameterFilter { $RequiredVersion.ToString() -eq '1.1.0' }
        Should -Invoke Uninstall-Module -Times 1 -Exactly -ParameterFilter { $RequiredVersion.ToString() -eq '1.0.0' }
        Should -Invoke Uninstall-Module -Times 0 -Exactly -ParameterFilter { $RequiredVersion.ToString() -eq '2.0.0' }
    }

    Context 'ShouldProcess' {
        BeforeEach {
            Mock Get-InstalledModule {
                if ($AllVersions) {
                    return @(
                        [pscustomobject]@{ Name = 'Foo'; Version = [version]'2.0.0'; PublishedDate = [datetime]'2024-03-01' },
                        [pscustomobject]@{ Name = 'Foo'; Version = [version]'1.0.0'; PublishedDate = [datetime]'2024-01-01' }
                    )
                }
                [pscustomobject]@{ Name = 'Foo'; Version = [version]'1.0.0' }
            }
            Mock Find-Module { [pscustomobject]@{ Name = $Name; Version = [version]'2.0.0' } }
        }

        It 'changes nothing with -WhatIf' {
            Update-Modules -WhatIf

            Should -Invoke Update-Module -Times 0 -Exactly
            Should -Invoke Uninstall-Module -Times 0 -Exactly
        }

        It 'proceeds without prompting with -Confirm:$false' {
            Update-Modules -Confirm:$false

            Should -Invoke Update-Module -Times 1 -Exactly -ParameterFilter { $Name -eq 'Foo' }
            Should -Invoke Uninstall-Module -Times 1 -Exactly -ParameterFilter { $RequiredVersion.ToString() -eq '1.0.0' }
        }
    }

    It 'processes every name piped to -Name' {
        Mock Get-InstalledModule { [pscustomobject]@{ Name = $Name; Version = [version]'1.0.0' } }
        Mock Find-Module { [pscustomobject]@{ Name = $Name; Version = [version]'2.0.0' } }

        'Foo', 'Bar' | Update-Modules

        Should -Invoke Update-Module -Times 1 -Exactly -ParameterFilter { $Name -eq 'Foo' }
        Should -Invoke Update-Module -Times 1 -Exactly -ParameterFilter { $Name -eq 'Bar' }
    }

    It 'prints the error line and continues when Find-Module fails for one module' {
        Mock Get-InstalledModule {
            [pscustomobject]@{ Name = 'Foo'; Version = [version]'1.0.0' }
            [pscustomobject]@{ Name = 'Bar'; Version = [version]'1.0.0' }
        }
        Mock Find-Module {
            if ($Name -eq 'Foo') { throw 'gallery is unreachable' }
            [pscustomobject]@{ Name = $Name; Version = [version]'2.0.0' }
        }

        Update-Modules

        @($script:HostLines | Where-Object { $_ -like '*Error updating module Foo*' }).Count | Should -Be 1
        Should -Invoke Update-Module -Times 1 -Exactly -ParameterFilter { $Name -eq 'Bar' }
    }
}
