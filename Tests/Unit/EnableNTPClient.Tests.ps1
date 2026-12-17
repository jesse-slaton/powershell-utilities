Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Set-Service, Start-Service, Restart-Service -Parameter Name, StartupType -Switch Confirm
    # Set-ItemProperty only has -Type under a registry path, which does not exist off Windows, and
    # Pester cannot mock a parameter the real command lacks. A function of the same name wins
    # command lookup, so the registry is never touched on any OS. It is removed in AfterAll.
    function global:Set-ItemProperty {
        [CmdletBinding()]
        param ($Path, $Name, $Value, $Type, [switch]$Confirm)
        throw 'Set-ItemProperty is a test shadow; Mock it before calling it.'
    }
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-Item -LiteralPath 'Function:\Set-ItemProperty' -ErrorAction Stop
    Remove-CommandStub -Name Set-Service, Start-Service, Restart-Service
}

Describe 'Enable-NtpClient' {
    BeforeEach {
        Mock Set-ItemProperty { }
        Mock Set-Service { }
    }

    It 'points W32Time at time.windows.com as a String value' {
        Enable-NtpClient
        Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\Parameters' -and
            $Name -eq 'NtpServer' -and $Value -eq 'time.windows.com,0x9' -and $Type -eq 'String'
        }
    }

    It 'sets a 15-minute (900 second) poll interval as a DWORD under the NtpClient provider' {
        Enable-NtpClient
        Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpClient' -and
            $Name -eq 'SpecialPollInterval' -and $Value -eq 900 -and $Value -is [int] -and $Type -eq 'DWORD'
        }
    }

    It 'sets the w32time service to start automatically' {
        Enable-NtpClient
        Should -Invoke Set-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'w32time' -and $StartupType -eq 'Automatic' }
    }

    It 'writes only those two registry values and produces no output' {
        @(Enable-NtpClient) | Should -BeNullOrEmpty
        Should -Invoke Set-ItemProperty -Times 2 -Exactly
    }

    It 'does not start, restart or resync the service' {
        Mock Start-Service { }
        Mock Restart-Service { }
        Enable-NtpClient
        Should -Invoke Start-Service -Times 0 -Exactly
        Should -Invoke Restart-Service -Times 0 -Exactly
    }

    It 'stops at the first failing write instead of going on' {
        Mock Set-ItemProperty { throw 'denied' }
        { Enable-NtpClient } | Should -Throw '*denied*'
        Should -Invoke Set-Service -Times 0 -Exactly
    }
}

Describe 'EnableNTPClient.ps1 in a local run' {
    BeforeAll {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $script:LocalCopy = Join-Path -Path $TestDrive -ChildPath 'EnableNTPClient.ps1'
    }

    BeforeEach {
        Mock Set-ItemProperty { }
        Mock Set-Service { }
    }

    It 'makes the change with no target, without the RemoteTarget module' {
        $null = & $script:LocalCopy
        Should -Invoke Set-ItemProperty -Times 2 -Exactly
        Should -Invoke Set-Service -Times 1 -Exactly
    }

    It 'changes nothing under -WhatIf' {
        $null = & $script:LocalCopy -WhatIf
        Should -Invoke Set-ItemProperty -Times 0 -Exactly
        Should -Invoke Set-Service -Times 0 -Exactly
    }

    It 'lets no command ask again under -Confirm, which is answered once' {
        $null = & $script:LocalCopy
        Should -Invoke Set-ItemProperty -Times 2 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
        Should -Invoke Set-Service -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
    }
}
