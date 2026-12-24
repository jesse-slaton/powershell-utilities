Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-InstalledPSResource -Parameter Name
    Register-CommandStub -Name Find-PSResource -Parameter Name
    Register-CommandStub -Name Update-PSResource -Parameter Name, Scope -Switch Prerelease, TrustRepository, AcceptLicense, Force, WhatIf, Confirm
    Register-CommandStub -Name Uninstall-PSResource -Parameter Name, Version -Switch Prerelease, WhatIf, Confirm
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    # A .NET type, like PowerShellGet 3's PSResourceInfo: one of it has no Count under strict mode.
    if (-not ('UpdateModulesTestResource' -as [type])) {
        Add-Type -TypeDefinition 'public class UpdateModulesTestResource { public string Type { get; set; } public string Name { get; set; } public System.Version Version { get; set; } public System.DateTime PublishedDate { get; set; } }'
    }
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-CommandStub -Name Get-InstalledPSResource, Find-PSResource, Update-PSResource, Uninstall-PSResource
}

Describe 'Update-PSModule' {
    BeforeEach {
        $script:HostLines = [System.Collections.Generic.List[string]]::new()
        $script:WarningLines = [System.Collections.Generic.List[string]]::new()
        Mock Write-ColoredInformation {
            $script:HostLines.Add([string]$Message)
        }
        Mock Write-Warning {
            $script:WarningLines.Add([string]$Message)
        }
        Mock Test-IsAdministrator { $true }
        Mock Get-InstalledPSResource { }
        Mock Find-PSResource { }
        Mock Update-PSResource { }
        Mock Uninstall-PSResource { }
    }

    It 'returns with a warning and touches nothing when the session is not elevated' {
        Mock Test-IsAdministrator { $false }

        Update-PSModule

        $script:WarningLines | Should -Contain 'Function Update-PSModule needs admin privileges. Break now.'
        Should -Invoke Get-InstalledPSResource -Times 0 -Exactly
        Should -Invoke Find-PSResource -Times 0 -Exactly
        Should -Invoke Update-PSResource -Times 0 -Exactly
        Should -Invoke Uninstall-PSResource -Times 0 -Exactly
    }

    It 'reports no modules and stops when nothing is installed' {
        Update-PSModule

        $script:HostLines | Should -Contain 'No modules found.'
        Should -Invoke Find-PSResource -Times 0 -Exactly
        Should -Invoke Update-PSResource -Times 0 -Exactly
    }

    It 'updates a module only when the gallery version is newer' {
        Mock Get-InstalledPSResource { [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0' } }
        Mock Find-PSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'2.0.0' } }

        Update-PSModule

        Should -Invoke Update-PSResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'Foo' }
    }

    It 'does not update a module when the gallery version is not newer' {
        Mock Get-InstalledPSResource { [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0' } }
        Mock Find-PSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'1.0.0' } }

        Update-PSModule

        Should -Invoke Update-PSResource -Times 0 -Exactly
    }

    It 'uninstalls older versions and keeps the most recently published one' {
        $script:AllVersions = @(
            [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'2.0.0'; PublishedDate = [datetime]'2024-03-01' },
            [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.1.0'; PublishedDate = [datetime]'2024-02-01' },
            [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0'; PublishedDate = [datetime]'2024-01-01' }
        )
        Mock Get-InstalledPSResource {
            if ($Name -eq 'Foo') { return $script:AllVersions }
            [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0' }
        }
        Mock Find-PSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'1.0.0' } }

        Update-PSModule

        Should -Invoke Uninstall-PSResource -Times 2 -Exactly
        Should -Invoke Uninstall-PSResource -Times 1 -Exactly -ParameterFilter { $Version.ToString() -eq '1.1.0' }
        Should -Invoke Uninstall-PSResource -Times 1 -Exactly -ParameterFilter { $Version.ToString() -eq '1.0.0' }
        Should -Invoke Uninstall-PSResource -Times 0 -Exactly -ParameterFilter { $Version.ToString() -eq '2.0.0' }
    }

    It 'checks the highest installed version of a module against the gallery' {
        Mock Get-InstalledPSResource {
            if ($Name -eq 'Foo') {
                return @(
                    [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0'; PublishedDate = [datetime]'2024-01-01' },
                    [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'2.0.0'; PublishedDate = [datetime]'2024-03-01' }
                )
            }
            [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'2.0.0'; PublishedDate = [datetime]'2024-03-01' }
        }
        Mock Find-PSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'2.0.0' } }

        Update-PSModule -Name 'Foo'

        Should -Invoke Update-PSResource -Times 0 -Exactly
    }

    It 'passes -Prerelease to update and only to prerelease versions being uninstalled' {
        Mock Get-InstalledPSResource {
            if ($Name -eq 'Foo') {
                return @(
                    [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'2.0.0'; IsPrerelease = $false; PublishedDate = [datetime]'2024-03-01' },
                    [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.5.0'; IsPrerelease = $true; Prerelease = 'beta'; PublishedDate = [datetime]'2024-02-01' },
                    [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0'; IsPrerelease = $false; PublishedDate = [datetime]'2024-01-01' }
                )
            }
            [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0'; IsPrerelease = $false; PublishedDate = [datetime]'2024-01-01' }
        }
        Mock Find-PSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'2.0.0' } }

        Update-PSModule -AllowPrerelease -Confirm:$false

        Should -Invoke Update-PSResource -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'Foo' -and $Prerelease -eq $true -and $TrustRepository -eq $true -and $AcceptLicense -eq $true -and $Scope -eq 'AllUsers'
        }
        Should -Invoke Uninstall-PSResource -Times 2 -Exactly
        Should -Invoke Uninstall-PSResource -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'Foo' -and $Version.ToString() -eq '1.5.0' -and $Prerelease -eq $true
        }
        Should -Invoke Uninstall-PSResource -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'Foo' -and $Version.ToString() -eq '1.0.0' -and $Prerelease -ne $true
        }
    }

    It 'ignores installed script resources in discovery and the final listing' {
        Mock Get-InstalledPSResource {
            @(
                [pscustomobject]@{ Type = 'Script'; Name = 'FooScript'; Version = [version]'1.0.0'; PublishedDate = [datetime]'2024-01-01' },
                [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0'; PublishedDate = [datetime]'2024-01-01' }
            )
        }
        Mock Find-PSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'2.0.0' } }

        Update-PSModule -Confirm:$false

        Should -Invoke Find-PSResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'Foo' }
        Should -Invoke Find-PSResource -Times 0 -Exactly -ParameterFilter { $Name -eq 'FooScript' }
        Should -Invoke Update-PSResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'Foo' }
        $script:HostLines | Should -Not -Contain '- Installed module FooScript version 1.0.0'
    }

    Context 'ShouldProcess' {
        BeforeEach {
            Mock Get-InstalledPSResource {
                if ($Name -eq 'Foo') {
                    return @(
                        [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'2.0.0'; PublishedDate = [datetime]'2024-03-01' },
                        [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0'; PublishedDate = [datetime]'2024-01-01' }
                    )
                }
                [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0' }
            }
            Mock Find-PSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'2.0.0' } }
        }

        It 'changes nothing with -WhatIf' {
            Update-PSModule -WhatIf

            Should -Invoke Update-PSResource -Times 0 -Exactly
            Should -Invoke Uninstall-PSResource -Times 0 -Exactly
        }

        It 'proceeds without prompting with -Confirm:$false' {
            Update-PSModule -Confirm:$false

            Should -Invoke Update-PSResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'Foo' }
            Should -Invoke Uninstall-PSResource -Times 1 -Exactly -ParameterFilter { $Version.ToString() -eq '1.0.0' }
        }

        It 'asks once with -Confirm, not again inside Update-PSResource or Uninstall-PSResource' {
            Update-PSModule -Confirm:$false

            Should -Invoke Update-PSResource -Times 1 -Exactly -ParameterFilter { $Confirm -eq $false -and $WhatIf -eq $false }
            Should -Invoke Uninstall-PSResource -Times 1 -Exactly -ParameterFilter { $Confirm -eq $false -and $WhatIf -eq $false }
        }
    }

    It 'finishes when one module of a .NET type is installed' {
        Mock Get-InstalledPSResource { [UpdateModulesTestResource]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0'; PublishedDate = [datetime]'2024-01-01' } }
        Mock Find-PSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'1.0.0' } }

        { Update-PSModule -ErrorAction Stop } | Should -Not -Throw
        $script:HostLines | Should -Contain 'No modules were updated.'
    }

    It 'lists a module that an update installed as a dependency' {
        $script:Reads = 0
        Mock Get-InstalledPSResource {
            $script:Reads++
            if ($script:Reads -eq 2) { return [pscustomobject]@{ Type = 'Module'; Name = 'Az.A'; Version = [version]'2.0.0'; PublishedDate = [datetime]'2024-03-01' } }
            [pscustomobject]@{ Type = 'Module'; Name = 'Az.A'; Version = [version]$(if ($script:Reads -eq 1) { '1.0.0' } else { '2.0.0' }) }
            if ($script:Reads -gt 1) { [pscustomobject]@{ Type = 'Module'; Name = 'Az.New'; Version = [version]'1.0.0' } }
        }
        Mock Find-PSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'2.0.0' } }

        { Update-PSModule -Name 'Az.*' -Confirm:$false -ErrorAction Stop } | Should -Not -Throw
        $script:HostLines | Should -Contain '- Updated module Az.A from version 1.0.0 to 2.0.0'
        $script:HostLines | Should -Contain '- Installed module Az.New version 1.0.0'
    }

    It 'writes nothing to the output stream' {
        Mock Get-InstalledPSResource { [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0'; PublishedDate = [datetime]'2024-01-01' } }
        Mock Find-PSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'1.0.0' } }

        $output = @(Update-PSModule)

        $output | Should -HaveCount 0
    }

    It 'processes every name piped to -Name' {
        Mock Get-InstalledPSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'1.0.0' } }
        Mock Find-PSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'2.0.0' } }

        'Foo', 'Bar' | Update-PSModule

        Should -Invoke Update-PSResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'Foo' }
        Should -Invoke Update-PSResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'Bar' }
    }

    It 'prints the error line and continues when Find-PSResource fails for one module' {
        Mock Get-InstalledPSResource {
            [pscustomobject]@{ Type = 'Module'; Name = 'Foo'; Version = [version]'1.0.0' }
            [pscustomobject]@{ Type = 'Module'; Name = 'Bar'; Version = [version]'1.0.0' }
        }
        Mock Find-PSResource {
            if ($Name -eq 'Foo') { throw 'gallery is unreachable' }
            [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'2.0.0' }
        }

        Update-PSModule

        @($script:HostLines | Where-Object { $_ -like '*Error updating module Foo*' }).Count | Should -Be 1
        Should -Invoke Update-PSResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'Bar' }
    }
}

