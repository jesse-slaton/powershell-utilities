#Requires -Version 5.1
Set-StrictMode -Version 3.0

BeforeDiscovery {
    # pwsh is optional; a host without it skips the child-process refusal test.
    $script:HasPwsh = [bool](Get-Command pwsh -ErrorAction SilentlyContinue)
}
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-CimInstance -Parameter ClassName, Filter, Property
    Register-CommandStub -Name Get-DscResource -Parameter Name
    Register-CommandStub -Name Get-ExecutionPolicy -Switch List
    Register-CommandStub -Name Get-Service -Parameter Name
    Register-CommandStub -Name Get-Stig -Parameter Technology
    Register-CommandStub -Name Invoke-DscResource -Parameter Name, ModuleName, Method, Property
    Register-CommandStub -Name New-StigCheckList -Parameter DscResults, XccdfPath, OutputPath
    Register-CommandStub -Name Test-DscConfiguration -Parameter ReferenceConfiguration, ComputerName
    Register-CommandStub -Name Start-DscConfiguration -Parameter Path, ComputerName -Switch Wait, Force
    Register-CommandStub -Name Install-PSResource -Parameter Name, Version, Scope, Repository -Switch TrustRepository
    Register-CommandStub -Name Install-Module -Parameter Name, RequiredVersion, Scope, Repository -Switch Force
    Register-CommandStub -Name Get-PackageProvider -Parameter Name -Switch ListAvailable
    Register-CommandStub -Name Get-PSRepository -Parameter Name
    Register-CommandStub -Name Get-WindowsFeature -Parameter Name
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    $script:ModuleFolder = Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/DisaStig'
    Import-Module -Name (Join-Path -Path $script:ModuleFolder -ChildPath 'DisaStig.psd1') -Force
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}
AfterAll {
    # The module may already be gone; cleanup must not fail the run.
    Remove-Module -Name DisaStig -Force -ErrorAction SilentlyContinue
    Remove-CommandStub -Name Get-CimInstance, Get-DscResource, Get-ExecutionPolicy, Get-Service, Get-Stig, Invoke-DscResource, New-StigCheckList, Test-DscConfiguration, Start-DscConfiguration, Install-PSResource, Install-Module, Get-PackageProvider, Get-PSRepository, Get-WindowsFeature
}

Describe 'Invoke-PowerStigAudit source' {
    It 'parses with no syntax errors under the running PowerShell parser' {
        $tokens = $null; $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
        @($errors).Count | Should -Be 0
    }
    It 'declares the Windows PowerShell 5.1 Desktop requirements' {
        $text = Get-Content -LiteralPath $script:ScriptPath -Raw
        $text | Should -Match '(?m)^#Requires -Version 5\.1\s*$'
        $text | Should -Match '(?m)^#Requires -PSEdition Desktop\s*$'
    }
    It 'never invokes a configuration-applying DSC command and calls Invoke-DscResource only with Method Get' {
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
        $commands = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ })
        foreach ($name in 'Start-DscConfiguration', 'Set-DscLocalConfigurationManager', 'Restore-DscConfiguration', 'Publish-DscConfiguration', 'Remove-DscConfigurationDocument', 'Invoke-CimMethod', 'Set-ExecutionPolicy') {
            $commands | Should -Not -Contain $name
        }
        $commands | Should -Contain 'Test-DscConfiguration'
        $commands | Should -Contain 'Invoke-DscResource'
        $invokes = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Invoke-DscResource' }, $true))
        foreach ($invoke in $invokes) {
            $invoke.Extent.Text | Should -Match '-Method\s+Get\b'
            $invoke.Extent.Text | Should -Not -Match '-Method\s+(Set|Test)\b'
        }
        (Get-Content -LiteralPath $script:ScriptPath -Raw) | Should -Not -Match '-Method\s+(Set|Test)\b'
    }
    It 'imports the DisaStig manifest from the repository with -ErrorAction Stop' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $imports = @()
        foreach ($command in $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Import-Module' }, $true)) {
            $parent = $command.Parent
            while ($parent -and $parent -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $parent = $parent.Parent }
            if (-not $parent) { $imports += $command }
        }
        # The other top-level import is RemoteTarget, on the remote path.
        $imports = @($imports | Where-Object { $_.Extent.Text -like '*DisaStig*' })
        $imports.Count | Should -Be 1
        $elements = @($imports[0].CommandElements)
        $errorAction = [array]::FindIndex($elements, [Predicate[object]] { param($e) $e -is [System.Management.Automation.Language.CommandParameterAst] -and $e.ParameterName -eq 'ErrorAction' })
        $errorAction | Should -BeGreaterThan 0
        $elements[$errorAction + 1].Extent.Text | Should -Be 'Stop'
        $join = @($imports[0].FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Join-Path' }, $true))
        $join.Count | Should -Be 1
        $joinElements = @($join[0].CommandElements)
        $pathIndex = [array]::FindIndex($joinElements, [Predicate[object]] { param($e) $e -is [System.Management.Automation.Language.CommandParameterAst] -and $e.ParameterName -eq 'Path' })
        $joinElements[$pathIndex + 1].Extent.Text | Should -Be '$PSScriptRoot'
        $childIndex = [array]::FindIndex($joinElements, [Predicate[object]] { param($e) $e -is [System.Management.Automation.Language.CommandParameterAst] -and $e.ParameterName -eq 'ChildPath' })
        $childIndex | Should -BeGreaterThan 0
        $childPath = $joinElements[$childIndex + 1].Value
        $resolved = Join-Path -Path (Split-Path -Parent $script:ScriptPath) -ChildPath $childPath
        Test-Path -LiteralPath $resolved -PathType Leaf | Should -BeTrue
        Split-Path -Leaf $resolved | Should -Be 'DisaStig.psd1'
    }
    It 'keeps the DisaStig module free of configuration-applying DSC commands' {
        foreach ($file in @(Get-ChildItem -LiteralPath $script:ModuleFolder -Recurse -Include '*.ps1', '*.psm1' -File)) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            $commands = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ })
            foreach ($name in 'Start-DscConfiguration', 'Set-DscLocalConfigurationManager', 'Restore-DscConfiguration', 'Publish-DscConfiguration', 'Remove-DscConfigurationDocument', 'Invoke-CimMethod', 'Set-ExecutionPolicy', 'Invoke-DscResource') {
                $commands | Should -Not -Contain $name -Because "$($file.Name) must not apply configuration"
            }
        }
    }
}

Describe 'Test-StigAuditHost' {
    It 'accepts Windows PowerShell 5.1 Desktop' {
        { Test-StigAuditHost -Edition 'Desktop' -PSVersion ([version]'5.1.19041.1') -Is64BitOperatingSystem $true -Is64BitProcess $true } | Should -Not -Throw
    }
    It 'refuses PowerShell 7 Core with an error naming Windows PowerShell 5.1 Desktop' {
        { Test-StigAuditHost -Edition 'Core' -PSVersion ([version]'7.4.0') } | Should -Throw '*Windows PowerShell 5.1 (Desktop edition)*'
    }
    It 'refuses a 32-bit process on 64-bit Windows with an error naming 64-bit Windows PowerShell 5.1' {
        { Test-StigAuditHost -Edition 'Desktop' -PSVersion ([version]'5.1.19041.1') -Is64BitOperatingSystem $true -Is64BitProcess $false } | Should -Throw '*64-bit Windows PowerShell 5.1*'
    }
    It 'refuses to run in a PowerShell 7 process' -Skip:(-not $script:HasPwsh) {
        $previous = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        try {
            $output = & pwsh -NoProfile -File $script:ScriptPath -OutputPath (Join-Path -Path $TestDrive -ChildPath 'never.json') 2>&1 | Out-String
            $exitCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $previous
        }
        $exitCode | Should -Not -Be 0
        $output | Should -Match 'Desktop'
    }
}

Describe 'Resolve-StigAuditTarget' {
    It 'maps <Name> to its PowerSTIG target' -ForEach @(
        @{ Name = 'Windows 11'; Caption = 'Microsoft Windows 11 Enterprise'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; DomainRole = 1; Technology = 'WindowsClient'; OsVersion = '11'; OsRole = ''; Benchmark = 'Windows 11 STIG' }
        @{ Name = 'Windows 10'; Caption = 'Microsoft Windows 10 Pro'; Version = '10.0.19045'; BuildNumber = 19045; ProductType = 1; DomainRole = 1; Technology = 'WindowsClient'; OsVersion = '10'; OsRole = ''; Benchmark = 'Windows 10 STIG' }
        @{ Name = 'Server 2016 MS'; Caption = 'Microsoft Windows Server 2016 Standard'; Version = '10.0.14393'; BuildNumber = 14393; ProductType = 3; DomainRole = 3; Technology = 'WindowsServer'; OsVersion = '2016'; OsRole = 'MS'; Benchmark = 'Windows Server 2016 MS STIG' }
        @{ Name = 'Server 2019 DC'; Caption = 'Microsoft Windows Server 2019 Datacenter'; Version = '10.0.17763'; BuildNumber = 17763; ProductType = 3; DomainRole = 5; Technology = 'WindowsServer'; OsVersion = '2019'; OsRole = 'DC'; Benchmark = 'Windows Server 2019 DC STIG' }
        @{ Name = 'Server 2022 MS'; Caption = 'Microsoft Windows Server 2022 Standard'; Version = '10.0.20348'; BuildNumber = 20348; ProductType = 3; DomainRole = 3; Technology = 'WindowsServer'; OsVersion = '2022'; OsRole = 'MS'; Benchmark = 'Windows Server 2022 MS STIG' }
        @{ Name = 'Server 2025 DC'; Caption = 'Microsoft Windows Server 2025 Standard'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 2; DomainRole = 4; Technology = 'WindowsServer'; OsVersion = '2025'; OsRole = 'DC'; Benchmark = 'Windows Server 2025 DC STIG' }
    ) {
        $target = Resolve-StigAuditTarget -Caption $Caption -Version $Version -BuildNumber $BuildNumber -ProductType $ProductType -DomainRole $DomainRole
        foreach ($pair in @(@('Technology', $Technology), @('OsVersion', $OsVersion), @('OsRole', $OsRole), @('Benchmark', $Benchmark))) { $target.($pair[0]) | Should -Be $pair[1] }
    }
    It 'refuses <Name> with a clear error instead of using the nearest STIG' -ForEach @(
        @{ Name = 'Windows 8.1'; Caption = 'Microsoft Windows 8.1 Pro'; Version = '6.3.9600'; BuildNumber = 9600; ProductType = 1; DomainRole = 1 }
        @{ Name = 'Windows Server 2012 R2'; Caption = 'Microsoft Windows Server 2012 R2 Standard'; Version = '6.3.9600'; BuildNumber = 9600; ProductType = 3; DomainRole = 3 }
    ) {
        $message = ''
        try { Resolve-StigAuditTarget -Caption $Caption -Version $Version -BuildNumber $BuildNumber -ProductType $ProductType -DomainRole $DomainRole } catch { $message = $_.Exception.Message }
        $message | Should -Match ([regex]::Escape($Caption))
        $message | Should -Match ([string]$BuildNumber)
        $message | Should -Match 'Windows Server 2025'
    }
    It 'refuses <Name> instead of choosing a server STIG' -ForEach @(
        @{ Name = 'Windows 11 multi-session SKU 175'; Caption = 'Microsoft Windows 11 Enterprise multi-session'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 3; DomainRole = 1; OperatingSystemSKU = 175 }
        @{ Name = 'Windows 11 multi-session caption'; Caption = 'Microsoft Windows 11 Enterprise multi-session'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 2; DomainRole = 1; OperatingSystemSKU = 0 }
        @{ Name = 'Windows 10 multi-session caption'; Caption = 'Microsoft Windows 10 Enterprise multi-session'; Version = '10.0.19045'; BuildNumber = 19045; ProductType = 3; DomainRole = 3; OperatingSystemSKU = 0 }
    ) {
        { Resolve-StigAuditTarget -Caption $Caption -Version $Version -BuildNumber $BuildNumber -ProductType $ProductType -DomainRole $DomainRole -OperatingSystemSKU $OperatingSystemSKU } | Should -Throw '*multi-session*'
    }
}

Describe 'Select-StigRelease' {
    BeforeEach {
        Mock Get-Stig -ModuleName DisaStig {
            @(
                [pscustomobject]@{ TechnologyVersion = '11'; TechnologyRole = ''; Version = [version]'2.6' }
                [pscustomobject]@{ TechnologyVersion = '11'; TechnologyRole = ''; Version = [version]'2.7' }
                [pscustomobject]@{ TechnologyVersion = '2025'; TechnologyRole = 'DC'; Version = [version]'1.1' }
                [pscustomobject]@{ TechnologyVersion = '2025'; TechnologyRole = 'MS'; Version = [version]'1.0' }
            )
        }
    }
    It 'selects the highest version for the exact OS and role' {
        Select-StigRelease -Technology 'WindowsClient' -OsVersion '11' -OsRole '' | Should -Be '2.7'
        Select-StigRelease -Technology 'WindowsServer' -OsVersion '2025' -OsRole 'DC' | Should -Be '1.1'
    }
    It 'refuses an OS or role with no exact STIG data and does not use another version' {
        { Select-StigRelease -Technology 'WindowsClient' -OsVersion '9' -OsRole '' } | Should -Throw '*no STIG data*'
        { Select-StigRelease -Technology 'WindowsServer' -OsVersion '2025' -OsRole 'XX' } | Should -Throw '*no STIG data*'
    }
}

Describe 'Get-StigRequiredModule' {
    It 'returns the 14 PowerSTIG 4.30.0 manifest RequiredModules and not the package-level VMware dependency' {
        $required = @(InModuleScope DisaStig { Get-StigRequiredModule })
        $required.Count | Should -Be 14
        @($required | Where-Object { $_.Name -eq 'Vmware.vSphereDsc' }).Count | Should -Be 0
        @($required | Where-Object { $_.Name -eq 'CertificateDsc' }).Version | Should -Be '5.0.0'
    }
}

