Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-Service, Set-Service, Start-Service -Parameter Name, StartupType
    # A function of the same name wins command lookup, so no registry is touched on any OS.
    # It is removed in AfterAll.
    function global:Set-ItemProperty {
        [CmdletBinding()]
        param ($Path, $Name, $Value)
        throw 'Set-ItemProperty is a test shadow; Mock it before calling it.'
    }
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
    $script:ConsentKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location\'
}

AfterAll {
    Remove-Item -LiteralPath 'Function:\Set-ItemProperty' -ErrorAction Stop
    Remove-CommandStub -Name Get-Service, Set-Service, Start-Service
}

Describe 'Enable-TimeZoneUpdate' {
    BeforeEach {
        Mock Set-Service { }
        Mock Start-Service { }
        Mock Set-ItemProperty { }
        Mock Get-ItemProperty { [pscustomobject]@{ Value = 'Allow' } }
    }

    Context 'when tzautoupdate already starts automatically' {
        BeforeEach {
            Mock Get-Service { [pscustomobject]@{ Name = 'tzautoupdate'; StartType = 'Automatic' } }
        }

        It 'outputs nothing' {
            @(Enable-TimeZoneUpdate) | Should -BeNullOrEmpty
        }

        It 'changes nothing: no service change, no start, no registry read or write' {
            $null = Enable-TimeZoneUpdate
            Should -Invoke Get-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'tzautoupdate' }
            Should -Invoke Set-Service -Times 0 -Exactly
            Should -Invoke Start-Service -Times 0 -Exactly
            Should -Invoke Get-ItemProperty -Times 0 -Exactly
            Should -Invoke Set-ItemProperty -Times 0 -Exactly
        }
    }

    Context 'when tzautoupdate is not automatic' {
        BeforeEach {
            Mock Get-Service { [pscustomobject]@{ Name = 'tzautoupdate'; StartType = 'Disabled' } }
        }

        It 'sets the service to Automatic and starts it' {
            $null = Enable-TimeZoneUpdate
            Should -Invoke Set-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'tzautoupdate' -and $StartupType -eq 'Automatic' }
            Should -Invoke Start-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'tzautoupdate' }
        }

        It 'reports "Location is enabled" and leaves the setting alone when location is already allowed' {
            Enable-TimeZoneUpdate | Should -BeExactly 'Location is enabled'
            Should -Invoke Get-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq $script:ConsentKey -and $Name -eq 'Value' }
            Should -Invoke Set-ItemProperty -Times 0 -Exactly
        }

        It 'reports "Location is disabled" and sets the consent value to Allow when it was Deny' {
            Mock Get-ItemProperty { [pscustomobject]@{ Value = 'Deny' } }
            Enable-TimeZoneUpdate | Should -BeExactly 'Location is disabled'
            Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
                $Path -eq $script:ConsentKey -and $Name -eq 'Value' -and $Value -eq 'Allow'
            }
        }

        It 'treats a Deny written in another case as Deny (PowerShell -eq is case-insensitive)' {
            Mock Get-ItemProperty { [pscustomobject]@{ Value = 'deny' } }
            Enable-TimeZoneUpdate | Should -BeExactly 'Location is disabled'
        }

        It 'changes the service before it reads the registry, and starts it last' {
            $order = [System.Collections.Generic.List[string]]::new()
            Mock Set-Service { $order.Add('Set-Service') }
            Mock Get-ItemProperty { $order.Add('Get-ItemProperty'); [pscustomobject]@{ Value = 'Allow' } }
            Mock Start-Service { $order.Add('Start-Service') }
            $null = Enable-TimeZoneUpdate
            $order | Should -Be @('Set-Service', 'Get-ItemProperty', 'Start-Service')
        }

        It 'does not start the service when the registry read fails' {
            Mock Get-ItemProperty { throw 'key not found' }
            { Enable-TimeZoneUpdate } | Should -Throw '*key not found*'
            Should -Invoke Start-Service -Times 0 -Exactly
        }
    }
}
