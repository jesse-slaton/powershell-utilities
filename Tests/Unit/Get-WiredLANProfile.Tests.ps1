Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-Service -Parameter Name
    Register-CommandStub -Name Set-Service -Parameter Name, StartupType, Status
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
    # A function shadows netsh.exe during command lookup, so netsh never runs.
    function global:netsh {
        $global:WiredLanTestNetshArgs = @($args)
        $global:WiredLanTestNetshOutput
    }
    $global:WiredLanTestNetshArgs = @()
    $global:WiredLanTestNetshOutput = @()
    $script:NetshProfiles = @(
        ''
        'Profile on interface Ethernet:'
        'Applied: Yes'
        'Profile version            : 1'
        '    Type                    : 802.1X'
        'AutoConfig Version         : 1.0'
        '802.1x                     : Enabled'
        'Enforced 802.1x            : No'
        'EAP type                   : Microsoft: Protected EAP (EAP-MSCHAP v2)'
        '802.1X auth credential     : User'
        'Cache user information     : Yes'
        ''
        'Profile on interface Ethernet 2:'
        'Applied: No'
        'Profile version            : 1'
        '    Type                    : 802.1X'
        'AutoConfig Version         : 1.0'
        '802.1x                     : Enabled'
        'Enforced 802.1x            : Yes'
        'EAP type                   : None'
        '802.1X auth credential     : Computer'
        'Cache user information     : No'
        ''
    )
}
AfterAll {
    Remove-CommandStub -Name Get-Service, Set-Service
    Remove-Item -LiteralPath 'Function:\netsh'
    Remove-Variable -Name WiredLanTestNetshArgs, WiredLanTestNetshOutput -Scope Global
}
Describe 'ConvertFrom-NetshProfiles' {
    It 'parses real multi-line netsh output with blank lines into one object per profile' {
        Set-StrictMode -Version 3.0
        $profiles = @(ConvertFrom-NetshProfiles -Profiles $script:NetshProfiles)
        $profiles.Count | Should -Be 2
        $profiles[0].ProfileOnInterface | Should -BeExactly 'Ethernet:'
        $profiles[0].Type | Should -BeExactly '802.1X'
        $profiles[0].Enabled802_1x | Should -BeExactly 'Enabled'
        $profiles[0].Enforced802_1x | Should -BeExactly 'No'
        $profiles[0].EAPType | Should -BeExactly 'Microsoft: Protected EAP (EAP-MSCHAP v2)'
        $profiles[0].AuthCredential802_1x | Should -BeExactly 'User'
        $profiles[1].Enforced802_1x | Should -BeExactly 'Yes'
    }
    It 'accepts an empty collection and blank lines' {
        @(ConvertFrom-NetshProfiles -Profiles @()) | Should -BeNullOrEmpty
        @(ConvertFrom-NetshProfiles -Profiles @('', '   ', '')) | Should -BeNullOrEmpty
    }
}
Describe 'Get-WiredLANProfile' {
    BeforeEach {
        $script:ServiceStatus = 'Running'
        $script:Calls = [System.Collections.Generic.List[string]]::new()
        Mock Get-Service { $script:Calls.Add('get'); [pscustomobject]@{ Status = $script:ServiceStatus } }
        Mock Set-Service { $script:Calls.Add('set') }
        $global:WiredLanTestNetshOutput = $script:NetshProfiles
        $global:WiredLanTestNetshArgs = @()
    }
    It 'reads dot3svc and outputs the first profile as seven pipe-separated fields' {
        $line = @(Get-WiredLANProfile)
        $line.Count | Should -Be 1
        $line[0] | Should -BeExactly 'Ethernet:|802.1X|Enabled|No|Microsoft: Protected EAP (EAP-MSCHAP v2)|User|Running'
        Should -Invoke Get-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'dot3svc' }
        Should -Invoke Set-Service -Times 0 -Exactly
        $global:WiredLanTestNetshArgs | Should -Be @('lan', 'show', 'profiles')
    }
    It 'starts dot3svc when stopped, without error, and reports the status read before the start' {
        $script:ServiceStatus = 'Stopped'
        $line = @(Get-WiredLANProfile -ErrorAction Stop)
        $line | Should -Be @('Ethernet:|802.1X|Enabled|No|Microsoft: Protected EAP (EAP-MSCHAP v2)|User|Stopped')
        Should -Invoke Set-Service -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'dot3svc' -and "$StartupType" -eq 'Automatic' -and "$Status" -eq 'Running'
        }
        ($script:Calls -join ',') | Should -Be 'get,set'
    }
    It 'changes nothing under -WhatIf when dot3svc is stopped' {
        $script:ServiceStatus = 'Stopped'
        $warnings = @()
        $output = @(Get-WiredLANProfile -WhatIf -WarningVariable warnings 3>$null)
        $output | Should -BeNullOrEmpty
        @($warnings).Count | Should -Be 0
        Should -Invoke Set-Service -Times 0 -Exactly
        $global:WiredLanTestNetshArgs | Should -BeNullOrEmpty
    }
    It 'throws when starting dot3svc fails' {
        $script:ServiceStatus = 'Stopped'
        Mock Set-Service { throw 'access denied' }
        { Get-WiredLANProfile } | Should -Throw '*Check that dot3svc is running.*'
        $global:WiredLanTestNetshArgs | Should -BeNullOrEmpty
    }
    It 'writes one warning and outputs nothing when there is no wired profile' {
        Set-StrictMode -Version 3.0
        $global:WiredLanTestNetshOutput = @('', 'There are no wired profiles on this system.', '')
        $warnings = @()
        $output = @(Get-WiredLANProfile -WarningVariable warnings 3>$null)
        $output | Should -BeNullOrEmpty
        @($warnings).Count | Should -Be 1
        $warnings[0].Message | Should -BeExactly 'No wired LAN profile was found.'
    }
}
Describe 'Get-WiredLANProfile.ps1' {
    It 'runs with <Arguments> and dot3svc stopped, answer <Answer>: <Expected>' -ForEach @(
        @{ Arguments = '-WhatIf'; Answer = 'Y'; Expected = 'get' }
        @{ Arguments = '-Confirm'; Answer = 'N'; Expected = 'get' }
        @{ Arguments = '-Confirm'; Answer = 'Y'; Expected = 'get,set,netsh' }
    ) {
        # A child process runs the real script and reads the answer from standard input.
        # The Set-Service stand-in supports ShouldProcess, so a second prompt would drop its call.
        $child = Join-Path -Path $TestDrive -ChildPath 'run-script.ps1'
        Set-Content -LiteralPath $child -Value @"
param(`$Script)
function Get-Service { Write-Host 'CALL:get'; [pscustomobject]@{ Status = 'Stopped' } }
function Set-Service { [CmdletBinding(SupportsShouldProcess)] param(`$Name, `$StartupType, `$Status) if (`$PSCmdlet.ShouldProcess(`$Name)) { Write-Host 'CALL:set' } }
function netsh { Write-Host 'CALL:netsh' }
& `$Script $Arguments
"@
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $output = @($Answer, 'N', 'N', 'N' | & $shell -NoProfile -File $child $script:ScriptPath) -join "`n"
        ([regex]::Matches($output, 'CALL:(\w+)') | ForEach-Object { $_.Groups[1].Value }) -join ',' | Should -Be $Expected
    }
}

