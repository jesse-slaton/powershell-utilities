Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Resolve-DnsName -Parameter Name, Type
    Register-CommandStub -Name Get-CimInstance -Parameter ClassName
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    # nltest /sc_verify output in the shapes Windows prints it.
    $script:Healthy = @(
        'Flags: b0 HAS_IP  HAS_TIMESERV'
        'Trusted DC Name \\dc01.corp.contoso.com'
        'Trusted DC Connection Status Status = 0 0x0 NERR_Success'
        'Trust Verification Status = 0 0x0 NERR_Success'
        'The command completed successfully'
    )
    $script:NoLogonServers = @(
        'Flags: 0'
        'Trusted DC Name'
        'Trusted DC Connection Status Status = 1311 0x51f ERROR_NO_LOGON_SERVERS'
        'Trust Verification Status = 1311 0x51f ERROR_NO_LOGON_SERVERS'
        'The command completed successfully'
    )
}

AfterAll {
    Remove-CommandStub -Name Resolve-DnsName
    Remove-CommandStub -Name Get-CimInstance
}

Describe 'Test-DomainSecureChannel.ps1' {
    It 'no longer calls Test-ComputerSecureChannel, which PowerShell 7 does not have' {
        $tokens = $null
        $parseErrors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$parseErrors)
        @($tokens | Where-Object { $_.Kind -ne 'Comment' -and $_.Text -match 'Test-ComputerSecureChannel' }) | Should -BeNullOrEmpty
    }

    Context '-DomainName' {
        BeforeAll {
            $script:Parameter = (Get-Command -Name $script:ScriptPath).Parameters['DomainName']
            $script:Pattern = ($script:Parameter.Attributes | Where-Object { $_ -is [System.Management.Automation.ValidatePatternAttribute] }).RegexPattern
        }

        It 'is optional, so the script still runs with no arguments' {
            ($script:Parameter.Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -BeFalse
        }

        It 'is resolved through Get-TargetDomainName before the check runs' {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
            $top = $ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] }
            "$top" | Should -Match 'Test-DomainSecureChannel -DomainName \(Get-TargetDomainName -DomainName \$DomainName\)'
        }

        It 'accepts a DNS domain name' {
            'corp.contoso.com' | Should -Match $script:Pattern
            'CONTOSO' | Should -Match $script:Pattern
        }

        It 'rejects a value that would add nltest arguments' {
            'corp.contoso.com /sc_reset:corp.contoso.com' | Should -Not -Match $script:Pattern
            'corp.contoso.com"' | Should -Not -Match $script:Pattern
            '' | Should -Not -Match $script:Pattern
        }
    }
}

Describe 'Get-TargetDomainName' {
    It 'returns the domain the computer is joined to when no domain is given' {
        Mock Get-CimInstance { [pscustomobject]@{ PartOfDomain = $true; Domain = 'corp.contoso.com' } }
        Get-TargetDomainName | Should -BeExactly 'corp.contoso.com'
        Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
    }

    It 'throws when the computer is not joined to a domain' {
        Mock Get-CimInstance { [pscustomobject]@{ PartOfDomain = $false; Domain = 'WORKGROUP' } }
        { Get-TargetDomainName } | Should -Throw '*not joined to a domain*-DomainName*'
    }

    It 'throws instead of passing an odd joined-domain name to nltest' {
        Mock Get-CimInstance { [pscustomobject]@{ PartOfDomain = $true; Domain = 'corp.contoso.com /sc_reset:x' } }
        { Get-TargetDomainName } | Should -Throw '*not a DNS domain name*'
    }

    It 'returns -DomainName unchanged, without looking up the joined domain' {
        Mock Get-CimInstance { [pscustomobject]@{ PartOfDomain = $true; Domain = 'joined.contoso.com' } }
        Get-TargetDomainName -DomainName 'other.contoso.com' | Should -BeExactly 'other.contoso.com'
        Should -Invoke Get-CimInstance -Times 0 -Exactly
    }
}

