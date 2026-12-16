Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-ADComputer -Parameter Filter, Properties
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SupportPath/SupportPath.psd1') -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    function Get-AdFilterVariable {
        # Get-ADComputer resolves the variables in a filter scriptblock from the scope
        # that called it. This reads one back out so a test can assert the value.
        param($ScriptBlock, [string]$Name)
        $sessionState = $ScriptBlock.GetType().GetProperty('SessionState', [System.Reflection.BindingFlags]'NonPublic, Instance').GetValue($ScriptBlock)
        $sessionState.PSVariable.GetValue($Name)
    }
}

AfterAll {
    Remove-CommandStub -Name Get-ADComputer
    Remove-Module -Name SupportPath -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
}

Describe 'Get-AllWorkstationsOUs' {
    It 'filters with a cutoff of DaysInactive days in the past' {
        $script:UsedCutoff = $null
        Mock Get-Date { [datetime]'2026-06-15T12:00:00' }
        Mock Get-ADComputer {
            $script:UsedCutoff = Get-AdFilterVariable -ScriptBlock $Filter -Name 'cutoff'
            @()
        }

        Get-AllWorkstationsOUs -OutputPath (Join-Path -Path $TestDrive -ChildPath 'a.csv')

        $script:UsedCutoff | Should -Be ([datetime]'2026-06-15T12:00:00').AddDays(-45)
    }

    It 'uses the DaysInactive parameter for the cutoff' {
        $script:UsedCutoff = $null
        Mock Get-Date { [datetime]'2026-06-15T12:00:00' }
        Mock Get-ADComputer {
            $script:UsedCutoff = Get-AdFilterVariable -ScriptBlock $Filter -Name 'cutoff'
            @()
        }

        Get-AllWorkstationsOUs -OutputPath (Join-Path -Path $TestDrive -ChildPath 'a.csv') -DaysInactive 90

        $script:UsedCutoff | Should -Be ([datetime]'2026-06-15T12:00:00').AddDays(-90)
    }

    It 'compares the replicated LastLogonDate with the cutoff, not the per-controller lastLogon' {
        Mock Get-ADComputer { $script:UsedFilter = "$Filter" }

        Get-AllWorkstationsOUs -OutputPath (Join-Path -Path $TestDrive -ChildPath 'a.csv')

        $script:UsedFilter | Should -Match '\bLastLogonDate -lt \$cutoff'
        $script:UsedFilter | Should -Not -Match '\blastLogon\b'
    }

    It 'queries Active Directory for every property and passes the filter through' {
        Mock Get-ADComputer { @() }

        Get-AllWorkstationsOUs -OutputPath (Join-Path -Path $TestDrive -ChildPath 'a.csv')

        Should -Invoke Get-ADComputer -Times 1 -Exactly -ParameterFilter { $Properties -eq '*' }
    }

    It 'writes one row per computer with Computer, Operating System and OU columns' {
        Mock Get-ADComputer {
            [pscustomobject]@{ Name = 'PC01'; OperatingSystem = 'Windows 10 Pro'; DistinguishedName = 'CN=PC01,OU=Workstations,DC=corp,DC=contoso' }
            [pscustomobject]@{ Name = 'PC02'; OperatingSystem = 'Windows 11 Pro'; DistinguishedName = 'CN=PC02,OU=Lab,DC=corp,DC=contoso' }
        }
        $csv = Join-Path -Path $TestDrive -ChildPath 'workstations.csv'

        Get-AllWorkstationsOUs -OutputPath $csv

        $rows = @(Import-Csv -Path $csv)
        $rows.Count | Should -Be 2
        $rows[0].PSObject.Properties.Name | Should -Be @('Computer', 'Operating System', 'OU')
        $rows[0].Computer | Should -Be 'PC01'
        $rows[0].'Operating System' | Should -Be 'Windows 10 Pro'
        $rows[0].OU | Should -Be 'OU=Workstations,DC=corp,DC=contoso'
        $rows[1].Computer | Should -Be 'PC02'
        $rows[1].'Operating System' | Should -Be 'Windows 11 Pro'
        $rows[1].OU | Should -Be 'OU=Lab,DC=corp,DC=contoso'
    }

    It 'removes the first component of the distinguished name for the OU' {
        Mock Get-ADComputer {
            [pscustomobject]@{ Name = 'PC01'; OperatingSystem = 'Windows 10 Pro'; DistinguishedName = 'CN=PC01,OU=Nested,OU=Workstations,DC=corp,DC=contoso' }
        }
        $csv = Join-Path -Path $TestDrive -ChildPath 'ou.csv'

        Get-AllWorkstationsOUs -OutputPath $csv

        (Import-Csv -Path $csv)[0].OU | Should -Be 'OU=Nested,OU=Workstations,DC=corp,DC=contoso'
    }

    It 'writes to an -OutputPath whose folder name has wildcard brackets' {
        Mock Get-ADComputer {
            [pscustomobject]@{ Name = 'PC01'; OperatingSystem = 'Windows 10 Pro'; DistinguishedName = 'CN=PC01,OU=Workstations,DC=corp,DC=contoso' }
        }
        $folder = Join-Path -Path $TestDrive -ChildPath 'Site[1]'
        $null = New-Item -ItemType Directory -Path $folder -Force -Confirm:$false
        $csv = Join-Path -Path $folder -ChildPath 'workstations.csv'

        Get-AllWorkstationsOUs -OutputPath $csv

        Test-Path -LiteralPath $csv -PathType Leaf | Should -BeTrue
    }

    It 'writes no rows when no workstation is inactive' {
        Mock Get-ADComputer { }
        $csv = Join-Path -Path $TestDrive -ChildPath 'empty.csv'

        Get-AllWorkstationsOUs -OutputPath $csv

        @(Import-Csv -Path $csv) | Should -BeNullOrEmpty
    }
}

