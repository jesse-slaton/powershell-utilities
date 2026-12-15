#Requires -Version 5.1
Set-StrictMode -Version 3.0

BeforeDiscovery {
    # pwsh is optional; a host without it skips the child-process refusal test.
    $script:HasPwsh = [bool](Get-Command pwsh -ErrorAction SilentlyContinue)
}
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-CimInstance -Parameter ClassName, Filter, Property
    Register-CommandStub -Name Get-Service -Parameter Name
    Register-CommandStub -Name Get-Stig -Parameter Technology
    Register-CommandStub -Name New-StigCheckList -Parameter DscResults, XccdfPath, OutputPath
    Register-CommandStub -Name Test-DscConfiguration -Parameter ReferenceConfiguration, ComputerName
    Register-CommandStub -Name Start-DscConfiguration -Parameter Path, ComputerName -Switch Wait, Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}
AfterAll {
    Remove-CommandStub -Name Get-CimInstance, Get-Service, Get-Stig, New-StigCheckList, Test-DscConfiguration, Start-DscConfiguration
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
    It 'never invokes a configuration-applying DSC command' {
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
        $commands = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ })
        foreach ($name in 'Start-DscConfiguration', 'Set-DscLocalConfigurationManager', 'Restore-DscConfiguration', 'Publish-DscConfiguration', 'Invoke-DscResource', 'Remove-DscConfigurationDocument', 'Invoke-CimMethod') {
            $commands | Should -Not -Contain $name
        }
        $commands | Should -Contain 'Test-DscConfiguration'
    }
}

