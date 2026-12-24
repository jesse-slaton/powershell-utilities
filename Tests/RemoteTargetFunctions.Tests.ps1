Set-StrictMode -Version 3.0
# What every function that runs on a remote target has to do, checked for each function in the
# table with the session cmdlets mocked. These files only define functions, so the target
# parameters are on the function, which sends itself to the target as text. A function's own
# test file covers what it does there.

BeforeDiscovery {
    # Call is the last statement of the text sent to the target. Changes marks a function that
    # supports -WhatIf and -Confirm, so it sends them. Ran is what the sent text prints when it
    # runs against the stand-ins of the last test (under -WhatIf when it changes something).
    # LocalCommands names the commands the local path calls, with the parameters their stubs
    # need, so a local run is mocked out. Own names the parameter that takes pipeline input,
    # Piped holds values to pipe, and Read returns them from what was sent; the three are optional.
    # A function whose pipeline input is the target itself (Get-GPProcessingTime) has no Own: its
    # own test file covers piped targets. Setup, also optional, runs before each test.
    $functions = @(
        @{ Script = 'Scripts/General/Test-VPNConnection.ps1'; Function = 'Test-VPNConnection'; OwnArgs = @{ LikeAdapterDNSDomain = '*.contoso.com' }; Call = 'Test-VPNConnection @Arguments'; Changes = $false; Ran = '(?m)^True$'; LocalCommands = @{ 'Get-CimInstance' = @('ClassName') } }
        @{ Script = 'Scripts/System/Reset-AclInheritance.ps1'; Function = 'Reset-AclInheritance'; OwnArgs = @{ Path = 'C:\Data' }; Call = 'Reset-AclInheritance @Arguments'; Changes = $true; Ran = 'What if: .*Persisting new security descriptor'; LocalCommands = @{ 'Test-Path' = @('LiteralPath') }
            Own = 'Path'; Piped = @('C:\Data', 'HKLM:\Software\Contoso'); Read = { $args[0].Arguments.Path }
        }
        @{ Script = 'Scripts/System/Update-PSModule.ps1'; Function = 'Update-PSModule'; OwnArgs = @{ AllowPrerelease = $true }; Call = '$Name | Update-PSModule @Arguments'; Changes = $true; Ran = 'What if: .*Update to version 2\.0\.0'; LocalCommands = @{ 'Test-IsAdministrator' = @() }
            Own = 'Name'; Piped = @('Pester', 'PSScriptAnalyzer'); Read = { $args[0].All[1] }
        }
        @{ Script = 'Scripts/ActiveDirectory/Get-GPProcessingTime.ps1'; Function = 'Get-GPProcessingTime'; OwnArgs = @{ ShowDetails = $true }; Call = 'Get-GPProcessingTime @Arguments'; Changes = $false; Ran = 'Cmp_ID\s+:'; LocalCommands = @{ 'Get-WinEvent' = @('FilterHashTable', 'FilterXml') }
            # A host in globalization-invariant mode cannot create the en-US culture the local path switches to.
            Setup = { if (-not (Test-CultureData -Name 'en-US')) { Mock New-Object { [System.Globalization.CultureInfo]::InvariantCulture } -ParameterFilter { $TypeName -eq 'System.Globalization.CultureInfo' } } }
        }
    )
    foreach ($row in $functions) {
        if (-not $row.ContainsKey('Own')) { $row.Own = $null; $row.Piped = @(); $row.Read = $null }
        if (-not $row.ContainsKey('Setup')) { $row.Setup = $null }
    }
}