Describe 'Get-AllWorkstationsOUs output folder' {
    BeforeEach {
        Mock Get-ADComputer {
            [pscustomobject]@{ Name = 'PC01'; OperatingSystem = 'Windows 10 Pro'; DistinguishedName = 'CN=PC01,OU=Workstations,DC=corp,DC=contoso' }
        }
        Mock Export-Csv { }
        Mock Test-SystemIdentity -ModuleName SupportPath { $false }
        $script:Temp = Join-Path -Path $TestDrive -ChildPath 'user-temp'
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp)
    }

    It 'writes workstationOUs.csv to the machine SUPPORT_PATH when -OutputPath is omitted' {
        $machine = Join-Path -Path $TestDrive -ChildPath 'machine-support'
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp -SupportPath $machine)
        $expected = Join-Path -Path $machine -ChildPath 'workstationOUs.csv'

        Get-AllWorkstationsOUs

        Should -Invoke Export-Csv -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $expected }
    }

    It 'falls back to the user TEMP when no variable is set' {
        $expected = Join-Path -Path $script:Temp -ChildPath 'workstationOUs.csv'

        Get-AllWorkstationsOUs

        Should -Invoke Export-Csv -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $expected }
    }

    It 'falls back to the machine TEMP under SYSTEM' {
        $machineTemp = Join-Path -Path $TestDrive -ChildPath 'machine-temp'
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp -MachineTemp $machineTemp)
        Mock Test-SystemIdentity -ModuleName SupportPath { $true }
        $expected = Join-Path -Path $machineTemp -ChildPath 'workstationOUs.csv'

        Get-AllWorkstationsOUs

        Should -Invoke Export-Csv -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $expected }
    }

    It 'creates a machine SUPPORT_PATH folder that does not exist yet' {
        $machine = Join-Path -Path $TestDrive -ChildPath 'new-support'
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp -SupportPath $machine)

        Get-AllWorkstationsOUs

        Test-Path -LiteralPath $machine -PathType Container | Should -BeTrue
    }

    It 'uses -OutputPath as given, ahead of the machine variable' {
        $machine = Join-Path -Path $TestDrive -ChildPath 'machine-support'
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp -SupportPath $machine)
        $given = Join-Path -Path $TestDrive -ChildPath 'given.csv'

        Get-AllWorkstationsOUs -OutputPath $given

        Should -Invoke Export-Csv -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $given }
    }
}