Describe 'Update-PSModule.ps1' {
    It 'only defines its functions, and runs nothing else' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
        $top.Count | Should -Be 0
        & $script:ScriptPath | Should -BeNullOrEmpty
    }

    It 'leaves strict mode off in the scope that dot-sources it, and turns it on in the function' {
        # A child process, because this test file itself runs under strict mode. The stand-in
        # for Test-IsAdministrator runs in the function's scope, so it sees its strict mode.
        $child = Join-Path -Path $TestDrive -ChildPath 'dotsource.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Path)
. $Path
function Test-IsAdministrator { try { $null = $neverSet; $script:inside = 'off' } catch { $script:inside = 'on' }; $false }
$script:inside = 'not run'
Update-PSModule -WarningAction SilentlyContinue # the elevation warning is not under test
if ($neverSet) { 'set' } else { "caller off, function $script:inside" }
'@
        $output = & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File $child -Path $script:ScriptPath
        "$output" | Should -BeExactly 'caller off, function on'
    }
}

Describe 'Write-ColoredInformation' {
    It 'keeps the console background color, as Write-Host does' {
        # Left empty, the record is drawn on black.
        $record = Write-ColoredInformation -Message 'x' -ForegroundColor Gray 6>&1
        $record.MessageData.BackgroundColor | Should -Be $Host.UI.RawUI.BackgroundColor
    }

    It 'writes nothing when the information preference is Ignore' {
        # Ignore is the preference under test.
        $records = @(& { $InformationPreference = 'Ignore'; Write-ColoredInformation -Message 'x' -ForegroundColor Green 6>&1 })
        $records.Count | Should -Be 0
    }

    It 'writes a colored line to the information stream, shown under the default preference' {
        # SilentlyContinue is the default preference, the case under test.
        $records = @(& { $InformationPreference = 'SilentlyContinue'; Write-ColoredInformation -Message 'No modules found.' -ForegroundColor Gray } 6>&1)
        $records.Count | Should -Be 1
        $records[0].MessageData.Message | Should -BeExactly 'No modules found.'
        $records[0].MessageData.ForegroundColor | Should -Be ([System.ConsoleColor]::Gray)
        # A child process, because only its console output shows what a user would see.
        $child = Join-Path -Path $TestDrive -ChildPath 'colored.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Path)
. $Path
Write-ColoredInformation -Message 'shown line' -ForegroundColor Green
'@
        $shell = (Get-Process -Id $PID).Path
        (& $shell -NoProfile -File $child -Path $script:ScriptPath) -join "`n" | Should -Match 'shown line'
    }
}

