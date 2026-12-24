Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    # Install-PSResource is missing from PowerShell 7 before 7.4, so stand it in for the mocks.
    Register-CommandStub -Name Install-PSResource -Parameter Name, Repository, Scope -Switch TrustRepository, AcceptLicense, Quiet, Confirm
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-CommandStub -Name Install-PSResource
}

Describe 'Get-ModuleInstaller' {
    It 'prefers Install-PSResource when PSResourceGet is available' {
        Mock Get-Command { [pscustomobject]@{ Name = $Name } }

        Get-ModuleInstaller -Edition Desktop | Should -Be 'Install-PSResource'
        Get-ModuleInstaller -Edition Core | Should -Be 'Install-PSResource'
    }

    It 'throws without PSResourceGet instead of falling back' {
        Mock Get-Command { $null } -ParameterFilter { $Name -eq 'Install-PSResource' }

        { Get-ModuleInstaller -Edition Core } | Should -Throw '*Install-PSResource is not available*'
    }

    It 'names the edition it decided for in the error' {
        Mock Get-Command { $null }

        { Get-ModuleInstaller -Edition Core } | Should -Throw '*this Core edition PowerShell host*'
        { Get-ModuleInstaller -Edition Desktop } | Should -Throw '*this Desktop edition PowerShell host*'
    }
}

Describe 'Install-PSWindowsUpdateModule' {
    BeforeEach {
        Mock Install-PSResource { }
        Mock Set-ItemProperty { }
    }

    It 'does nothing when PSWindowsUpdate is already installed' {
        Mock Get-Module { [pscustomobject]@{ Name = 'PSWindowsUpdate' } } -ParameterFilter { $Name -eq 'PSWindowsUpdate' }

        Install-PSWindowsUpdateModule | Should -Be 'PSWindowsUpdate Module is Already Installed.'
        Should -Invoke Install-PSResource -Times 0 -Exactly
    }

    Context 'when PSWindowsUpdate is missing' {
        BeforeEach {
            Mock Get-Module { } -ParameterFilter { $Name -eq 'PSWindowsUpdate' }
        }

        It 'installs it for all users from PSGallery with Install-PSResource' {
            Mock Get-ModuleInstaller { 'Install-PSResource' }

            Install-PSWindowsUpdateModule | Should -Be 'Installing PSWindowsUpdate with Install-PSResource'
            Should -Invoke Install-PSResource -Times 1 -Exactly -ParameterFilter {
                $Name -eq 'PSWindowsUpdate' -and $Repository -eq 'PSGallery' -and $Scope -eq 'AllUsers' -and $TrustRepository
            }
        }

        It 'writes no registry values, registers no repository and leaves session TLS alone' {
            Mock Get-ModuleInstaller { 'Install-PSResource' }
            $before = [System.Net.ServicePointManager]::SecurityProtocol

            Install-PSWindowsUpdateModule | Out-Null

            [System.Net.ServicePointManager]::SecurityProtocol | Should -Be $before
            Should -Invoke Set-ItemProperty -Times 0 -Exactly
        }

        It 'stops when the install fails' {
            Mock Get-ModuleInstaller { 'Install-PSResource' }
            Mock Install-PSResource { throw 'gallery unreachable' }

            { Install-PSWindowsUpdateModule } | Should -Throw '*gallery unreachable*'
        }
    }
}

Describe 'Install-PSWindowsUpdateModule-Package.ps1' {
    It 'has no registry TLS plumbing and no ServicePointManager use' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $code = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -or $n -is [System.Management.Automation.Language.ExpressionAst] }, $true) | ForEach-Object { $_.Extent.Text })
        $code | Where-Object { $_ -match 'SchUseStrongCrypto|WebClient|ServicePointManager' } | Should -BeNullOrEmpty
    }
}

Describe 'Install-PSWindowsUpdateModule-Package.ps1 in a local run' {
    BeforeAll {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $script:LocalCopy = Join-Path -Path $TestDrive -ChildPath 'Install-PSWindowsUpdateModule-Package.ps1'
    }

    BeforeEach {
        Mock Get-Module { } -ParameterFilter { $Name -eq 'PSWindowsUpdate' }
        Mock Install-PSResource { }
    }

    It 'makes the change with no target, without the RemoteTarget module' {
        $null = & $script:LocalCopy
        Should -Invoke Install-PSResource -Times 1 -Exactly
        $LASTEXITCODE | Should -Be 0
    }

    It 'changes nothing under -WhatIf' {
        $null = & $script:LocalCopy -WhatIf
        Should -Invoke Install-PSResource -Times 0 -Exactly
    }

    It 'lets no command ask again under -Confirm, which is answered once' {
        $null = & $script:LocalCopy
        Should -Invoke Install-PSResource -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
    }
}

Describe 'Install-PSWindowsUpdateModule-Package.ps1 exit code after an error that ends it' {
    BeforeEach {
        Mock Get-Module { } -ParameterFilter { $Name -eq 'PSWindowsUpdate' }
        Mock Install-PSResource { throw 'gallery unreachable' }
        Mock Import-Module { throw 'module missing' } -ParameterFilter { $Name -like '*RemoteTarget.psd1' }
        $global:LASTEXITCODE = 0 # left over from an earlier command
    }

    It 'is 1, and the error still reaches the caller, in <Case>' -ForEach @(
        @{ Case = 'a local run'; Target = @{}; Message = '*gallery unreachable*' }
        @{ Case = 'a run on a target'; Target = @{ ComputerName = 'PC01' }; Message = '*module missing*' }
    ) {
        { & $script:ScriptPath @Target } | Should -Throw $Message
        $LASTEXITCODE | Should -Be 1
    }

    It 'is 1 when the caller silences errors' {
        # A child process: inside a test, Pester's own try makes a silenced throw end the script anyway.
        $child = Join-Path -Path $TestDrive -ChildPath 'silenced.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Package)
function Get-Module { }
function Install-PSResource { throw 'gallery unreachable' }
$global:LASTEXITCODE = 0
$null = & $Package -ErrorAction SilentlyContinue
"code $LASTEXITCODE"
'@
        & (Get-Process -Id $PID).Path -NoProfile -File $child $script:ScriptPath | Should -Be 'code 1'
    }
}

Describe 'Install-PSWindowsUpdateModule-Package.ps1 exit code for targets' {
    It 'is <Expected> when <Case>' -ForEach @(
        @{ Case = 'every target worked'; Fail = $false; Action = 'SilentlyContinue'; Expected = 0 }
        @{ Case = 'a target failed'; Fail = $true; Action = 'SilentlyContinue'; Expected = 1 }
        @{ Case = 'a target failed and -ErrorAction is Ignore'; Fail = $true; Action = 'Ignore'; Expected = 1 }
    ) {
        Mock Import-Module { }
        $failTarget = $Fail
        function Invoke-ScriptOnTarget {
            [CmdletBinding()]
            param($ScriptBlock, $ArgumentList, $BoundParameters)
            $null = $ScriptBlock, $ArgumentList, $BoundParameters
            if ($failTarget) { Write-Error -Message 'cannot connect' }
        }
        & $script:ScriptPath -ComputerName 'PC01' -ErrorAction $Action # the exit code is the result here
        $LASTEXITCODE | Should -Be $Expected
    }
}
