Set-StrictMode -Version 3.0
# What every script that changes a remote target has to do, checked for each script in the table
# with the session cmdlets mocked. A script's own test file covers what it does on the target.

BeforeDiscovery {
    $scripts = @(
        @{ Script = 'Scripts/Application/Remove-TableauDesktop.ps1'; Entry = 'Remove-TableauDesktop'; OwnArgs = @{ UninstallString = 'C:\Tableau\uninstall.exe' } }
        @{ Script = 'Scripts/General/Initialize-SupportPath.ps1'; Entry = 'Initialize-SupportPath' }
        @{ Script = 'Scripts/General/DSQuery Shortcut.ps1'; Entry = 'Install-DistributionListShortcut'; Modules = @('Modules/Shortcut/Shortcut.psd1') }
        @{ Script = 'Scripts/General/New-MtrWallpaper.ps1'; Entry = 'New-MtrWallpaper' }
        @{ Script = 'Scripts/Network/Disable-NetBiosOverTcpIp.ps1'; Entry = 'Disable-NetBiosOverTcpIp' }
        @{ Script = 'Scripts/Network/Enable-NtpClient.ps1'; Entry = 'Enable-NtpClient' }
        @{ Script = 'Scripts/Network/Enable-TimeZoneUpdate.ps1'; Entry = 'Enable-TimeZoneUpdate' }
        @{ Script = 'Scripts/Network/Find-WMIPigs.ps1'; Entry = 'Invoke-WmiActivityCapture'; Modules = @('Modules/SupportPath/SupportPath.psd1'); SentArgs = @{ ErrorAction = { "$ErrorActionPreference" } } }
        @{ Script = 'Scripts/System/Invoke-HardeningKittyAudit.ps1'; Entry = 'Invoke-BaselineAuditCommand'; OwnArgs = @{ Benchmark = 'CIS' }; Modules = @('Modules/BaselineAudit/BaselineAudit.psd1', 'Modules/SupportPath/SupportPath.psd1'); SentArgs = @{ ErrorAction = { "$ErrorActionPreference" }; InstallPrerequisites = { $false }; PrerequisiteSource = { '' } }; ConfirmImpact = 'Low' }
        @{ Script = 'Scripts/System/Install-PSWindowsUpdateModule-Package.ps1'; Entry = 'Install-PSWindowsUpdateModule' }
        @{ Script = 'Scripts/System/Get-WMIActivityTrace.ps1'; Entry = 'Invoke-WmiActivityTrace'; SentArgs = @{ ErrorAction = { "$ErrorActionPreference" } }; Grouped = $true; Call = 'Invoke-WmiActivityTrace @Arguments -OnTarget' }
        @{ Script = 'Scripts/System/Remove-WsusSetting.ps1'; Entry = 'Remove-WsusSetting' }
        @{ Script = 'Scripts/System/Reset-Display.ps1'; Entry = 'Reset-Display' }
    )
    foreach ($row in $scripts) {
        # The OwnArgs column is optional: a script without it sends no arguments of its own.
        if (-not $row.ContainsKey('OwnArgs')) { $row.OwnArgs = @{} }
        # The Modules column is optional: a script without it sends no repo module. With -Module
        # the helper sends (payload, script text, arguments) and the mock below unwraps it.
        if (-not $row.ContainsKey('Modules')) { $row.Modules = @() }
        # The SentArgs column is optional: arguments a script always sends besides WhatIf and
        # Confirm, each with a script block that gives the value expected from the caller's scope
        # (CI runs Pester with $ErrorActionPreference = 'Stop', a local run with Continue).
        if (-not $row.ContainsKey('SentArgs')) { $row.SentArgs = @{} }
        # The ConfirmImpact column is optional: the script's ConfirmImpact, Medium unless it says
        # otherwise. A local run asks when $ConfirmPreference is at or below it.
        if (-not $row.ContainsKey('ConfirmImpact')) { $row.ConfirmImpact = 'Medium' }
        # The Grouped column is optional: a script with it groups the remote output on this
        # computer (Group-Object), so the checks below read the records back out of the groups.
        if (-not $row.ContainsKey('Grouped')) { $row.Grouped = $false }
        # The Call column is optional: the last statement of the sent text, by default the entry
        # point with the sent arguments.
        if (-not $row.ContainsKey('Call')) { $row.Call = "$($row.Entry) @Arguments" }
    }
}