Describe 'ConvertFrom-NltestScVerify' {
    It 'returns True when both statuses are NERR_Success and nltest exits 0' {
        ConvertFrom-NltestScVerify -ExitCode 0 -Output $script:Healthy | Should -BeExactly $true
    }

    It 'returns False when nltest reports ERROR_NO_LOGON_SERVERS' {
        ConvertFrom-NltestScVerify -ExitCode 0 -Output $script:NoLogonServers | Should -BeExactly $false
    }

    It 'returns False when nltest fails with ERROR_TRUSTED_RELATIONSHIP_FAILURE' {
        $output = 'I_NetLogonControl failed: Status = 1789 0x6fd ERROR_TRUSTED_RELATIONSHIP_FAILURE'
        ConvertFrom-NltestScVerify -ExitCode 1789 -Output $output | Should -BeExactly $false
    }

    It 'reads the status codes, not the labels, so a localized display language still works' {
        $german = @(
            'Kennzeichen: b0 HAS_IP  HAS_TIMESERV'
            'Vertrauenswuerdiger Domaenencontroller \\dc01.corp.contoso.com'
            'Verbindungsstatus = 0 0x0 NERR_Success'
            'Vertrauensueberpruefung = 0 0x0 NERR_Success'
        )
        ConvertFrom-NltestScVerify -ExitCode 0 -Output $german | Should -BeExactly $true
    }

    It 'returns False when nltest exits 0 but the DC connection status is an error such as access denied' {
        $output = @(
            'Flags: 0'
            'Trusted DC Name'
            'Trusted DC Connection Status Status = 5 0x5 ERROR_ACCESS_DENIED'
            'Trust Verification Status = 0 0x0 NERR_Success'
            'The command completed successfully'
        )
        ConvertFrom-NltestScVerify -ExitCode 0 -Output $output | Should -BeExactly $false
    }

    It 'throws, quoting nltest, when it cannot check the channel (access denied)' {
        $output = 'I_NetLogonControl failed: Status = 5 0x5 ERROR_ACCESS_DENIED'
        { ConvertFrom-NltestScVerify -ExitCode 5 -Output $output } | Should -Throw '*could not check the secure channel (exit code 5)*ERROR_ACCESS_DENIED*'
    }

    It 'throws for an unknown domain instead of answering False' {
        $output = 'I_NetLogonControl failed: Status = 1355 0x54b ERROR_NO_SUCH_DOMAIN'
        { ConvertFrom-NltestScVerify -ExitCode 1355 -Output $output } | Should -Throw '*ERROR_NO_SUCH_DOMAIN*'
    }

    It 'throws when nltest exits non-zero even though every status is 0' {
        { ConvertFrom-NltestScVerify -ExitCode 1 -Output $script:Healthy } | Should -Throw '*exit code 1*'
    }

    It 'throws when the output holds no status at all' {
        { ConvertFrom-NltestScVerify -ExitCode 0 -Output @() } | Should -Throw '*printed no status*'
        { ConvertFrom-NltestScVerify -ExitCode 9009 -Output "'nltest.exe' is not recognized" } | Should -Throw '*printed no status (exit code 9009)*'
    }
}

Describe 'Invoke-NltestScVerify' {
    BeforeAll {
        # A function shadows nltest.exe during command lookup, so nltest never runs.
        function global:nltest.exe {
            $global:CdtTestArgs = $args
            $global:LASTEXITCODE = 1789
            'I_NetLogonControl failed: Status = 1789 0x6fd ERROR_TRUSTED_RELATIONSHIP_FAILURE'
        }
    }

    AfterAll {
        Remove-Item -LiteralPath 'Function:\nltest.exe' -ErrorAction SilentlyContinue # absent when an earlier step failed
        Remove-Variable -Name CdtTestArgs -Scope Global -ErrorAction SilentlyContinue # absent when an earlier step failed
    }

    It 'passes the domain as one /sc_verify argument and returns the exit code and output' {
        $result = Invoke-NltestScVerify -DomainName 'corp.contoso.com'
        @($global:CdtTestArgs) | Should -Be @('/sc_verify:corp.contoso.com')
        $result.ExitCode | Should -Be 1789
        $result.Output | Should -Be @('I_NetLogonControl failed: Status = 1789 0x6fd ERROR_TRUSTED_RELATIONSHIP_FAILURE')
    }
}