Describe 'Update-Modules, the old name' {
    It 'is an alias that a dot-sourced run defines' {
        $target = & { . $script:ScriptPath; (Get-Alias -Name Update-Modules -ErrorAction Stop).Definition }
        $target | Should -BeExactly 'Update-PSModule'
    }
}

Describe 'Update-PSModule positions' {
    BeforeEach {
        Mock Write-ColoredInformation { }
        Mock Test-IsAdministrator { $true }
        Mock Get-InstalledPSResource { }
    }

    It 'keeps -Name at position 0 in every parameter set, and no target parameter has a position' {
        foreach ($set in (Get-Command -Name Update-PSModule).ParameterSets) {
            @($set.Parameters | Where-Object { $_.Position -ge 0 } | ForEach-Object -MemberName Name) | Should -Be @('Name')
        }
    }

    It 'binds a name by position in a local run' {
        # Called through a variable, which is how a positional call is written in a test here.
        $command = 'Update-PSModule'
        & $command 'Pester'
        Should -Invoke Get-InstalledPSResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'Pester' }
    }
}

Describe 'Update-PSModule with a target' {
    BeforeAll {
        Import-Module (Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
    }

    AfterAll {
        Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
    }

    BeforeEach {
        $calls = [System.Collections.Generic.List[object]]::new()
        Mock Invoke-ScriptOnTarget {
            $calls.Add([pscustomobject]@{ Probe = $ScriptBlock; ArgumentList = $ArgumentList })
            'remote result'
        }
        Mock Test-IsAdministrator { throw 'checked here' }
        Mock Get-InstalledPSResource { throw 'read here' }
        Mock Write-ColoredInformation { }
        Mock Update-PSResource { }
        Mock Uninstall-PSResource { }
    }

    It 'checks elevation and reads modules only on the target' {
        Update-PSModule -ComputerName 'PC01' | Should -Be 'remote result'
        Should -Invoke Test-IsAdministrator -Times 0 -Exactly
        Should -Invoke Get-InstalledPSResource -Times 0 -Exactly
    }

    It 'sends -AllowPrerelease as a plain bool only when it was given' {
        $null = Update-PSModule -ComputerName 'PC01' -AllowPrerelease
        $null = Update-PSModule -ComputerName 'PC01'
        $calls[0].ArgumentList[0].AllowPrerelease | Should -BeOfType [bool]
        $calls[0].ArgumentList[0].AllowPrerelease | Should -BeTrue
        $calls[1].ArgumentList[0].ContainsKey('AllowPrerelease') | Should -BeFalse
    }

    It 'sends <Case> in one call' -ForEach @(
        @{ Case = 'piped names'; Piped = @('Pester', 'PSScriptAnalyzer'); Named = @{}; Expected = @('Pester', 'PSScriptAnalyzer') }
        @{ Case = 'objects piped by property name'; Piped = @([pscustomobject]@{ Type = 'Module'; Name = 'Pester' }); Named = @{}; Expected = @('Pester') }
        @{ Case = 'a name given with -Name'; Piped = $null; Named = @{ Name = 'Az.*' }; Expected = @('Az.*') }
    ) {
        if ($null -eq $Piped) { $null = Update-PSModule -ComputerName 'PC01' @Named } else { $null = $Piped | Update-PSModule -HostName 'srv01' @Named }
        $calls.Count | Should -Be 1
        $calls[0].ArgumentList.Count | Should -Be 2
        @($calls[0].ArgumentList[1]) | Should -BeExactly $Expected
    }

    It 'sends no name when none was given, so the target uses its default' {
        $null = Update-PSModule -ComputerName 'PC01'
        $calls[0].ArgumentList.Count | Should -Be 1
    }

    It 'sends -ErrorAction Stop to the target only when it is in effect' {
        $null = Update-PSModule -ComputerName 'PC01' -ErrorAction Stop
        $null = Update-PSModule -ComputerName 'PC01' -ErrorAction Continue
        $calls[0].ArgumentList[0].ErrorAction | Should -Be 'Stop'
        $calls[1].ArgumentList[0].ContainsKey('ErrorAction') | Should -BeFalse
    }

    It 'takes one name with -Name, but no piped name, with -ComputerName and -SSHTransport' {
        $null = Update-PSModule -Name 'Pester' -ComputerName 'srv01' -SSHTransport
        @($calls[0].ArgumentList[1]) | Should -BeExactly @('Pester')
        { 'Pester' | Update-PSModule -ComputerName 'srv01' -SSHTransport -ErrorAction Stop } | Should -Throw -ExpectedMessage '*input object cannot be bound*'
        $calls.Count | Should -Be 1
    }

    It 'runs the sent text for each name sent, and for every module when none was sent' {
        Mock Test-IsAdministrator { $true }
        Mock Get-InstalledPSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'1.0.0'; PublishedDate = [datetime]'2024-01-01' } }
        Mock Find-PSResource { [pscustomobject]@{ Type = 'Module'; Name = $Name; Version = [version]'2.0.0' } }
        $null = 'Pester', 'PSScriptAnalyzer' | Update-PSModule -ComputerName 'PC01' -Confirm:$false
        $null = Update-PSModule -ComputerName 'PC01' -Confirm:$false
        $named = $calls[0].ArgumentList
        $null = & $calls[0].Probe @named
        Should -Invoke Update-PSResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'Pester' }
        Should -Invoke Update-PSResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'PSScriptAnalyzer' }
        $all = $calls[1].ArgumentList
        $null = & $calls[1].Probe @all
        Should -Invoke Update-PSResource -Times 1 -Exactly -ParameterFilter { $Name -eq '*' }
    }
}

