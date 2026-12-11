BeforeAll {
    $script:ScriptPath = Join-Path $PSScriptRoot 'Install-TestDependencies.ps1'

    # Mock needs the command to exist, and older PowerShell 7 releases do not ship
    # Install-PSResource (PSResourceGet). Register-CommandStub stands in for it.
    Import-Module "$PSScriptRoot/TestHelpers.psm1" -Force
    Register-CommandStub -Name Install-PSResource -Parameter Name, Version, Repository, Scope -Switch TrustRepository, AcceptLicense, Quiet

    # Runs the installer with every install, load and unload call mocked, and returns what it
    # printed. Unless a test mocks Get-Module -ListAvailable itself, nothing is installed yet.
    function Invoke-Installer {
        Mock Get-Module -ParameterFilter { -not $ListAvailable } { }
        if (-not $script:PinnedVersionsInstalled) {
            Mock Get-Module -ParameterFilter { $ListAvailable } { }
        }
        Mock Install-PSResource { }
        Mock Remove-Module { }
        Mock Import-Module { }
        & $script:ScriptPath 6>&1 | ForEach-Object { "$_" }
    }
}

AfterAll {
    Remove-CommandStub -Name Install-PSResource
}

Describe 'Install-TestDependencies.ps1' {
    Context 'when Install-PSResource is available' {
        BeforeAll {
            Mock Get-Command -ParameterFilter { $Name -eq 'Install-PSResource' } { [pscustomobject]@{ Name = 'Install-PSResource' } }
            $script:Output = Invoke-Installer
        }

        It 'installs each pinned version with Install-PSResource from PSGallery for the current user' {
            Should -Invoke Install-PSResource -Times 1 -Exactly -Scope Context -ParameterFilter {
                $Name -eq 'Pester' -and $Version -eq '5.6.1' -and $Repository -eq 'PSGallery' -and $Scope -eq 'CurrentUser' -and $TrustRepository
            }
            Should -Invoke Install-PSResource -Times 1 -Exactly -Scope Context -ParameterFilter {
                $Name -eq 'PSScriptAnalyzer' -and $Version -eq '1.23.0' -and $Repository -eq 'PSGallery' -and $Scope -eq 'CurrentUser' -and $TrustRepository
            }
        }

        It 'names the install command in its output' {
            $script:Output | Should -Contain 'Installing Pester 5.6.1 with Install-PSResource'
            $script:Output | Should -Contain 'Installing PSScriptAnalyzer 1.23.0 with Install-PSResource'
        }

        It 'loads the pinned versions into the session' {
            Should -Invoke Import-Module -Times 1 -Exactly -Scope Context -ParameterFilter { $Name -eq 'Pester' -and $RequiredVersion -eq '5.6.1' -and $Global }
            Should -Invoke Import-Module -Times 1 -Exactly -Scope Context -ParameterFilter { $Name -eq 'PSScriptAnalyzer' -and $RequiredVersion -eq '1.23.0' -and $Global }
        }
    }

    Context 'when the pinned versions are already installed' {
        BeforeAll {
            Mock Get-Command -ParameterFilter { $Name -eq 'Install-PSResource' } { [pscustomobject]@{ Name = 'Install-PSResource' } }
            $script:PinnedVersionsInstalled = $true
            Mock Get-Module -ParameterFilter { $ListAvailable } {
                switch ($Name) {
                    'Pester' { [pscustomobject]@{ Name = 'Pester'; Version = [version]'5.6.1' } }
                    'PSScriptAnalyzer' { [pscustomobject]@{ Name = 'PSScriptAnalyzer'; Version = [version]'1.23.0' } }
                }
            }
            $script:Output = Invoke-Installer
        }

        AfterAll {
            $script:PinnedVersionsInstalled = $false
        }

        It 'installs nothing' {
            Should -Invoke Install-PSResource -Times 0 -Exactly -Scope Context
            $script:Output | Should -Contain 'Pester 5.6.1 already installed'
        }
    }

    Context 'when Install-PSResource is missing' {
        BeforeAll {
            Mock Get-Command -ParameterFilter { $Name -eq 'Install-PSResource' } { }
        }

        It 'needs no install command when the pinned versions are already installed' {
            $script:PinnedVersionsInstalled = $true
            try {
                Mock Get-Module -ParameterFilter { $ListAvailable } {
                    switch ($Name) {
                        'Pester' { [pscustomobject]@{ Name = 'Pester'; Version = [version]'5.6.1' } }
                        'PSScriptAnalyzer' { [pscustomobject]@{ Name = 'PSScriptAnalyzer'; Version = [version]'1.23.0' } }
                    }
                }
                { Invoke-Installer } | Should -Not -Throw
                Should -Invoke Install-PSResource -Times 0 -Exactly
                Should -Invoke Import-Module -Times 2 -Exactly
            } finally {
                $script:PinnedVersionsInstalled = $false
            }
        }

        It 'stops with an error instead of using another installer' {
            { Invoke-Installer } | Should -Throw '*Install the Microsoft.PowerShell.PSResourceGet module*'
            Should -Invoke Install-PSResource -Times 0 -Exactly
        }
    }
}