Describe 'Test-DomainSecureChannel' {
    BeforeEach {
        Mock Invoke-NltestScVerify { [pscustomobject]@{ ExitCode = 0; Output = $script:Healthy } }
    }

    It 'returns the resolution message and runs no nltest when no SRV record resolves' {
        Mock Resolve-DnsName { }
        Test-DomainSecureChannel -DomainName 'corp.contoso.com' | Should -BeExactly 'Unable to resolve domain controller addresses.'
        Should -Invoke Invoke-NltestScVerify -Times 0 -Exactly
    }

    It 'ignores answers that are not SRV records' {
        Mock Resolve-DnsName { [pscustomobject]@{ Type = 'A'; Section = 'Additional'; Name = 'dc01.corp.contoso.com'; IPAddress = '192.0.2.10' } }
        Test-DomainSecureChannel -DomainName 'corp.contoso.com' | Should -BeExactly 'Unable to resolve domain controller addresses.'
        Should -Invoke Invoke-NltestScVerify -Times 0 -Exactly
    }

    It 'looks up the domain controller SRV records of the given domain' {
        Mock Resolve-DnsName { [pscustomobject]@{ Type = 'SRV'; Section = 'Answer'; Name = '_ldap._tcp.dc._msdcs.corp.contoso.com'; NameTarget = 'dc01.corp.contoso.com'; Port = 389 } }
        $null = Test-DomainSecureChannel -DomainName 'corp.contoso.com'
        Should -Invoke Resolve-DnsName -Times 1 -Exactly -ParameterFilter { $Name -eq '_ldap._tcp.dc._msdcs.corp.contoso.com' -and $Type -eq 'SRV' }
    }

    It 'returns True for a healthy channel, checking the given domain' {
        Mock Resolve-DnsName { [pscustomobject]@{ Type = 'SRV'; Section = 'Answer'; Name = '_ldap._tcp.dc._msdcs.corp.contoso.com'; NameTarget = 'dc01.corp.contoso.com'; Port = 389 } }
        Test-DomainSecureChannel -DomainName 'corp.contoso.com' | Should -BeExactly $true
        Should -Invoke Invoke-NltestScVerify -Times 1 -Exactly -ParameterFilter { $DomainName -eq 'corp.contoso.com' }
    }

    It 'returns False for a broken channel' {
        Mock Resolve-DnsName { [pscustomobject]@{ Type = 'SRV'; Section = 'Answer'; Name = '_ldap._tcp.dc._msdcs.corp.contoso.com'; NameTarget = 'dc01.corp.contoso.com'; Port = 389 } }
        Mock Invoke-NltestScVerify { [pscustomobject]@{ ExitCode = 0; Output = $script:NoLogonServers } }
        Test-DomainSecureChannel -DomainName 'corp.contoso.com' | Should -BeExactly $false
    }

    It 'lets an nltest failure stop the caller' {
        Mock Resolve-DnsName { [pscustomobject]@{ Type = 'SRV'; Section = 'Answer'; Name = '_ldap._tcp.dc._msdcs.corp.contoso.com'; NameTarget = 'dc01.corp.contoso.com'; Port = 389 } }
        Mock Invoke-NltestScVerify { [pscustomobject]@{ ExitCode = 5; Output = @('I_NetLogonControl failed: Status = 5 0x5 ERROR_ACCESS_DENIED') } }
        { Test-DomainSecureChannel -DomainName 'corp.contoso.com' } | Should -Throw '*ERROR_ACCESS_DENIED*'
    }
}