Describe 'Get-StigMissingPrerequisite' {
    BeforeAll {
        $script:PreviousProgramFiles = $env:ProgramFiles
    }
    AfterAll {
        $env:ProgramFiles = $script:PreviousProgramFiles
    }
    BeforeEach {
        $script:ProgramFiles = Join-Path -Path $TestDrive -ChildPath 'ProgramFiles'
        $script:ModuleRoot = Join-Path -Path $script:ProgramFiles -ChildPath 'WindowsPowerShell/Modules'
        $env:ProgramFiles = $script:ProgramFiles
        $script:Elevated = $true
        $script:WinRmStatus = 'Running'
        $script:WinRmError = $false
        $script:PowerStigVersions = @([version]'4.30.0')
        $script:PowerStigModuleBases = @{}
        $script:ExtraPowerStigBases = @()
        $script:InstalledModules = @{}
        $script:ModuleBaseOverrides = @{}
        $script:MachinePolicies = @(
            [pscustomobject]@{ Scope = 'MachinePolicy'; ExecutionPolicy = 'Undefined' }
            [pscustomobject]@{ Scope = 'UserPolicy'; ExecutionPolicy = 'Undefined' }
            [pscustomobject]@{ Scope = 'Process'; ExecutionPolicy = 'Undefined' }
            [pscustomobject]@{ Scope = 'CurrentUser'; ExecutionPolicy = 'Undefined' }
            [pscustomobject]@{ Scope = 'LocalMachine'; ExecutionPolicy = 'RemoteSigned' }
        )
        foreach ($item in (InModuleScope DisaStig { Get-StigRequiredModule })) { $script:InstalledModules[$item.Name] = [version]$item.Version }
        Mock Test-StigAuditElevated -ModuleName DisaStig { $script:Elevated }
        Mock Get-ExecutionPolicy -ModuleName DisaStig { $script:MachinePolicies }
        Mock Get-CimInstance -ModuleName DisaStig { throw 'must not be called when a machine policy is defined' }
        Mock Get-Service -ModuleName DisaStig { if ($script:WinRmError) { throw 'not found' }; [pscustomobject]@{ Status = $script:WinRmStatus } } -ParameterFilter { $Name -eq 'WinRM' }
        Mock Get-Module -ModuleName DisaStig {
            if ($Name -eq 'PowerSTIG') {
                foreach ($extra in $script:ExtraPowerStigBases) { [pscustomobject]@{ Name = 'PowerSTIG'; Version = [version]'4.30.0'; ModuleBase = $extra } }
                foreach ($v in $script:PowerStigVersions) {
                    $base = Join-Path -Path (Join-Path -Path $script:ModuleRoot -ChildPath 'PowerSTIG') -ChildPath $v.ToString()
                    if ($script:PowerStigModuleBases.ContainsKey($v.ToString())) { $base = $script:PowerStigModuleBases[$v.ToString()] }
                    [pscustomobject]@{ Name = 'PowerSTIG'; Version = $v; ModuleBase = $base }
                }
                return
            }
            if ($script:InstalledModules.ContainsKey([string]$Name)) {
                foreach ($v in @($script:InstalledModules[[string]$Name])) {
                    $key = '{0}|{1}' -f ([string]$Name), $v.ToString()
                    $base = Join-Path -Path (Join-Path -Path $script:ModuleRoot -ChildPath ([string]$Name)) -ChildPath $v.ToString()
                    if ($script:ModuleBaseOverrides.ContainsKey($key)) { $base = $script:ModuleBaseOverrides[$key] }
                    [pscustomobject]@{ Name = [string]$Name; Version = $v; ModuleBase = $base }
                }
            }
        } -ParameterFilter { $ListAvailable }
    }
    It 'returns nothing when every prerequisite is present at its exact version in the WindowsPowerShell Modules folder' {
        @(Get-StigMissingPrerequisite).Count | Should -Be 0
    }
    It 'rejects a required module when only a newer version is installed' {
        $script:InstalledModules['CertificateDsc'] = [version]'6.0.0'
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'CertificateDsc 5\.0\.0 \(found: 6\.0\.0\)'
    }
    It 'accepts a required module at its exact version in place, ignoring path case, and rejects a copy outside' {
        $script:ModuleBaseOverrides['CertificateDsc|5.0.0'] = (Join-Path -Path (Join-Path -Path $script:ModuleRoot -ChildPath 'CertificateDsc') -ChildPath '5.0.0').ToUpperInvariant()
        @(Get-StigMissingPrerequisite).Count | Should -Be 0
        $script:ModuleBaseOverrides['nx|1.0'] = Join-Path -Path $TestDrive -ChildPath 'OtherModules/nx/1.0'
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'nx 1\.0 \(found outside'
    }
    It 'rejects an exact required version outside the WindowsPowerShell Modules folder and names its path' {
        $outside = Join-Path -Path $TestDrive -ChildPath 'OtherModules/CertificateDsc/5.0.0'
        $script:ModuleBaseOverrides['CertificateDsc|5.0.0'] = $outside
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'CertificateDsc 5\.0\.0 \(found outside .*: .*OtherModules.*CertificateDsc.*5\.0\.0\)'
        $text | Should -Match ([regex]::Escape($outside))
    }
    It 'does not treat a sibling folder whose name starts with Modules as the module folder' {
        $sibling = Join-Path -Path $script:ProgramFiles -ChildPath 'WindowsPowerShell/Modules2/CertificateDsc/5.0.0'
        $script:ModuleBaseOverrides['CertificateDsc|5.0.0'] = $sibling
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'CertificateDsc 5\.0\.0 \(found outside'
        $text | Should -Match ([regex]::Escape($sibling))
    }
    It 'does not let a path with .. segments climb out of the module folder' {
        $climb = Join-Path -Path $script:ModuleRoot -ChildPath '../../../Elsewhere/CertificateDsc/5.0.0'
        $script:ModuleBaseOverrides['CertificateDsc|5.0.0'] = $climb
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'CertificateDsc 5\.0\.0 \(found outside'
    }
    It 'accepts exact and newer versions installed together and still rejects newer-only' {
        $script:InstalledModules['CertificateDsc'] = @([version]'5.0.0', [version]'6.0.0')
        @(Get-StigMissingPrerequisite).Count | Should -Be 0
        $script:InstalledModules['CertificateDsc'] = @([version]'6.0.0')
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'CertificateDsc 5\.0\.0 \(found: 6\.0\.0\)'
    }
    It 'rejects PowerSTIG 4.30.0 installed outside the WindowsPowerShell Modules folder' {
        $outside = Join-Path -Path $TestDrive -ChildPath 'OtherModules/PowerSTIG/4.30.0'
        $script:PowerStigModuleBases['4.30.0'] = $outside
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'PowerSTIG 4\.30\.0 \(found outside .*PowerSTIG.*4\.30\.0\)'
        $text | Should -Match ([regex]::Escape($outside))
    }
    It 'rejects a second PowerSTIG 4.30.0 copy outside the WindowsPowerShell Modules folder even when the machine-wide copy is present' {
        $perUser = Join-Path -Path $TestDrive -ChildPath 'Users/me/Documents/WindowsPowerShell/Modules/PowerSTIG/4.30.0'
        $script:ExtraPowerStigBases = @($perUser)
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'PowerSTIG 4\.30\.0 only in .*another copy is at'
        $text | Should -Match ([regex]::Escape($perUser))
    }
    It 'names missing elevation, WinRM, PowerSTIG, and absent or wrong-version required modules' {
        $script:Elevated = $false
        $script:WinRmError = $true
        $script:PowerStigVersions = @([version]'4.29.0')
        $script:InstalledModules['AccessControlDsc'] = [version]'1.4.2'
        $script:InstalledModules.Remove('nx')
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'Administrator elevation'
        $text | Should -Match 'WinRM service \(not installed\)'
        $text | Should -Match 'PowerSTIG 4\.30\.0 \(found: 4\.29\.0\)'
        $text | Should -Match 'AccessControlDsc 1\.4\.3 \(found: 1\.4\.2\)'
        $text | Should -Match 'nx 1\.0 \(not installed\)'
    }
    It 'reports a stopped WinRM service' {
        $script:WinRmStatus = 'Stopped'
        (@(Get-StigMissingPrerequisite) -join '; ') | Should -Match 'WinRM service \(status Stopped\)'
    }
    It 'reports a <Policy> LocalMachine policy as missing with the LocalMachine fix command' -ForEach @(
        @{ Policy = 'Restricted' }
        @{ Policy = 'AllSigned' }
    ) {
        $script:MachinePolicies = @(
            [pscustomobject]@{ Scope = 'MachinePolicy'; ExecutionPolicy = 'Undefined' }
            [pscustomobject]@{ Scope = 'Process'; ExecutionPolicy = 'Bypass' }
            [pscustomobject]@{ Scope = 'CurrentUser'; ExecutionPolicy = 'Bypass' }
            [pscustomobject]@{ Scope = 'LocalMachine'; ExecutionPolicy = $Policy }
        )
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match "Machine execution policy $Policy \(LocalMachine\)"
        $text | Should -Match ([regex]::Escape('Set-ExecutionPolicy -Scope LocalMachine RemoteSigned'))
    }
    It 'reports a MachinePolicy Group Policy restriction and says LocalMachine cannot override it' {
        $script:MachinePolicies = @(
            [pscustomobject]@{ Scope = 'MachinePolicy'; ExecutionPolicy = 'AllSigned' }
            [pscustomobject]@{ Scope = 'LocalMachine'; ExecutionPolicy = 'RemoteSigned' }
        )
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'Machine execution policy AllSigned \(MachinePolicy Group Policy\)'
        $text | Should -Match 'cannot override Group Policy'
        $text | Should -Not -Match ([regex]::Escape('Set-ExecutionPolicy -Scope LocalMachine RemoteSigned'))
    }
    It 'uses MachinePolicy before LocalMachine so a RemoteSigned MachinePolicy overrides a Restricted LocalMachine' {
        $script:MachinePolicies = @(
            [pscustomobject]@{ Scope = 'MachinePolicy'; ExecutionPolicy = 'RemoteSigned' }
            [pscustomobject]@{ Scope = 'LocalMachine'; ExecutionPolicy = 'Restricted' }
        )
        @(Get-StigMissingPrerequisite).Count | Should -Be 0
    }
    It 'treats both machine scopes unset as <Name>' -ForEach @(
        @{ Name = 'Restricted on a client'; ProductType = 1; HasFinding = $true }
        @{ Name = 'RemoteSigned on a domain controller'; ProductType = 2; HasFinding = $false }
        @{ Name = 'RemoteSigned on a server'; ProductType = 3; HasFinding = $false }
    ) {
        $script:MachinePolicies = @(
            [pscustomobject]@{ Scope = 'MachinePolicy'; ExecutionPolicy = 'Undefined' }
            [pscustomobject]@{ Scope = 'Process'; ExecutionPolicy = 'Bypass' }
            [pscustomobject]@{ Scope = 'CurrentUser'; ExecutionPolicy = 'Bypass' }
            [pscustomobject]@{ Scope = 'LocalMachine'; ExecutionPolicy = 'Undefined' }
        )
        $script:ProductType = $ProductType
        Mock Get-CimInstance -ModuleName DisaStig { [pscustomobject]@{ ProductType = $script:ProductType } } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
        $text = @(Get-StigMissingPrerequisite) -join '; '
        if ($HasFinding) {
            $text | Should -Match 'Machine execution policy Restricted \(Windows default\)'
            $text | Should -Match ([regex]::Escape('Set-ExecutionPolicy -Scope LocalMachine RemoteSigned'))
        } else {
            $text | Should -Not -Match 'Machine execution policy'
        }
    }
    It 'reports that the machine execution policy could not be determined when the lookup fails' {
        Mock Get-ExecutionPolicy -ModuleName DisaStig { throw 'policy lookup failed' }
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'Machine execution policy \(could not be determined: policy lookup failed\)'
    }
    It 'reports that the machine execution policy could not be determined when the Windows default lookup fails' {
        $script:MachinePolicies = @(
            [pscustomobject]@{ Scope = 'MachinePolicy'; ExecutionPolicy = 'Undefined' }
            [pscustomobject]@{ Scope = 'LocalMachine'; ExecutionPolicy = 'Undefined' }
        )
        Mock Get-CimInstance -ModuleName DisaStig { throw 'cim failed' } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'Machine execution policy \(could not be determined: cim failed\)'
    }
    It 'reports that the machine execution policy could not be determined for an unknown ProductType' {
        $script:MachinePolicies = @(
            [pscustomobject]@{ Scope = 'MachinePolicy'; ExecutionPolicy = 'Undefined' }
            [pscustomobject]@{ Scope = 'LocalMachine'; ExecutionPolicy = 'Undefined' }
        )
        Mock Get-CimInstance -ModuleName DisaStig { [pscustomobject]@{ ProductType = 4 } } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'Machine execution policy \(could not be determined: Unsupported Windows ProductType 4\.\)'
    }
    It 'treats a LocalMachine policy of Default like Undefined and uses the Windows default' {
        $script:MachinePolicies = @(
            [pscustomobject]@{ Scope = 'MachinePolicy'; ExecutionPolicy = 'Undefined' }
            [pscustomobject]@{ Scope = 'LocalMachine'; ExecutionPolicy = 'Default' }
        )
        Mock Get-CimInstance -ModuleName DisaStig { [pscustomobject]@{ ProductType = 1 } } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'Machine execution policy Restricted \(Windows default\)'
    }
    It 'treats a MachinePolicy policy of Default like Undefined and uses LocalMachine' {
        $script:MachinePolicies = @(
            [pscustomobject]@{ Scope = 'MachinePolicy'; ExecutionPolicy = 'Default' }
            [pscustomobject]@{ Scope = 'LocalMachine'; ExecutionPolicy = 'RemoteSigned' }
        )
        @(Get-StigMissingPrerequisite).Count | Should -Be 0
    }
    It 'reports an unknown machine policy instead of passing' {
        $script:MachinePolicies = @(
            [pscustomobject]@{ Scope = 'MachinePolicy'; ExecutionPolicy = 'Undefined' }
            [pscustomobject]@{ Scope = 'LocalMachine'; ExecutionPolicy = 'RemoteSignedish' }
        )
        $text = @(Get-StigMissingPrerequisite) -join '; '
        $text | Should -Match 'Machine execution policy RemoteSignedish \(LocalMachine\)'
    }
    It 'accepts only RemoteSigned, Unrestricted, and Bypass at LocalMachine' -ForEach @(
        @{ Policy = 'RemoteSigned' }
        @{ Policy = 'Unrestricted' }
        @{ Policy = 'Bypass' }
    ) {
        $script:MachinePolicies = @(
            [pscustomobject]@{ Scope = 'MachinePolicy'; ExecutionPolicy = 'Undefined' }
            [pscustomobject]@{ Scope = 'LocalMachine'; ExecutionPolicy = $Policy }
        )
        @(Get-StigMissingPrerequisite).Count | Should -Be 0
    }
}

Describe 'Get-StigPrerequisiteLogFolder' {
    BeforeEach {
        $script:EnvironmentValues = @{}
        $script:SystemIdentity = $false
        Mock Get-StigEnvironmentVariable -ModuleName DisaStig {
            $key = "$Target/$Name"
            if ($script:EnvironmentValues.ContainsKey($key)) { $script:EnvironmentValues[$key] } else { $null }
        }
        Mock Test-StigSystemIdentity -ModuleName DisaStig { $script:SystemIdentity }
    }
    It 'returns the machine SUPPORT_LOGS_PATH when set' {
        $script:EnvironmentValues['Machine/SUPPORT_LOGS_PATH'] = 'D:\SupportLogs'
        $script:EnvironmentValues['Process/TEMP'] = 'C:\Users\me\Temp'
        InModuleScope DisaStig { Get-StigPrerequisiteLogFolder } | Should -Be 'D:\SupportLogs'
    }
    It 'ignores a blank machine SUPPORT_LOGS_PATH and returns the user TEMP for an ordinary user' {
        $script:EnvironmentValues['Machine/SUPPORT_LOGS_PATH'] = '  '
        $script:EnvironmentValues['Process/TEMP'] = 'C:\Users\me\Temp'
        InModuleScope DisaStig { Get-StigPrerequisiteLogFolder } | Should -Be 'C:\Users\me\Temp'
    }
    It 'returns the machine TEMP under SYSTEM, never the process TEMP' {
        $script:SystemIdentity = $true
        $script:EnvironmentValues['Machine/TEMP'] = 'C:\Windows\Temp'
        $script:EnvironmentValues['Process/TEMP'] = 'C:\Windows\system32\config\systemprofile\AppData\Local\Temp'
        InModuleScope DisaStig { Get-StigPrerequisiteLogFolder } | Should -Be 'C:\Windows\Temp'
    }
    It 'throws under SYSTEM when the machine TEMP is missing' {
        $script:SystemIdentity = $true
        { InModuleScope DisaStig { Get-StigPrerequisiteLogFolder } } | Should -Throw '*machine TEMP*'
    }
}

Describe 'Write-StigPrerequisiteLog' {
    It 'creates the logs folder and appends a timestamped plain-ASCII entry' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'support-logs/nested'
        Mock Get-StigPrerequisiteLogFolder -ModuleName DisaStig { $folder }
        InModuleScope DisaStig { Write-StigPrerequisiteLog -Message 'Installed PowerSTIG 4.30.0 with Install-PSResource.' }
        $file = Join-Path -Path $folder -ChildPath 'Invoke-PowerStigAudit.log'
        Test-Path -LiteralPath $file -PathType Leaf | Should -BeTrue
        [System.IO.File]::ReadAllText($file) | Should -Match '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}[+-]\d{2}:\d{2} \[INFO\] DisaStig Installed PowerSTIG 4\.30\.0 with Install-PSResource\.'
    }
    It 'warns and does not throw when the log cannot be written' {
        Mock Get-StigPrerequisiteLogFolder -ModuleName DisaStig { throw 'no logs folder' }
        $output = InModuleScope DisaStig { Write-StigPrerequisiteLog -Message 'Installed PowerSTIG 4.30.0.' 3>&1 }
        ($output | Out-String) | Should -Match 'Could not write the PowerSTIG prerequisite install log'
    }
}

Describe 'Get-StigMissingModule' {
    BeforeAll { $script:PreviousProgramFiles = $env:ProgramFiles }
    AfterAll { $env:ProgramFiles = $script:PreviousProgramFiles }
    BeforeEach {
        $env:ProgramFiles = Join-Path -Path $TestDrive -ChildPath 'ProgramFiles'
        $script:ModuleRoot = Join-Path -Path $env:ProgramFiles -ChildPath 'WindowsPowerShell/Modules'
        $script:PowerStigVersions = @([version]'4.30.0')
        $script:InstalledModules = @{}
        $script:ModuleBaseOverrides = @{}
        foreach ($item in (InModuleScope DisaStig { Get-StigRequiredModule })) { $script:InstalledModules[$item.Name] = [version]$item.Version }
        Mock Get-Module -ModuleName DisaStig {
            if ($Name -eq 'PowerSTIG') {
                foreach ($v in $script:PowerStigVersions) {
                    [pscustomobject]@{ Name = 'PowerSTIG'; Version = $v; ModuleBase = (Join-Path -Path (Join-Path -Path $script:ModuleRoot -ChildPath 'PowerSTIG') -ChildPath $v.ToString()) }
                }
                return
            }
            if ($script:InstalledModules.ContainsKey([string]$Name)) {
                foreach ($v in @($script:InstalledModules[[string]$Name])) {
                    $key = '{0}|{1}' -f ([string]$Name), $v.ToString()
                    $base = Join-Path -Path (Join-Path -Path $script:ModuleRoot -ChildPath ([string]$Name)) -ChildPath $v.ToString()
                    if ($script:ModuleBaseOverrides.ContainsKey($key)) { $base = $script:ModuleBaseOverrides[$key] }
                    [pscustomobject]@{ Name = [string]$Name; Version = $v; ModuleBase = $base }
                }
            }
        } -ParameterFilter { $ListAvailable }
    }
    It 'returns nothing when PowerSTIG and every required module are present at their exact versions' {
        @(InModuleScope DisaStig { Get-StigMissingModule }).Count | Should -Be 0
    }
    It 'returns PowerSTIG and a required module with their exact versions when they are missing or at the wrong version' {
        $script:PowerStigVersions = @([version]'4.29.0')
        $script:InstalledModules['CertificateDsc'] = [version]'6.0.0'
        $missing = @(InModuleScope DisaStig { Get-StigMissingModule })
        $missing.Count | Should -Be 2
        ($missing | Where-Object { $_.Name -eq 'PowerSTIG' }).Version | Should -Be '4.30.0'
        ($missing | Where-Object { $_.Name -eq 'CertificateDsc' }).Version | Should -Be '5.0.0'
    }
    It 'treats an exact version outside the machine module folder as missing' {
        $script:ModuleBaseOverrides['CertificateDsc|5.0.0'] = Join-Path -Path $TestDrive -ChildPath 'Other/CertificateDsc/5.0.0'
        $missing = @(InModuleScope DisaStig { Get-StigMissingModule })
        ($missing | Where-Object { $_.Name -eq 'CertificateDsc' }).Version | Should -Be '5.0.0'
    }
}

Describe 'Invoke-StigModuleInstall' {
    BeforeEach {
        $script:PsResourceGetPresent = $true
        $script:PowerShellGetPresent = $true
        $script:NuGetPresent = $true
        $script:NuGetVersion = [version]'2.8.5.201'
        $script:RepositoryMissing = $false
        $script:PsResourceArgs = $null
        $script:ModuleArgs = $null
        $script:PsResourceRepositoryName = $null
        $script:RepositoryNameChecked = $null
        Mock Get-Command -ModuleName DisaStig {
            if ($Name -eq 'Install-PSResource') { if ($script:PsResourceGetPresent) { [pscustomobject]@{ Name = 'Install-PSResource' } } }
            elseif ($Name -eq 'Install-Module') { if ($script:PowerShellGetPresent) { [pscustomobject]@{ Name = 'Install-Module' } } }
        }
        Mock Get-PackageProvider -ModuleName DisaStig { if ($script:NuGetPresent) { [pscustomobject]@{ Name = 'NuGet'; Version = $script:NuGetVersion } } } -ParameterFilter { $ListAvailable -and $Name -eq 'NuGet' }
        Mock Get-PSRepository -ModuleName DisaStig { $script:RepositoryNameChecked = $Name; if ($script:RepositoryMissing) { throw "repository '$Name' was not found" }; [pscustomobject]@{ Name = $Name } }
        Mock Install-PSResource -ModuleName DisaStig { $script:PsResourceArgs = @{ Name = $Name; Version = $Version; Scope = $Scope; Repository = $Repository; TrustRepository = [bool]$TrustRepository } }
        Mock Install-Module -ModuleName DisaStig { $script:ModuleArgs = @{ Name = $Name; RequiredVersion = $RequiredVersion; Scope = $Scope; Repository = $Repository; Force = [bool]$Force } }
        Mock Write-StigPrerequisiteLog -ModuleName DisaStig { }
    }
    It 'installs with Install-PSResource for all users when PSResourceGet is present, without a source' {
        InModuleScope DisaStig { Invoke-StigModuleInstall -Name 'PowerSTIG' -Version '4.30.0' }
        $script:PsResourceArgs.Name | Should -Be 'PowerSTIG'
        $script:PsResourceArgs.Version | Should -Be '4.30.0'
        $script:PsResourceArgs.Scope | Should -Be 'AllUsers'
        $script:PsResourceArgs.TrustRepository | Should -BeTrue
        $script:PsResourceArgs.Repository | Should -Be 'PSGallery'
        Should -Invoke Install-Module -ModuleName DisaStig -Times 0 -Exactly
        Should -Invoke Write-StigPrerequisiteLog -ModuleName DisaStig -Times 1 -Exactly -ParameterFilter { $Message -like '*PowerSTIG*4.30.0*Install-PSResource*' }
    }
    It 'passes -Source to Install-PSResource as -Repository' {
        InModuleScope DisaStig { Invoke-StigModuleInstall -Name 'PowerSTIG' -Version '4.30.0' -Source 'LocalPsRepo' }
        $script:PsResourceArgs.Repository | Should -Be 'LocalPsRepo'
        Should -Invoke Install-Module -ModuleName DisaStig -Times 0 -Exactly
    }
    It 'falls back to Install-Module with -RequiredVersion and PSGallery when PSResourceGet is absent' {
        $script:PsResourceGetPresent = $false
        InModuleScope DisaStig { Invoke-StigModuleInstall -Name 'CertificateDsc' -Version '5.0.0' }
        $script:ModuleArgs.Name | Should -Be 'CertificateDsc'
        $script:ModuleArgs.RequiredVersion | Should -Be '5.0.0'
        $script:ModuleArgs.Scope | Should -Be 'AllUsers'
        $script:ModuleArgs.Repository | Should -Be 'PSGallery'
        $script:ModuleArgs.Force | Should -BeTrue
        $script:RepositoryNameChecked | Should -Be 'PSGallery'
        Should -Invoke Get-PackageProvider -ModuleName DisaStig -Times 1 -Exactly
        Should -Invoke Install-PSResource -ModuleName DisaStig -Times 0 -Exactly
    }
    It 'falls back to Install-Module with -RequiredVersion when PSResourceGet is absent, honoring -Source' {
        $script:PsResourceGetPresent = $false
        InModuleScope DisaStig { Invoke-StigModuleInstall -Name 'CertificateDsc' -Version '5.0.0' -Source 'LocalPsRepo' }
        $script:ModuleArgs.Name | Should -Be 'CertificateDsc'
        $script:ModuleArgs.RequiredVersion | Should -Be '5.0.0'
        $script:ModuleArgs.Scope | Should -Be 'AllUsers'
        $script:ModuleArgs.Repository | Should -Be 'LocalPsRepo'
        $script:ModuleArgs.Force | Should -BeTrue
        $script:RepositoryNameChecked | Should -Be 'LocalPsRepo'
        Should -Invoke Install-PSResource -ModuleName DisaStig -Times 0 -Exactly
    }
    It 'throws naming both installers when neither is available' {
        $script:PsResourceGetPresent = $false
        $script:PowerShellGetPresent = $false
        { InModuleScope DisaStig { Invoke-StigModuleInstall -Name 'PowerSTIG' -Version '4.30.0' } } | Should -Throw '*both unavailable*'
    }
    It 'throws noninteractively when the Install-Module fallback lacks the NuGet provider' {
        $script:PsResourceGetPresent = $false
        $script:NuGetPresent = $false
        { InModuleScope DisaStig { Invoke-StigModuleInstall -Name 'PowerSTIG' -Version '4.30.0' } } | Should -Throw '*NuGet package provider is not installed*'
        Should -Invoke Install-Module -ModuleName DisaStig -Times 0 -Exactly
    }
    It 'throws noninteractively when the NuGet provider is older than PowerShellGet v2 requires' {
        $script:PsResourceGetPresent = $false
        $script:NuGetVersion = [version]'2.8.5.127'
        { InModuleScope DisaStig { Invoke-StigModuleInstall -Name 'PowerSTIG' -Version '4.30.0' } } | Should -Throw '*NuGet package provider version 2.8.5.127 is older than 2.8.5.201*'
        Should -Invoke Install-Module -ModuleName DisaStig -Times 0 -Exactly
    }
    It 'throws noninteractively when the Install-Module fallback repository is not registered' {
        $script:PsResourceGetPresent = $false
        $script:RepositoryMissing = $true
        { InModuleScope DisaStig { Invoke-StigModuleInstall -Name 'PowerSTIG' -Version '4.30.0' -Source 'LocalPsRepo' } } | Should -Throw '*repository ''LocalPsRepo'' is not registered*'
        Should -Invoke Install-Module -ModuleName DisaStig -Times 0 -Exactly
    }
    It 'does not fall back to Install-Module when Install-PSResource throws' {
        Mock Install-PSResource -ModuleName DisaStig { throw 'gallery refused' }
        { InModuleScope DisaStig { Invoke-StigModuleInstall -Name 'PowerSTIG' -Version '4.30.0' } } | Should -Throw '*gallery refused*'
        Should -Invoke Install-Module -ModuleName DisaStig -Times 0 -Exactly
    }
}

