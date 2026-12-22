BeforeAll {
    $script:ScriptPath = Join-Path -Path $PSScriptRoot -ChildPath 'Install-TestDependencies.ps1'

    # Mock needs the command to exist, and older PowerShell 7 releases do not ship
    # Install-PSResource (PSResourceGet). Register-CommandStub stands in for it.
    Import-Module "$PSScriptRoot/TestHelpers.psm1" -Force
    Register-CommandStub -Name Install-PSResource -Parameter Name, Version, Repository, Scope -Switch TrustRepository, AcceptLicense, Quiet

    $script:LoadedModulesMocked = $false
    $script:PinnedVersionsInstalled = $false

    # Runs the installer with every install, load and unload call mocked, and returns what it
    # printed. Unless a test mocks Get-Module -ListAvailable itself, nothing is installed yet.
    function Invoke-Installer {
        if (-not $script:LoadedModulesMocked) {
            Mock Get-Module -ParameterFilter { -not $ListAvailable } { }
        }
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
            Should -Invoke Install-PSResource -Times 1 -Exactly -Scope Context -ParameterFilter {
                $Name -eq 'InvokeBuild' -and $Version -eq '5.14.23' -and $Repository -eq 'PSGallery' -and $Scope -eq 'CurrentUser' -and $TrustRepository
            }
            Should -Invoke Install-PSResource -Times 3 -Exactly -Scope Context
        }

        It 'names the install command in its output' {
            $script:Output | Should -Contain 'Installing Pester 5.6.1 with Install-PSResource'
            $script:Output | Should -Contain 'Installing PSScriptAnalyzer 1.23.0 with Install-PSResource'
            $script:Output | Should -Contain 'Installing InvokeBuild 5.14.23 with Install-PSResource'
        }

        It 'loads the pinned versions into the session' {
            Should -Invoke Import-Module -Times 1 -Exactly -Scope Context -ParameterFilter { $Name -eq 'Pester' -and $RequiredVersion -eq '5.6.1' -and $Global }
            Should -Invoke Import-Module -Times 1 -Exactly -Scope Context -ParameterFilter { $Name -eq 'PSScriptAnalyzer' -and $RequiredVersion -eq '1.23.0' -and $Global }
            Should -Invoke Import-Module -Times 1 -Exactly -Scope Context -ParameterFilter { $Name -eq 'InvokeBuild' -and $RequiredVersion -eq '5.14.23' -and $Global }
        }
    }

    Context 'when other versions are already loaded' {
        BeforeAll {
            Mock Get-Command -ParameterFilter { $Name -eq 'Install-PSResource' } { [pscustomobject]@{ Name = 'Install-PSResource' } }
            $script:LoadedModulesMocked = $true
            Mock Get-Module -ParameterFilter { -not $ListAvailable } {
                if ($Name -eq 'Pester') {
                    [pscustomobject]@{ Name = 'Pester'; Version = [version]'5.5.0' }
                    [pscustomobject]@{ Name = 'Pester'; Version = [version]'5.6.1' }
                }
            }
            $script:Output = Invoke-Installer
        }

        AfterAll {
            $script:LoadedModulesMocked = $false
        }

        It 'unloads only loaded versions that differ from the pin' {
            Should -Invoke Remove-Module -Times 1 -Exactly -Scope Context
            Should -Invoke Remove-Module -Times 1 -Exactly -Scope Context -ParameterFilter { $Name -match '5\.5\.0' }
            Should -Invoke Remove-Module -Times 0 -Exactly -Scope Context -ParameterFilter { $Name -match '5\.6\.1' }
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
                    'InvokeBuild' { [pscustomobject]@{ Name = 'InvokeBuild'; Version = [version]'5.14.23' } }
                    default { $null }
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
            $script:Output | Should -Contain 'InvokeBuild 5.14.23 already installed'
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
                        'InvokeBuild' { [pscustomobject]@{ Name = 'InvokeBuild'; Version = [version]'5.14.23' } }
                        default { $null }
                    }
                }
                { Invoke-Installer } | Should -Not -Throw
                Should -Invoke Install-PSResource -Times 0 -Exactly
                Should -Invoke Import-Module -Times 3 -Exactly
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

Describe 'the pins and test paths that .build.ps1 reads' {
    BeforeAll {
        # The build file reads the pins from this installer's parameter defaults, so they live
        # in one place. Only its helper functions are loaded; the build file never runs here.
        $script:BuildRoot = Split-Path -Parent $PSScriptRoot
        . (Get-ScriptFunctionDefinition -Path (Join-Path -Path $script:BuildRoot -ChildPath '.build.ps1') -Name Get-PinnedModuleVersion, Get-TestRunPath)
        $script:TestPath = @()
        $script:Edition = 'Core'
        # The build file names it in camelCase; variable names ignore case.
        $script:DesktopTestPath = @('./Tests/Unit/Desktop.Tests.ps1')
    }

    It 'reads each pinned version from the installer defaults' {
        Get-PinnedModuleVersion -ParameterName 'PesterVersion' | Should -Be '5.6.1'
        Get-PinnedModuleVersion -ParameterName 'ScriptAnalyzerVersion' | Should -Be '1.23.0'
    }

    It 'stops when the installer has no such pin' {
        { Get-PinnedModuleVersion -ParameterName 'NoSuchVersion' } | Should -Throw '*Cannot read the pinned NoSuchVersion default*'
    }

    It 'runs a shard with Tests/Shards.Tests.ps1 first, and the whole suite without one' {
        $script:Shard = 'rest'
        $paths = @(Get-TestRunPath)
        $paths[0] | Should -Be './Tests/Shards.Tests.ps1'
        $paths | Should -Contain './Tests/Install-TestDependencies.Tests.ps1'
        $script:Shard = ''
        @(Get-TestRunPath) | Should -Be @('./Tests')
    }

    It 'stops on a shard that Tests/shards.psd1 does not define' {
        $script:Shard = 'no-such-shard'
        { Get-TestRunPath } | Should -Throw "*Expected one shard named 'no-such-shard'*"
    }

    It 'runs only the Windows PowerShell 5.1 files for Edition Desktop' {
        $script:Shard = 'rest'
        $script:Edition = 'Desktop'
        try {
            @(Get-TestRunPath) | Should -Be @('./Tests/Unit/Desktop.Tests.ps1')
        } finally {
            $script:Edition = 'Core'
        }
    }
}