Describe 'A missing PSResourceGet stops the whole run under SilentlyContinue (#346)' {
    BeforeAll {
        # A throw outside a try does not stop a function under -ErrorAction SilentlyContinue, so a
        # Pester test cannot prove the guard. Run the function at the top level of a non-interactive
        # child process with a stand-in Get-Command that hides PSResourceGet and a marker if the
        # code after the refusal runs.
        $script:Shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    }

    It 'stops at the refusal under <Mode>' -ForEach @(
        @{ Mode = 'Parameter' }
        @{ Mode = 'Preference' }
    ) {
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $root
        $scriptPath = $script:ScriptPath -replace "'", "''"
        $call = if ($Mode -eq 'Parameter') {
            'Update-PSModule -ErrorAction SilentlyContinue'
        } else {
            "`$ErrorActionPreference = 'SilentlyContinue'`nUpdate-PSModule"
        }
        # No try around the call: inside one, a throw would always stop and the test would prove nothing.
        $child = Join-Path -Path $root -ChildPath 'child.ps1'
        Set-Content -LiteralPath $child -Value @"
. '$scriptPath'
function Get-Command { param([string]`$Name, `$ErrorAction) }
function Test-IsAdministrator { `$true }
function Write-ColoredInformation { param(`$Message, `$ForegroundColor) [Console]::Out.WriteLine('CARRIED-ON') }
$call
"@
        $ErrorActionPreference = 'Continue'
        $output = @(& $script:Shell -NoProfile -NonInteractive -File $child 2>&1) -join "`n"

        $output | Should -Not -Match 'CARRIED-ON'
        $output | Should -Not -Match 'Retrieving all installed modules'
        if ($Mode -eq 'Parameter') {
            $output | Should -Match 'Microsoft\.PowerShell\.PSResourceGet'
        }
    }
}