Describe 'Install-StigPrerequisite' {
    BeforeEach {
        Mock Test-StigAuditHost -ModuleName DisaStig { }
        Mock Get-StigMissingPrerequisite -ModuleName DisaStig { $script:MissingPrereq }
        Mock Get-StigMissingModule -ModuleName DisaStig { $script:MissingModule }
        Mock Invoke-StigModuleInstall -ModuleName DisaStig { $script:Installed.Add([string]$Name); $script:Sources.Add([string]$Source) }
        $script:MissingPrereq = @()
        $script:MissingModule = @()
        $script:Installed = [System.Collections.Generic.List[string]]::new()
        $script:Sources = [System.Collections.Generic.List[string]]::new()
    }
    It 'installs nothing when nothing is missing' {
        InModuleScope DisaStig { Install-StigPrerequisite -Confirm:$false }
        Should -Invoke Invoke-StigModuleInstall -ModuleName DisaStig -Times 0 -Exactly
    }
    It 'refuses an unsupported host before discovering prerequisites' {
        Mock Test-StigAuditHost -ModuleName DisaStig { throw 'This script requires 64-bit Windows PowerShell 5.1: refused test host.' }
        { InModuleScope DisaStig { Install-StigPrerequisite -Confirm:$false } } | Should -Throw '*64-bit Windows PowerShell 5.1*'
        Should -Invoke Get-StigMissingPrerequisite -ModuleName DisaStig -Times 0 -Exactly
        Should -Invoke Invoke-StigModuleInstall -ModuleName DisaStig -Times 0 -Exactly
    }
    It 'installs PowerSTIG first, re-reads, then installs the still-missing module' {
        $script:ModuleCalls = 0
        Mock Get-StigMissingModule -ModuleName DisaStig {
            $script:ModuleCalls++
            if ($script:ModuleCalls -eq 1) { @([pscustomobject]@{ Name = 'PowerSTIG'; Version = '4.30.0' }, [pscustomobject]@{ Name = 'CertificateDsc'; Version = '5.0.0' }) }
            else { @([pscustomobject]@{ Name = 'CertificateDsc'; Version = '5.0.0' }) }
        }
        InModuleScope DisaStig { Install-StigPrerequisite -Confirm:$false }
        $script:Installed.ToArray() | Should -Be @('PowerSTIG', 'CertificateDsc')
    }
    It 'passes -Source to every install' {
        $script:ModuleCalls = 0
        Mock Get-StigMissingModule -ModuleName DisaStig {
            $script:ModuleCalls++
            if ($script:ModuleCalls -eq 1) { @([pscustomobject]@{ Name = 'PowerSTIG'; Version = '4.30.0' }, [pscustomobject]@{ Name = 'CertificateDsc'; Version = '5.0.0' }) }
            else { @([pscustomobject]@{ Name = 'CertificateDsc'; Version = '5.0.0' }) }
        }
        InModuleScope DisaStig { Install-StigPrerequisite -Source 'LocalPsRepo' -Confirm:$false }
        $script:Sources.ToArray() | Should -Be @('LocalPsRepo', 'LocalPsRepo')
    }
    It 'refuses a host blocker before installing anything' {
        $script:MissingPrereq = @('Administrator elevation (run Windows PowerShell 5.1 as Administrator)')
        $script:MissingModule = @([pscustomobject]@{ Name = 'PowerSTIG'; Version = '4.30.0' })
        { InModuleScope DisaStig { Install-StigPrerequisite -Confirm:$false } } | Should -Throw '*cannot make*Administrator elevation*'
        Should -Invoke Invoke-StigModuleInstall -ModuleName DisaStig -Times 0 -Exactly
    }
    It 'refuses a shadowing PowerSTIG copy before installing anything (<Case>)' -ForEach @(
        @{ Case = 'only outside the machine folder'; Message = 'PowerSTIG 4.30.0 (found outside C:\Users\me\Documents\WindowsPowerShell\Modules\PowerSTIG\4.30.0)' }
        @{ Case = 'another copy outside'; Message = 'PowerSTIG 4.30.0 only in C:\Program Files\WindowsPowerShell\Modules (another copy is at C:\Users\me\Documents\WindowsPowerShell\Modules\PowerSTIG\4.30.0; remove it so the audit cannot load it)' }
    ) {
        $script:MissingPrereq = @($Message)
        $script:MissingModule = @([pscustomobject]@{ Name = 'PowerSTIG'; Version = '4.30.0' })
        { InModuleScope DisaStig { Install-StigPrerequisite -Confirm:$false } } | Should -Throw '*cannot make*PowerSTIG 4.30.0*'
        Should -Invoke Invoke-StigModuleInstall -ModuleName DisaStig -Times 0 -Exactly
    }
    It 'installs nothing under -WhatIf' {
        $script:MissingModule = @([pscustomobject]@{ Name = 'PowerSTIG'; Version = '4.30.0' })
        InModuleScope DisaStig { Install-StigPrerequisite -WhatIf }
        Should -Invoke Invoke-StigModuleInstall -ModuleName DisaStig -Times 0 -Exactly
    }
    It 'throws naming the still-missing prerequisite when the re-check fails' {
        $script:PrereqCalls = 0
        $script:ModuleCalls = 0
        Mock Get-StigMissingPrerequisite -ModuleName DisaStig {
            $script:PrereqCalls++
            if ($script:PrereqCalls -eq 1) { @() } else { @('CertificateDsc 5.0.0 (not installed)') }
        }
        Mock Get-StigMissingModule -ModuleName DisaStig {
            $script:ModuleCalls++
            if ($script:ModuleCalls -eq 1) { @([pscustomobject]@{ Name = 'PowerSTIG'; Version = '4.30.0' }) } else { @() }
        }
        { InModuleScope DisaStig { Install-StigPrerequisite -Confirm:$false } } | Should -Throw '*still missing*CertificateDsc 5.0.0 (not installed)*'
        Should -Invoke Invoke-StigModuleInstall -ModuleName DisaStig -Times 1 -Exactly -ParameterFilter { $Name -eq 'PowerSTIG' }
    }
    It 'does not retry PowerSTIG and reports it when it is still missing after the first install' {
        Mock Get-StigMissingPrerequisite -ModuleName DisaStig { @('PowerSTIG 4.30.0 (not installed)') }
        Mock Get-StigMissingModule -ModuleName DisaStig { @([pscustomobject]@{ Name = 'PowerSTIG'; Version = '4.30.0' }) }
        { InModuleScope DisaStig { Install-StigPrerequisite -Confirm:$false } } | Should -Throw '*still missing*PowerSTIG 4.30.0 (not installed)*'
        Should -Invoke Invoke-StigModuleInstall -ModuleName DisaStig -Times 1 -Exactly -ParameterFilter { $Name -eq 'PowerSTIG' }
    }
}

Describe 'Get-StigPowerStigModuleBase' {
    BeforeAll { $script:PreviousProgramFiles = $env:ProgramFiles }
    AfterAll { $env:ProgramFiles = $script:PreviousProgramFiles }
    BeforeEach {
        $env:ProgramFiles = Join-Path -Path $TestDrive -ChildPath 'ProgramFiles'
        $script:MachineBase = Join-Path -Path $env:ProgramFiles -ChildPath 'WindowsPowerShell/Modules/PowerSTIG/4.30.0'
        $script:PerUserBase = Join-Path -Path $TestDrive -ChildPath 'Users/me/Documents/WindowsPowerShell/Modules/PowerSTIG/4.30.0'
        $script:Bases = @($script:PerUserBase, $script:MachineBase)
        Mock Get-Module -ModuleName DisaStig { foreach ($b in $script:Bases) { [pscustomobject]@{ Name = 'PowerSTIG'; Version = [version]'4.30.0'; ModuleBase = $b } } } -ParameterFilter { $ListAvailable -and $Name -eq 'PowerSTIG' }
    }
    It 'returns the machine-wide copy when a per-user copy is listed first' {
        Get-StigPowerStigModuleBase | Should -Be $script:MachineBase
    }
    It 'throws when the only 4.30.0 copy is outside the WindowsPowerShell Modules folder' {
        $script:Bases = @($script:PerUserBase)
        { Get-StigPowerStigModuleBase } | Should -Throw '*not installed in*'
    }
}
Describe 'Get-StigDefinition' {
    BeforeAll {
        $script:ModuleBase = Join-Path -Path $TestDrive -ChildPath 'PowerSTIG'
        $processedDir = Join-Path -Path (Join-Path -Path $script:ModuleBase -ChildPath 'StigData') -ChildPath 'Processed'
        $archiveDir = Join-Path -Path (Join-Path -Path (Join-Path -Path $script:ModuleBase -ChildPath 'StigData') -ChildPath 'Archive') -ChildPath 'Windows.Client'
        $null = New-Item -ItemType Directory -Path $processedDir, $archiveDir -Force
        $utf8 = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
        $processed = '<DISASTIG fullversion="2.7" releaseinfo="Release: 7 Benchmark Date: 01 Apr 2026 3.5.2 1.10.0" title="Microsoft Windows 11 Security Technical Implementation Guide" filename="U_MS_Windows_11_STIG_V2R7_Manual-xccdf.xml"><RegistryRule><Rule id="V-100.a" severity="high" dscresource="RegistryPolicyFile"><Ensure>Present</Ensure><Key>HKLM\Software\Test</Key><ValueData>1</ValueData><ValueName>TestValue</ValueName><ValueType>Dword</ValueType><LegacyId>V-93001</LegacyId><IsNullOrEmpty>False</IsNullOrEmpty><OrganizationValueRequired>False</OrganizationValueRequired><DuplicateOf /></Rule><Rule id="V-100.b" severity="high" dscresource="RegistryPolicyFile"><Ensure>Present</Ensure><Key>HKLM\Software\Test</Key><ValueData>2</ValueData><ValueName>SecondValue</ValueName><ValueType>Dword</ValueType><OrganizationValueRequired>False</OrganizationValueRequired><DuplicateOf /></Rule></RegistryRule><AccountPolicyRule><Rule id="V-300" severity="medium" dscresource="AccountPolicy"><PolicyName>Lockout</PolicyName><PolicyValue></PolicyValue><OrganizationValueRequired>True</OrganizationValueRequired><DuplicateOf /></Rule></AccountPolicyRule><RootCertificateRule><Rule id="V-301.a" severity="medium" dscresource="RootCertificate"><Location></Location><Thumbprint>AAAA</Thumbprint><OrganizationValueRequired>True</OrganizationValueRequired><DuplicateOf /></Rule><Rule id="V-301.b" severity="medium" dscresource="RootCertificate"><Location>Cert:\LocalMachine\Root</Location><Thumbprint>BBBB</Thumbprint><OrganizationValueRequired>False</OrganizationValueRequired><DuplicateOf /></Rule></RootCertificateRule><WindowsFeatureRule><Rule id="V-500" severity="medium" dscresource="WindowsFeature"><Name>SimpleTCP</Name><Ensure>Absent</Ensure><OrganizationValueRequired>False</OrganizationValueRequired><DuplicateOf /></Rule></WindowsFeatureRule><ManualRule><Rule id="V-200" severity="medium" dscresource="None"><DuplicateOf /></Rule></ManualRule><DocumentRule><Rule id="V-201" severity="low" dscresource="None"><DuplicateOf /></Rule></DocumentRule><PermissionRule><Rule id="V-302" severity="medium" dscresource="RegistryAccessEntry"><Path>HKLM:\SYSTEM</Path><AccessControlEntry><Entry><Type></Type><Principal>SYSTEM</Principal></Entry><Entry><Type></Type><Principal>Server Operators</Principal></Entry></AccessControlEntry><OrganizationValueRequired>False</OrganizationValueRequired><DuplicateOf /></Rule></PermissionRule></DISASTIG>'
        $orgDefault = '<OrganizationalSettings fullversion="2.7"><OrganizationalSetting id="V-300" PolicyValue="15" /><OrganizationalSetting id="V-301.a" Location="" /></OrganizationalSettings>'
        $xccdf = '<Benchmark xmlns="http://checklists.nist.gov/xccdf/1.1" id="Microsoft_Windows_11_STIG"><Group id="V-100"><title>SRG-OS-1</title><Rule id="SV-100r1_rule" severity="high"><title>Automated rule one</title></Rule></Group><Group id="V-200"><title>SRG-OS-2</title><Rule id="SV-200r1_rule" severity="medium"><title>Manual rule two</title></Rule></Group><Group id="V-201"><title>SRG-OS-3</title><Rule id="SV-201r1_rule" severity="low"><title>Document rule three</title></Rule></Group><Group id="V-300"><title>SRG-OS-4</title><Rule id="SV-300r1_rule" severity="medium"><title>Organizational rule four</title></Rule></Group><Group id="V-301"><title>SRG-OS-5</title><Rule id="SV-301r1_rule" severity="medium"><title>Root certificate rule five</title></Rule></Group><Group id="V-500"><title>SRG-OS-6</title><Rule id="SV-500r1_rule" severity="medium"><title>Feature rule six</title></Rule></Group><Group id="V-302"><title>SRG-OS-7</title><Rule id="SV-302r1_rule" severity="medium"><title>ACL rule seven</title></Rule></Group></Benchmark>'
        [System.IO.File]::WriteAllText((Join-Path -Path $processedDir -ChildPath 'WindowsClient-11-2.7.xml'), $processed, $utf8)
        [System.IO.File]::WriteAllText((Join-Path -Path $processedDir -ChildPath 'WindowsClient-11-2.7.org.default.xml'), $orgDefault, $utf8)
        [System.IO.File]::WriteAllText((Join-Path -Path $archiveDir -ChildPath 'U_MS_Windows_11_STIG_V2R7_Manual-xccdf.xml'), $xccdf, $utf8)
        $script:Target = [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = ''; Benchmark = 'Windows 11 STIG' }
        $script:Definition = Get-StigDefinition -ModuleBase $script:ModuleBase -Target $script:Target -StigVersion '2.7'
    }
    It 'names the benchmark and version and resolves the archive XCCDF' {
        $script:Definition.Benchmark | Should -Be 'Windows 11 STIG'
        $script:Definition.BenchmarkVersion | Should -Be 'V2R7'
        $script:Definition.ReleaseInfo | Should -Match '^Release: 7 '
        $script:Definition.XccdfPath | Should -BeLike '*Windows.Client*U_MS_Windows_11_STIG_V2R7_Manual-xccdf.xml'
    }
    It 'reads human names, severity, manual rules, sub-rules and recommended values' {
        $rules = @($script:Definition.Rules)
        $rules.Count | Should -Be 7
        $split = $rules | Where-Object { $_.Id -eq 'V-100' }
        $split.Name | Should -Be 'Automated rule one'
        $split.Severity | Should -Be 'High'
        @($split.SubRuleIds) | Should -Be @('V-100.a', 'V-100.b')
        $split.RecommendedValue | Should -Match 'ValueName=TestValue'
        ($rules | Where-Object { $_.Id -eq 'V-300' }).RecommendedValue | Should -Match 'PolicyValue=15'
        ($rules | Where-Object { $_.Id -eq 'V-200' }).IsManual | Should -BeTrue
        ($rules | Where-Object { $_.Id -eq 'V-200' }).RecommendedValue | Should -Be ''
        ($rules | Where-Object { $_.Id -eq 'V-201' }).IsManual | Should -BeTrue
        ($rules | Where-Object { $_.Id -eq 'V-201' }).Severity | Should -Be 'Low'
        @(($rules | Where-Object { $_.Id -eq 'V-302' }).SubRules[0].AccessControlPrincipals) | Should -Be @('SYSTEM', 'Server Operators')
    }
    It 'marks a sub-rule whose required organizational value is empty as skipped, and only that one' {
        $rules = @($script:Definition.Rules)
        @(($rules | Where-Object { $_.Id -eq 'V-301' }).SkippedSubRuleIds) | Should -Be @('V-301.a')
        @(($rules | Where-Object { $_.Id -eq 'V-301' }).SubRuleIds) | Should -Be @('V-301.a', 'V-301.b')
        @(($rules | Where-Object { $_.Id -eq 'V-300' }).SkippedSubRuleIds).Count | Should -Be 0
        @(($rules | Where-Object { $_.Id -eq 'V-100' }).SkippedSubRuleIds).Count | Should -Be 0
    }
    It 'extracts sub-rule resource names and properties without metadata and fills empty values from the org default' {
        $rules = @($script:Definition.Rules)
        $metadata = @('Description', 'DuplicateOf', 'IsNullOrEmpty', 'LegacyId', 'OrganizationValueRequired', 'OrganizationValueTestString', 'RawString')
        $split = $rules | Where-Object { $_.Id -eq 'V-100' }
        @($split.SubRules).Count | Should -Be 2
        $split.SubRules[0].Id | Should -Be 'V-100.a'
        $split.SubRules[0].ResourceName | Should -Be 'RegistryPolicyFile'
        @($split.SubRules[0].Properties.Keys | Sort-Object) | Should -Be @('Ensure', 'Key', 'ValueData', 'ValueName', 'ValueType')
        foreach ($key in $metadata) { $split.SubRules[0].Properties.ContainsKey($key) | Should -BeFalse }
        $org = $rules | Where-Object { $_.Id -eq 'V-300' }
        $org.SubRules[0].ResourceName | Should -Be 'AccountPolicy'
        @($org.SubRules[0].Properties.Keys | Sort-Object) | Should -Be @('PolicyName', 'PolicyValue')
        $org.SubRules[0].Properties['PolicyValue'] | Should -Be '15'
        # PowerSTIG's WindowsClient composite applies WindowsFeatureRule entries with WindowsOptionalFeature.
        ($rules | Where-Object { $_.Id -eq 'V-500' }).SubRules[0].ResourceName | Should -Be 'WindowsOptionalFeature'
        foreach ($key in $metadata) { $org.SubRules[0].Properties.ContainsKey($key) | Should -BeFalse }
    }
    It 'turns fullversion into V<version>R<release> without dropping a trailing zero' {
        InModuleScope DisaStig {
            ConvertTo-StigBenchmarkVersion -FullVersion '2.7' | Should -Be 'V2R7'
            ConvertTo-StigBenchmarkVersion -FullVersion '2.10' | Should -Be 'V2R10'
            ConvertTo-StigBenchmarkVersion -FullVersion '1.1' | Should -Be 'V1R1'
        }
    }
    It 'throws when the processed STIG file is missing' {
        { Get-StigDefinition -ModuleBase $script:ModuleBase -Target $script:Target -StigVersion '9.9' } | Should -Throw '*processed STIG data was not found*'
    }
    It 'throws when the archive XCCDF file is missing' {
        $missingBase = Join-Path -Path $TestDrive -ChildPath 'PowerSTIG-no-xccdf'
        $destDir = Join-Path -Path (Join-Path -Path $missingBase -ChildPath 'StigData') -ChildPath 'Processed'
        $null = New-Item -ItemType Directory -Path $destDir -Force
        $source = Join-Path -Path (Join-Path -Path (Join-Path -Path $script:ModuleBase -ChildPath 'StigData') -ChildPath 'Processed') -ChildPath 'WindowsClient-11-2.7.xml'
        Copy-Item -LiteralPath $source -Destination $destDir
        { Get-StigDefinition -ModuleBase $missingBase -Target $script:Target -StigVersion '2.7' } | Should -Throw '*archive XCCDF was not found*'
    }
    It 'refuses a rule that mixes independent sub-rules with a DuplicateOf target' {
        $partialBase = Join-Path -Path $TestDrive -ChildPath 'PowerSTIG-partial-duplicate'
        $partialProcessedDir = Join-Path -Path (Join-Path -Path $partialBase -ChildPath 'StigData') -ChildPath 'Processed'
        $partialArchiveDir = Join-Path -Path (Join-Path -Path (Join-Path -Path $partialBase -ChildPath 'StigData') -ChildPath 'Archive') -ChildPath 'Windows.Client'
        $null = New-Item -ItemType Directory -Path $partialProcessedDir, $partialArchiveDir -Force
        $utf8 = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
        $partialProcessed = '<DISASTIG fullversion="2.8" releaseinfo="Release: 8 Benchmark Date: 01 May 2026 3.5.2 1.10.0" title="Microsoft Windows 11 Security Technical Implementation Guide" filename="U_MS_Windows_11_STIG_V2R8_Manual-xccdf.xml"><RegistryRule><Rule id="V-400" severity="high" dscresource="RegistryPolicyFile"><Ensure>Present</Ensure><Key>HKLM\Software\Test</Key><ValueData>1</ValueData><ValueName>Target</ValueName><ValueType>Dword</ValueType><OrganizationValueRequired>False</OrganizationValueRequired><DuplicateOf /></Rule><Rule id="V-401.a" severity="high" dscresource="RegistryPolicyFile"><Ensure>Present</Ensure><Key>HKLM\Software\Test</Key><ValueData>2</ValueData><ValueName>Own</ValueName><ValueType>Dword</ValueType><OrganizationValueRequired>False</OrganizationValueRequired><DuplicateOf /></Rule><Rule id="V-401.b" severity="high" dscresource="RegistryPolicyFile"><Ensure>Present</Ensure><Key>HKLM\Software\Test</Key><ValueData>3</ValueData><ValueName>Dup</ValueName><ValueType>Dword</ValueType><OrganizationValueRequired>False</OrganizationValueRequired><DuplicateOf>V-400</DuplicateOf></Rule></RegistryRule></DISASTIG>'
        $partialXccdf = '<Benchmark xmlns="http://checklists.nist.gov/xccdf/1.1" id="Microsoft_Windows_11_STIG"><Group id="V-400"><title>SRG-OS-1</title><Rule id="SV-400r1_rule" severity="high"><title>Target rule</title></Rule></Group><Group id="V-401"><title>SRG-OS-2</title><Rule id="SV-401r1_rule" severity="high"><title>Partial duplicate rule</title></Rule></Group></Benchmark>'
        [System.IO.File]::WriteAllText((Join-Path -Path $partialProcessedDir -ChildPath 'WindowsClient-11-2.8.xml'), $partialProcessed, $utf8)
        [System.IO.File]::WriteAllText((Join-Path -Path $partialArchiveDir -ChildPath 'U_MS_Windows_11_STIG_V2R8_Manual-xccdf.xml'), $partialXccdf, $utf8)
        { Get-StigDefinition -ModuleBase $partialBase -Target $script:Target -StigVersion '2.8' } | Should -Throw '*V-401*V-400*WindowsClient-11-2.8.xml*'
    }
}