Describe 'Test-StigAuditHost' {
    It 'accepts Windows PowerShell 5.1 Desktop' {
        { Test-StigAuditHost -Edition 'Desktop' -PSVersion ([version]'5.1.19041.1') } | Should -Not -Throw
    }
    It 'refuses PowerShell 7 Core with an error naming Windows PowerShell 5.1 Desktop' {
        { Test-StigAuditHost -Edition 'Core' -PSVersion ([version]'7.4.0') } | Should -Throw '*Windows PowerShell 5.1 (Desktop edition)*'
    }
    It 'refuses the script in a PowerShell 7 process before code runs' -Skip:(-not $script:HasPwsh) {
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
        Mock Get-Stig {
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

Describe 'Get-StigMissingPrerequisite' {
    BeforeEach {
        $script:Elevated = $true
        $script:WinRmStatus = 'Running'
        $script:WinRmError = $false
        $script:PowerStigVersions = @([version]'4.30.0')
        $script:InstalledModules = @{}
        foreach ($item in Get-StigRequiredModule) { $script:InstalledModules[$item.Name] = [version]$item.Version }
        Mock Test-StigAuditElevated { $script:Elevated }
        Mock Get-Service { if ($script:WinRmError) { throw 'not found' }; [pscustomobject]@{ Status = $script:WinRmStatus } } -ParameterFilter { $Name -eq 'WinRM' }
        Mock Get-Module {
            if ($Name -eq 'PowerSTIG') { foreach ($v in $script:PowerStigVersions) { [pscustomobject]@{ Name = 'PowerSTIG'; Version = $v } }; return }
            if ($script:InstalledModules.ContainsKey([string]$Name)) { [pscustomobject]@{ Name = [string]$Name; Version = $script:InstalledModules[[string]$Name] } }
        } -ParameterFilter { $ListAvailable }
    }
    It 'returns nothing when every prerequisite is present, including a newer required module' {
        @(Get-StigMissingPrerequisite).Count | Should -Be 0
        $script:InstalledModules['AccessControlDsc'] = [version]'1.4.4'
        @(Get-StigMissingPrerequisite).Count | Should -Be 0
    }
    It 'names missing elevation, WinRM, PowerSTIG, and absent or too-old required modules' {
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
}

Describe 'Get-StigDefinition' {
    BeforeAll {
        $script:ModuleBase = Join-Path -Path $TestDrive -ChildPath 'PowerSTIG'
        $processedDir = Join-Path -Path (Join-Path -Path $script:ModuleBase -ChildPath 'StigData') -ChildPath 'Processed'
        $archiveDir = Join-Path -Path (Join-Path -Path (Join-Path -Path $script:ModuleBase -ChildPath 'StigData') -ChildPath 'Archive') -ChildPath 'Windows.Client'
        $null = New-Item -ItemType Directory -Path $processedDir, $archiveDir -Force
        $utf8 = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
        $processed = '<DISASTIG fullversion="2.7" releaseinfo="Release: 7 Benchmark Date: 01 Apr 2026 3.5.2 1.10.0" title="Microsoft Windows 11 Security Technical Implementation Guide" filename="U_MS_Windows_11_STIG_V2R7_Manual-xccdf.xml"><RegistryRule><Rule id="V-100.a" severity="high" dscresource="RegistryPolicyFile"><Ensure>Present</Ensure><Key>HKLM\Software\Test</Key><ValueData>1</ValueData><ValueName>TestValue</ValueName><ValueType>Dword</ValueType><OrganizationValueRequired>False</OrganizationValueRequired><DuplicateOf /></Rule><Rule id="V-100.b" severity="high" dscresource="RegistryPolicyFile"><Ensure>Present</Ensure><Key>HKLM\Software\Test</Key><ValueData>2</ValueData><ValueName>SecondValue</ValueName><ValueType>Dword</ValueType><OrganizationValueRequired>False</OrganizationValueRequired><DuplicateOf /></Rule></RegistryRule><AccountPolicyRule><Rule id="V-300" severity="medium" dscresource="AccountPolicy"><PolicyName>Lockout</PolicyName><PolicyValue></PolicyValue><OrganizationValueRequired>True</OrganizationValueRequired><DuplicateOf /></Rule></AccountPolicyRule><ManualRule><Rule id="V-200" severity="medium" dscresource="None"><DuplicateOf /></Rule></ManualRule><DocumentRule><Rule id="V-201" severity="low" dscresource="None"><DuplicateOf /></Rule></DocumentRule></DISASTIG>'
        $orgDefault = '<OrganizationalSettings fullversion="2.7"><OrganizationalSetting id="V-300" PolicyValue="15" /></OrganizationalSettings>'
        $xccdf = '<Benchmark xmlns="http://checklists.nist.gov/xccdf/1.1" id="Microsoft_Windows_11_STIG"><Group id="V-100"><title>SRG-OS-1</title><Rule id="SV-100r1_rule" severity="high"><title>Automated rule one</title></Rule></Group><Group id="V-200"><title>SRG-OS-2</title><Rule id="SV-200r1_rule" severity="medium"><title>Manual rule two</title></Rule></Group><Group id="V-201"><title>SRG-OS-3</title><Rule id="SV-201r1_rule" severity="low"><title>Document rule three</title></Rule></Group><Group id="V-300"><title>SRG-OS-4</title><Rule id="SV-300r1_rule" severity="medium"><title>Organizational rule four</title></Rule></Group></Benchmark>'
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
        $rules.Count | Should -Be 4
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
    }
    It 'turns fullversion into V<version>R<release> without dropping a trailing zero' {
        ConvertTo-StigBenchmarkVersion -FullVersion '2.7' | Should -Be 'V2R7'
        ConvertTo-StigBenchmarkVersion -FullVersion '2.10' | Should -Be 'V2R10'
        ConvertTo-StigBenchmarkVersion -FullVersion '1.1' | Should -Be 'V1R1'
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
}

Describe 'Get-StigConfigurationText' {
    It 'generates client and server configurations with the pinned versions and no apply call' {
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

Describe 'Invoke-StigMofCompile' {
    It 'removes the temp folder and rethrows when compiling the configuration fails' {
        $tempRoot = Join-Path -Path $TestDrive -ChildPath ('temp-root-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $tempRoot -Force
        $previousTemp = $env:TEMP
        try {
            $env:TEMP = $tempRoot
            Mock Get-StigConfigurationText { "throw 'compile boom'" }
            { Invoke-StigMofCompile -Target ([pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = '' }) -StigVersion '2.7' } | Should -Throw '*compile boom*'
            @(Get-ChildItem -LiteralPath $tempRoot -Force).Count | Should -Be 0
        } finally {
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
        Mock Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = 'Microsoft Windows 11 Enterprise'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; OperatingSystemSKU = 48; CSName = 'HOST01'; DomainRole = 1 } }
        Mock Select-StigRelease { '2.7' }
        Mock Get-StigDefinition { [pscustomobject]@{ Benchmark = $script:Rules.Benchmark; BenchmarkVersion = $script:Rules.BenchmarkVersion; ReleaseInfo = 'Release: 7 Benchmark Date: 01 Apr 2026 3.5.2 1.10.0'; StigTitle = 'Microsoft Windows 11 Security Technical Implementation Guide'; XccdfPath = $script:XccdfPath; Rules = $script:Rules.Rules } }
        Mock Invoke-StigMofCompile { [pscustomobject]@{ MofPath = $script:MofPath; TempDirectory = $script:TempDirectory } }
        Mock Test-DscConfiguration {
            [pscustomobject]@{
                PSComputerName = 'localhost'; InDesiredState = $false
                ResourcesInDesiredState = @(
                    [pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }
                    [pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-200][medium][SRG-OS-2]::[WindowsClient]Baseline' }
                )
                ResourcesNotInDesiredState = @()
            }
        }
        Mock Start-DscConfiguration { throw 'Start-DscConfiguration must not be called.' }
        Mock New-StigCheckList { }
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
        Should -Invoke New-StigCheckList -Times 1 -Exactly -ParameterFilter { $OutputPath -eq (Join-Path -Path $expectedDir -ChildPath 'relative.ckl') }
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
        Should -Invoke New-StigCheckList -Times 1 -Exactly -ParameterFilter { $XccdfPath -eq $script:XccdfPath -and $OutputPath -eq $checklistPath -and $null -ne $DscResults }
    }
    It 'writes the JSON report before the checklist so a checklist failure keeps the report' {
        $outputPath = Join-Path -Path $TestDrive -ChildPath 'report-before-ckl.json'
        Mock New-StigCheckList { throw 'checklist failed' }
        { Invoke-StigAudit -OutputPath $outputPath -ChecklistPath (Join-Path -Path $TestDrive -ChildPath 'fail.ckl') } | Should -Throw '*checklist failed*'
        Test-Path -LiteralPath $outputPath -PathType Leaf | Should -BeTrue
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
}