Describe 'Get-WiredLANProfile -Confirm without a console' {
    It 'exits nonzero and changes nothing when the confirmation cannot be asked' {
        # A non-interactive child cannot prompt, so ShouldProcess throws. The stand-ins record any change.
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        $marker = Join-Path -Path $TestDrive -ChildPath 'changes.txt'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Marker)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Get-Service { [pscustomobject]@{ Status = 'Stopped' } }
function Set-Service { Add-Content -LiteralPath $Marker -Value 'Set-Service' -Confirm:$false }
function netsh { Add-Content -LiteralPath $Marker -Value 'netsh' -Confirm:$false }
Get-WiredLANProfile -Confirm
'@
        $shell = (Get-Process -Id $PID).Path
        $output = (& $shell -NoProfile -NonInteractive -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $marker *>&1) -join "`n"
        $LASTEXITCODE | Should -Not -Be 0
        $output | Should -Match 'NonInteractive'
        Test-Path -LiteralPath $marker | Should -BeFalse
    }
}

Describe 'Get-WiredLANProfile.ps1 on targets' {
    BeforeAll {
        Import-Module (Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
    }

    AfterAll {
        Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
    }

    BeforeEach {
        # Unqualified on purpose: in a mock called from the script under test, $script: is
        # that script's scope, not this file's.
        $targetSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        $opened = [System.Collections.Generic.List[string]]::new()
        $sent = [System.Collections.Generic.List[hashtable]]::new()
        Mock New-PSSession -ModuleName RemoteTarget {
            $opened.Add(@(foreach ($name in 'ComputerName', 'HostName', 'KeyFilePath', 'UseSSL', 'ConfigurationName') {
                        if ($PesterBoundParameters.ContainsKey($name)) { "$name=$($PesterBoundParameters[$name])" }
                    }) -join ';')
            $targetSession
        }
        Mock Get-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Remove-PSSession -ModuleName RemoteTarget {}
        Mock Test-SshRemotingSupport -ModuleName RemoteTarget { $true }
        Mock Invoke-Command -ModuleName RemoteTarget {
            $sent.Add(@{ Script = $ScriptBlock.ToString(); Arguments = @($ArgumentList); Session = $Session })
            'remote result'
        }
        Mock Get-Service { [pscustomobject]@{ Status = 'Running' } }
        Mock Set-Service { }
        $global:WiredLanTestNetshOutput = $script:NetshProfiles
    }

    It 'runs on this computer with no target, without a session or the RemoteTarget module' {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $result = @(& (Join-Path -Path $TestDrive -ChildPath 'Get-WiredLANProfile.ps1'))
        $result | Should -BeExactly @('Ethernet:|802.1X|Enabled|No|Microsoft: Protected EAP (EAP-MSCHAP v2)|User|Running')
        $opened.Count | Should -Be 0
        $sent.Count | Should -Be 0
    }

    It 'opens a session for <Case>' -ForEach @(
        @{ Case = '-ComputerName'; Target = @{ ComputerName = 'PC01', 'PC02'; UseSSL = $true }; Expected = 'ComputerName=PC01 PC02;UseSSL=True;ConfigurationName=PowerShell.7' }
        @{ Case = '-ConfigurationName'; Target = @{ ComputerName = 'PC01'; ConfigurationName = 'JEA' }; Expected = 'ComputerName=PC01;ConfigurationName=JEA' }
        @{ Case = '-SSHTransport given as false'; Target = @{ ComputerName = 'PC01'; SSHTransport = $false }; Expected = 'ComputerName=PC01;ConfigurationName=PowerShell.7' }
        @{ Case = '-SSHTransport'; Target = @{ ComputerName = 'srv01'; SSHTransport = $true }; Expected = 'HostName=srv01' }
        @{ Case = '-HostName'; Target = @{ HostName = 'admin@srv01'; KeyFilePath = '/keys/id' }; Expected = 'HostName=admin@srv01;KeyFilePath=/keys/id' }
    ) {
        & $script:ScriptPath @Target | Should -Be 'remote result'
        $opened | Should -Be @($Expected)
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'runs in caller sessions and leaves them open' {
        $callerSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        & $script:ScriptPath -Session $callerSession | Should -Be 'remote result'
        [object]::ReferenceEquals($sent[0].Session[0], $callerSession) | Should -BeTrue
        $opened.Count | Should -Be 0
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'passes its error preference on, so an unreachable target stops the run only when asked' {
        Mock New-PSSession -ModuleName RemoteTarget { Write-Error -Message 'cannot connect to PC02' -ErrorAction $PesterBoundParameters['ErrorAction']; $targetSession }
        & $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction SilentlyContinue | Should -Be 'remote result' # the error is asserted below
        { & $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction Stop } | Should -Throw '*cannot connect to PC02*'
    }

    It 'sends WhatIf=<WhatIf> and Confirm=<Confirm> for <Case>' -ForEach @(
        @{ Case = 'no switch'; Switches = @{}; WhatIf = $false; Confirm = $false }
        @{ Case = '-WhatIf'; Switches = @{ WhatIf = $true }; WhatIf = $true; Confirm = $false }
        @{ Case = '-Confirm'; Switches = @{ Confirm = $true }; WhatIf = $false; Confirm = $true }
        @{ Case = '-Confirm:$false'; Switches = @{ Confirm = $false }; WhatIf = $false; Confirm = $false }
    ) {
        & $script:ScriptPath -ComputerName 'PC01' @Switches | Should -Be 'remote result'
        $sent[0].Arguments[0].WhatIf | Should -Be $WhatIf
        $sent[0].Arguments[0].Confirm | Should -Be $Confirm
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'follows a $ConfirmPreference of Medium and a $WhatIfPreference, as a local run does' {
        & { Set-Variable -Name ConfirmPreference -Value 'Medium'; $null = & $script:ScriptPath -ComputerName 'PC01' }
        $sent[0].Arguments[0].Confirm | Should -BeTrue
        & { Set-Variable -Name WhatIfPreference -Value $true; $null = & $script:ScriptPath -ComputerName 'PC01' }
        $sent[1].Arguments[0].WhatIf | Should -BeTrue
    }

    It 'gives <Expected> in a clean runspace with dot3svc stopped and <Case>' -ForEach @(
        @{ Case = 'no switch'; Switches = @{}; Expected = 'set,Ethernet:|802.1X|Enabled|No|Microsoft: Protected EAP (EAP-MSCHAP v2)|User|Stopped' }
        @{ Case = '-WhatIf'; Switches = @{ WhatIf = $true }; Expected = '' }
    ) {
        $null = & $script:ScriptPath -ComputerName 'PC01' @Switches
        $stub = @"
function Get-Service { [pscustomobject]@{ Status = 'Stopped' } }
function Set-Service { [CmdletBinding(SupportsShouldProcess)] param(`$Name, `$StartupType, `$Status) `$null = `$PSCmdlet.ShouldProcess(`$Name); 'set' }
function netsh { '$($script:NetshProfiles -join "','")' }
"@
        @(Invoke-InCleanRunspace -Stub $stub -Script $sent[0].Script -ArgumentList $sent[0].Arguments) -join ',' | Should -BeExactly $Expected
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
function global:Get-Service { [pscustomobject]@{ Status = 'Stopped' } }
function global:Set-Service { throw 'Stand-in: the service cannot be started.' }
function global:netsh { [Console]::Out.WriteLine('CARRIED-ON') }
'@
        $refusal = 'Check that dot3svc is running\.'
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $root
        # A copy with a marker line after the script's last statement: reaching it means the guard
        # did not stop the script (without the guard the function's throw leaves the caller running).
        $copy = Join-Path -Path $root -ChildPath 'Get-WiredLANProfile.ps1'
        [System.IO.File]::WriteAllText($copy, ([System.IO.File]::ReadAllText($script:ScriptPath) + "`n[Console]::Out.WriteLine('CARRIED-ON')`n"))
        $scriptPath = $copy -replace "'", "''"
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