Describe 'Get-StigCompatibilitySkipRule' {
    It 'skips unavailable Windows features and ACL subrules with unresolvable principals' {
        Mock Get-WindowsFeature { param($Name) if ($Name -eq 'Missing-Feature') { $null } else { [pscustomobject]@{ Name = $Name } } }
        Mock Test-StigIdentityResolvable { param($Identity) $Identity -ne 'Server Operators' }
        $definition = [pscustomobject]@{
            Rules = @(
                [pscustomobject]@{
                    Id = 'V-1'; IsManual = $false; DuplicateOf = ''
                    SubRules = @(
                        [pscustomobject]@{ Id = 'V-1'; ResourceName = 'WindowsFeature'; Properties = @{ Name = 'Missing-Feature' }; AccessControlPrincipals = @() }
                        [pscustomobject]@{ Id = 'V-2'; ResourceName = 'WindowsFeature'; Properties = @{ Name = 'Available-Feature' }; AccessControlPrincipals = @() }
                        [pscustomobject]@{ Id = 'V-3'; ResourceName = 'RegistryAccessEntry'; Properties = @{}; AccessControlPrincipals = @('SYSTEM', 'Server Operators') }
                        [pscustomobject]@{ Id = 'V-4'; ResourceName = 'NTFSAccessEntry'; Properties = @{}; AccessControlPrincipals = @('SYSTEM', 'NT SERVICE\TrustedInstaller') }
                    )
                }
                [pscustomobject]@{
                    Id = 'V-5'; IsManual = $true; DuplicateOf = ''
                    SubRules = @(
                        [pscustomobject]@{ Id = 'V-5'; ResourceName = 'WindowsFeature'; Properties = @{ Name = 'Missing-Feature' }; AccessControlPrincipals = @() }
                    )
                }
                [pscustomobject]@{
                    Id = 'V-6'; IsManual = $false; DuplicateOf = 'V-1'
                    SubRules = @(
                        [pscustomobject]@{ Id = 'V-6'; ResourceName = 'WindowsFeature'; Properties = @{ Name = 'Missing-Feature' }; AccessControlPrincipals = @() }
                    )
                }
            )
        }

        @(Get-StigCompatibilitySkipRule -Definition $definition) | Should -Be @('V-1', 'V-3')
        Should -Invoke Get-WindowsFeature -Times 2 -Exactly
        Should -Invoke Test-StigIdentityResolvable -Times 4 -Exactly
    }
}