BeforeAll {
    Import-Module "$PSScriptRoot/TestHelpers.psm1" -Force
    Import-Module (Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
}

AfterAll {
    Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
}

Describe '<Function> on targets' -ForEach $functions {
    BeforeAll {
        $path = Join-Path -Path (Get-RepoRoot) -ChildPath $Script
        . (Get-ScriptFunctionDefinition -Path $path)
        foreach ($name in $LocalCommands.Keys) { Register-CommandStub -Name $name -Parameter $LocalCommands[$name] }
    }

    AfterAll {
        Remove-CommandStub -Name @($LocalCommands.Keys)
    }

    BeforeEach {
        if ($Setup) { . $Setup }
        # Unqualified on purpose: in a mock called from the function under test, $script: is
        # not this file's scope.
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
            $sent.Add(@{ Script = $ScriptBlock; Arguments = $ArgumentList[0]; All = $ArgumentList; Session = $Session })
            'remote result'
        }
    }

    It 'opens a session for <Case> and closes it' -ForEach @(
        @{ Case = '-ComputerName'; Target = @{ ComputerName = 'PC01', 'PC02'; UseSSL = $true }; Expected = 'ComputerName=PC01 PC02;UseSSL=True;ConfigurationName=PowerShell.7' }
        @{ Case = '-ConfigurationName'; Target = @{ ComputerName = 'PC01'; ConfigurationName = 'JEA' }; Expected = 'ComputerName=PC01;ConfigurationName=JEA' }
        @{ Case = '-SSHTransport given as false'; Target = @{ ComputerName = 'PC01'; SSHTransport = $false }; Expected = 'ComputerName=PC01;ConfigurationName=PowerShell.7' }
        @{ Case = '-SSHTransport'; Target = @{ ComputerName = 'srv01'; SSHTransport = $true }; Expected = 'HostName=srv01' }
        @{ Case = '-HostName'; Target = @{ HostName = 'admin@srv01'; KeyFilePath = '/keys/id' }; Expected = 'HostName=admin@srv01;KeyFilePath=/keys/id' }
    ) {
        & $Function @Target @OwnArgs | Should -Be 'remote result'
        $opened | Should -Be @($Expected)
        $sent.Count | Should -Be 1
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'runs in caller sessions and leaves them open' {
        $callerSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        & $Function -Session $callerSession @OwnArgs | Should -Be 'remote result'
        [object]::ReferenceEquals($sent[0].Session[0], $callerSession) | Should -BeTrue
        $opened.Count | Should -Be 0
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'passes its error preference on, so an unreachable target stops the run only when asked' {
        Mock New-PSSession -ModuleName RemoteTarget { Write-Error -Message 'cannot connect to PC02' -ErrorAction $PesterBoundParameters['ErrorAction']; $targetSession }
        & $Function -ComputerName 'PC01', 'PC02' -ErrorAction SilentlyContinue @OwnArgs | Should -Be 'remote result' # the error is asserted below
        { & $Function -ComputerName 'PC01', 'PC02' -ErrorAction Stop @OwnArgs } | Should -Throw '*cannot connect to PC02*'
    }

    It 'sends InformationAction Ignore when the caller asks for it, so the target stays silent' {
        $null = & $Function -ComputerName 'PC01' -InformationAction Ignore @OwnArgs
        $sent[0].Arguments['InformationAction'] | Should -BeExactly 'Ignore'
    }

    It 'sends the caller''s information preference <Preference>, so a reused session set to Ignore still follows it' -ForEach @(
        @{ Preference = 'Continue' }
        @{ Preference = 'SilentlyContinue' }
    ) {
        # Inherited from the caller's scope, not given with -InformationAction.
        Set-Variable -Name InformationPreference -Value $Preference
        $null = & $Function -ComputerName 'PC01' @OwnArgs
        $sent[0].Arguments['InformationAction'] | Should -BeExactly $Preference
    }

    It 'sends its own arguments and nothing else' {
        # Continue, so a run with $ErrorActionPreference = 'Stop' does not add the ErrorAction a function may send.
        $null = & $Function -ComputerName 'PC01' @OwnArgs -ErrorAction Continue
        $expected = @($OwnArgs.Keys) + @('InformationAction') + @(if ($Changes) { 'WhatIf', 'Confirm' })
        @($sent[0].Arguments.Keys | Sort-Object) | Should -Be @($expected | Sort-Object)
        foreach ($name in $OwnArgs.Keys) { $sent[0].Arguments[$name] | Should -BeExactly $OwnArgs[$name] }
    }

    # Skipped for a function that changes nothing: it has no -WhatIf or -Confirm to send.
    It 'sends WhatIf=<WhatIf> and Confirm=<Confirm> for <Case>' -ForEach @(
        @{ Case = 'no switch'; Switches = @{}; WhatIf = $false; Confirm = $false }
        @{ Case = '-WhatIf'; Switches = @{ WhatIf = $true }; WhatIf = $true; Confirm = $false }
        @{ Case = '-Confirm'; Switches = @{ Confirm = $true }; WhatIf = $false; Confirm = $true }
        @{ Case = '-Confirm:$false'; Switches = @{ Confirm = $false }; WhatIf = $false; Confirm = $false }
    ) -Skip:(-not $Changes) {
        & $Function -ComputerName 'PC01' @Switches @OwnArgs | Should -Be 'remote result'
        $sent[0].Arguments.WhatIf | Should -Be $WhatIf
        $sent[0].Arguments.Confirm | Should -Be $Confirm
    }

    It 'does not import the RemoteTarget module, or need it, without a target' {
        # A copy with no Modules folder beside it: importing the module would fail.
        $copy = Join-Path -Path $TestDrive -ChildPath (Split-Path -Path $Script -Leaf)
        Copy-Item -LiteralPath $path -Destination $copy
        . (Get-ScriptFunctionDefinition -Path $copy)
        Mock Import-Module { throw 'imported' }
        # The local work is mocked out, so it reads nothing from this computer.
        @($LocalCommands.Keys).Count | Should -BeGreaterThan 0 # each row names the commands it mocks out
        foreach ($name in $LocalCommands.Keys) { Mock $name {} }
        # With its commands mocked out, the local work may report that it found nothing, or warn.
        $null = & $Function @OwnArgs 2>$null 3>$null
        foreach ($name in $LocalCommands.Keys) { Should -Invoke $name -Times 1 }
        Should -Invoke Import-Module -Times 0 -Exactly
        $opened.Count | Should -Be 0
    }

    It 'sends every function the file defines, unchanged, then calls <Function>' {
        $null = & $Function -ComputerName 'PC01' @OwnArgs
        $isFunction = { $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }
        $local = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null)
        $expected = @($local.FindAll($isFunction, $false) | ForEach-Object { "$($_.Name) $($_.Body)" })
        $actual = @($sent[0].Script.Ast.FindAll($isFunction, $false) | ForEach-Object { "$($_.Name) $($_.Body)" })
        $expected.Count | Should -BeGreaterThan 0
        $actual | Should -BeExactly $expected
        "$($sent[0].Script.Ast.EndBlock.Statements[0])" | Should -BeExactly 'Set-StrictMode -Version 3.0'
        "$($sent[0].Script.Ast.EndBlock.Statements[-1])" | Should -BeExactly $Call
    }

    # Skipped for a function without pipeline input.
    It 'takes pipeline input only through -<Own>' -Skip:(-not $Own) {
        $isPipeline = { $_ -is [System.Management.Automation.ParameterAttribute] -and ($_.ValueFromPipeline -or $_.ValueFromPipelineByPropertyName) }
        $names = @((Get-Command -Name $Function).Parameters.Values | Where-Object { @($_.Attributes | Where-Object $isPipeline).Count -gt 0 } | ForEach-Object -MemberName Name)
        $names | Should -Be @($Own)
    }

    It 'sends every piped value in one call, over one set of sessions' -Skip:(-not $Own) {
        $Piped | & $Function -ComputerName 'PC01', 'PC02' | Should -Be 'remote result'
        $opened.Count | Should -Be 1
        $sent.Count | Should -Be 1
        @(& $Read $sent[0]) | Should -BeExactly $Piped
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'binds a piped string to -<Own>, also with -Session' -Skip:(-not $Own) {
        $callerSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        $Piped[0] | & $Function -Session $callerSession | Should -Be 'remote result'
        @(& $Read $sent[0]) | Should -BeExactly @($Piped[0])
    }

    It 'opens no session when nothing is piped' -Skip:(-not $Own) {
        @() | & $Function -ComputerName 'PC01' | Should -BeNullOrEmpty
        $opened.Count | Should -Be 0
        $sent.Count | Should -Be 0
    }

    It 'runs the sent text under strict mode, and names the machine in a preview only in a remote session' {
        # A child process, because only its redirected output holds the preview text. The stand-ins
        # are aliases where the sent text defines a function of the same name: an alias wins.
        $child = Join-Path -Path $TestDrive -ChildPath 'run.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Probe, [switch]$Remote, [switch]$WhatIf, $OwnArgsFile)
if ($Remote) { $PSSenderInfo = 'a remote session' }
function Get-StandInTrue { $true }
Set-Alias -Name Test-IsAdministrator -Value Get-StandInTrue
# Every path exists except a variable, which is looked up for real so $PSSenderInfo counts.
function Test-Path {
    param($LiteralPath, $PathType)
    if ($LiteralPath -like 'Variable:*') { return Microsoft.PowerShell.Management\Test-Path -LiteralPath $LiteralPath }
    $true
}
function Get-ChildItem { }
function Get-WinEvent { }
function Get-InstalledPSResource { [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0'; PublishedDate = [datetime]'2024-01-01' } }
function Find-PSResource { [pscustomobject]@{ Name = 'Foo'; Version = [version]'2.0.0' } }
# Never the real ones, even if a change lets the run past its question.
function Update-PSResource { throw 'real Update-PSResource reached' }
function Uninstall-PSResource { throw 'real Uninstall-PSResource reached' }
function Get-Acl {
    $descriptor = [pscustomobject]@{ AreAccessRulesProtected = $true }
    $descriptor | Add-Member -MemberType ScriptMethod -Name SetAccessRuleProtection -Value { }
    $descriptor | Add-Member -MemberType ScriptMethod -Name GetAccessRules -Value { , @() }
    $descriptor
}
function Get-CimInstance {
    [pscustomobject]@{ DeviceID = '1'; Index = 1; PNPDeviceID = 'ROOT\NET\0000'; Manufacturer = 'Contoso'; DNSDomain = $null
        DefaultIPGateway = $null; DHCPServer = $null; IPEnabled = $true; PhysicalAdapter = $true; Description = 'Contoso VPN Adapter' }
}
$splat = Get-Content -LiteralPath $OwnArgsFile -Raw | ConvertFrom-Json -AsHashtable
if ($WhatIf) { $splat += @{ WhatIf = $true; Confirm = $false } }
. $Probe -Arguments $splat
'@
        $null = & $Function -ComputerName 'PC01' @OwnArgs
        $probe = Join-Path -Path $TestDrive -ChildPath 'probe.ps1'
        Set-Content -LiteralPath $probe -Value $sent[0].Script.ToString()
        $shell = (Get-Process -Id $PID).Path
        # In a file, because PowerShell before 7.3 drops the quotes of a JSON argument.
        $ownArgsFile = Join-Path -Path $TestDrive -ChildPath 'ownargs.json'
        ConvertTo-Json -InputObject $OwnArgs | Set-Content -LiteralPath $ownArgsFile
        # A function that changes something runs under -WhatIf, so the stand-ins are never written to.
        $whatIf = @(if ($Changes) { '-WhatIf' })
        $localRun = (& $shell -NoProfile -File $child -Probe $probe -OwnArgsFile $ownArgsFile @whatIf) -join "`n"
        $localRun | Should -Match $Ran
        if ($Changes) {
            $name = [regex]::Escape([Environment]::MachineName)
            (& $shell -NoProfile -File $child -Probe $probe -Remote -WhatIf -OwnArgsFile $ownArgsFile) -join "`n" | Should -Match "What if: .* on $name"
            $localRun | Should -Match "What if: (?!.* on $name)"
        }
    }
}
