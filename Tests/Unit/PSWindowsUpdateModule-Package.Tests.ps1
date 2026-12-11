BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    # Install-PSResource is missing from PowerShell 7 before 7.4, so stand it in for the mocks.
    Register-CommandStub -Name Install-PSResource -Parameter Name, Repository, Scope -Switch TrustRepository, AcceptLicense, Quiet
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
            # Start from a value without Tls12, so adding it would show.
            $Saved = [System.Net.ServicePointManager]::SecurityProtocol
            try {
                [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls

                Install-PSWindowsUpdateModule | Out-Null

                [System.Net.ServicePointManager]::SecurityProtocol | Should -Be ([System.Net.SecurityProtocolType]::Tls)
            } finally {
                [System.Net.ServicePointManager]::SecurityProtocol = $Saved
            }
            Should -Invoke Set-ItemProperty -Times 0 -Exactly
        }

        It 'stops when the install fails' {
            Mock Get-ModuleInstaller { 'Install-PSResource' }
            Mock Install-PSResource { throw 'gallery unreachable' }

            { Install-PSWindowsUpdateModule } | Should -Throw '*gallery unreachable*'
        }
    }
}

Describe 'PSWindowsUpdateModule-Package.ps1' {
    It 'has no registry TLS plumbing and no ServicePointManager use' {
        $Ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $Code = @($Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -or $n -is [System.Management.Automation.Language.ExpressionAst] }, $true) | ForEach-Object { $_.Extent.Text })
        $Code | Where-Object { $_ -match 'SchUseStrongCrypto|WebClient|ServicePointManager' } | Should -BeNullOrEmpty
    }
}