Describe 'ConvertTo-StigCurrentValueText' {
    It 'skips base-resource members and null values and quotes values containing separators' {
        $value = [pscustomobject][ordered]@{
            ConfigurationName = 'Baseline'
            DependsOn = @('[File]x')
            ModuleName = 'PSDscResources'
            ModuleVersion = '2.12.0.0'
            PsDscRunAsCredential = 'cred'
            ResourceId = '[Registry][V-1]'
            SourceInfo = 'info'
            Name = 'Test;Value'
            Formula = 'a=b'
            Quote = 'say "hi"'
            Empty = ''
            Unset = $null
        }
        ConvertTo-StigCurrentValueText -Value $value | Should -Be 'Empty=; Formula="a=b"; Name="Test;Value"; Quote="say ""hi"""'
    }
    It 'reads CimInstanceProperties from a simulated CimInstance' {
        $cim = [pscustomobject]@{
            CimInstanceProperties = @(
                [pscustomobject]@{ Name = 'ConfigurationName'; Value = 'Baseline' }
                [pscustomobject]@{ Name = 'Name'; Value = 'Spooler' }
                [pscustomobject]@{ Name = 'StartMode'; Value = 'Auto' }
                [pscustomobject]@{ Name = 'Missing'; Value = $null }
            )
        }
        ConvertTo-StigCurrentValueText -Value $cim | Should -Be 'Name=Spooler; StartMode=Auto'
    }
    It 'joins array values and returns null for scalars, arrays, and null' {
        ConvertTo-StigCurrentValueText -Value ([pscustomobject]@{ Members = @('Users', 'Administrators') }) | Should -Be 'Members=Users, Administrators'
        ConvertTo-StigCurrentValueText -Value 'text' | Should -BeNullOrEmpty
        ConvertTo-StigCurrentValueText -Value 42 | Should -BeNullOrEmpty
        ConvertTo-StigCurrentValueText -Value @('a', 'b') | Should -BeNullOrEmpty
        ConvertTo-StigCurrentValueText -Value @([pscustomobject]@{ A = 1 }) | Should -BeNullOrEmpty
        ConvertTo-StigCurrentValueText -Value $null | Should -BeNullOrEmpty
    }
    It 'prints only the compared property names sorted, skipping null values and joining arrays' {
        $value = [pscustomobject][ordered]@{
            ConfigurationName = 'Baseline'
            ResourceId = '[WindowsOptionalFeature][V-1]'
            CustomProperties = @('a', 'b')
            Description = 'long noisy description'
            Ensure = 'Present'
            Name = 'SimpleTCP'
            Missing = $null
            ValueData = @('Allow', 'Deny')
        }
        ConvertTo-StigCurrentValueText -Value $value -PropertyNames @('ValueData', 'Missing', 'Name', 'Ensure') | Should -Be 'Ensure=Present; Name=SimpleTCP; ValueData=Allow, Deny'
        ConvertTo-StigCurrentValueText -Value $value -PropertyNames @('valuedata', 'ENSURE') | Should -Be 'ENSURE=Present; valuedata=Allow, Deny'
    }
}
Describe 'ConvertFrom-StigDscResult' {
    BeforeAll {
        $script:Rules = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{ Id = 'V-100'; Name = 'Split rule'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-100.a', 'V-100.b'); DuplicateOf = ''; RecommendedValue = 'ValueData=1' }
                [pscustomobject]@{ Id = 'V-101'; Name = 'Missing rule'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-101'); DuplicateOf = ''; RecommendedValue = 'ValueData=2' }
                [pscustomobject]@{ Id = 'V-200'; Name = 'Manual rule'; Severity = 'Low'; IsManual = $true; SubRuleIds = @(); DuplicateOf = ''; RecommendedValue = '' }
            )
        }
    }
    It 'fails a split rule when one sub-rule fails and keeps a manual rule Manual even when present as desired' {
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @(
                [pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-100.a][high][SRG]::[WindowsClient]Baseline' }
                [pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-200][low][SRG]::[WindowsClient]Baseline' }
            )
            ResourcesNotInDesiredState = @([pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-100.b][high][SRG]::[WindowsClient]Baseline' })
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $script:Rules)
        $results.Count | Should -Be 3
        ($results | Where-Object { $_.Id -eq 'V-100' }).Result | Should -Be 'Failed'
        ($results | Where-Object { $_.Id -eq 'V-101' }).Result | Should -Be 'NotRead'
        ($results | Where-Object { $_.Id -eq 'V-200' }).Result | Should -Be 'Manual'
        ($results | Where-Object { $_.Id -eq 'V-101' }).CurrentValue | Should -BeNullOrEmpty
        ($results | Where-Object { $_.Id -eq 'V-200' }).CurrentValue | Should -BeNullOrEmpty
        ($results | Where-Object { $_.Id -eq 'V-101' }).Tool | Should -Be 'PowerSTIG'
    }
    It 'passes a split rule only when every sub-rule is in desired state and ignores non-rule resources' {
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @(
                [pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-100.a][high][SRG]::[WindowsClient]Baseline' }
                [pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-100.b][high][SRG]::[WindowsClient]Baseline' }
                [pscustomobject]@{ ResourceId = '[RefreshRegistryPolicy]PowerSTIGRefreshRegistryPolicy' }
            )
            ResourcesNotInDesiredState = @()
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $script:Rules)
        ($results | Where-Object { $_.Id -eq 'V-100' }).Result | Should -Be 'Passed'
        ($results | Where-Object { $_.Id -eq 'V-101' }).Result | Should -Be 'NotRead'
    }
    It 'reports NotRead, never Passed, for a bare boolean or a result without resource lists' {
        foreach ($dscResult in $true, $false, ([pscustomobject]@{ InDesiredState = $true })) {
            $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $script:Rules)
            ($results | Where-Object { $_.Id -eq 'V-100' }).Result | Should -Be 'NotRead'
            ($results | Where-Object { $_.Id -eq 'V-200' }).Result | Should -Be 'Manual'
        }
    }
    It 'reports a skipped placeholder as NotRead even though its always-true test passes, and still fails on a failing sibling' {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{ Id = 'V-301'; Name = 'Skipped single'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-301'); SkippedSubRuleIds = @('V-301'); DuplicateOf = ''; RecommendedValue = '' }
                [pscustomobject]@{ Id = 'V-302'; Name = 'Skipped part, passing part'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-302.a', 'V-302.b'); SkippedSubRuleIds = @('V-302.a'); DuplicateOf = ''; RecommendedValue = '' }
                [pscustomobject]@{ Id = 'V-303'; Name = 'Skipped part, failing part'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-303.a', 'V-303.b'); SkippedSubRuleIds = @('V-303.a'); DuplicateOf = ''; RecommendedValue = '' }
            )
        }
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @(
                [pscustomobject]@{ ResourceId = '[Script][V-301][medium][SRG]::[WindowsClient]Baseline' }
                [pscustomobject]@{ ResourceId = '[Script][V-302.a][medium][SRG]::[WindowsClient]Baseline' }
                [pscustomobject]@{ ResourceId = '[RootCertificate][V-302.b][medium][SRG]::[WindowsClient]Baseline' }
                [pscustomobject]@{ ResourceId = '[Script][V-303.a][medium][SRG]::[WindowsClient]Baseline' }
            )
            ResourcesNotInDesiredState = @([pscustomobject]@{ ResourceId = '[RootCertificate][V-303.b][medium][SRG]::[WindowsClient]Baseline' })
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        ($results | Where-Object { $_.Id -eq 'V-301' }).Result | Should -Be 'NotRead'
        ($results | Where-Object { $_.Id -eq 'V-302' }).Result | Should -Be 'NotRead'
        ($results | Where-Object { $_.Id -eq 'V-303' }).Result | Should -Be 'Failed'
    }
    It 'does not treat a PowerSTIG skip placeholder as a passed result when the definition does not mark it skipped' {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{ Id = 'V-304'; Name = 'Compatibility skipped'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-304'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = '' }
            )
        }
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Script][V-304][medium][[Skip] SRG-OS-000095-GPOS-00049]::[WindowsServer]Baseline' })
            ResourcesNotInDesiredState = @()
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        $results[0].Result | Should -Be 'NotRead'
    }
    It 'makes a duplicate rule inherit the original rule result, Failed and Passed' {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{ Id = 'V-100'; Name = 'Original'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-100'); DuplicateOf = ''; RecommendedValue = 'x' }
                [pscustomobject]@{ Id = 'V-101'; Name = 'Duplicate'; Severity = 'High'; IsManual = $false; SubRuleIds = @(); DuplicateOf = 'V-100'; RecommendedValue = '' }
            )
        }
        $failedResult = [pscustomobject]@{ ResourcesInDesiredState = @(); ResourcesNotInDesiredState = @([pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-100][high][SRG]::[WindowsClient]Baseline' }) }
        $failed = @(ConvertFrom-StigDscResult -DscResult $failedResult -Definition $definition)
        ($failed | Where-Object { $_.Id -eq 'V-101' }).Result | Should -Be 'Failed'
        $passedResult = [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-100][high][SRG]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = @() }
        $passed = @(ConvertFrom-StigDscResult -DscResult $passedResult -Definition $definition)
        ($passed | Where-Object { $_.Id -eq 'V-101' }).Result | Should -Be 'Passed'
    }
    It 'fills CurrentValue from Invoke-DscResource Get for allow-listed resources using result-entry module metadata and inherits it for duplicates' {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{ Id = 'V-100'; Name = 'Automated with value'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-100'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = 'ValueData=1'; SubRules = @([pscustomobject]@{ Id = 'V-100'; ResourceName = 'Registry'; Properties = @{ Ensure = 'Present'; Key = 'HKLM:\Software\Test'; ValueData = '1'; ValueName = 'TestValue' }; Skipped = $false }) }
                [pscustomobject]@{ Id = 'V-101'; Name = 'Automated whose Get fails'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-101'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = 'ValueData=2'; SubRules = @([pscustomobject]@{ Id = 'V-101'; ResourceName = 'Registry'; Properties = @{ Key = 'HKLM:\Software\Test' }; Skipped = $false }) }
                [pscustomobject]@{ Id = 'V-102'; Name = 'Duplicate of V-100'; Severity = 'High'; IsManual = $false; SubRuleIds = @(); SkippedSubRuleIds = @(); DuplicateOf = 'V-100'; RecommendedValue = ''; SubRules = @() }
                [pscustomobject]@{ Id = 'V-200'; Name = 'Manual rule'; Severity = 'Low'; IsManual = $true; SubRuleIds = @(); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = ''; SubRules = @([pscustomobject]@{ Id = 'V-200'; ResourceName = 'Registry'; Properties = @{}; Skipped = $false }) }
            )
        }
        Mock Get-DscResource { throw 'Get-DscResource must not be used' }
        Mock Invoke-DscResource {
            if ($Name -eq 'Registry' -and $Property['ValueName'] -eq 'TestValue') {
                return [pscustomobject]@{ Ensure = 'Present'; Key = 'HKLM:\Software\Test'; ValueName = 'TestValue'; ValueData = '1'; Extra = 'noise' }
            }
            throw 'Get failed'
        }
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @(
                [pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-01]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
                [pscustomobject]@{ ResourceId = '[Registry][V-200][low][SRG-02]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
            )
            ResourcesNotInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-101][medium][SRG-03]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' })
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        ($results | Where-Object { $_.Id -eq 'V-100' }).Result | Should -Be 'Passed'
        ($results | Where-Object { $_.Id -eq 'V-100' }).CurrentValue | Should -Be 'Ensure=Present; Key=HKLM:\Software\Test; ValueData=1; ValueName=TestValue'
        ($results | Where-Object { $_.Id -eq 'V-101' }).Result | Should -Be 'Failed'
        ($results | Where-Object { $_.Id -eq 'V-101' }).CurrentValue | Should -BeNullOrEmpty
        ($results | Where-Object { $_.Id -eq 'V-102' }).Result | Should -Be 'Passed'
        ($results | Where-Object { $_.Id -eq 'V-102' }).CurrentValue | Should -Be 'Ensure=Present; Key=HKLM:\Software\Test; ValueData=1; ValueName=TestValue'
        ($results | Where-Object { $_.Id -eq 'V-200' }).Result | Should -Be 'Manual'
        ($results | Where-Object { $_.Id -eq 'V-200' }).CurrentValue | Should -BeNullOrEmpty
        Should -Invoke Invoke-DscResource -Times 2 -Exactly -ParameterFilter { $Method -eq 'Get' -and ("$($ModuleName.ModuleName)$($ModuleName.Name)" -eq 'PSDscResources') -and ("$($ModuleName.RequiredVersion)" -eq '2.12.0.0') -and -not "$($ModuleName.ModuleVersion)$($ModuleName.Version)" }
        Should -Invoke Invoke-DscResource -Times 0 -Exactly -ParameterFilter { $Method -eq 'Set' }
        Should -Invoke Get-DscResource -Times 0 -Exactly
    }
    It 'calls Get only for allow-listed resource types, not AuditSetting, and takes module metadata from each result entry' {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{ Id = 'V-400'; Name = 'Transformed resource'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-400'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = 'ValueData=1'; SubRules = @([pscustomobject]@{ Id = 'V-400'; ResourceName = 'RegistryPolicyFile'; Properties = @{ Ensure = 'Present'; Key = 'HKLM\Software\Test'; ValueName = 'TestValue' }; Skipped = $false }) }
                [pscustomobject]@{ Id = 'V-401'; Name = 'Account policy'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-401'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = ''; SubRules = @([pscustomobject]@{ Id = 'V-401'; ResourceName = 'AccountPolicy'; Properties = @{ PolicyName = 'Lockout'; PolicyValue = '15' }; Skipped = $false }) }
                [pscustomobject]@{ Id = 'V-402'; Name = 'Audit setting'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-402'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = ''; SubRules = @([pscustomobject]@{ Id = 'V-402'; ResourceName = 'AuditSetting'; Properties = @{ Query = 'SELECT * FROM x'; Property = 'FileSystem'; DesiredValue = 'NTFS|ReFS'; Operator = '-match' }; Skipped = $false }) }
                [pscustomobject]@{ Id = 'V-403'; Name = 'Registry value'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-403'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = ''; SubRules = @([pscustomobject]@{ Id = 'V-403'; ResourceName = 'Registry'; Properties = @{ Key = 'HKLM:\Software\Test'; ValueName = 'Test' }; Skipped = $false }) }
            )
        }
        Mock Get-DscResource { throw 'Get-DscResource must not be used' }
        Mock Invoke-DscResource {
            if ($Name -eq 'AuditSetting') { return [pscustomobject]@{ Property = 'FileSystem'; DesiredValue = 'NTFS|ReFS' } }
            return [pscustomobject]@{ ValueName = 'Test' }
        }
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @(
                [pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-400][high][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
                [pscustomobject]@{ ResourceId = '[AccountPolicy][V-401][medium][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
                [pscustomobject]@{ ResourceId = '[AuditSetting][V-402][medium][SRG]::[WindowsClient]Baseline'; ModuleName = 'AuditSystemDsc'; ModuleVersion = '1.1.0' }
                [pscustomobject]@{ ResourceId = '[Registry][V-403][medium][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
            )
            ResourcesNotInDesiredState = @()
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        ($results | Where-Object { $_.Id -eq 'V-400' }).Result | Should -Be 'Passed'
        ($results | Where-Object { $_.Id -eq 'V-400' }).CurrentValue | Should -BeNullOrEmpty
        ($results | Where-Object { $_.Id -eq 'V-401' }).CurrentValue | Should -BeNullOrEmpty
        ($results | Where-Object { $_.Id -eq 'V-402' }).CurrentValue | Should -BeNullOrEmpty
        ($results | Where-Object { $_.Id -eq 'V-403' }).CurrentValue | Should -Be 'ValueName=Test'
        Should -Invoke Get-DscResource -Times 0 -Exactly
        Should -Invoke Invoke-DscResource -Times 1 -Exactly -ParameterFilter { $Method -eq 'Get' -and $Name -eq 'Registry' -and ("$($ModuleName.ModuleName)$($ModuleName.Name)" -eq 'PSDscResources') -and ("$($ModuleName.RequiredVersion)" -eq '2.12.0.0') -and -not "$($ModuleName.ModuleVersion)$($ModuleName.Version)" }
        Should -Invoke Invoke-DscResource -Times 0 -Exactly -ParameterFilter { $Name -eq 'RegistryPolicyFile' -or $Name -eq 'AccountPolicy' -or $Name -eq 'AuditSetting' }
    }
    It 'skips Get for a skipped sub-rule and prefixes sub-rule IDs on a multi-sub-rule CurrentValue' {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{
                    Id = 'V-301'; Name = 'Split with skipped part'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-301.a', 'V-301.b'); SkippedSubRuleIds = @('V-301.a'); DuplicateOf = ''; RecommendedValue = ''
                    SubRules = @(
                        [pscustomobject]@{ Id = 'V-301.a'; ResourceName = 'Registry'; Properties = @{ ValueName = 'Skipped' }; Skipped = $true }
                        [pscustomobject]@{ Id = 'V-301.b'; ResourceName = 'Registry'; Properties = @{ ValueName = 'Kept' }; Skipped = $false }
                    )
                }
            )
        }
        Mock Get-DscResource { throw 'Get-DscResource must not be used' }
        Mock Invoke-DscResource { [pscustomobject]@{ ValueData = '1'; ValueName = $Property['ValueName'] } }
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @(
                [pscustomobject]@{ ResourceId = '[Script][V-301.a][medium][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
                [pscustomobject]@{ ResourceId = '[Registry][V-301.b][medium][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
            )
            ResourcesNotInDesiredState = @()
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        ($results | Where-Object { $_.Id -eq 'V-301' }).Result | Should -Be 'NotRead'
        ($results | Where-Object { $_.Id -eq 'V-301' }).CurrentValue | Should -Be 'V-301.b: ValueName=Kept'
        Should -Invoke Invoke-DscResource -Times 1 -Exactly -ParameterFilter { $Method -eq 'Get' -and $Property['ValueName'] -eq 'Kept' -and ("$($ModuleName.RequiredVersion)" -eq '2.12.0.0') -and -not "$($ModuleName.ModuleVersion)$($ModuleName.Version)" }
        Should -Invoke Invoke-DscResource -Times 0 -Exactly -ParameterFilter { $Property['ValueName'] -eq 'Skipped' }
        Should -Invoke Get-DscResource -Times 0 -Exactly
    }
    It 'marks a failed Get in a multi-sub-rule as unread instead of dropping it' {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{
                    Id = 'V-302'; Name = 'Split with unread part'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-302.a', 'V-302.b'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = ''
                    SubRules = @(
                        [pscustomobject]@{ Id = 'V-302.a'; ResourceName = 'Registry'; Properties = @{ ValueName = 'Good' }; Skipped = $false }
                        [pscustomobject]@{ Id = 'V-302.b'; ResourceName = 'Registry'; Properties = @{ ValueName = 'Bad' }; Skipped = $false }
                    )
                }
            )
        }
        Mock Get-DscResource { throw 'Get-DscResource must not be used' }
        Mock Invoke-DscResource {
            if ($Property['ValueName'] -eq 'Good') { return [pscustomobject]@{ ValueData = '1'; ValueName = 'Good' } }
            throw 'Get failed'
        }
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @(
                [pscustomobject]@{ ResourceId = '[Registry][V-302.a][medium][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
                [pscustomobject]@{ ResourceId = '[Registry][V-302.b][medium][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
            )
            ResourcesNotInDesiredState = @()
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        ($results | Where-Object { $_.Id -eq 'V-302' }).Result | Should -Be 'Passed'
        ($results | Where-Object { $_.Id -eq 'V-302' }).CurrentValue | Should -Be 'V-302.a: ValueName=Good; V-302.b: (unread)'
        Should -Invoke Get-DscResource -Times 0 -Exactly
    }
    It 'passes Registry ValueData as a string array and drops empty values' {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{ Id = 'V-500'; Name = 'Registry with value'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-500'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = 'ValueData=Allow'; SubRules = @([pscustomobject]@{ Id = 'V-500'; ResourceName = 'Registry'; Properties = @{ Ensure = 'Present'; Key = 'HKLM:\Software\Test'; ValueData = 'Allow'; ValueName = 'Value'; ValueType = 'String' }; Skipped = $false }) }
                [pscustomobject]@{ Id = 'V-501'; Name = 'Registry with empty value'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-501'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = 'ValueData='; SubRules = @([pscustomobject]@{ Id = 'V-501'; ResourceName = 'Registry'; Properties = @{ Ensure = 'Absent'; Key = 'HKLM:\Software\Test'; ValueData = ''; ValueName = 'Empty'; ValueType = 'String' }; Skipped = $false }) }
            )
        }
        Mock Get-DscResource { throw 'Get-DscResource must not be used' }
        Mock Invoke-DscResource {
            return [pscustomobject]@{ Ensure = [string]$Property['Ensure']; Key = [string]$Property['Key']; ValueData = $Property['ValueData']; ValueName = [string]$Property['ValueName']; ValueType = [string]$Property['ValueType'] }
        }
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @(
                [pscustomobject]@{ ResourceId = '[Registry][V-500][high][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
                [pscustomobject]@{ ResourceId = '[Registry][V-501][high][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
            )
            ResourcesNotInDesiredState = @()
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        ($results | Where-Object { $_.Id -eq 'V-500' }).CurrentValue | Should -Be 'Ensure=Present; Key=HKLM:\Software\Test; ValueData=Allow; ValueName=Value; ValueType=String'
        ($results | Where-Object { $_.Id -eq 'V-501' }).CurrentValue | Should -Be 'Ensure=Absent; Key=HKLM:\Software\Test; ValueData=; ValueName=Empty; ValueType=String'
        Should -Invoke Invoke-DscResource -Times 1 -Exactly -ParameterFilter { $Property['ValueName'] -eq 'Value' -and $Property['ValueData'] -is [string[]] -and @($Property['ValueData']).Count -eq 1 -and $Property['ValueData'][0] -eq 'Allow' }
        Should -Invoke Invoke-DscResource -Times 1 -Exactly -ParameterFilter { $Property['ValueName'] -eq 'Empty' -and $Property['ValueData'] -is [string[]] -and @($Property['ValueData']).Count -eq 0 }
    }
    It 'prints only the sub-rule compared properties from a noisy WindowsOptionalFeature Get result' {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{ Id = 'V-600'; Name = 'Optional feature'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-600'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = 'Name=SimpleTCP'; SubRules = @([pscustomobject]@{ Id = 'V-600'; ResourceName = 'WindowsOptionalFeature'; Properties = @{ Name = 'SimpleTCP'; Ensure = 'Present' }; Skipped = $false }) }
            )
        }
        Mock Get-DscResource { throw 'Get-DscResource must not be used' }
        Mock Invoke-DscResource {
            return [pscustomobject]@{
                CimInstanceProperties = @(
                    [pscustomobject]@{ Name = 'ConfigurationName'; Value = 'Baseline' }
                    [pscustomobject]@{ Name = 'CustomProperties'; Value = @('a', 'b') }
                    [pscustomobject]@{ Name = 'Description'; Value = 'A long noisy description' }
                    [pscustomobject]@{ Name = 'DisplayName'; Value = 'Simple TCP/IP Services' }
                    [pscustomobject]@{ Name = 'Ensure'; Value = 'Present' }
                    [pscustomobject]@{ Name = 'Name'; Value = 'SimpleTCP' }
                    [pscustomobject]@{ Name = 'State'; Value = 'Present' }
                )
            }
        }
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[WindowsOptionalFeature][V-600][medium][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' })
            ResourcesNotInDesiredState = @()
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        ($results | Where-Object { $_.Id -eq 'V-600' }).CurrentValue | Should -Be 'Ensure=Present; Name=SimpleTCP'
        Should -Invoke Invoke-DscResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'WindowsOptionalFeature' -and ("$($ModuleName.RequiredVersion)" -eq '2.12.0.0') -and -not "$($ModuleName.ModuleVersion)$($ModuleName.Version)" }
        Should -Invoke Get-DscResource -Times 0 -Exactly
    }
    It 'uses ModuleName and ModuleVersion from each result entry and never calls Get-DscResource' {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{ Id = 'V-700'; Name = 'Registry rule'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-700'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = ''; SubRules = @([pscustomobject]@{ Id = 'V-700'; ResourceName = 'Registry'; Properties = @{ Ensure = 'Present'; Key = 'HKLM:\Software\Test'; ValueName = 'One' }; Skipped = $false }) }
                [pscustomobject]@{ Id = 'V-701'; Name = 'Feature rule'; Severity = 'Medium'; IsManual = $false; SubRuleIds = @('V-701'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = ''; SubRules = @([pscustomobject]@{ Id = 'V-701'; ResourceName = 'WindowsOptionalFeature'; Properties = @{ Ensure = 'Present'; Name = 'Two' }; Skipped = $false }) }
            )
        }
        Mock Get-DscResource { [pscustomobject]@{ Name = $Name; Module = [pscustomobject]@{ Name = 'WrongModule'; Version = '9.9.9' } } }
        Mock Invoke-DscResource {
            if ($Name -eq 'Registry') { return [pscustomobject]@{ ValueName = 'One' } }
            return [pscustomobject]@{ Name = 'Two'; Ensure = 'Present' }
        }
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @(
                [pscustomobject]@{ ResourceId = '[Registry][V-700][high][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
                [pscustomobject]@{ ResourceId = '[WindowsOptionalFeature][V-701][medium][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.13.0.0' }
            )
            ResourcesNotInDesiredState = @()
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        ($results | Where-Object { $_.Id -eq 'V-700' }).CurrentValue | Should -Be 'ValueName=One'
        ($results | Where-Object { $_.Id -eq 'V-701' }).CurrentValue | Should -Be 'Ensure=Present; Name=Two'
        Should -Invoke Invoke-DscResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'Registry' -and ("$($ModuleName.ModuleName)$($ModuleName.Name)" -eq 'PSDscResources') -and ("$($ModuleName.RequiredVersion)" -eq '2.12.0.0') -and -not "$($ModuleName.ModuleVersion)$($ModuleName.Version)" }
        Should -Invoke Invoke-DscResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'WindowsOptionalFeature' -and ("$($ModuleName.ModuleName)$($ModuleName.Name)" -eq 'PSDscResources') -and ("$($ModuleName.RequiredVersion)" -eq '2.13.0.0') -and -not "$($ModuleName.ModuleVersion)$($ModuleName.Version)" }
        Should -Invoke Get-DscResource -Times 0 -Exactly
    }
    It 'leaves CurrentValue null when the result entry is missing or lacks module metadata, without Get-DscResource fallback' {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{ Id = 'V-710'; Name = 'Entry without module'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-710'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = ''; SubRules = @([pscustomobject]@{ Id = 'V-710'; ResourceName = 'Registry'; Properties = @{ Ensure = 'Present'; Key = 'HKLM:\Software\Test'; ValueName = 'NoMeta' }; Skipped = $false }) }
                [pscustomobject]@{ Id = 'V-711'; Name = 'No entry'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-711'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = ''; SubRules = @([pscustomobject]@{ Id = 'V-711'; ResourceName = 'Registry'; Properties = @{ Ensure = 'Present'; Key = 'HKLM:\Software\Test'; ValueName = 'NoEntry' }; Skipped = $false }) }
            )
        }
        Mock Get-DscResource { [pscustomobject]@{ Name = $Name; Module = [pscustomobject]@{ Name = 'PSDscResources'; Version = '2.12.0.0' } } }
        Mock Invoke-DscResource { [pscustomobject]@{ ValueName = 'ShouldNotRead'; ValueData = '1' } }
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-710][high][SRG]::[WindowsClient]Baseline'; ModuleName = ''; ModuleVersion = '' })
            ResourcesNotInDesiredState = @()
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        ($results | Where-Object { $_.Id -eq 'V-710' }).Result | Should -Be 'Passed'
        ($results | Where-Object { $_.Id -eq 'V-710' }).CurrentValue | Should -BeNullOrEmpty
        ($results | Where-Object { $_.Id -eq 'V-711' }).Result | Should -Be 'NotRead'
        ($results | Where-Object { $_.Id -eq 'V-711' }).CurrentValue | Should -BeNullOrEmpty
        Should -Invoke Invoke-DscResource -Times 0 -Exactly
        Should -Invoke Get-DscResource -Times 0 -Exactly
    }
    It 'leaves CurrentValue null when only one of ModuleName and ModuleVersion is present' -ForEach @(
        @{ Label = 'no version'; Module = 'PSDscResources'; Version = '' }
        @{ Label = 'no name'; Module = ''; Version = '2.12.0.0' }
    ) {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @([pscustomobject]@{ Id = 'V-720'; Name = 'Half metadata'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-720'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = ''; SubRules = @([pscustomobject]@{ Id = 'V-720'; ResourceName = 'Registry'; Properties = @{ Ensure = 'Present'; Key = 'HKLM:\Software\Test'; ValueName = 'Half' }; Skipped = $false }) })
        }
        Mock Invoke-DscResource { [pscustomobject]@{ ValueName = 'ShouldNotRead' } }
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-720][high][SRG]::[WindowsClient]Baseline'; ModuleName = $Module; ModuleVersion = $Version })
            ResourcesNotInDesiredState = @()
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        $results[0].Result | Should -Be 'Passed'
        $results[0].CurrentValue | Should -BeNullOrEmpty
        Should -Invoke Invoke-DscResource -Times 0 -Exactly
    }
    It 'keeps the result and leaves CurrentValue null when a sub-rule Properties value is not a dictionary' {
        $definition = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @([pscustomobject]@{ Id = 'V-730'; Name = 'Bad properties'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-730'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = ''; SubRules = @([pscustomobject]@{ Id = 'V-730'; ResourceName = 'Registry'; Properties = [pscustomobject]@{ Key = 'HKLM:\X' }; Skipped = $false }) })
        }
        Mock Invoke-DscResource { [pscustomobject]@{ ValueName = 'ShouldNotRead' } }
        $dscResult = [pscustomobject]@{
            ResourcesInDesiredState = @()
            ResourcesNotInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-730][high][SRG]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' })
        }
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        $results[0].Result | Should -Be 'Failed'
        $results[0].CurrentValue | Should -BeNullOrEmpty
        Should -Invoke Invoke-DscResource -Times 0 -Exactly
    }
}

Describe 'Resolve-StigAuditDomain' {
    It 'returns no domain or forest for a workgroup computer and never looks up a forest' {
        Mock Get-StigAuditForestName -ModuleName DisaStig { throw 'must not be called' }
        $domain = Resolve-StigAuditDomain -PartOfDomain $false -DomainName 'WORKGROUP'
        $domain.DomainName | Should -Be ''
        $domain.ForestName | Should -Be ''
        Should -Invoke Get-StigAuditForestName -ModuleName DisaStig -Times 0 -Exactly
    }
    It 'returns the domain and its forest for a joined computer' {
        Mock Get-StigAuditForestName -ModuleName DisaStig { 'corp.example' }
        $domain = Resolve-StigAuditDomain -PartOfDomain $true -DomainName 'child.corp.example'
        $domain.DomainName | Should -Be 'child.corp.example'
        $domain.ForestName | Should -Be 'corp.example'
    }
    It 'still binds the old -Domain name' {
        Mock Get-StigAuditForestName -ModuleName DisaStig { 'corp.example' }
        (Resolve-StigAuditDomain -PartOfDomain $true -Domain 'corp.example').DomainName | Should -Be 'corp.example'
    }
    It 'resolves each piped object by property name' {
        Mock Get-StigAuditForestName -ModuleName DisaStig { 'corp.example' }
        $in = [pscustomobject]@{ PartOfDomain = $true; Domain = 'a.corp.example' }, [pscustomobject]@{ PartOfDomain = $false; Domain = 'WORKGROUP' }
        $out = @($in | Resolve-StigAuditDomain)
        $out.Count | Should -Be 2
        $out[0].DomainName | Should -Be 'a.corp.example'
        $out[1].DomainName | Should -Be ''
    }
    It 'warns and uses the domain as the forest when the forest cannot be read' {
        Mock Get-StigAuditForestName -ModuleName DisaStig { throw 'no domain controller' }
        Mock Write-Warning -ModuleName DisaStig { }
        $domain = Resolve-StigAuditDomain -PartOfDomain $true -DomainName 'corp.example'
        $domain.ForestName | Should -Be 'corp.example'
        Should -Invoke Write-Warning -ModuleName DisaStig -Times 1 -Exactly -ParameterFilter { $Message -like '*forest*corp.example*' }
    }
}

Describe 'Get-StigConfigurationText' {
    It 'passes DomainName and ForestName only when both are given' {
        InModuleScope DisaStig {
            $client = [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = '' }
            $joined = Get-StigConfigurationText -Target $client -StigVersion '2.7' -DomainName 'corp.example' -ForestName 'corp.example'
            $joined | Should -Match "DomainName = 'corp\.example'"
            $joined | Should -Match "ForestName = 'corp\.example'"
            Get-StigConfigurationText -Target $client -StigVersion '2.7' | Should -Not -Match 'DomainName|ForestName'
        }
    }
    It 'generates client and server configurations with the pinned versions and no apply call' {
        InModuleScope DisaStig {
            $client = [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = '' }
            $text = Get-StigConfigurationText -Target $client -StigVersion '2.7'
            $text | Should -Match 'WindowsClient Baseline'
            $text | Should -Match "OsVersion = '11'"
            $text | Should -Match "StigVersion = '2.7'"
            $text | Should -Match 'ModuleVersion 4\.30\.0'
            $text | Should -Not -Match 'OsRole'
            $server = [pscustomobject]@{ Technology = 'WindowsServer'; OsVersion = '2025'; OsRole = 'DC' }
            $serverText = Get-StigConfigurationText -Target $server -StigVersion '1.1'
            $serverText | Should -Match 'WindowsServer Baseline'
            $serverText | Should -Match "OsRole = 'DC'"
            $text + $serverText | Should -Not -Match 'Start-DscConfiguration'
        }
    }
    It 'adds SkipRule only when IDs are given and refuses an ID that is not a rule ID' {
        InModuleScope DisaStig {
            $client = [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = '' }
            Get-StigConfigurationText -Target $client -StigVersion '2.7' | Should -Not -Match 'SkipRule'
            Get-StigConfigurationText -Target $client -StigVersion '2.7' -SkipRule 'V-1', 'V-2.a' | Should -Match "SkipRule = @\('V-1', 'V-2\.a'\)"
            foreach ($bad in "V-1'); Remove-Item x; ('", '', "V-1`n", "V-1$([char]0x2019)", "V-$([char]0x0661)") { { Get-StigConfigurationText -Target $client -StigVersion '2.7' -SkipRule $bad } | Should -Throw '*not a rule ID*' }
            { Get-StigConfigurationText -Target $client -StigVersion '2.7' -SkipRule @($null) } | Should -Throw '*not a rule ID*'
        }
    }
}

Describe 'Invoke-StigMofCompile' {
    It 'removes the temp folder and rethrows when compiling the configuration fails' {
        $tempRoot = Join-Path -Path $TestDrive -ChildPath ('temp-root-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $tempRoot -Force
        $previousTemp = $env:TEMP
        try {
            $env:TEMP = $tempRoot
            Mock Get-StigConfigurationText -ModuleName DisaStig { "throw 'compile boom'" }
            { Invoke-StigMofCompile -Target ([pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = '' }) -StigVersion '2.7' -SkipRule 'V-1', 'V-2' } | Should -Throw '*compile boom*'
            Should -Invoke Get-StigConfigurationText -ModuleName DisaStig -Times 1 -Exactly -ParameterFilter { ($SkipRule -join ',') -eq 'V-1,V-2' }
            @(Get-ChildItem -LiteralPath $tempRoot -Force).Count | Should -Be 0
        } finally {
            $env:TEMP = $previousTemp
        }
    }

    It 'removes resources for manual rules and preserves exact MOF bytes: <Case>' -ForEach @(
        @{ Case = 'UTF-16 LE'; Encoding = [System.Text.Encoding]::Unicode }
        @{ Case = 'UTF-8 with BOM'; Encoding = (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true) }
        @{ Case = 'UTF-8 without BOM'; Encoding = (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false) }
    ) {
        $path = Join-Path -Path $TestDrive -ChildPath ('manual-' + [guid]::NewGuid().ToString('N') + '.mof')
        $kept = "instance of MSFT_RegistryResource as `$MSFT_RegistryResource1ref`r`n{`r`nResourceID = `"[Registry][V-2][medium][SRG]::[WindowsServer]Baseline`";`r`n ValueName = `"Enabled`";`r`n};`r`n"
        $manual = "instance of DSC_CertificateImport as `$DSC_CertificateImport1ref`r`n{`r`nResourceID = `"[CertificateImport][V-1][medium][SRG]::[WindowsServer]Baseline`";`r`n Thumbprint = NULL;`r`n};`r`n"
        $expectedText = "/* header */`r`n$kept"
        $content = $expectedText + $manual
        [System.IO.File]::WriteAllText($path, $content, $Encoding)
        $definition = [pscustomobject]@{
            Rules = @(
                [pscustomobject]@{ Id = 'V-1'; IsManual = $true }
                [pscustomobject]@{ Id = 'V-2'; IsManual = $false }
            )
        }

        InModuleScope DisaStig -Parameters @{ MofPath = $path; Definition = $definition } {
            Remove-StigManualRuleResource -MofPath $MofPath -Definition $Definition -Confirm:$false -WhatIf:$false
        }

        $expectedBytes = @($Encoding.GetPreamble()) + @($Encoding.GetBytes($expectedText))
        $bytes = [System.IO.File]::ReadAllBytes($path)
        $bytes | Should -Be $expectedBytes
    }
    It 'creates and cleans up its temp folder without a second confirmation when ConfirmPreference is Low' {
        # Set-DisaStigSettings asks once for the whole run; the compile's own file operations must
        # not prompt again (a declined prompt left no folder and WriteAllText failed).
        $tempRoot = Join-Path -Path $TestDrive -ChildPath ('temp-root-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $tempRoot -Force
        $previousTemp = $env:TEMP
        $previousConfirm = $global:ConfirmPreference
        try {
            $env:TEMP = $tempRoot
            $target = [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = '' }
            # Pester's own Mock setup also honors ConfirmPreference, so Low is set only around the calls.
            Mock Get-StigConfigurationText -ModuleName DisaStig { "function StigAuditConfiguration { param(`$OutputPath) [System.IO.File]::WriteAllText((Join-Path -Path `$OutputPath -ChildPath 'localhost.mof'), 'mof') }" }
            $global:ConfirmPreference = 'Low'
            $compile = Invoke-StigMofCompile -Target $target -StigVersion '2.7'
            $global:ConfirmPreference = $previousConfirm
            Test-Path -LiteralPath $compile.MofPath -PathType Leaf | Should -BeTrue
            Mock Get-StigConfigurationText -ModuleName DisaStig { "throw 'compile boom'" }
            $global:ConfirmPreference = 'Low'
            $failure = $null
            try { $null = Invoke-StigMofCompile -Target $target -StigVersion '2.7' } catch { $failure = $_ }
            $global:ConfirmPreference = $previousConfirm
            "$failure" | Should -BeLike '*compile boom*'
            @(Get-ChildItem -LiteralPath $tempRoot -Force).Count | Should -Be 1
        } finally {
            $global:ConfirmPreference = $previousConfirm
            $env:TEMP = $previousTemp
        }
    }
}

Describe 'Invoke-StigAudit' {
    BeforeEach {
        $script:XccdfPath = Join-Path -Path $TestDrive -ChildPath 'U_MS_Windows_11_STIG_V2R7_Manual-xccdf.xml'
        $script:Rules = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{ Id = 'V-100'; Name = 'Automated rule'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-100'); DuplicateOf = ''; RecommendedValue = 'ValueData=1' }
                [pscustomobject]@{ Id = 'V-200'; Name = 'Manual rule'; Severity = 'Medium'; IsManual = $true; SubRuleIds = @(); DuplicateOf = ''; RecommendedValue = '' }
            )
        }
        $script:TempDirectory = Join-Path -Path $TestDrive -ChildPath ('compile-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:TempDirectory -Force
        $script:MofPath = Join-Path -Path $script:TempDirectory -ChildPath 'localhost.mof'
        [System.IO.File]::WriteAllText($script:MofPath, '')
        Mock Test-StigAuditHost { }
        Mock Get-StigMissingPrerequisite { @() }
        Mock Import-Module { }
        Mock Get-StigPowerStigModuleBase { 'C:\ProgramFiles\PowerShell\Modules\PowerSTIG\4.30.0' }
        Mock Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = 'Microsoft Windows 11 Enterprise'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; OperatingSystemSKU = 48; CSName = 'HOST01'; DomainRole = 1; PartOfDomain = $false; Domain = 'WORKGROUP' } }
        Mock Select-StigRelease { '2.7' }
        Mock Get-StigDefinition { [pscustomobject]@{ Benchmark = $script:Rules.Benchmark; BenchmarkVersion = $script:Rules.BenchmarkVersion; ReleaseInfo = 'Release: 7 Benchmark Date: 01 Apr 2026 3.5.2 1.10.0'; StigTitle = 'Microsoft Windows 11 Security Technical Implementation Guide'; XccdfPath = $script:XccdfPath; Rules = $script:Rules.Rules } }
        Mock Invoke-StigMofCompile { [pscustomobject]@{ MofPath = $script:MofPath; TempDirectory = $script:TempDirectory } }
        Mock Test-DscConfiguration {
            [pscustomobject]@{
                PSComputerName = 'localhost'; InDesiredState = $false
                ResourcesInDesiredState = @(
                    [pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-100][high][SRG-OS-1]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
                    [pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-200][medium][SRG-OS-2]::[WindowsClient]Baseline'; ModuleName = 'PSDscResources'; ModuleVersion = '2.12.0.0' }
                )
                ResourcesNotInDesiredState = @()
            }
        }
        Mock Start-DscConfiguration { throw 'Start-DscConfiguration must not be called.' }
        # Where PowerSTIG is installed the mock binds its real parameters: the XccdfPath check
        # needs a real STIG file, and the paths arrive typed, so filters compare them as text.
        Mock New-StigCheckList -RemoveParameterValidation XccdfPath { }
        Mock Update-StigChecklistStatus { }
    }
    It 'refuses an unsupported operating system under -WhatIf, before the approval point, under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = 'Microsoft Windows Server 2012 R2 Standard'; Version = '6.3.9600'; BuildNumber = 9600; ProductType = 3; OperatingSystemSKU = 7; CSName = 'HOST01'; DomainRole = 3; PartOfDomain = $false; Domain = 'WORKGROUP' } }
        $ErrorActionPreference = $Preference

        { Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-2012.json') -WhatIf } | Should -Throw '*2012 R2*'
        Should -Invoke Import-Module -Times 0 -Exactly -ParameterFilter { $Name -eq 'PowerSTIG' }
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
    }

    It 'tests the reference configuration, cleans the temp folder and never calls Start-DscConfiguration' {
        $report = Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-no-apply.json')
        Should -Invoke Test-DscConfiguration -Times 1 -Exactly -ParameterFilter { $ReferenceConfiguration -eq $script:MofPath }
        Should -Invoke Start-DscConfiguration -Times 0 -Exactly
        Should -Invoke Invoke-StigMofCompile -Times 1 -Exactly
        Should -Invoke New-StigCheckList -Times 0 -Exactly
        $report.SchemaVersion | Should -Be 1
        $report.Tool | Should -Be 'PowerSTIG'
        $report.ToolVersion | Should -Be '4.30.0'
        $report.Benchmark | Should -Be 'Windows 11 STIG'
        $report.BenchmarkVersion | Should -Be 'V2R7'
        Test-Path -LiteralPath $script:TempDirectory | Should -BeFalse
    }
    It 'passes compatibility skips and the definition to the compile' {
        Mock Get-StigCompatibilitySkipRule { @('V-200') }
        $null = Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-skip.json')
        Should -Invoke Invoke-StigMofCompile -Times 1 -Exactly -ParameterFilter {
            ($SkipRule -join ',') -eq 'V-200' -and
            $Definition.Benchmark -eq $script:Rules.Benchmark -and
            $Definition.BenchmarkVersion -eq $script:Rules.BenchmarkVersion -and
            $Definition.XccdfPath -eq $script:XccdfPath
        }
    }
    It 'writes UTF-8 JSON without a BOM, keeps manual rules Manual and keeps Results an array' {
        $outputPath = Join-Path -Path $TestDrive -ChildPath 'report.json'
        $null = Invoke-StigAudit -OutputPath $outputPath
        $bytes = [System.IO.File]::ReadAllBytes($outputPath)
        ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeFalse
        $text = [System.IO.File]::ReadAllText($outputPath)
        $text | Should -Match '"StartedUtc":\s*"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z"'
        $json = $text | ConvertFrom-Json
        $json.ComputerName | Should -Be 'HOST01'
        $json.OSCaption | Should -Be 'Microsoft Windows 11 Enterprise'
        $json.OSVersion | Should -Be '10.0.26100'
        $json.OSBuild | Should -Be 26100
        @($json.Results).Count | Should -Be 2
        ($json.Results | Where-Object { $_.Id -eq 'V-100' }).Result | Should -Be 'Passed'
        ($json.Results | Where-Object { $_.Id -eq 'V-200' }).Result | Should -Be 'Manual'
        ($json.Results | Where-Object { $_.Id -eq 'V-200' }).CurrentValue | Should -BeNullOrEmpty
        $onePath = Join-Path -Path $TestDrive -ChildPath 'one.json'
        Save-StigAuditReport -Report ([pscustomobject]@{ Results = @([pscustomobject]@{ Id = 'V-1' }) }) -Path $onePath
        ([System.IO.File]::ReadAllText($onePath)) | Should -Match '"Results":\s*\['
    }
    It 'writes ISO 8601 UTC timestamps when the current culture is fi-FI' {
        if (-not (Test-CultureData -Name 'fi-FI')) {
            Set-ItResult -Skipped -Because 'this host has no fi-FI culture data (globalization-invariant mode)'
            return
        }
        $previousCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('fi-FI')
            $outputPath = Join-Path -Path $TestDrive -ChildPath 'report-fifi.json'
            $null = Invoke-StigAudit -OutputPath $outputPath
            $text = [System.IO.File]::ReadAllText($outputPath)
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $previousCulture
        }
        $text | Should -Match '"StartedUtc":\s*"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z"'
        $text | Should -Match '"FinishedUtc":\s*"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z"'
    }
    It 'resolves relative OutputPath and ChecklistPath under the PowerShell current location' {
        Push-Location -LiteralPath $TestDrive
        try {
            $expectedDir = (Get-Location).ProviderPath
            $null = Invoke-StigAudit -OutputPath 'relative.json' -ChecklistPath 'relative.ckl'
        } finally {
            Pop-Location
        }
        Test-Path -LiteralPath (Join-Path -Path $expectedDir -ChildPath 'relative.json') -PathType Leaf | Should -BeTrue
        Should -Invoke New-StigCheckList -Times 1 -Exactly -ParameterFilter { "$OutputPath" -eq (Join-Path -Path $expectedDir -ChildPath 'relative.ckl') }
    }
    It 'fails before auditing when OutputPath or ChecklistPath parent folder is missing' {
        $missingFolder = Join-Path -Path $TestDrive -ChildPath 'missing-folder'
        { Invoke-StigAudit -OutputPath (Join-Path -Path $missingFolder -ChildPath 'report.json') } | Should -Throw '*Output folder was not found*'
        { Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-ok.json') -ChecklistPath (Join-Path -Path $missingFolder -ChildPath 'report.ckl') } | Should -Throw '*Checklist folder was not found*'
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
        Should -Invoke Test-DscConfiguration -Times 0 -Exactly
    }
    It 'calls New-StigCheckList with the result and XCCDF path only when ChecklistPath is given' {
        $outputPath = Join-Path -Path $TestDrive -ChildPath 'report-ckl.json'
        $checklistPath = Join-Path -Path $TestDrive -ChildPath 'report.ckl'
        $null = Invoke-StigAudit -OutputPath $outputPath -ChecklistPath $checklistPath
        Should -Invoke New-StigCheckList -Times 1 -Exactly -ParameterFilter { "$XccdfPath" -eq $script:XccdfPath -and "$OutputPath" -eq $checklistPath -and $null -ne $DscResults }
    }
    It 'writes the JSON report before the checklist so a checklist failure keeps the report' {
        $outputPath = Join-Path -Path $TestDrive -ChildPath 'report-before-ckl.json'
        Mock New-StigCheckList -RemoveParameterValidation XccdfPath { throw 'checklist failed' }
        { Invoke-StigAudit -OutputPath $outputPath -ChecklistPath (Join-Path -Path $TestDrive -ChildPath 'fail.ckl') } | Should -Throw '*checklist failed*'
        Test-Path -LiteralPath $outputPath -PathType Leaf | Should -BeTrue
    }
    It 'rejects a ChecklistPath equal to OutputPath, ignoring case, before compiling' {
        $outputPath = Join-Path -Path $TestDrive -ChildPath 'same.ckl'
        $checklistPath = Join-Path -Path $TestDrive -ChildPath 'SAME.CKL'
        { Invoke-StigAudit -OutputPath $outputPath -ChecklistPath $checklistPath } | Should -Throw '*must differ from OutputPath*'
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
    }
    It 'passes the domain and forest of a joined computer to the compile' {
        Mock Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = 'Microsoft Windows 11 Enterprise'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; OperatingSystemSKU = 4; CSName = 'HOST01'; DomainRole = 1; PartOfDomain = $true; Domain = 'corp.example' } }
        Mock Get-StigAuditForestName -ModuleName DisaStig { 'corp.example' }
        $null = Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-joined.json')
        Should -Invoke Invoke-StigMofCompile -Times 1 -Exactly -ParameterFilter { $DomainName -eq 'corp.example' -and $ForestName -eq 'corp.example' }
    }
    It 'passes the caller warning preference <Preference> to the forest warning' -ForEach @(
        @{ Preference = 'SilentlyContinue'; Expected = 0 }
        @{ Preference = 'Continue'; Expected = 1 }
    ) {
        Mock Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = 'Microsoft Windows 11 Enterprise'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; OperatingSystemSKU = 4; CSName = 'HOST01'; DomainRole = 1; PartOfDomain = $true; Domain = 'corp.example' } }
        Mock Get-StigAuditForestName -ModuleName DisaStig { throw 'no domain controller' }
        $WarningPreference = $Preference
        $output = @(Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath "report-warning-$Preference.json") 3>&1)
        $warnings = @($output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] -and $_.Message -like '*forest*corp.example*' })
        $warnings.Count | Should -Be $Expected
        Should -Invoke Invoke-StigMofCompile -Times 1 -Exactly -ParameterFilter { $ForestName -eq 'corp.example' }
    }
    It 'clears the PowerSTIG checklist cache before New-StigCheckList and then sets statuses from the report' {
        $script:Calls = @()
        Mock Clear-StigChecklistCache { $script:Calls += 'clear' }
        Mock New-StigCheckList -RemoveParameterValidation XccdfPath { $script:Calls += 'export' }
        Mock Update-StigChecklistStatus { $script:Calls += 'status' }
        $checklistPath = Join-Path -Path $TestDrive -ChildPath 'cache.ckl'
        $null = Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-cache.json') -ChecklistPath $checklistPath
        $script:Calls | Should -Be @('clear', 'export', 'status')
        # The run was approved once; the checklist write must not ask again.
        Should -Invoke Update-StigChecklistStatus -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey('Confirm') -and -not $Confirm }
        Should -Invoke Update-StigChecklistStatus -Times 1 -Exactly -ParameterFilter { $Path -eq $checklistPath -and (@($Results) | Where-Object { $_.Id -eq 'V-100' }).Result -eq 'Passed' }
    }
    It 'cleans up the temp folder without asking again after the one approval' {
        Mock Remove-Item { }
        $null = Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-cleanup.json')
        Should -Invoke Remove-Item -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $script:TempDirectory -and $PesterBoundParameters.ContainsKey('Confirm') -and -not $Confirm -and $PesterBoundParameters.ContainsKey('WhatIf') -and -not $WhatIf }
    }
    It 'rejects a ChecklistPath that does not end in .ckl before compiling' {
        { Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-bad.json') -ChecklistPath (Join-Path -Path $TestDrive -ChildPath 'bad.txt') } | Should -Throw '*must end in .ckl*'
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
    }
    It 'names every missing prerequisite and compiles nothing' {
        Mock Get-StigMissingPrerequisite { @('Administrator elevation', 'WinRM service (not installed)') }
        { Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-missing.json') } | Should -Throw '*Missing: Administrator elevation; WinRM service (not installed)*'
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
        Should -Invoke Test-DscConfiguration -Times 0 -Exactly
    }
    It 'installs the missing prerequisites with -InstallPrerequisites and audits once they are satisfied' {
        $script:MissingCount = 0
        Mock Get-StigMissingPrerequisite {
            $script:MissingCount++
            if ($script:MissingCount -eq 1) { @('PowerSTIG 4.30.0 (not installed)') } else { @() }
        }
        Mock Install-StigPrerequisite { $script:InstallSource = $Source }
        $null = Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-install.json') -InstallPrerequisites -PrerequisiteSource 'LocalPsRepo'
        Should -Invoke Install-StigPrerequisite -Times 1 -Exactly -ParameterFilter { $Source -eq 'LocalPsRepo' }
        Should -Invoke Invoke-StigMofCompile -Times 1 -Exactly
    }
    It 'forwards an explicit -Confirm:$false and -WhatIf to the install helper' {
        Mock Get-StigMissingPrerequisite { @('PowerSTIG 4.30.0 (not installed)') }
        Mock Install-StigPrerequisite { }
        $report = Join-Path -Path $TestDrive -ChildPath 'report-install-confirm.json'
        { Invoke-StigAudit -OutputPath $report -InstallPrerequisites -Confirm:$false } | Should -Throw '*Missing: PowerSTIG 4.30.0*'
        Should -Invoke Install-StigPrerequisite -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey('Confirm') -and -not $PesterBoundParameters['Confirm'] }
        { Invoke-StigAudit -OutputPath $report -InstallPrerequisites -WhatIf } | Should -Throw '*Missing: PowerSTIG 4.30.0*'
        Should -Invoke Install-StigPrerequisite -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey('WhatIf') -and $PesterBoundParameters['WhatIf'] }
    }

    It 'does not install when -InstallPrerequisites is omitted and still names what is missing' {
        Mock Get-StigMissingPrerequisite { @('PowerSTIG 4.30.0 (not installed)') }
        Mock Install-StigPrerequisite { throw 'must not be called without -InstallPrerequisites' }
        { Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-noinstall.json') } | Should -Throw '*Missing: PowerSTIG 4.30.0 (not installed)*'
        Should -Invoke Install-StigPrerequisite -Times 0 -Exactly
    }
    It 'reports a missing prerequisite that remains after a declined install' {
        Mock Get-StigMissingPrerequisite { @('PowerSTIG 4.30.0 (not installed)') }
        Mock Install-StigPrerequisite { }
        { Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-declined.json') -InstallPrerequisites } | Should -Throw '*Missing: PowerSTIG 4.30.0 (not installed)*'
        Should -Invoke Install-StigPrerequisite -Times 1 -Exactly
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
    }
    It 'asks for an administrator account on the target when a remote session is not elevated, under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Get-StigMissingPrerequisite { @('Administrator elevation (run Windows PowerShell 5.1 as Administrator)', 'WinRM service (not installed)') }
        $ErrorActionPreference = $Preference
        { Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'local.json') } | Should -Throw '*Missing: Administrator elevation (run Windows PowerShell 5.1 as Administrator); WinRM*'
        $PSSenderInfo = 'a remote session'
        { Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'remote.json') } | Should -Throw "*Missing: Administrator elevation on $([Environment]::MachineName) (connect with an account that is an administrator on the target*UAC remote restrictions*); WinRM service (not installed)"
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
    }
    It 'keeps the remote target-account guidance when the installer reports an elevation blocker' {
        Mock Get-StigMissingPrerequisite { @('Administrator elevation (run Windows PowerShell 5.1 as Administrator)') }
        Mock Install-StigPrerequisite { throw 'Cannot install the missing prerequisites because this needs a change install cannot make: Administrator elevation (run Windows PowerShell 5.1 as Administrator)' }
        $PSSenderInfo = 'a remote session'
        { Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-remote-install.json') -InstallPrerequisites -Confirm:$false } | Should -Throw "*cannot make: Administrator elevation on $([Environment]::MachineName) (connect with an account that is an administrator on the target*UAC remote restrictions*"
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
    }
    It 'stops before compiling when the prerequisite check reports a Restricted machine execution policy' {
        Mock Get-StigMissingPrerequisite { @('Machine execution policy Restricted (LocalMachine); run Set-ExecutionPolicy -Scope LocalMachine RemoteSigned from an elevated 64-bit Windows PowerShell 5.1 session') }
        { Invoke-StigAudit -OutputPath (Join-Path -Path $TestDrive -ChildPath 'report-policy.json') } | Should -Throw '*Machine execution policy Restricted*Set-ExecutionPolicy -Scope LocalMachine RemoteSigned*'
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
        Should -Invoke Test-DscConfiguration -Times 0 -Exactly
    }
    It 'fills CurrentValue for automated rules from a read-only Get and keeps manual rules null' {
        $script:Rules = [pscustomobject]@{
            Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'
            Rules = @(
                [pscustomobject]@{ Id = 'V-100'; Name = 'Automated rule'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-100'); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = 'ValueData=1'; SubRules = @([pscustomobject]@{ Id = 'V-100'; ResourceName = 'Registry'; Properties = @{ Ensure = 'Present'; Key = 'HKLM:\Software\Test'; ValueData = '1'; ValueName = 'TestValue' }; Skipped = $false }) }
                [pscustomobject]@{ Id = 'V-200'; Name = 'Manual rule'; Severity = 'Medium'; IsManual = $true; SubRuleIds = @(); SkippedSubRuleIds = @(); DuplicateOf = ''; RecommendedValue = ''; SubRules = @() }
            )
        }
        Mock Get-DscResource { throw 'Get-DscResource must not be used' }
        Mock Invoke-DscResource { [pscustomobject]@{ Ensure = 'Present'; Key = 'HKLM:\Software\Test'; ValueName = 'TestValue'; ValueData = '1'; CustomProperties = @('noise') } }
        $outputPath = Join-Path -Path $TestDrive -ChildPath 'report-current.json'
        $null = Invoke-StigAudit -OutputPath $outputPath
        $json = [System.IO.File]::ReadAllText($outputPath) | ConvertFrom-Json
        ($json.Results | Where-Object { $_.Id -eq 'V-100' }).CurrentValue | Should -Be 'Ensure=Present; Key=HKLM:\Software\Test; ValueData=1; ValueName=TestValue'
        ($json.Results | Where-Object { $_.Id -eq 'V-200' }).CurrentValue | Should -BeNullOrEmpty
        Should -Invoke Invoke-DscResource -Times 1 -Exactly -ParameterFilter { $Method -eq 'Get' -and $Property['ValueData'] -is [string[]] -and ("$($ModuleName.RequiredVersion)" -eq '2.12.0.0') -and -not "$($ModuleName.ModuleVersion)$($ModuleName.Version)" }
        Should -Invoke Invoke-DscResource -Times 0 -Exactly -ParameterFilter { $Method -eq 'Set' }
        Should -Invoke Get-DscResource -Times 0 -Exactly
    }
}

Describe 'Clear-StigChecklistCache' {
    It 'resets the cached DSC result inside the loaded PowerSTIG module' {
        $stale = New-Module -Name PowerSTIG -ScriptBlock { Set-Variable -Name 'allResources' -Scope Script -Value @('stale'); function Get-StaleChecklistCache { Get-Variable -Name 'allResources' -Scope Script -ValueOnly }; Export-ModuleMember -Function Get-StaleChecklistCache } | Import-Module -PassThru
        try {
            Get-StaleChecklistCache | Should -Be 'stale'
            Clear-StigChecklistCache
            Get-StaleChecklistCache | Should -BeNullOrEmpty
        } finally {
            Remove-Module -ModuleInfo $stale
        }
    }
}

Describe 'Update-StigChecklistStatus' {
    It 'sets automated statuses from the report, leaves manual and unknown rules alone, and writes no BOM' {
        $vuln = '<VULN><STIG_DATA><VULN_ATTRIBUTE>Vuln_Num</VULN_ATTRIBUTE><ATTRIBUTE_DATA>{0}</ATTRIBUTE_DATA></STIG_DATA><STATUS>{1}</STATUS><FINDING_DETAILS>d</FINDING_DETAILS><COMMENTS>Addressed by PowerStig MOF</COMMENTS></VULN>'
        $body = ($vuln -f 'V-100', 'NotAFinding') + ($vuln -f 'V-101', 'NotAFinding') + ($vuln -f 'V-102', 'Open') + ($vuln -f 'V-200', 'Not_Reviewed') + ($vuln -f 'V-999', 'NotAFinding')
        $path = Join-Path -Path $TestDrive -ChildPath 'status.ckl'
        [System.IO.File]::WriteAllText($path, "<?xml version=`"1.0`" encoding=`"UTF-8`"?><CHECKLIST><STIGS><iSTIG>$body</iSTIG></STIGS></CHECKLIST>")
        $results = @(
            [pscustomobject]@{ Id = 'V-100'; Result = 'Failed' }
            [pscustomobject]@{ Id = 'V-101'; Result = 'NotRead' }
            [pscustomobject]@{ Id = 'V-102'; Result = 'Passed' }
            [pscustomobject]@{ Id = 'V-200'; Result = 'Manual' }
        )
        Update-StigChecklistStatus -Path $path -Results $results
        $bytes = [System.IO.File]::ReadAllBytes($path)
        ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeFalse
        $xml = [xml][System.IO.File]::ReadAllText($path)
        $status = @{}; $comments = @{}
        foreach ($node in $xml.SelectNodes('//VULN')) { $id = $node.STIG_DATA.ATTRIBUTE_DATA; $status[$id] = $node.STATUS; $comments[$id] = $node.COMMENTS }
        $status['V-100'] | Should -Be 'Open'
        $comments['V-100'] | Should -Be 'Status set from the audit report result Failed; PowerSTIG reported NotAFinding.'
        $status['V-101'] | Should -Be 'Not_Reviewed'
        $status['V-102'] | Should -Be 'NotAFinding'
        $status['V-200'] | Should -Be 'Not_Reviewed'
        $comments['V-200'] | Should -Be 'Addressed by PowerStig MOF'
        $status['V-999'] | Should -Be 'NotAFinding'
    }
}

Describe 'Invoke-PowerStigAudit.ps1 on remote targets' {
    BeforeAll {
        # The script cannot run under PowerShell 7 because of its #Requires -PSEdition Desktop line,
        # so these tests run a copy without #Requires lines, with $PSScriptRoot fixed to the real
        # script folder so the repository modules resolve; everything else is the real script.
        $script:Harness = Join-Path -Path $TestDrive -ChildPath 'Invoke-PowerStigAudit.ps1'
        $scriptFolder = (Split-Path -Parent $script:ScriptPath) -replace "'", "''"
        $text = [System.IO.File]::ReadAllText($script:ScriptPath) -replace '(?m)^#Requires[^\r\n]*\r?\n', ''
        [System.IO.File]::WriteAllText($script:Harness, $text.Replace('$PSScriptRoot', "'$scriptFolder'"))
        $script:RemoteTargetPath = Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1'
        Import-Module -Name $script:RemoteTargetPath -Force
        function New-TestSession {
            param($Connection)
            New-MockObject -Type System.Management.Automation.Runspaces.PSSession -Properties @{ Name = 'caller session'; Runspace = [pscustomobject]@{ ConnectionInfo = $Connection } }
        }
    }
    AfterAll {
        Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
    }
    BeforeEach {
        # Unqualified on purpose: in a mock called from the script under test, $script: is that
        # script's scope, not this file's.
        $targetSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        $sentModules = [System.Collections.Generic.List[string]]::new()
        $sentArguments = [System.Collections.Generic.List[hashtable]]::new()
        $sentText = [System.Collections.Generic.List[string]]::new()
        $targetFolder = Join-Path -Path $TestDrive -ChildPath "target-$([guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $targetFolder -ItemType Directory -Force
        $compileFolder = Join-Path -Path $targetFolder -ChildPath 'compile'
        $null = New-Item -Path $compileFolder -ItemType Directory -Force
        $mofPath = Join-Path -Path $compileFolder -ChildPath 'localhost.mof'
        [System.IO.File]::WriteAllText($mofPath, '')
        Mock New-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Get-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Remove-PSSession -ModuleName RemoteTarget {}
        # Runs the sent text here, as the target would, and adds PSComputerName as Invoke-Command
        # does. DisaStig is already imported in this session, so only the module names are kept.
        # The target's D:\Audit folder is $targetFolder here, so the paths work on any test host.
        Mock Invoke-Command -ModuleName RemoteTarget {
            foreach ($entry in $ArgumentList[0]) { $sentModules.Add($entry.Name) }
            $sentText.Add($ArgumentList[1])
            $sent = $ArgumentList[2][0]
            $sentArguments.Add($sent.Clone())
            foreach ($name in 'OutputPath', 'ChecklistPath') { if ("$($sent[$name])" -like 'D:\Audit\*') { $sent[$name] = Join-Path -Path $targetFolder -ChildPath $sent[$name].Substring(9) } }
            $PSSenderInfo = 'a remote session'
            try {
                & ([scriptblock]::Create($ArgumentList[1])) -Arguments $sent | Add-Member -NotePropertyName PSComputerName -NotePropertyValue 'PC01' -PassThru
            } catch {
                # Invoke-Command reports a throw on the target as a RemoteException.
                throw (New-Object -TypeName System.Management.Automation.RemoteException -ArgumentList $_.Exception.Message)
            }
        }
        # Stand-ins for the target. Mocks are aliases, which win over the functions the sent text defines.
        Mock Test-StigAuditHost { }
        Mock Get-StigMissingPrerequisite { @() }
        Mock Import-Module -ParameterFilter { $Name -eq 'PowerSTIG' } { }
        Mock Get-StigPowerStigModuleBase { 'C:\Program Files\WindowsPowerShell\Modules\PowerSTIG\4.30.0' }
        Mock Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = 'Microsoft Windows 11 Enterprise'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; OperatingSystemSKU = 48; CSName = 'PC01'; DomainRole = 1; PartOfDomain = $false; Domain = 'WORKGROUP' } }
        Mock Select-StigRelease { '2.7' }
        Mock Get-StigDefinition {
            [pscustomobject]@{
                Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'; ReleaseInfo = 'Release: 7'; StigTitle = 'Windows 11 STIG'; XccdfPath = 'C:\x.xml'
                Rules = @(
                    [pscustomobject]@{ Id = 'V-100'; Name = 'Automated rule'; Severity = 'High'; IsManual = $false; SubRuleIds = @('V-100'); DuplicateOf = ''; RecommendedValue = 'ValueData=1' }
                    [pscustomobject]@{ Id = 'V-200'; Name = 'Manual rule'; Severity = 'Medium'; IsManual = $true; SubRuleIds = @(); DuplicateOf = ''; RecommendedValue = '' }
                )
            }
        }
        Mock Invoke-StigMofCompile { [pscustomobject]@{ MofPath = $mofPath; TempDirectory = $compileFolder } }
        Mock Test-DscConfiguration { [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = @() } }
        Mock Start-DscConfiguration { throw 'Start-DscConfiguration must not be called.' }
        Mock New-StigCheckList -RemoveParameterValidation XccdfPath { }
        Mock Update-StigChecklistStatus { }
    }

    It 'audits the target with DisaStig sent by -Module, leaves the report there and returns its rows under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference

        $rows = @(& $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json')

        $sentModules | Should -BeExactly @('DisaStig')
        $sentArguments[0]['ErrorAction'] | Should -Be "$ErrorActionPreference"
        $rows.Count | Should -Be 2
        $rows[0].Id | Should -Be 'V-100'
        $rows[0].Result | Should -Be 'Passed'
        $rows[1].Result | Should -Be 'Manual'
        # Rows, not the report: a nested Results list would not survive remoting. The mock adds
        # PSComputerName as Invoke-Command does.
        $rows[0].PSObject.Properties.Name | Should -Not -Contain 'Results'
        $rows[0].PSComputerName | Should -Be 'PC01'
        $report = [System.IO.File]::ReadAllText((Join-Path -Path $targetFolder -ChildPath 'stig.json')) | ConvertFrom-Json
        $report.ComputerName | Should -Be 'PC01'
        @($report.Results).Count | Should -Be 2
        Should -Invoke Start-DscConfiguration -Times 0 -Exactly
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'sends every function the script defines, unchanged, and then runs the audit inside a try, under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        # This test file already defines the functions, so only the sent text shows a missing one.
        $ErrorActionPreference = $Preference
        $null = & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json'

        $isFunction = { $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }
        $local = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $expected = @($local.FindAll($isFunction, $false) | ForEach-Object { "$($_.Name) $($_.Body)" })
        $sentAst = [scriptblock]::Create($sentText[0]).Ast
        $actual = @($sentAst.FindAll($isFunction, $false) | ForEach-Object { "$($_.Name) $($_.Body)" })
        $expected.Count | Should -BeGreaterThan 0
        $actual | Should -BeExactly $expected
        "$($sentAst.EndBlock.Statements[0])" | Should -BeExactly 'Set-StrictMode -Version 3.0'
        "$($sentAst.EndBlock.Statements[-2])" | Should -BeExactly 'try { $report = Invoke-StigAudit @Arguments } catch { throw }'
        "$($sentAst.EndBlock.Statements[-1])" | Should -BeExactly 'if ($null -ne $report) { $report.Results }'
    }

    It 'sends Confirm=<Expected> at a $ConfirmPreference of <Confirm>, as the Low impact asks locally, under <Preference>' -ForEach @(
        @{ Confirm = 'Low'; Expected = $true; Preference = 'Stop' }
        @{ Confirm = 'Low'; Expected = $true; Preference = 'Continue' }
        @{ Confirm = 'Medium'; Expected = $false; Preference = 'Continue' }
    ) {
        # Recorded only: nothing here could answer the question the target would ask.
        Mock Invoke-Command -ModuleName RemoteTarget { $sentArguments.Add($ArgumentList[2][0].Clone()) }
        $ErrorActionPreference = $Preference
        # Pester's own Mock setup also honors ConfirmPreference, so it is set only in a child scope
        # around the call, as Tests/RemoteTargetScripts.Tests.ps1 does.
        & { Set-Variable -Name ConfirmPreference -Value $Confirm; $null = & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' }

        $sentArguments[0]['Confirm'] | Should -Be $Expected
    }

    It 'passes -Credential, -Port, -UseSSL and -ThrottleLimit on to the WinRM connection under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        # Not named $credential: a ParameterFilter would read that test variable when -Credential is missing.
        $auditAccount = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList 'audit-admin', (New-Object -TypeName System.Security.SecureString)
        $ErrorActionPreference = $Preference

        $null = & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' -Credential $auditAccount -Port 5986 -UseSSL -ThrottleLimit 4

        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey('Credential') -and $Credential.UserName -eq 'audit-admin' -and $Port -eq 5986 -and $UseSSL -and $ThrottleLimit -eq 4 }
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $ThrottleLimit -eq 4 }
    }

    It 'opens the WinRM session on <Expected> for <Case>' -ForEach @(
        @{ Case = 'no -ConfigurationName'; Given = @{}; Expected = 'Microsoft.PowerShell' }
        @{ Case = 'an explicit -ConfigurationName'; Given = @{ ConfigurationName = 'Stig.Audit' }; Expected = 'Stig.Audit' }
    ) {
        $null = & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' @Given

        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $ConfigurationName -eq $Expected -and "$ComputerName" -eq 'PC01' }
    }

    It 'runs in a supplied WinRM session and leaves it open under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $session = New-TestSession -Connection (New-Object -TypeName System.Management.Automation.Runspaces.WSManConnectionInfo)
        $ErrorActionPreference = $Preference

        $rows = @(& $script:Harness -Session $session -OutputPath 'D:\Audit\stig.json' -ChecklistPath 'D:\Audit\stig.ckl')

        $rows.Count | Should -Be 2
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { @($Session).Count -eq 1 -and $Session[0].Name -eq 'caller session' }
        Should -Invoke New-StigCheckList -Times 1 -Exactly -ParameterFilter { "$OutputPath" -eq (Join-Path -Path $targetFolder -ChildPath 'stig.ckl') }
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'refuses <Case> before anything runs under <Preference>' -ForEach @(
        @{ Case = 'an SSH session'; Kind = 'SSH'; Preference = 'Stop' }
        @{ Case = 'an SSH session'; Kind = 'SSH'; Preference = 'Continue' }
        @{ Case = 'a session without a connection'; Kind = 'None'; Preference = 'Continue' }
    ) {
        $connection = $null
        if ($Kind -eq 'SSH') {
            # Windows PowerShell 5.1 has no SSH type; any connection that is not WinRM is refused the same way.
            $connection = [pscustomobject]@{ Transport = 'SSH' }
            if ('System.Management.Automation.Runspaces.SSHConnectionInfo' -as [type]) { $connection = New-Object -TypeName System.Management.Automation.Runspaces.SSHConnectionInfo -ArgumentList 'admin', 'srv01', '' }
        }
        $sessions = @((New-TestSession -Connection (New-Object -TypeName System.Management.Automation.Runspaces.WSManConnectionInfo)), (New-TestSession -Connection $connection))
        $ErrorActionPreference = $Preference

        { & $script:Harness -Session $sessions -OutputPath 'D:\Audit\stig.json' } | Should -Throw "*every session must be a WinRM session*Session 'caller session' uses*"
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
    }

    # A real PowerShell 7 endpoint is refused first by the -Module wrapper, because DisaStig is
    # Desktop only; this covers the probe's own host check, the second line of defense.
    It 'reports a target that is not 64-bit Windows PowerShell 5.1 through the probe''s own host check before any change, under <Preference> (<Case>)' -ForEach @(
        @{ Case = 'PowerShell 7'; Preference = 'Stop'; Expected = '*requires Windows PowerShell 5.1 (Desktop edition)*' }
        @{ Case = 'PowerShell 7'; Preference = 'Continue'; Expected = '*requires Windows PowerShell 5.1 (Desktop edition)*' }
        @{ Case = '32-bit'; Preference = 'Continue'; Expected = '*requires 64-bit Windows PowerShell 5.1*' }
    ) {
        if ($Case -eq '32-bit') { Mock Test-StigAuditHost { & (Get-Module -Name DisaStig) { Test-StigAuditHost -Edition 'Desktop' -PSVersion '5.1.19041.1' -Is64BitOperatingSystem $true -Is64BitProcess $false } } }
        else { Mock Test-StigAuditHost { & (Get-Module -Name DisaStig) { Test-StigAuditHost -Edition 'Core' -PSVersion '7.4.0' } } }
        $ErrorActionPreference = $Preference

        if ($Preference -eq 'Stop') {
            { & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' } | Should -Throw $Expected
        } else {
            $failures = $null
            $rows = @(& $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' -ErrorVariable failures 2>$null)
            $rows.Count | Should -Be 0
            "$failures" | Should -BeLike $Expected
        }
        Should -Invoke Get-StigMissingPrerequisite -Times 0 -Exactly
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
        Test-Path -LiteralPath (Join-Path -Path $targetFolder -ChildPath 'stig.json') | Should -BeFalse
    }

    It 'reports a target without PowerSTIG 4.30.0 before it loads or compiles anything, under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Get-StigMissingPrerequisite { @('PowerSTIG 4.30.0 (not installed)') }
        $ErrorActionPreference = $Preference

        if ($Preference -eq 'Stop') {
            { & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' } | Should -Throw '*Missing: PowerSTIG 4.30.0 (not installed)*'
        } else {
            $failures = $null
            $null = & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' -ErrorVariable failures 2>$null
            "$failures" | Should -BeLike '*Missing: PowerSTIG 4.30.0 (not installed)*'
        }
        Should -Invoke Import-Module -Times 0 -Exactly -ParameterFilter { $Name -eq 'PowerSTIG' }
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
        Test-Path -LiteralPath (Join-Path -Path $targetFolder -ChildPath 'stig.json') | Should -BeFalse
    }

    It 'refuses -<Name> <Value> before any session opens under <Preference>' -ForEach @(
        @{ Name = 'OutputPath'; Value = 'stig.json'; Preference = 'Stop'; Expected = '*-OutputPath must be a local full path on the target*' }
        @{ Name = 'OutputPath'; Value = '.\Audit\stig.json'; Preference = 'Continue'; Expected = '*-OutputPath must be a local full path on the target*' }
        @{ Name = 'OutputPath'; Value = '\\server\share\stig.json'; Preference = 'Continue'; Expected = '*-OutputPath must be a local full path on the target*' }
        @{ Name = 'OutputPath'; Value = ' '; Preference = 'Stop'; Expected = '*-OutputPath must be a local full path on the target*' }
        @{ Name = 'OutputPath'; Value = 'D:stig.json'; Preference = 'Continue'; Expected = '*-OutputPath must be a local full path on the target*' }
        @{ Name = 'ChecklistPath'; Value = 'stig.ckl'; Preference = 'Stop'; Expected = '*-ChecklistPath must be a local full path on the target*' }
        @{ Name = 'ChecklistPath'; Value = '\\server\share\stig.ckl'; Preference = 'Continue'; Expected = '*-ChecklistPath must be a local full path on the target*' }
        @{ Name = 'ChecklistPath'; Value = 'D:\Audit\stig.txt'; Preference = 'Continue'; Expected = '*ChecklistPath must end in .ckl*' }
    ) {
        $given = @{ OutputPath = 'D:\Audit\stig.json' }
        $given[$Name] = $Value
        $ErrorActionPreference = $Preference

        { & $script:Harness -ComputerName 'PC01' @given } | Should -Throw $Expected
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'treats a blank -ChecklistPath as not given and writes no checklist' {
        $null = & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' -ChecklistPath ' '

        Should -Invoke New-StigCheckList -Times 0 -Exactly
        Test-Path -LiteralPath (Join-Path -Path $targetFolder -ChildPath 'stig.json') | Should -BeTrue
    }

    It 'sends -WhatIf and checks the target, but compiles and writes nothing, under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference

        $rows = @(& $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' -WhatIf)

        $rows.Count | Should -Be 0
        $sentArguments[0]['WhatIf'] | Should -BeTrue
        $sentArguments[0]['Confirm'] | Should -BeFalse
        Should -Invoke Get-StigMissingPrerequisite -Times 1 -Exactly
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
        Test-Path -LiteralPath (Join-Path -Path $targetFolder -ChildPath 'stig.json') | Should -BeFalse
    }

    It 'sends the caller -WarningAction to the target audit' {
        $null = & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' -WarningAction SilentlyContinue
        $null = & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json'

        $sentArguments[0]['WarningAction'] | Should -BeExactly 'SilentlyContinue'
        $sentArguments[1]['WarningAction'] | Should -BeExactly "$WarningPreference"
    }

    It 'sends -Verbose only when the caller asked' {
        $null = & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' -Verbose 4>$null
        $null = & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json'

        $sentArguments[0]['Verbose'] | Should -BeTrue
        $sentArguments[1].ContainsKey('Verbose') | Should -BeFalse
    }

    It 'forwards -InstallPrerequisites and -PrerequisiteSource to the target with -Confirm:$false' {
        $null = & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' -InstallPrerequisites -PrerequisiteSource 'LocalPsRepo' -Confirm:$false

        $sentArguments[0]['InstallPrerequisites'] | Should -BeTrue
        $sentArguments[0]['PrerequisiteSource'] | Should -Be 'LocalPsRepo'
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'refuses remote -InstallPrerequisites without -Confirm:$false before any session opens under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference
        { & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' -InstallPrerequisites } | Should -Throw '*High-impact confirmation*Confirm:$false*'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'refuses -PrerequisiteSource without -InstallPrerequisites before any session opens under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference
        { & $script:Harness -ComputerName 'PC01' -OutputPath 'D:\Audit\stig.json' -PrerequisiteSource 'LocalPsRepo' } | Should -Throw '*-PrerequisiteSource requires -InstallPrerequisites*'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'refuses -PrerequisiteSource without -InstallPrerequisites on a local run' {
        { & $script:Harness -OutputPath (Join-Path -Path $targetFolder -ChildPath 'local-source.json') -PrerequisiteSource 'LocalPsRepo' } | Should -Throw '*-PrerequisiteSource requires -InstallPrerequisites*'
        Should -Invoke Import-Module -Times 0 -Exactly -ParameterFilter { $Name -like '*DisaStig*' }
    }

    It 'keeps -OutputPath and -ChecklistPath at positions 0 and 1 in every parameter set' {
        $command = Get-Command -Name $script:Harness
        @($command.ParameterSets.Name | Sort-Object) | Should -Be @('ComputerName', 'Local', 'Session')
        $common = @([System.Management.Automation.Cmdlet]::CommonParameters) + @([System.Management.Automation.Cmdlet]::OptionalCommonParameters)
        $expectedNames = @{
            Local = 'ChecklistPath', 'InstallPrerequisites', 'OutputPath', 'PrerequisiteSource'
            ComputerName = 'ChecklistPath', 'ComputerName', 'ConfigurationName', 'Credential', 'InstallPrerequisites', 'OutputPath', 'Port', 'PrerequisiteSource', 'ThrottleLimit', 'UseSSL'
            Session = 'ChecklistPath', 'InstallPrerequisites', 'OutputPath', 'PrerequisiteSource', 'Session', 'ThrottleLimit'
        }
        foreach ($set in $command.ParameterSets) {
            @($set.Parameters.Name | Where-Object { $common -notcontains $_ } | Sort-Object) | Should -Be $expectedNames[$set.Name] -Because "the $($set.Name) set"
        }
        foreach ($set in $command.ParameterSets) {
            ($set.Parameters | Where-Object { $_.Name -eq 'OutputPath' }).Position | Should -Be 0 -Because "OutputPath in the $($set.Name) set"
            ($set.Parameters | Where-Object { $_.Name -eq 'ChecklistPath' }).Position | Should -Be 1 -Because "ChecklistPath in the $($set.Name) set"
        }
    }

    It 'still audits this computer in this process, importing DisaStig itself, with no target parameter' {
        # The script imports DisaStig itself on the local path; this file's import must not hide that.
        Remove-Module -Name DisaStig -Force
        $output = Join-Path -Path $targetFolder -ChildPath 'local.json'
        $checklist = Join-Path -Path $targetFolder -ChildPath 'local.ckl'

        $result = @(& $script:Harness $output $checklist)

        @(Get-Module -Name DisaStig).Count | Should -Be 1
        $result.Count | Should -Be 1
        $result[0].SchemaVersion | Should -Be 1
        @($result[0].Results).Count | Should -Be 2
        $result[0].PSObject.Properties.Name | Should -Not -Contain 'PSComputerName'
        Test-Path -LiteralPath $output | Should -BeTrue
        Should -Invoke New-StigCheckList -Times 1 -Exactly -ParameterFilter { "$OutputPath" -eq $checklist }
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'in a child process, <Case>' -ForEach @(
        @{ Case = 'opens no session for a refused argument, and a target stops at a failed check, under -ErrorAction SilentlyContinue outside a try'; Mode = 'Silent'; Answers = @() }
        @{ Case = 'previews the audit on the named target under -WhatIf'; Mode = 'WhatIf'; Answers = @() }
        @{ Case = 'asks once and runs nothing when the approval is declined'; Mode = 'Decline'; Answers = @('N', 'N', 'N') }
        @{ Case = 'asks once and runs the audit when it is approved'; Mode = 'Accept'; Answers = @('Y', 'N', 'N') }
        @{ Case = 'stops a local run at a failed check under -ErrorAction SilentlyContinue outside a try'; Mode = 'LocalSilent'; Answers = @() }
        @{ Case = 'stops at -PrerequisiteSource without -InstallPrerequisites under -ErrorAction SilentlyContinue outside a try'; Mode = 'SourceSilent'; Answers = @() }
        @{ Case = 'asks once before compiling in a local run at a $ConfirmPreference of Low'; Mode = 'LocalLow'; Answers = @('N', 'N', 'N') }
        @{ Case = 'does not ask in a local run at a $ConfirmPreference of Medium'; Mode = 'LocalMedium'; Answers = @('N', 'N', 'N') }
    ) {
        # Pester runs each test inside a try, where any throw stops, and its host cannot answer a
        # prompt; a child process runs the script at its top level and reads the answers from
        # standard input. The session cmdlets are replaced inside RemoteTarget there, and the
        # sent text runs in that process as the target would.
        $child = Join-Path -Path $TestDrive -ChildPath 'remote-child.ps1'
        Set-Content -LiteralPath $child -Value @'
param($ScriptPath, $RemoteTarget, $Mode, $Folder)
$m = Import-Module -Name $RemoteTarget -Force -PassThru
& $m {
    param($Folder)
    $script:log = New-Object -TypeName System.Collections.Generic.List[string]
    $script:capture = $false
    function script:New-PSSession { $script:log.Add('New-PSSession'); [pscustomobject]@{ Name = 'fake' } }
    function script:Get-PSSession { @() }
    function script:Remove-PSSession { }
    function script:Invoke-Command {
        param($Session, $ScriptBlock, $ArgumentList, $ThrottleLimit)
        $script:log.Add('Invoke-Command')
        $PSSenderInfo = 'a remote session'
        $sent = $ArgumentList[2][0]
        $sent['OutputPath'] = Join-Path -Path $Folder -ChildPath 'stig.json'
        $script:sent = @($ArgumentList[1], $sent)
        if ($script:capture) { return }
        & ([scriptblock]::Create($ArgumentList[1])) -Arguments $sent
    }
} $Folder
function global:Test-StigAuditHost { }
$global:StandInMissing = @()
function global:Get-StigMissingPrerequisite { $global:StandInMissing }
function global:Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = 'Microsoft Windows 11 Enterprise'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; OperatingSystemSKU = 4; CSName = 'HOST01'; DomainRole = 1; PartOfDomain = $false; Domain = 'WORKGROUP' } }
function global:Resolve-StigAuditTarget { [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = '' } }
# RemoteTarget is already imported above, so only the PowerSTIG import, the first step after the approval, is marked.
function global:Import-Module { [CmdletBinding()] param($Name, $RequiredVersion) if ("$Name" -eq 'PowerSTIG') { [Console]::Out.WriteLine('CALL:import'); throw 'stop after approval' } }
$target = @{ ComputerName = 'PC01'; OutputPath = 'D:\Audit\stig.json' }
$local = Join-Path -Path $Folder -ChildPath 'stig.json'
if ($Mode -eq 'LocalSilent') {
    # A local run whose check fails must stop there even when the caller silences errors.
    $global:StandInMissing = 'PowerSTIG 4.30.0 (not installed)'
    & $ScriptPath -OutputPath $local -ErrorAction SilentlyContinue
    return
}
if ($Mode -eq 'SourceSilent') {
    # The -PrerequisiteSource refusal must stop before importing DisaStig or auditing.
    $global:StandInMissing = @()
    & $ScriptPath -OutputPath $local -PrerequisiteSource 'LocalPsRepo' -ErrorAction SilentlyContinue
    return
}
if ($Mode -like 'Local*') {
    $ConfirmPreference = $Mode.Substring(5)
    try { & $ScriptPath -OutputPath $local } catch { "CAUGHT:$($_.Exception.Message)" }
    $unread = 0
    while ($unread -lt 5 -and $Host.UI.ReadLine()) { $unread++ }
    "UNREAD:$unread"
    return
}
if ($Mode -eq 'Silent') {
    foreach ($case in @(@{ OutputPath = 'rel.json' }, @{ ChecklistPath = '\\server\share\stig.ckl' }, @{ ChecklistPath = 'D:\Audit\stig.txt' }, @{})) {
        $Error.Clear()
        $given = $target.Clone()
        foreach ($key in $case.Keys) { $given[$key] = $case[$key] }
        & $ScriptPath @given -ErrorAction SilentlyContinue
        $message = if ($Error.Count -gt 0) { $Error[-1].Exception.Message } else { '' }
        "LOG:$(& $m { $script:log -join ','; $script:log.Clear() })|$message"
    }
    # A target whose check fails must stop there even when the caller silences errors. Here the
    # helper's own try would hide a missing one in the sent text, so that text runs as a target
    # runs it: at the top level of its own process, outside any try.
    $global:StandInMissing = 'PowerSTIG 4.30.0 (not installed)'
    & $m { $script:capture = $true }
    & $ScriptPath @target -ErrorAction SilentlyContinue
    $probe, $sent = & $m { $script:sent }
    $PSSenderInfo = 'a remote session'
    & ([scriptblock]::Create($probe)) -Arguments $sent
    return
}
try {
    if ($Mode -eq 'WhatIf') { & $ScriptPath @target -WhatIf } else { & $ScriptPath @target -Confirm }
} catch { "CAUGHT:$($_.Exception.Message)" }
if ($Mode -ne 'WhatIf') {
    $unread = 0
    while ($unread -lt 5 -and $Host.UI.ReadLine()) { $unread++ }
    "UNREAD:$unread"
}
'@
        $ErrorActionPreference = 'Continue'
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName

        $output = @($Answers | & $shell -NoProfile -File $child $script:Harness $script:RemoteTargetPath $Mode $targetFolder 2>$null) -join "`n"

        switch ($Mode) {
            'Silent' {
                $lines = @([regex]::Matches($output, '(?m)^LOG:.*$') | ForEach-Object { $_.Value })
                $lines.Count | Should -Be 4
                $lines[0] | Should -BeLike 'LOG:|*-OutputPath must be a local full path*'
                $lines[1] | Should -BeLike 'LOG:|*-ChecklistPath must be a local full path*'
                $lines[2] | Should -BeLike 'LOG:|*must end in .ckl*'
                $lines[3] | Should -BeLike 'LOG:New-PSSession,Invoke-Command|*'
                # Only the valid run reaches the PowerSTIG import, not the target missing PowerSTIG.
                [regex]::Matches($output, 'CALL:import').Count | Should -Be 1
            }
            'WhatIf' {
                $output | Should -Match "What if: Performing the operation .*stig\.json on $([regex]::Escape([Environment]::MachineName))"
                $output | Should -Not -Match 'CALL:import'
            }
            'LocalSilent' {
                $output | Should -Not -Match 'CALL:import'
            }
            'SourceSilent' {
                $output | Should -Not -Match 'CALL:import'
            }
            'LocalMedium' {
                $output | Should -Match 'UNREAD:3\b'
                [regex]::Matches($output, 'CALL:import').Count | Should -Be 1
            }
            default {
                $output | Should -Match 'UNREAD:2\b'
                [regex]::Matches($output, 'CALL:import').Count | Should -Be ([int]($Mode -eq 'Accept'))
            }
        }
        Test-Path -LiteralPath (Join-Path -Path $targetFolder -ChildPath 'stig.json') | Should -BeFalse
    }
}
