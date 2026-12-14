Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Stop-Service, Start-Service -Parameter Name -Switch Confirm
    Register-CommandStub -Name Set-Service -Parameter Name, StartupType -Switch Confirm
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-CommandStub -Name Stop-Service, Start-Service, Set-Service
}

Describe 'Remove-WSUSSettings' {
    BeforeEach {
        $script:Calls = [System.Collections.Generic.List[string]]::new()
        Mock Stop-Service { $script:Calls.Add('stop-service') }
        Mock Remove-ItemProperty { $script:Calls.Add("remove-itemproperty:$Name") }
        Mock Remove-Item { $script:Calls.Add('remove-item') }
        Mock Set-Service { $script:Calls.Add('set-service') }
        Mock Start-Service { $script:Calls.Add('start-service') }
    }

    It 'does the steps in order' {
        Remove-WSUSSettings
        $script:Calls -join ',' | Should -Be 'stop-service,remove-itemproperty:WUServer,remove-itemproperty:WUStatusServer,remove-item,set-service,start-service'
    }

    It 'removes the WUServer and WUStatusServer values from the WindowsUpdate key' {
        Remove-WSUSSettings
        Should -Invoke Remove-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -and $Name -eq 'WUServer' }
        Should -Invoke Remove-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -and $Name -eq 'WUStatusServer' }
    }

    It 'removes the whole WindowsUpdate key recursively' {
        Remove-WSUSSettings
        Should -Invoke Remove-Item -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -and $Recurse }
    }

    It 'sets wuauserv back to Automatic startup' {
        Remove-WSUSSettings
        Should -Invoke Set-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'wuauserv' -and $StartupType -eq 'Automatic' }
    }

    It 'stops then starts the wuauserv service by name' {
        Remove-WSUSSettings
        Should -Invoke Stop-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'wuauserv' }
        Should -Invoke Start-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'wuauserv' }
    }

    It 'does not let any command prompt again after the one confirmation' {
        $script:Seen = [System.Collections.Generic.List[string]]::new()
        foreach ($command in 'Stop-Service', 'Remove-ItemProperty', 'Remove-Item', 'Set-Service', 'Start-Service') {
            Mock $command { $script:Seen.Add("$($PesterBoundParameters['Confirm'])") }
        }

        Remove-WSUSSettings

        $script:Seen.Count | Should -Be 6
        $script:Seen | Select-Object -Unique | Should -Be 'False'
    }

    It 'changes nothing under -WhatIf' {
        Remove-WSUSSettings -WhatIf
        Should -Invoke Stop-Service -Times 0 -Exactly
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
        Should -Invoke Remove-Item -Times 0 -Exactly
        Should -Invoke Set-Service -Times 0 -Exactly
        Should -Invoke Start-Service -Times 0 -Exactly
    }

    It 'changes no registry or service state when the service will not stop' {
        Mock Stop-Service { throw 'cannot stop wuauserv' }
        { Remove-WSUSSettings } | Should -Throw
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
        Should -Invoke Remove-Item -Times 0 -Exactly
        Should -Invoke Set-Service -Times 0 -Exactly
        Should -Invoke Start-Service -Times 0 -Exactly
    }

    It 'reports an error when the service will not start' {
        Mock Start-Service { throw 'cannot start wuauserv' }
        { Remove-WSUSSettings } | Should -Throw
    }
}

Describe 'RemoveWSUSSettings.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'ends by running Remove-WSUSSettings with no arguments' {
        "$($script:Top[-1])" | Should -BeExactly 'Remove-WSUSSettings'
    }
}