BeforeAll {
    Import-Module "$PSScriptRoot/TestHelpers.psm1" -Force
    Import-Module (Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
}

AfterAll {
    Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
}

Describe '<Script> on targets' -ForEach $scripts {
    BeforeEach {
        # Unqualified on purpose: in a mock called from the script under test, $script: is
        # that script's scope, not this file's.
        $path = Join-Path -Path (Get-RepoRoot) -ChildPath $Script
        $targetSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        $opened = [System.Collections.Generic.List[string]]::new()
        $sent = [System.Collections.Generic.List[hashtable]]::new()
        Mock New-PSSession -ModuleName RemoteTarget {
            $opened.Add(@(foreach ($name in 'ComputerName', 'HostName', 'KeyFilePath', 'UseSSL', 'ConfigurationName') {
                        if ($PesterBoundParameters.ContainsKey($name)) { "$name=$($PesterBoundParameters[$name])" }
                    }) -join ';')
            $targetSession
        }
        $unwrap = if ($Grouped) { { $input | ForEach-Object -MemberName Group } } else { { $input } }
        Mock Get-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Remove-PSSession -ModuleName RemoteTarget {}
        Mock Test-SshRemotingSupport -ModuleName RemoteTarget { $true }
        Mock Invoke-Command -ModuleName RemoteTarget {
            if ($Modules.Count -gt 0) {
                # With -Module the helper sends (payload, script text, arguments) and the script
                # block is the fixed wrapper. Unwrap so the checks below read the caller's script
                # and arguments as the rows without a module do. The helper wraps the arguments in
                # an extra single-element array, so read the element out.
                $sent.Add(@{ Script = [scriptblock]::Create($ArgumentList[1]); Arguments = $ArgumentList[2][0]; Session = $Session; ModulePayload = $ArgumentList[0] })
            } else {
                $sent.Add(@{ Script = $ScriptBlock; Arguments = $ArgumentList[0]; Session = $Session })
            }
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
        & $path @Target @OwnArgs | & $unwrap | Should -Be 'remote result'
        $opened | Should -Be @($Expected)
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'runs in caller sessions and leaves them open' {
        $callerSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        & $path -Session $callerSession @OwnArgs | & $unwrap | Should -Be 'remote result'
        [object]::ReferenceEquals($sent[0].Session[0], $callerSession) | Should -BeTrue
        $opened.Count | Should -Be 0
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'sends the modules its row declares' -Skip:(-not $Modules.Count) {
        $null = & $path -ComputerName 'PC01' @OwnArgs
        $sentNames = @($sent[0].ModulePayload | ForEach-Object { $_.Name })
        $expectedNames = @($Modules | ForEach-Object { [System.IO.Path]::GetFileNameWithoutExtension($_) })
        $sentNames | Should -BeExactly $expectedNames
    }

    It 'passes its error preference on, so an unreachable target stops the run only when asked' {
        Mock New-PSSession -ModuleName RemoteTarget { Write-Error -Message 'cannot connect to PC02' -ErrorAction $PesterBoundParameters['ErrorAction']; $targetSession }
        & $path -ComputerName 'PC01', 'PC02' -ErrorAction SilentlyContinue @OwnArgs | & $unwrap | Should -Be 'remote result' # the error is asserted below
        { & $path -ComputerName 'PC01', 'PC02' -ErrorAction Stop @OwnArgs } | Should -Throw '*cannot connect to PC02*'
    }

    It 'sends WhatIf=<WhatIf> and Confirm=<Confirm> for <Case>' -ForEach @(
        @{ Case = 'no switch'; Switches = @{}; WhatIf = $false; Confirm = $false }
        @{ Case = '-WhatIf'; Switches = @{ WhatIf = $true }; WhatIf = $true; Confirm = $false }
        @{ Case = '-Confirm'; Switches = @{ Confirm = $true }; WhatIf = $false; Confirm = $true }
        @{ Case = '-Confirm:$false'; Switches = @{ Confirm = $false }; WhatIf = $false; Confirm = $false }
    ) {
        & $path -ComputerName 'PC01' @Switches @OwnArgs | & $unwrap | Should -Be 'remote result'
        $sent[0].Arguments.Count | Should -Be (2 + $OwnArgs.Count + $SentArgs.Count)
        foreach ($name in $SentArgs.Keys) { $sent[0].Arguments[$name] | Should -BeExactly (& $SentArgs[$name]) }
        $sent[0].Arguments.WhatIf | Should -Be $WhatIf
        $sent[0].Arguments.Confirm | Should -Be $Confirm
        foreach ($name in $OwnArgs.Keys) { $sent[0].Arguments[$name] | Should -BeExactly $OwnArgs[$name] }
    }

    It 'follows a $ConfirmPreference of <ConfirmImpact> and a $WhatIfPreference, as a local run does' {
        & { Set-Variable -Name ConfirmPreference -Value $ConfirmImpact; $null = & $path -ComputerName 'PC01' @OwnArgs }
        $sent[0].Arguments.Confirm | Should -BeTrue
        & { Set-Variable -Name WhatIfPreference -Value $true; $null = & $path -ComputerName 'PC01' @OwnArgs }
        $sent[1].Arguments.WhatIf | Should -BeTrue
        # One level above the script's ConfirmImpact, a local run does not ask.
        $above = @{ Low = 'Medium'; Medium = 'High'; High = 'None' }[$ConfirmImpact]
        & { Set-Variable -Name ConfirmPreference -Value $above; $null = & $path -ComputerName 'PC01' @OwnArgs }
        $sent[2].Arguments.Confirm | Should -BeFalse
    }

    It 'sends every function it defines, unchanged, and then calls <Call>' {
        $null = & $path -ComputerName 'PC01' @OwnArgs
        $isFunction = { $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }
        $local = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null)
        $expected = @($local.FindAll($isFunction, $false) | ForEach-Object { "$($_.Name) $($_.Body)" })
        $actual = @($sent[0].Script.Ast.FindAll($isFunction, $false) | ForEach-Object { "$($_.Name) $($_.Body)" })
        $expected.Count | Should -BeGreaterThan 0
        $actual | Should -BeExactly $expected
        "$($sent[0].Script.Ast.EndBlock.Statements[0])" | Should -BeExactly 'Set-StrictMode -Version 3.0'
        "$($sent[0].Script.Ast.EndBlock.Statements[-1])" | Should -BeExactly $Call
    }

    It 'names the target in the -WhatIf preview in a remote session, and not in a local run' {
        # A child process, because only its redirected output holds the preview text. The stand-ins
        # are aliases where the sent text defines a function of the same name: an alias wins.
        $child = Join-Path -Path $TestDrive -ChildPath 'preview.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Probe, [switch]$Remote, $OwnArgsFile)
if ($Remote) { $PSSenderInfo = 'a remote session' }
function Get-StandInTrue { $true }
function Get-StandInPath { 'D:\Support' }
function Resolve-SupportPath { [System.IO.Path]::GetTempPath() }
Set-Alias -Name Test-ElevatedSession -Value Get-StandInTrue
Set-Alias -Name Get-MachineVariable -Value Get-StandInPath
Set-Alias -Name ConvertTo-FullPath -Value Get-StandInPath
function Get-CimInstance { [pscustomobject]@{ Description = 'Adapter one' } }
function Get-Service { [pscustomobject]@{ StartType = 'Disabled' } }
function Get-Module { }
function Install-PSResource { }
$splat = @{ WhatIf = $true; Confirm = $false }
$splat += Get-Content -LiteralPath $OwnArgsFile -Raw | ConvertFrom-Json -AsHashtable
. $Probe -Arguments $splat
'@
        $null = & $path -ComputerName 'PC01' @OwnArgs
        $probe = Join-Path -Path $TestDrive -ChildPath 'probe.ps1'
        Set-Content -LiteralPath $probe -Value $sent[0].Script.ToString()
        $shell = (Get-Process -Id $PID).Path
        $name = [regex]::Escape([Environment]::MachineName)
        # In a file, because PowerShell before 7.3 drops the quotes of a JSON argument.
        $ownArgsFile = Join-Path -Path $TestDrive -ChildPath 'ownargs.json'
        ConvertTo-Json -InputObject $OwnArgs | Set-Content -LiteralPath $ownArgsFile
        (& $shell -NoProfile -File $child -Probe $probe -Remote -OwnArgsFile $ownArgsFile) -join "`n" | Should -Match "What if: .* on $name"
        (& $shell -NoProfile -File $child -Probe $probe -OwnArgsFile $ownArgsFile) -join "`n" | Should -Match "What if: (?!.* on $name)"
    }
}