Describe 'Test-DomainSecureChannel.ps1 on targets' {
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
        Mock Get-CimInstance { [pscustomobject]@{ PartOfDomain = $true; Domain = 'here.contoso.com' } }
        Mock Resolve-DnsName { }
    }

    It 'runs on this computer with no target, without a session or the RemoteTarget module' {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $result = @(& (Join-Path -Path $TestDrive -ChildPath 'Test-DomainSecureChannel.ps1'))
        $result | Should -BeExactly @('Unable to resolve domain controller addresses.')
        $opened.Count | Should -Be 0
        $sent.Count | Should -Be 0
    }

    It 'opens a session for <Case>' -ForEach @(
        @{ Case = '-ComputerName'; Target = @{ ComputerName = 'PC01', 'PC02'; UseSSL = $true }; Expected = 'ComputerName=PC01 PC02;UseSSL=True' }
        @{ Case = '-ConfigurationName'; Target = @{ ComputerName = 'PC01'; ConfigurationName = 'JEA' }; Expected = 'ComputerName=PC01;ConfigurationName=JEA' }
        @{ Case = '-SSHTransport given as false'; Target = @{ ComputerName = 'PC01'; SSHTransport = $false }; Expected = 'ComputerName=PC01' }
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

    It 'sends -DomainName as an argument, never as script text' {
        $null = & $script:ScriptPath -ComputerName 'PC01' -DomainName 'other.contoso.com'
        $sent[0].Arguments | Should -Be @('other.contoso.com')
        $sent[0].Script | Should -Not -Match 'other\.contoso'
    }

    It 'takes -DomainName by position, in a local run too' {
        $null = & $script:ScriptPath 'other.contoso.com' -ComputerName 'PC01'
        $sent[0].Arguments | Should -Be @('other.contoso.com')
        $local = (Get-Command -Name $script:ScriptPath).ParameterSets | Where-Object { $_.Name -eq 'Local' }
        @($local.Parameters | Where-Object { $_.Position -ge 0 }).Name | Should -Be 'DomainName'
    }

    It 'refuses a -DomainName that is not a domain name before it opens a session' {
        { & $script:ScriptPath -ComputerName 'PC01' -DomainName "x'; exit #" } | Should -Throw '*DomainName*'
        $opened.Count | Should -Be 0
    }

    It 'checks <Expected> in a clean runspace when -DomainName is <Given>' -ForEach @(
        @{ Given = 'not given'; Arguments = @{}; Expected = 'there.contoso.com' }
        @{ Given = 'given'; Arguments = @{ DomainName = 'other.contoso.com' }; Expected = 'other.contoso.com' }
    ) {
        $null = & $script:ScriptPath -ComputerName 'PC01' @Arguments
        # The joined domain differs from this computer's, so a name resolved here would show.
        $stub = @"
function Get-CimInstance { [pscustomobject]@{ PartOfDomain = `$true; Domain = 'there.contoso.com' } }
function Resolve-DnsName { [pscustomobject]@{ Type = 'SRV' } }
function nltest.exe { `$global:LASTEXITCODE = 0; if (`$args[0] -eq '/sc_verify:$Expected') { 'Status = 0 0x0 NERR_Success' } else { "Status = 5 0x5 `$args" } }
"@
        Invoke-InCleanRunspace -Stub $stub -Script $sent[0].Script -ArgumentList $sent[0].Arguments | Should -BeExactly $true
    }
}

Describe 'A refusal stops the whole script under SilentlyContinue (#346)' {
    BeforeAll {
        $script:Shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    }

    It 'stops at the refusal and reports it (SilentlyContinue by <_>)' -ForEach @('Parameter', 'Preference') {
        $mode = $_
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $root
        $copy = Join-Path -Path $root -ChildPath 'Test-DomainSecureChannel.ps1'
        [System.IO.File]::WriteAllText($copy, ([System.IO.File]::ReadAllText($script:ScriptPath) + "`n[Console]::Out.WriteLine('CARRIED-ON')`n"))
        $scriptPath = $copy -replace "'", "''"
        $call = if ($mode -eq 'Parameter') {
            "& '$scriptPath' -DomainName 'corp.contoso.com' -ErrorAction SilentlyContinue"
        } else {
            "`$ErrorActionPreference = 'SilentlyContinue'`n& '$scriptPath' -DomainName 'corp.contoso.com'"
        }
        $child = Join-Path -Path $root -ChildPath 'child.ps1'
        Set-Content -LiteralPath $child -Value @"
function global:Resolve-DnsName { [CmdletBinding()] param([string]`$Name, [string]`$Type) [pscustomobject]@{ Type = 'SRV'; NameTarget = 'dc01.corp.contoso.com'; Port = 389 } }
function global:nltest.exe { `$global:LASTEXITCODE = 5; 'I_NetLogonControl failed: Status = 5 0x5 ERROR_ACCESS_DENIED' }
`$Error.Clear()
$call
[Console]::Out.WriteLine("ERROR:`$(`$Error[0])")
"@
        $ErrorActionPreference = 'Continue'
        $output = @(& $script:Shell -NoProfile -NonInteractive -File $child 2>&1) -join "`n"

        $output | Should -Not -Match 'CARRIED-ON'
        $output | Should -Match '(?m)^ERROR:.*could not check the secure channel.*ERROR_ACCESS_DENIED'
    }
}
