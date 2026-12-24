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

Describe 'Enable-NtpClient.ps1 in a local run' {
    BeforeAll {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $script:LocalCopy = Join-Path -Path $TestDrive -ChildPath 'Enable-NtpClient.ps1'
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

Describe 'A refusal stops the whole script under SilentlyContinue (#346)' {
    BeforeAll {
        # A throw outside a try does not stop a script under -ErrorAction SilentlyContinue, so a
        # Pester test (which runs inside a try) cannot prove the guard. Run the whole script at the
        # top level of a non-interactive child process; stand-ins make the refusal happen on any
        # platform and print a marker when the code after the refusal runs.
        $script:Shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    }

    It 'stops at the refusal and reports it (SilentlyContinue by <_>)' -ForEach @('Parameter', 'Preference') {
        $mode = $_
        $arguments = '-Confirm:$false'
        $setup = @'
function global:Set-ItemProperty { [CmdletBinding(SupportsShouldProcess)] param($Path, $Name, $Value, $Type) if ($Name -eq 'NtpServer') { throw 'Stand-in: access denied.' }; [Console]::Out.WriteLine('CARRIED-ON') }
function global:Set-Service { [Console]::Out.WriteLine('CARRIED-ON') }
'@
        $refusal = 'Stand-in: access denied'
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $root
        $scriptPath = $script:ScriptPath -replace "'", "''"
        $call = if ($mode -eq 'Parameter') {
            "& '$scriptPath' $arguments -ErrorAction SilentlyContinue"
        } else {
            "`$ErrorActionPreference = 'SilentlyContinue'`n& '$scriptPath' $arguments"
        }
        # No try around the call: inside one, a throw would always stop and the test would prove nothing.
        $child = Join-Path -Path $root -ChildPath 'child.ps1'
        Set-Content -LiteralPath $child -Value @"
$setup
`$Error.Clear()
$call
[Console]::Out.WriteLine("ERROR:`$(`$Error[0])")
"@
        $ErrorActionPreference = 'Continue'
        $output = @(& $script:Shell -NoProfile -NonInteractive -File $child 2>&1) -join "`n"

        $output | Should -Not -Match 'CARRIED-ON'
        # The refusal is the last error: nothing ran after it to add another.
        $output | Should -Match "(?m)^ERROR:.*($refusal)"
    }
}
