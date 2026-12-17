Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-Service, Set-Service, Start-Service -Parameter Name, StartupType -Switch Confirm
    Register-CommandStub -Name Get-CimInstance -Parameter ClassName, Filter
    # A function of the same name wins command lookup, so no registry is touched on any OS.
    # It is removed in AfterAll.
    function global:Set-ItemProperty {
        [CmdletBinding()]
        param ($Path, $Name, $Value, [switch]$Confirm)
        throw 'Set-ItemProperty is a test shadow; Mock it before calling it.'
    }
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
    $script:ConsentKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location\'
}

AfterAll {
    Remove-Item -LiteralPath 'Function:\Set-ItemProperty' -ErrorAction Stop
    Remove-CommandStub -Name Get-Service, Set-Service, Start-Service, Get-CimInstance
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

        It 'handles location before it makes the service Automatic, and starts it last' {
            $order = [System.Collections.Generic.List[string]]::new()
            Mock Set-Service { $order.Add('Set-Service') }
            Mock Get-ItemProperty { $order.Add('Get-ItemProperty'); [pscustomobject]@{ Value = 'Allow' } }
            Mock Start-Service { $order.Add('Start-Service') }
            $null = Enable-TimeZoneUpdate
            $order | Should -Be @('Get-ItemProperty', 'Set-Service', 'Start-Service')
        }

        It 'accepts a start that Windows records with exit code 0, because the service stops by itself' {
            Mock Start-Service { Write-Error -Message 'Failed to start service' -ErrorId 'StartServiceFailed,Microsoft.PowerShell.Commands.StartServiceCommand' -ErrorAction $PesterBoundParameters['ErrorAction'] }
            Mock Get-CimInstance { [pscustomobject]@{ ExitCode = 0 } } -ParameterFilter { $Filter -eq "Name='tzautoupdate'" }
            Enable-TimeZoneUpdate | Should -BeExactly 'Location is enabled'
        }

        It 'reports a start that Windows refused, whatever the exit code of the last run' {
            Mock Start-Service { Write-Error -Message 'cannot be started' -ErrorId 'CouldNotStartService,Microsoft.PowerShell.Commands.StartServiceCommand' -ErrorAction $PesterBoundParameters['ErrorAction'] }
            Mock Get-CimInstance { [pscustomobject]@{ ExitCode = 0 } }
            { Enable-TimeZoneUpdate } | Should -Throw '*cannot be started*'
        }

        It 'reports a start that failed with another exit code' {
            Mock Start-Service { Write-Error -Message 'Failed to start service' -ErrorId 'StartServiceFailed,Microsoft.PowerShell.Commands.StartServiceCommand' -ErrorAction $PesterBoundParameters['ErrorAction'] }
            Mock Get-CimInstance { [pscustomobject]@{ ExitCode = 1053 } }
            { Enable-TimeZoneUpdate } | Should -Throw '*Failed to start service*'
        }

        It 'leaves the service alone when location cannot be <Case>, so a later run tries again' -ForEach @(
            @{ Case = 'read'; Command = 'Get-ItemProperty' }
            @{ Case = 'changed'; Command = 'Set-ItemProperty' }
        ) {
            Mock Get-ItemProperty { [pscustomobject]@{ Value = 'Deny' } }
            # Not a throw: a real failure here only writes an error unless the script asks for a stop.
            Mock $Command { Write-Error -Message 'access denied' -ErrorAction $PesterBoundParameters['ErrorAction'] }
            { Enable-TimeZoneUpdate } | Should -Throw '*access denied*'
            Should -Invoke Set-Service -Times 0 -Exactly
            Should -Invoke Start-Service -Times 0 -Exactly
        }
    }
}

Describe 'EnableTimeZoneUpdate.ps1 in a local run' {
    BeforeAll {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $script:LocalCopy = Join-Path -Path $TestDrive -ChildPath 'EnableTimeZoneUpdate.ps1'
    }

    BeforeEach {
        Mock Get-Service { [pscustomobject]@{ StartType = 'Disabled' } }
        Mock Get-ItemProperty { [pscustomobject]@{ Value = 'Deny' } }
        foreach ($command in 'Set-ItemProperty', 'Set-Service', 'Start-Service') { Mock $command { } }
    }

    It 'makes the change with no target, without the RemoteTarget module' {
        $null = & $script:LocalCopy
        foreach ($command in 'Set-ItemProperty', 'Set-Service', 'Start-Service') { Should -Invoke $command -Times 1 -Exactly }
    }

    It 'changes nothing under -WhatIf' {
        $null = & $script:LocalCopy -WhatIf
        foreach ($command in 'Set-ItemProperty', 'Set-Service', 'Start-Service') { Should -Invoke $command -Times 0 -Exactly }
    }

    It 'lets no command ask again under -Confirm, which is answered once' {
        $null = & $script:LocalCopy
        Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
        Should -Invoke Set-Service -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
        Should -Invoke Start-Service -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
    }
}
