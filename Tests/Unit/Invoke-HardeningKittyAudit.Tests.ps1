#Requires -Version 7.0
# Behavior tests for Scripts/System/Invoke-HardeningKittyAudit.ps1. The script's functions are
# loaded from the AST and HardeningKitty, CIM and the registry are mocked, so the suite runs on
# macOS, Linux and Windows with no baseline tool installed.

Set-StrictMode -Version 3.0

BeforeDiscovery {
    $script:ListCases = @(
        @{ Benchmark = 'CIS'; Product = 'Windows11'; Release = '21H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'CIS Microsoft Windows 11 Enterprise'; Version = '1.0.0'; File = 'finding_list_cis_microsoft_windows_11_enterprise_21h2_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows11'; Release = '22H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'CIS Microsoft Windows 11 Enterprise'; Version = '2.0.0'; File = 'finding_list_cis_microsoft_windows_11_enterprise_22h2_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows11'; Release = '23H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'CIS Microsoft Windows 11 Enterprise'; Version = '3.0.0'; File = 'finding_list_cis_microsoft_windows_11_enterprise_23h2_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows11'; Release = '24H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'CIS Microsoft Windows 11 Enterprise'; Version = '4.0.0'; File = 'finding_list_cis_microsoft_windows_11_enterprise_24h2_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '1809'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'CIS Microsoft Windows 10 Enterprise'; Version = '1.6.1'; File = 'finding_list_cis_microsoft_windows_10_enterprise_1809_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '1903'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'CIS Microsoft Windows 10 Enterprise'; Version = '1.7.1'; File = 'finding_list_cis_microsoft_windows_10_enterprise_1903_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '1909'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'CIS Microsoft Windows 10 Enterprise'; Version = '1.8.1'; File = 'finding_list_cis_microsoft_windows_10_enterprise_1909_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '2004'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'CIS Microsoft Windows 10 Enterprise'; Version = '1.9.1'; File = 'finding_list_cis_microsoft_windows_10_enterprise_2004_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '20H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'CIS Microsoft Windows 10 Enterprise'; Version = '1.10.1'; File = 'finding_list_cis_microsoft_windows_10_enterprise_20h2_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '21H1'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'CIS Microsoft Windows 10 Enterprise'; Version = '1.11.0'; File = 'finding_list_cis_microsoft_windows_10_enterprise_21h1_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '21H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'CIS Microsoft Windows 10 Enterprise'; Version = '1.12.0'; File = 'finding_list_cis_microsoft_windows_10_enterprise_21h2_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '22H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'CIS Microsoft Windows 10 Enterprise'; Version = '3.0.0'; File = 'finding_list_cis_microsoft_windows_10_enterprise_22h2_3.0.0_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Server2019'; Release = '1809'; TargetRole = 'Standalone'; TargetEdition = 'Standard'; Name = 'CIS Microsoft Windows Server 2019'; Version = '3.0.0'; File = 'finding_list_cis_microsoft_windows_server_2019_1809_3.0.0_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Server2022'; Release = '21H2'; TargetRole = 'Standalone'; TargetEdition = 'Standard'; Name = 'CIS Microsoft Windows Server 2022'; Version = '4.0.0'; File = 'finding_list_cis_microsoft_windows_server_2022_22h2_4.0.0_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Server2022'; Release = '22H2'; TargetRole = 'Standalone'; TargetEdition = 'Standard'; Name = 'CIS Microsoft Windows Server 2022'; Version = '4.0.0'; File = 'finding_list_cis_microsoft_windows_server_2022_22h2_4.0.0_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Server2025'; Release = '24H2'; TargetRole = 'Standalone'; TargetEdition = 'Standard'; Name = 'CIS Microsoft Windows Server 2025'; Version = '1.0.0'; File = 'finding_list_cis_microsoft_windows_server_2025_24h2_1.0.0_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows11'; Release = '21H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'Microsoft Security Baseline Windows 11 21H2'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_11_21h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows11'; Release = '22H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'Microsoft Security Baseline Windows 11 22H2'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_11_22h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows11'; Release = '23H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'Microsoft Security Baseline Windows 11 23H2'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_11_23h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows11'; Release = '24H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'Microsoft Security Baseline Windows 11 24H2'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_11_24h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows11'; Release = '25H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'Microsoft Security Baseline Windows 11 25H2'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_11_25h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows10'; Release = '2004'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'Microsoft Security Baseline Windows 10 2004'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_10_2004_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows10'; Release = '20H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'Microsoft Security Baseline Windows 10 20H2'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_10_20h2_21h1_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows10'; Release = '21H1'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'Microsoft Security Baseline Windows 10 21H1'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_10_20h2_21h1_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows10'; Release = '21H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'Microsoft Security Baseline Windows 10 21H2'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_10_21h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows10'; Release = '22H2'; TargetRole = 'Standalone'; TargetEdition = 'Enterprise'; Name = 'Microsoft Security Baseline Windows 10 22H2'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_10_22h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Server2022'; Release = '21H2'; TargetRole = 'DC'; TargetEdition = 'Standard'; Name = 'Microsoft Security Baseline Windows Server 2022 21H2'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_server_2022_21h2_dc_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Server2022'; Release = '21H2'; TargetRole = 'Member'; TargetEdition = 'Standard'; Name = 'Microsoft Security Baseline Windows Server 2022 21H2'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_server_2022_21h2_member_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Server2025'; Release = '24H2'; TargetRole = 'DC'; TargetEdition = 'Standard'; Name = 'Microsoft Security Baseline Windows Server 2025 2602'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_server_2025_2602_dc_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Server2025'; Release = '24H2'; TargetRole = 'Member'; TargetEdition = 'Standard'; Name = 'Microsoft Security Baseline Windows Server 2025 2602'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_server_2025_2602_member_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Server2025'; Release = '24H2'; TargetRole = 'Standalone'; TargetEdition = 'Standard'; Name = 'Microsoft Security Baseline Windows Server 2025 2602'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_server_2025_2602_member_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Server2022'; Release = '21H2'; TargetRole = 'Standalone'; TargetEdition = 'Standard'; Name = 'Microsoft Security Baseline Windows Server 2022 21H2'; Version = 'Final'; File = 'finding_list_msft_security_baseline_windows_server_2022_21h2_member_machine.csv' }
    )
}

BeforeAll {
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.psm1') -Force
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/BaselineAudit/BaselineAudit.psd1') -Force
    # The script imports this itself; the function definitions loaded below do not run that import.
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SupportPath/SupportPath.psd1') -Force

    $script:RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath

    Register-CommandStub -Name Get-CimInstance -Parameter ClassName, Filter, ComputerName
    Register-CommandStub -Name Get-ItemProperty -Parameter LiteralPath, Name, Path
    Register-CommandStub -Name Invoke-HardeningKitty -Parameter Mode, FileFindingList, ReportFile -Switch Report, SkipMachineInformation, SkipUserInformation
    Register-CommandStub -Name Expand-Archive -Parameter LiteralPath, DestinationPath -Switch Force

    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    $script:ListCsv = @'
ID,Category,Name,Method,RecommendedValue,Severity
1.1.1,Account Policies,Length of password history maintained,accountpolicy,24,Low
1.2.1,Account Policies,Account lockout duration,accountpolicy,15,High
1.2.2,Account Policies,Account lockout threshold,accountpolicy,5,Medium
1.2.3,Account Policies,Reset account lockout counter,accountpolicy,15,Medium
2.3.1,System Services,Server (LanmanServer),service,4,Medium
3.1.1,Security Options,Network security LAN Manager authentication level,secedit,5,Medium
'@
    $script:ReportCsv = @'
ID,Category,Name,Severity,Result,Recommended,TestResult,SeverityFinding,DefaultValue
1.1.1,Account Policies,Length of password history maintained,Passed,24,24,Passed,Low,False
1.2.1,Account Policies,Account lockout duration,High,30,15,Failed,High,False
1.2.2,Account Policies,Account lockout threshold,Medium,0,5,Failed,Medium,True
1.2.3,Account Policies,Reset account lockout counter,Passed,15,15,Passed,Medium,True
3.1.1,Security Options,Network security LAN Manager authentication level,Medium,,5,Failed,Medium,False
'@
    # One row per operator that HardeningKitty 0.9.4 lists use, plus a blank one. 2.3.1.3 is the
    # rename rule from #264: it passes when the account is NOT named Administrator.
    $script:OperatorListCsv = @'
ID,Category,Name,Method,RecommendedValue,Operator,Severity
1.1.1,Account Policies,Length of password history maintained,accountpolicy,24,>=,Low
1.1.2,Account Policies,Maximum password age,accountpolicy,365,<=!0,Low
1.1.3,Account Policies,Minimum password age,accountpolicy,1,>=,Low
1.2.1,Account Policies,Account lockout duration,accountpolicy,15,>=,High
1.2.2,Account Policies,Account lockout threshold,accountpolicy,5,<=,Medium
2.2.1,User Rights Assignment,Access this computer from the network,accesschk,BUILTIN\Administrators,contains,Medium
2.3.1.3,Security Options,Accounts: Rename administrator account,localaccount,Administrator,!=,Medium
2.3.1.4,Security Options,Interactive logon: Message title,Registry,,=|0,Low
2.3.1.5,Security Options,Accounts: Guest account status,localaccount,False,=,Medium
2.3.1.6,Security Options,A row with no operator,Registry,1,,Low
18.6.18.1,Administrative Templates: Network,SSL Cipher Suite Order (RSA key transport),Registry,TLS_RSA_,notcontains,Medium
'@
    $script:OperatorReportCsv = @'
ID,Category,Name,Severity,Result,Recommended,TestResult,SeverityFinding,DefaultValue
2.3.1.3,Security Options,Accounts: Rename administrator account,Medium,Administrator,Administrator,Failed,Medium,False
2.3.1.5,Security Options,Accounts: Guest account status,Passed,False,False,Passed,Medium,False
'@
    function Write-Fixture {
        param(
            [Parameter(Mandatory)]
            [string]$Name,

            [Parameter(Mandatory)]
            [string]$Content
        )
        $path = Join-Path -Path $TestDrive -ChildPath $Name
        [System.IO.File]::WriteAllText($path, $Content, [System.Text.UTF8Encoding]::new($false))
        $path
    }

    function New-TestTarget {
        param(
            [string]$Product = 'Windows11',
            [string]$Release = '24H2',
            [string]$Role = 'Standalone',
            [string]$Edition = 'Enterprise',
            [string]$ProductName = 'Windows 10 Enterprise',
            [string]$InstallationType = 'Client',
            [int]$BuildNumber = 26100,
            [string]$CurrentBuild = '26100',
            [string]$ReleaseId = ''
        )
        [pscustomobject]@{
            Product          = $Product
            ProductName      = $ProductName
            EditionID        = $Edition
            InstallationType = $InstallationType
            DisplayVersion   = $Release
            ReleaseId        = $ReleaseId
            CurrentBuild     = $CurrentBuild
            Role             = $Role
            DomainRole       = 0
            Caption          = 'Microsoft Windows 11 Enterprise'
            Version          = '10.0.26100'
            BuildNumber      = $BuildNumber
            ComputerName     = 'HOST01'
        }
    }
}

AfterAll {
    # The stubs are global; removing them keeps a later file from passing only because of them.
    Remove-CommandStub -Name Get-CimInstance, Get-ItemProperty, Invoke-HardeningKitty, Expand-Archive -ErrorAction SilentlyContinue
    Remove-Module -Name SupportPath -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
}

Describe 'Invoke-HardeningKittyAudit.ps1 mode lock' {
    BeforeAll {
        $tokens = $null
        $parseErrors = $null
        $script:ScriptAst = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$parseErrors)
    }

    It 'calls Invoke-HardeningKitty once, with the literal Audit mode' {
        $calls = @($script:ScriptAst.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Invoke-HardeningKitty'
                }, $true))

        $calls.Count | Should -Be 1
        $modeArguments = @($calls[0].CommandElements | Where-Object {
                $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'Mode'
            })
        $modeArguments.Count | Should -Be 1
        $modeIndex = $calls[0].CommandElements.IndexOf($modeArguments[0])
        $modeValue = $calls[0].CommandElements[$modeIndex + 1]
        $modeValue | Should -BeOfType [System.Management.Automation.Language.StringConstantExpressionAst]
        $modeValue.Value | Should -BeExactly 'Audit'
    }

    It 'has no splatted argument on the HardeningKitty call' {
        $call = @($script:ScriptAst.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Invoke-HardeningKitty'
                }, $true))[0]

        $splatted = @($call.CommandElements | Where-Object {
                $_ -is [System.Management.Automation.Language.VariableExpressionAst] -and $_.Splatted
            })
        $splatted.Count | Should -Be 0
    }

    It 'passes only the audit parameters to HardeningKitty' {
        $call = @($script:ScriptAst.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Invoke-HardeningKitty'
                }, $true))[0]
        $passedParameters = @($call.CommandElements | Where-Object {
                $_ -is [System.Management.Automation.Language.CommandParameterAst]
            } | ForEach-Object { $_.ParameterName } | Sort-Object)

        ($passedParameters -join ',') | Should -Be 'FileFindingList,Mode,Report,ReportFile,SkipMachineInformation,SkipUserInformation'
    }

    It 'has no parameter that could reach another mode' {
        $parameterNames = @($script:ScriptAst.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })

        foreach ($banned in @('Mode', 'Source', 'AllowCustomList', 'Backup', 'Filter')) {
            $parameterNames | Should -Not -Contain $banned
        }
        $script:ScriptAst.Extent.Text | Should -Not -Match 'ValueFromRemainingArguments'
    }

    It 'uses no write-mode string constants' {
        $strings = @($script:ScriptAst.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.StringConstantExpressionAst]
                }, $true) | ForEach-Object { $_.Value })

        foreach ($banned in @('HailMary', 'GPO', 'Config')) {
            $strings | Should -Not -Contain $banned
        }
    }

    It 'contains no command that changes a setting' {
        $commandNames = @($script:ScriptAst.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.CommandAst]
                }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ })
        $bannedCommands = @(
            'Set-ItemProperty', 'New-ItemProperty', 'Remove-ItemProperty', 'Rename-ItemProperty',
            'Set-Service', 'New-Service', 'Remove-Service', 'Set-GPRegistryValue', 'Set-MpPreference',
            'Add-MpPreference', 'Remove-MpPreference', 'Set-LocalUser', 'Set-LocalGroup',
            'Set-SmbServerConfiguration', 'Set-NetFirewallProfile', 'Set-ExecutionPolicy', 'Set-Acl',
            'Start-Process', 'schtasks', 'gpupdate', 'secedit', 'reg', 'reg.exe', 'auditpol',
            'auditpol.exe', 'net', 'net.exe', 'netsh'
        )

        foreach ($banned in $bannedCommands) {
            $commandNames | Should -Not -Contain $banned
        }
    }
}

Describe 'Resolve-BaselineAuditFindingList' {
    It 'selects <Benchmark> <Product> <Release> (<TargetRole>) -> <File>' -TestCases $script:ListCases {
        param($Benchmark, $Product, $Release, $TargetRole, $TargetEdition, $Name, $Version, $File)
        $target = New-TestTarget -Product $Product -Release $Release -Role $TargetRole -Edition $TargetEdition

        $list = Resolve-BaselineAuditFindingList -Target $target -Benchmark $Benchmark -Scope Machine

        $list.ListFile | Should -Be $File
        $list.Benchmark | Should -Be $Name
        $list.BenchmarkVersion | Should -Be $Version
    }

    It 'refuses a Windows release with no list instead of using the nearest one' {
        $target = New-TestTarget -Product 'Windows11' -Release '25H2'

        $errorMessage = $null
        try {
            $null = Resolve-BaselineAuditFindingList -Target $target -Benchmark 'CIS' -Scope Machine
        } catch {
            $errorMessage = $_.Exception.Message
        }

        $errorMessage | Should -Match '25H2'
        $errorMessage | Should -Match '21H2, 22H2, 23H2, 24H2'
        $errorMessage | Should -Match 'nearest list is never used'
    }

    It 'refuses a CIS Server 2022 release that is not a known alias' {
        $target = New-TestTarget -Product 'Server2022' -Release '25H2' -Edition 'Standard'

        $errorMessage = $null
        try {
            $null = Resolve-BaselineAuditFindingList -Target $target -Benchmark 'CIS' -Scope Machine
        } catch {
            $errorMessage = $_.Exception.Message
        }

        $errorMessage | Should -Match '25H2'
        $errorMessage | Should -Match 'release: 21H2, 22H2\.'
        $errorMessage | Should -Match 'nearest list is never used'
    }

    It 'refuses a CIS Server 2022 target with no reported release' {
        $target = New-TestTarget -Product 'Server2022' -Release '' -Edition 'Standard'

        { Resolve-BaselineAuditFindingList -Target $target -Benchmark 'CIS' -Scope Machine } | Should -Throw -ExpectedMessage '*neither a DisplayVersion nor a ReleaseId*'
    }

    It 'refuses a non-Enterprise edition for a CIS client list' {
        $target = New-TestTarget -Product 'Windows11' -Release '24H2' -Edition 'Professional'

        $errorMessage = $null
        try {
            $null = Resolve-BaselineAuditFindingList -Target $target -Benchmark 'CIS' -Scope Machine
        } catch {
            $errorMessage = $_.Exception.Message
        }

        $errorMessage | Should -Match 'edition: Enterprise'
    }

    It 'refuses a Microsoft server release with no list' {
        $target = New-TestTarget -Product 'Server2019' -Release '1809' -Edition 'Standard'

        { Resolve-BaselineAuditFindingList -Target $target -Benchmark 'Microsoft' -Scope Machine } | Should -Throw -ExpectedMessage '*release*'
    }

    It 'uses the Microsoft member-server list for a standalone server, not the DC list' {
        $target = New-TestTarget -Product 'Server2025' -Release '24H2' -Role 'Standalone' -Edition 'Standard'

        $list = Resolve-BaselineAuditFindingList -Target $target -Benchmark 'Microsoft' -Scope Machine

        $list.ListFile | Should -Be 'finding_list_msft_security_baseline_windows_server_2025_2602_member_machine.csv'
    }

    It 'refuses a target with no reported release' {
        $target = New-TestTarget -Product 'Windows11' -Release ''

        { Resolve-BaselineAuditFindingList -Target $target -Benchmark 'CIS' -Scope Machine } | Should -Throw -ExpectedMessage '*DisplayVersion*'
    }

    It 'derives the user list from the machine list' {
        $target = New-TestTarget

        $list = Resolve-BaselineAuditFindingList -Target $target -Benchmark 'CIS' -Scope User

        $list.ListFile | Should -Be 'finding_list_cis_microsoft_windows_11_enterprise_24h2_user.csv'
    }
}

Describe 'Get-BaselineAuditTarget' {
    It 'detects <Expected> from installation type <InstallationType> and CIM build <CimBuild> with CurrentBuild <CurrentBuild>' -TestCases @(
        @{ CimBuild = 26100; CurrentBuild = '26100'; InstallationType = 'Client'; ProductName = 'Windows 10 Enterprise'; Edition = 'Enterprise'; Release = '24H2'; ReleaseId = ''; Expected = 'Windows11'; ExpectedRelease = '24H2'; ExpectedBuild = 26100 }
        @{ CimBuild = 22621; CurrentBuild = '22621'; InstallationType = 'Client'; ProductName = 'Windows 10 Enterprise'; Edition = 'Enterprise'; Release = '22H2'; ReleaseId = ''; Expected = 'Windows11'; ExpectedRelease = '22H2'; ExpectedBuild = 22621 }
        @{ CimBuild = 22000; CurrentBuild = '22000'; InstallationType = 'Client'; ProductName = 'Windows 10 Enterprise'; Edition = 'Enterprise'; Release = '21H2'; ReleaseId = ''; Expected = 'Windows11'; ExpectedRelease = '21H2'; ExpectedBuild = 22000 }
        @{ CimBuild = 19045; CurrentBuild = '19045'; InstallationType = 'Client'; ProductName = 'Windows 10 Enterprise'; Edition = 'Enterprise'; Release = '22H2'; ReleaseId = ''; Expected = 'Windows10'; ExpectedRelease = '22H2'; ExpectedBuild = 19045 }
        @{ CimBuild = 17763; CurrentBuild = '17763'; InstallationType = 'Client'; ProductName = 'Windows 10 Enterprise'; Edition = 'Enterprise'; Release = ''; ReleaseId = '1809'; Expected = 'Windows10'; ExpectedRelease = '1809'; ExpectedBuild = 17763 }
        @{ CimBuild = 19045; CurrentBuild = '26100'; InstallationType = 'Client'; ProductName = 'Windows 10 Enterprise'; Edition = 'Enterprise'; Release = '24H2'; ReleaseId = ''; Expected = 'Windows11'; ExpectedRelease = '24H2'; ExpectedBuild = 26100 }
        @{ CimBuild = 17763; CurrentBuild = '17763'; InstallationType = 'Server'; ProductName = 'Windows Server 2019 Standard'; Edition = 'Standard'; Release = ''; ReleaseId = '1809'; Expected = 'Server2019'; ExpectedRelease = '1809'; ExpectedBuild = 17763 }
        @{ CimBuild = 20348; CurrentBuild = '20348'; InstallationType = 'Server'; ProductName = 'Windows Server 2022 Standard'; Edition = 'Standard'; Release = '21H2'; ReleaseId = ''; Expected = 'Server2022'; ExpectedRelease = '21H2'; ExpectedBuild = 20348 }
        @{ CimBuild = 26100; CurrentBuild = '26100'; InstallationType = 'Server'; ProductName = 'Windows Server 2025 Standard'; Edition = 'Standard'; Release = '24H2'; ReleaseId = ''; Expected = 'Server2025'; ExpectedRelease = '24H2'; ExpectedBuild = 26100 }
        @{ CimBuild = 17763; CurrentBuild = '17763'; InstallationType = 'Server Core'; ProductName = 'Windows Server 2019 Standard'; Edition = 'Standard'; Release = ''; ReleaseId = '1809'; Expected = 'Server2019'; ExpectedRelease = '1809'; ExpectedBuild = 17763 }
        @{ CimBuild = 20348; CurrentBuild = '20348'; InstallationType = 'Server Core'; ProductName = 'Windows Server 2022 Standard'; Edition = 'Standard'; Release = '21H2'; ReleaseId = ''; Expected = 'Server2022'; ExpectedRelease = '21H2'; ExpectedBuild = 20348 }
        @{ CimBuild = 26100; CurrentBuild = '26100'; InstallationType = 'Server Core'; ProductName = 'Windows Server 2025 Standard'; Edition = 'Standard'; Release = '24H2'; ReleaseId = ''; Expected = 'Server2025'; ExpectedRelease = '24H2'; ExpectedBuild = 26100 }
    ) {
        param($CimBuild, $CurrentBuild, $InstallationType, $ProductName, $Edition, $Release, $ReleaseId, $Expected, $ExpectedRelease, $ExpectedBuild)
        Mock Get-CimInstance { [pscustomobject]@{ Caption = 'Microsoft Windows'; Version = '10.0.0'; BuildNumber = $CimBuild } } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
        Mock Get-CimInstance { [pscustomobject]@{ DomainRole = 3 } } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
        Mock Get-ItemProperty { [pscustomobject]@{ ProductName = $ProductName; EditionID = $Edition; InstallationType = $InstallationType; DisplayVersion = $Release; ReleaseId = $ReleaseId; CurrentBuild = $CurrentBuild } }

        $target = Get-BaselineAuditTarget

        $target.Product | Should -Be $Expected
        $target.DisplayVersion | Should -Be $ExpectedRelease
        $target.BuildNumber | Should -Be $ExpectedBuild
    }

    It 'selects the CIS 24H2 list for a real Windows 11 registry shape' {
        Mock Get-CimInstance { [pscustomobject]@{ Caption = 'Microsoft Windows 11 Enterprise'; Version = '10.0.26100'; BuildNumber = '26100' } } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
        Mock Get-CimInstance { [pscustomobject]@{ DomainRole = 3 } } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
        Mock Get-ItemProperty { [pscustomobject]@{ ProductName = 'Windows 10 Enterprise'; EditionID = 'Enterprise'; InstallationType = 'Client'; DisplayVersion = '24H2'; ReleaseId = '2009'; CurrentBuild = '26100' } }

        $target = Get-BaselineAuditTarget
        $list = Resolve-BaselineAuditFindingList -Target $target -Benchmark 'CIS' -Scope Machine

        $target.Product | Should -Be 'Windows11'
        $list.ListFile | Should -Be 'finding_list_cis_microsoft_windows_11_enterprise_24h2_machine.csv'
    }

    It 'maps DomainRole <DomainRole> to <ExpectedRole>' -TestCases @(
        @{ DomainRole = 5; ExpectedRole = 'DC' }
        @{ DomainRole = 4; ExpectedRole = 'DC' }
        @{ DomainRole = 3; ExpectedRole = 'Member' }
        @{ DomainRole = 2; ExpectedRole = 'Standalone' }
        @{ DomainRole = 0; ExpectedRole = 'Standalone' }
    ) {
        param($DomainRole, $ExpectedRole)
        Mock Get-CimInstance { [pscustomobject]@{ Caption = 'Microsoft Windows 11 Enterprise'; Version = '10.0.26100'; BuildNumber = '26100' } } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
        Mock Get-CimInstance { [pscustomobject]@{ DomainRole = $DomainRole } } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
        Mock Get-ItemProperty { [pscustomobject]@{ ProductName = 'Windows 10 Enterprise'; EditionID = 'Enterprise'; InstallationType = 'Client'; DisplayVersion = '24H2'; CurrentBuild = '26100' } }

        $target = Get-BaselineAuditTarget

        $target.Role | Should -Be $ExpectedRole
    }

    It 'refuses an unsupported product' {
        Mock Get-CimInstance { [pscustomobject]@{ Caption = 'Microsoft Windows Server 2016 Standard'; Version = '10.0.14393'; BuildNumber = '14393' } } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
        Mock Get-CimInstance { [pscustomobject]@{ DomainRole = 3 } } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
        Mock Get-ItemProperty { [pscustomobject]@{ ProductName = 'Windows Server 2016 Standard'; EditionID = 'Standard'; InstallationType = 'Server'; DisplayVersion = '1607'; CurrentBuild = '14393' } }

        { Get-BaselineAuditTarget } | Should -Throw -ExpectedMessage '*Server 2016*'
    }
}

Describe 'Assert-BaselineAuditListPresent' {
    It 'returns the list path and refuses a missing list' {
        $listsFolder = Join-Path -Path $TestDrive -ChildPath 'lists'
        $null = New-Item -Path $listsFolder -ItemType Directory -Force
        $listFile = 'finding_list_cis_microsoft_windows_11_enterprise_24h2_machine.csv'
        $null = New-Item -Path (Join-Path -Path $listsFolder -ChildPath $listFile) -ItemType File -Force
        $list = [pscustomobject]@{ ListFile = $listFile }

        Assert-BaselineAuditListPresent -ModuleBase $TestDrive -List $list | Should -Be (Join-Path -Path $listsFolder -ChildPath $listFile)
        { Assert-BaselineAuditListPresent -ModuleBase $TestDrive -List ([pscustomobject]@{ ListFile = 'absent.csv' }) } | Should -Throw -ExpectedMessage '*absent.csv*'
    }

    It 'accepts every operator the result format knows, and a blank one' {
        $listsFolder = Join-Path -Path $TestDrive -ChildPath 'operators-known/lists'
        $null = New-Item -Path $listsFolder -ItemType Directory -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $listsFolder -ChildPath 'known.csv'), $script:OperatorListCsv, [System.Text.UTF8Encoding]::new($false))

        { Assert-BaselineAuditListPresent -ModuleBase (Split-Path -Parent $listsFolder) -List ([pscustomobject]@{ ListFile = 'known.csv' }) } | Should -Not -Throw
    }

    It 'refuses a list row with an operator the result format does not know, under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $listsFolder = Join-Path -Path $TestDrive -ChildPath 'operators-unknown/lists'
        $null = New-Item -Path $listsFolder -ItemType Directory -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $listsFolder -ChildPath 'unknown.csv'), @'
ID,Category,Name,Method,RecommendedValue,Operator,Severity
1.1.1,Account Policies,Length of password history maintained,accountpolicy,24,>=,Low
1.1.2,Account Policies,Maximum password age,accountpolicy,365,=>,Low
'@, [System.Text.UTF8Encoding]::new($false))
        $ErrorActionPreference = $Preference

        { Assert-BaselineAuditListPresent -ModuleBase (Split-Path -Parent $listsFolder) -List ([pscustomobject]@{ ListFile = 'unknown.csv' }) } | Should -Throw -ExpectedMessage "*'1.1.2'*operator '=>'*does not know*"
    }
}

Describe 'Resolve-HardeningKittyModule' {
    It 'accepts the pinned version from an explicit manifest' {
        $manifest = Write-Fixture -Name 'HardeningKitty-094.psd1' -Content "@{ RootModule = 'HardeningKitty.psm1'; ModuleVersion = '0.9.4' }"

        $module = Resolve-HardeningKittyModule -ModulePath $manifest

        $module.Version | Should -Be '0.9.4'
        $module.ManifestPath | Should -Be $manifest
    }

    It 'refuses another version and names the pinned one' {
        $manifest = Write-Fixture -Name 'HardeningKitty-093.psd1' -Content "@{ RootModule = 'HardeningKitty.psm1'; ModuleVersion = '0.9.3' }"

        { Resolve-HardeningKittyModule -ModulePath $manifest } | Should -Throw -ExpectedMessage '*0.9.3*'
    }

    It 'refuses a missing module and prints the install steps' {
        $errorMessage = $null
        try {
            $null = Resolve-HardeningKittyModule -ModulePath (Join-Path -Path $TestDrive -ChildPath 'absent')
        } catch {
            $errorMessage = $_.Exception.Message
        }

        $errorMessage | Should -Match 'v\.0\.9\.4\.zip'
        $errorMessage | Should -Match 'WindowsPowerShell\\Modules\\HardeningKitty\\0\.9\.4'
    }
}

Describe 'Install-HardeningKittyPrerequisite' {
    BeforeEach {
        $script:InstallRoot = Join-Path -Path $TestDrive -ChildPath ("install-{0}" -f [guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $script:InstallRoot -ItemType Directory -Force
        $script:ProgramFiles = Join-Path -Path $script:InstallRoot -ChildPath 'ProgramFiles'
        $null = New-Item -Path $script:ProgramFiles -ItemType Directory -Force
        $script:OriginalProgramFiles = [Environment]::GetEnvironmentVariable('ProgramFiles', 'Process')
        $env:ProgramFiles = $script:ProgramFiles
        $script:TempRoot = Join-Path -Path $script:InstallRoot -ChildPath 'temp-root'
        $null = New-Item -Path $script:TempRoot -ItemType Directory -Force
        $script:OriginalTemp = @{
            TMPDIR = [Environment]::GetEnvironmentVariable('TMPDIR', 'Process')
            TEMP   = [Environment]::GetEnvironmentVariable('TEMP', 'Process')
            TMP    = [Environment]::GetEnvironmentVariable('TMP', 'Process')
        }
        $env:TMPDIR = $script:TempRoot
        $env:TEMP = $script:TempRoot
        $env:TMP = $script:TempRoot
        $script:Destination = [System.IO.Path]::Combine($script:ProgramFiles, 'WindowsPowerShell', 'Modules', 'HardeningKitty', '0.9.4')
        $script:LogFolder = Join-Path -Path $script:InstallRoot -ChildPath 'logs'
        $script:LogPath = Join-Path -Path $script:LogFolder -ChildPath 'Invoke-HardeningKittyAudit.log'
        $script:SourceFolder = Join-Path -Path $script:InstallRoot -ChildPath 'packages'
        $null = New-Item -Path $script:SourceFolder -ItemType Directory -Force
        $script:SourceArchive = Join-Path -Path $script:SourceFolder -ChildPath 'HardeningKitty-v.0.9.4.zip'
        [System.IO.File]::WriteAllText($script:SourceArchive, 'zip fixture')
        $script:PinnedHash = 'cb1b9e8ec531de2e22f5dc0d178059e4a4836b54935dcd856ef4414a7ffdc14d'
        $script:CopyCalls = [System.Collections.Generic.List[string]]::new()
        $script:CopyCount = 0
        $script:FailCopyOn = $null
        $script:FailRestoreCopy = $false
        $script:DownloadUri = $null
        $script:ManifestPresentDuringStaging = $null
        $script:NewManifestDuringStaging = $null
        $script:ModuleReadyDuringStaging = $null
        $script:ListsReadyDuringStaging = $null
        $script:AclSnapshot = [pscustomobject]@{ Marker = 'destination-acl' }
        $script:AclCaptureCopyCount = $null
        $script:AclRestorePath = $null
        $script:AclRestoreSnapshot = $null
        $script:AclRestoreCopyCount = $null
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Resolve-SupportPath { $script:LogFolder }
        Mock Get-FileHash { [pscustomobject]@{ Hash = $script:PinnedHash } }
        Mock Invoke-WebRequest { throw 'must not download when -PrerequisiteSource is supplied' }
        Mock Invoke-RestMethod { throw 'must not call Invoke-RestMethod' }
        Mock Expand-Archive {
            $extractRoot = Join-Path -Path $DestinationPath -ChildPath 'HardeningKitty-v.0.9.4'
            $null = New-Item -Path (Join-Path -Path $extractRoot -ChildPath 'lists') -ItemType Directory -Force
            [System.IO.File]::WriteAllText((Join-Path -Path $extractRoot -ChildPath 'HardeningKitty.psd1'), "@{`n    RootModule = 'HardeningKitty.psm1'`n    ModuleVersion = '0.9.4'`n}`n")
            [System.IO.File]::WriteAllText((Join-Path -Path $extractRoot -ChildPath 'HardeningKitty.psm1'), "# fixture`n")
            [System.IO.File]::WriteAllText((Join-Path -Path $extractRoot -ChildPath 'lists/finding_list.csv'), "ID,Name`n1,test`n")
        }
        Mock Copy-Item {
            $script:CopyCalls.Add("$LiteralPath|$Destination")
            $script:CopyCount++
            if ($null -ne $script:FailCopyOn -and $script:CopyCount -eq $script:FailCopyOn) {
                $script:FailCopyOn = $null
                throw 'injected copy failure'
            }
            if ($script:FailRestoreCopy -and $LiteralPath -like '*previous' -and $Destination -eq $script:Destination) {
                $script:FailRestoreCopy = $false
                throw 'injected restore failure'
            }
            if ($Destination -like '*HardeningKitty.psd1.staging-*') {
                $publishedManifest = Join-Path -Path $script:Destination -ChildPath 'HardeningKitty.psd1'
                $script:ManifestPresentDuringStaging = Test-Path -LiteralPath $publishedManifest
                $script:NewManifestDuringStaging = $script:ManifestPresentDuringStaging -and ((Get-Content -LiteralPath $publishedManifest -Raw) -match "ModuleVersion = '0\.9\.4'")
                $script:ModuleReadyDuringStaging = Test-Path -LiteralPath (Join-Path -Path $script:Destination -ChildPath 'HardeningKitty.psm1') -PathType Leaf
                $script:ListsReadyDuringStaging = Test-Path -LiteralPath (Join-Path -Path $script:Destination -ChildPath 'lists/finding_list.csv') -PathType Leaf
            }
            if (Test-Path -LiteralPath $LiteralPath -PathType Container) {
                $targetFolder = $Destination
                if (Test-Path -LiteralPath $Destination -PathType Container) {
                    $targetFolder = Join-Path -Path $Destination -ChildPath (Split-Path -Path $LiteralPath -Leaf)
                }
                $null = New-Item -Path $targetFolder -ItemType Directory -Force
                foreach ($file in @(Get-ChildItem -LiteralPath $LiteralPath -Recurse -File)) {
                    $relativePath = [System.IO.Path]::GetRelativePath($LiteralPath, $file.FullName)
                    $targetFile = Join-Path -Path $targetFolder -ChildPath $relativePath
                    $parentFolder = Split-Path -Path $targetFile -Parent
                    if (-not (Test-Path -LiteralPath $parentFolder -PathType Container)) {
                        $null = New-Item -Path $parentFolder -ItemType Directory -Force
                    }
                    [System.IO.File]::Copy($file.FullName, $targetFile, $true)
                }
            } else {
                $parentFolder = Split-Path -Path $Destination -Parent
                if (-not (Test-Path -LiteralPath $parentFolder -PathType Container)) {
                    $null = New-Item -Path $parentFolder -ItemType Directory -Force
                }
                [System.IO.File]::Copy($LiteralPath, $Destination, $true)
            }
        }
        Mock Get-HardeningKittyAclSnapshot {
            $script:AclCaptureCopyCount = $script:CopyCount
            return $script:AclSnapshot
        }
        Mock Set-HardeningKittyAclSnapshot {
            $script:AclRestorePath = $Path
            $script:AclRestoreSnapshot = $Snapshot
            $script:AclRestoreCopyCount = $script:CopyCount
        }
    }

    AfterEach {
        foreach ($name in @('TMPDIR', 'TEMP', 'TMP', 'ProgramFiles')) {
            $value = if ($name -eq 'ProgramFiles') { $script:OriginalProgramFiles } else { $script:OriginalTemp[$name] }
            [Environment]::SetEnvironmentVariable($name, $value, 'Process')
        }
    }

    It 'pins the v0.9.4 archive URL and SHA256 and gives the download a timeout' {
        $text = Get-Content -LiteralPath $script:ScriptPath -Raw

        $text | Should -Match 'https://github\.com/scipag/HardeningKitty/archive/refs/tags/v\.0\.9\.4\.zip'
        $text | Should -Match 'cb1b9e8ec531de2e22f5dc0d178059e4a4836b54935dcd856ef4414a7ffdc14d'
        $text | Should -Match 'Invoke-WebRequest[^\r\n]*-TimeoutSec\s+300'
        $text | Should -Not -Match 'Convert\]::ToHexString'
        $text | Should -Not -Match 'SHA256\]::HashData'
    }

    It 'installs from a local archive without downloading and logs the result' {
        Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false

        Test-Path -LiteralPath (Join-Path -Path $script:Destination -ChildPath 'HardeningKitty.psd1') -PathType Leaf | Should -BeTrue
        Test-Path -LiteralPath (Join-Path -Path $script:Destination -ChildPath 'HardeningKitty.psm1') -PathType Leaf | Should -BeTrue
        Test-Path -LiteralPath (Join-Path -Path $script:Destination -ChildPath 'lists/finding_list.csv') -PathType Leaf | Should -BeTrue
        Test-Path -LiteralPath $script:LogPath -PathType Leaf | Should -BeTrue
        (Get-Content -LiteralPath $script:LogPath -Raw) | Should -Match 'Installed HardeningKitty 0\.9\.4 .*HardeningKitty-v\.0\.9\.4\.zip'
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
        Should -Invoke Invoke-RestMethod -Times 0 -Exactly
        Should -Invoke Get-FileHash -Times 2 -Exactly
        Should -Invoke Get-FileHash -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $script:SourceArchive -and $Algorithm -eq 'SHA256' }
        Should -Invoke Get-FileHash -Times 1 -Exactly -ParameterFilter { $LiteralPath -like '*HardeningKitty-source-*.zip' -and $LiteralPath -ne $script:SourceArchive -and $Algorithm -eq 'SHA256' }
        Should -Invoke Expand-Archive -Times 1 -Exactly -ParameterFilter { $LiteralPath -like '*HardeningKitty-source-*.zip' -and $LiteralPath -ne $script:SourceArchive }
        Should -Invoke Copy-Item -Times 4 -Exactly
        $script:CopyCalls[0] | Should -Match 'HardeningKitty-v\.0\.9\.4\.zip\|.*HardeningKitty-source-.*\.zip$'
        $script:CopyCalls[1] | Should -Match 'HardeningKitty\.psm1\|.*HardeningKitty\.psm1$'
        $script:CopyCalls[2] | Should -Match 'lists\|'
        $script:CopyCalls[3] | Should -Match 'HardeningKitty\.psd1\|.*HardeningKitty\.psd1\.staging-[0-9a-f]+$'
        $script:ManifestPresentDuringStaging | Should -BeFalse
        $script:ModuleReadyDuringStaging | Should -BeTrue
        $script:ListsReadyDuringStaging | Should -BeTrue
        @(Get-ChildItem -LiteralPath $script:Destination -Filter 'HardeningKitty.psd1.staging-*').Count | Should -Be 0
    }

    It 'suppresses Expand-Archive confirmation after the install is approved' {
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
        $calls = @($ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Expand-Archive'
                }, $true))
        $calls.Count | Should -Be 1
        $parameters = @{}
        $elements = $calls[0].CommandElements
        for ($index = 0; $index -lt $elements.Count; $index++) {
            $element = $elements[$index]
            if ($element -is [System.Management.Automation.Language.CommandParameterAst] -and $null -ne $element.Argument) {
                $parameters[$element.ParameterName] = $element.Argument.Extent.Text
            }
        }
        $parameters['Confirm'] | Should -Be '$false'
        $parameters['WhatIf'] | Should -Be '$false'
    }

    It 'downloads the pinned archive when no local source is supplied' {
        Mock Invoke-WebRequest {
            $script:DownloadUri = $Uri
            [System.IO.File]::WriteAllText($OutFile, 'downloaded zip')
        }

        Install-HardeningKittyPrerequisite -Confirm:$false

        $script:DownloadUri | Should -Be 'https://github.com/scipag/HardeningKitty/archive/refs/tags/v.0.9.4.zip'
        Test-Path -LiteralPath (Join-Path -Path $script:Destination -ChildPath 'HardeningKitty.psd1') -PathType Leaf | Should -BeTrue
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
        Should -Invoke Invoke-WebRequest -Times 1 -Exactly
        Should -Invoke Get-FileHash -Times 1 -Exactly
    }

    It 'refuses a wrong hash from -PrerequisiteSource without extracting or installing' {
        Mock Get-FileHash { [pscustomobject]@{ Hash = ('0' * 64) } }

        { Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false } | Should -Throw '*SHA256*not the pinned hash*'

        Test-Path -LiteralPath $script:Destination | Should -BeFalse
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
        Should -Invoke Expand-Archive -Times 0 -Exactly
        Should -Invoke Copy-Item -Times 0 -Exactly
        Test-Path -LiteralPath $script:LogPath | Should -BeFalse
    }

    It 'removes the temporary download when its hash does not match' {
        Mock Invoke-WebRequest { [System.IO.File]::WriteAllText($OutFile, 'tampered zip') }
        Mock Get-FileHash { [pscustomobject]@{ Hash = ('f' * 64) } }

        { Install-HardeningKittyPrerequisite -Confirm:$false } | Should -Throw '*SHA256*not the pinned hash*'

        Test-Path -LiteralPath $script:Destination | Should -BeFalse
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
        Should -Invoke Expand-Archive -Times 0 -Exactly
        Should -Invoke Copy-Item -Times 0 -Exactly
    }

    It 'refuses a missing -PrerequisiteSource archive clearly' {
        $missing = Join-Path -Path $script:InstallRoot -ChildPath 'missing.zip'

        { Install-HardeningKittyPrerequisite -Source $missing -Confirm:$false } | Should -Throw '*was not found*local path*'

        Test-Path -LiteralPath $script:Destination | Should -BeFalse
        Should -Invoke Get-FileHash -Times 0 -Exactly
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
        Should -Invoke Copy-Item -Times 0 -Exactly
    }

    It 'installs nothing under -WhatIf' {
        $null = Install-HardeningKittyPrerequisite -WhatIf

        Test-Path -LiteralPath $script:Destination | Should -BeFalse
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
        Should -Invoke Get-FileHash -Times 0 -Exactly
        Should -Invoke Expand-Archive -Times 0 -Exactly
        Should -Invoke Copy-Item -Times 0 -Exactly
    }

    It 'refuses a non-Windows host' {
        Mock Test-BaselineAuditWindowsHost { $false }

        { Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false } | Should -Throw '*runs on Windows only*'

        Should -Invoke Get-FileHash -Times 0 -Exactly
        Should -Invoke Copy-Item -Times 0 -Exactly
    }

    It 'refuses a non-elevated session' {
        Mock Test-BaselineAuditElevated { $false }

        { Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false } | Should -Throw '*needs an elevated PowerShell 7 session*'

        Test-Path -LiteralPath $script:Destination | Should -BeFalse
        Should -Invoke Get-FileHash -Times 0 -Exactly
        Should -Invoke Copy-Item -Times 0 -Exactly
    }

    It 'rolls back a partial install, removes newly created parent folders, and cleans the temporary folder when a copy fails' {
        $script:FailCopyOn = 3

        { Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false } | Should -Throw '*Could not install HardeningKitty 0.9.4*injected copy failure*'

        Test-Path -LiteralPath $script:Destination | Should -BeFalse
        Test-Path -LiteralPath (Join-Path -Path $script:ProgramFiles -ChildPath 'WindowsPowerShell') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path -Path $script:ProgramFiles -ChildPath 'WindowsPowerShell/Modules/HardeningKitty') | Should -BeFalse
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
        Test-Path -LiteralPath $script:LogPath | Should -BeFalse
    }

    It 'refuses a pre-existing non-directory destination and leaves it unchanged' {
        $destinationParent = Split-Path -Path $script:Destination -Parent
        $null = New-Item -Path $destinationParent -ItemType Directory -Force
        [System.IO.File]::WriteAllText($script:Destination, 'keep me')

        { Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false } | Should -Throw '*exists and is not a folder*'

        Test-Path -LiteralPath $script:Destination -PathType Leaf | Should -BeTrue
        (Get-Content -LiteralPath $script:Destination -Raw) | Should -Be 'keep me'
        Should -Invoke Get-FileHash -Times 0 -Exactly
        Should -Invoke Copy-Item -Times 0 -Exactly
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
    }

    It 'refuses a caller archive replaced after the pre-prompt hash check' {
        $script:HashPaths = [System.Collections.Generic.List[string]]::new()
        Mock Get-FileHash {
            $script:HashPaths.Add($LiteralPath)
            if ($LiteralPath -eq $script:SourceArchive) {
                [System.IO.File]::WriteAllText($script:SourceArchive, 'swapped after the pre-prompt hash check')
                [pscustomobject]@{ Hash = $script:PinnedHash }
            } else {
                [pscustomobject]@{ Hash = ('a' * 64) }
            }
        }

        { Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false } | Should -Throw '*SHA256*not the pinned hash*'

        $script:HashPaths.Count | Should -Be 2
        $script:HashPaths[0] | Should -Be $script:SourceArchive
        $script:HashPaths[1] | Should -Match 'HardeningKitty-source-[0-9a-f]+\.zip$'
        $script:HashPaths[1] | Should -Not -Be $script:SourceArchive
        Should -Invoke Copy-Item -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $script:SourceArchive -and $Destination -like '*HardeningKitty-source-*.zip' }
        Should -Invoke Expand-Archive -Times 0 -Exactly
        Test-Path -LiteralPath $script:Destination | Should -BeFalse
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
    }

    It 'restores an existing destination when a copy fails' {
        $null = New-Item -Path (Join-Path -Path $script:Destination -ChildPath 'lists') -ItemType Directory -Force
        $oldManifest = Join-Path -Path $script:Destination -ChildPath 'HardeningKitty.psd1'
        $oldModule = Join-Path -Path $script:Destination -ChildPath 'HardeningKitty.psm1'
        $marker = Join-Path -Path $script:Destination -ChildPath 'old-marker.txt'
        [System.IO.File]::WriteAllText($oldManifest, "@{`n    ModuleVersion = '0.9.0'`n}`n")
        [System.IO.File]::WriteAllText($oldModule, "# old module`n")
        [System.IO.File]::WriteAllText($marker, 'keep')
        $script:FailCopyOn = 4

        { Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false } | Should -Throw '*Could not install HardeningKitty 0.9.4*injected copy failure*'

        (Get-Content -LiteralPath $oldManifest -Raw) | Should -Match "ModuleVersion = '0\.9\.0'"
        (Get-Content -LiteralPath $oldModule -Raw) | Should -Be "# old module`n"
        Test-Path -LiteralPath $marker -PathType Leaf | Should -BeTrue
        Test-Path -LiteralPath (Join-Path -Path $script:Destination -ChildPath 'lists/finding_list.csv') | Should -BeFalse
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
        Test-Path -LiteralPath $script:LogPath | Should -BeFalse
        $script:AclCaptureCopyCount | Should -Be 1
        $script:AclRestorePath | Should -Be $script:Destination
        $script:AclRestoreSnapshot | Should -Be $script:AclSnapshot
        $script:AclRestoreCopyCount | Should -Be 5
    }

    It 'leaves an existing destination unchanged when its ACLs cannot be captured' {
        $null = New-Item -Path (Join-Path -Path $script:Destination -ChildPath 'lists') -ItemType Directory -Force
        $marker = Join-Path -Path $script:Destination -ChildPath 'old-marker.txt'
        [System.IO.File]::WriteAllText($marker, 'keep')
        Mock Get-HardeningKittyAclSnapshot { throw 'injected ACL capture failure' }

        { Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false } | Should -Throw '*Could not install HardeningKitty 0.9.4*injected ACL capture failure*'

        (Get-Content -LiteralPath $marker -Raw) | Should -Be 'keep'
        Should -Invoke Copy-Item -Times 1 -Exactly
        Should -Invoke Set-HardeningKittyAclSnapshot -Times 0 -Exactly
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
        Test-Path -LiteralPath $script:LogPath | Should -BeFalse
    }

    It 'updates an existing destination and publishes the replacement manifest last' {
        $null = New-Item -Path (Join-Path -Path $script:Destination -ChildPath 'lists') -ItemType Directory -Force
        $oldManifest = Join-Path -Path $script:Destination -ChildPath 'HardeningKitty.psd1'
        [System.IO.File]::WriteAllText($oldManifest, "@{`n    ModuleVersion = '0.9.0'`n}`n")

        Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false

        (Get-Content -LiteralPath $oldManifest -Raw) | Should -Match "ModuleVersion = '0\.9\.4'"
        Test-Path -LiteralPath (Join-Path -Path $script:Destination -ChildPath 'lists/finding_list.csv') -PathType Leaf | Should -BeTrue
        $script:NewManifestDuringStaging | Should -BeFalse
        $script:CopyCalls[2] | Should -Match 'HardeningKitty\.psm1\|'
        $script:CopyCalls[3] | Should -Match 'lists\|'
        $script:CopyCalls[4] | Should -Match 'HardeningKitty\.psd1\.staging-'
        @(Get-ChildItem -LiteralPath $script:Destination -Filter 'HardeningKitty.psd1.staging-*').Count | Should -Be 0
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
    }

    It 'does not undo a successful install when the log cannot be written' {
        Mock Resolve-SupportPath { throw 'log folder unavailable' }
        $warnings = $null

        $null = Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false -WarningAction Continue -WarningVariable warnings

        Test-Path -LiteralPath (Join-Path -Path $script:Destination -ChildPath 'HardeningKitty.psd1') -PathType Leaf | Should -BeTrue
        "$warnings" | Should -Match 'Could not write the HardeningKitty prerequisite install log'
    }

    It 'does not abort a successful install when logging fails under -WarningAction Stop' {
        Mock Resolve-SupportPath { throw 'log folder unavailable' }

        { Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false -WarningAction Stop } | Should -Not -Throw

        Test-Path -LiteralPath (Join-Path -Path $script:Destination -ChildPath 'HardeningKitty.psd1') -PathType Leaf | Should -BeTrue
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
    }

    It 'keeps a successful install when temporary cleanup fails under -WarningAction Stop' {
        Mock Remove-Item {
            if ([string]$LiteralPath -like '*hardeningkitty-install-*') { throw 'injected cleanup failure' }
        }
        $warnings = $null
        $caught = $null
        try {
            Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false -WarningAction Stop -WarningVariable warnings
        } catch {
            $caught = $_
        }

        $caught | Should -BeNullOrEmpty
        Test-Path -LiteralPath (Join-Path -Path $script:Destination -ChildPath 'HardeningKitty.psd1') -PathType Leaf | Should -BeTrue
        "$warnings" | Should -Match 'Could not remove the HardeningKitty install temporary folder'
        foreach ($dir in @(Get-ChildItem -LiteralPath $script:TempRoot -Directory)) {
            [System.IO.Directory]::Delete($dir.FullName, $true)
        }
    }

    It 'keeps the original install error when rollback fails under -WarningAction Stop' {
        $null = New-Item -Path (Join-Path -Path $script:Destination -ChildPath 'lists') -ItemType Directory -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $script:Destination -ChildPath 'HardeningKitty.psd1'), "@{`n    ModuleVersion = '0.9.0'`n}`n")
        $script:FailCopyOn = 4
        $script:FailRestoreCopy = $true
        $caught = $null
        $warnings = $null

        try {
            Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false -WarningAction Stop -WarningVariable warnings
        } catch {
            $caught = $_
        }

        $caught | Should -Not -BeNullOrEmpty
        $caught.Exception.Message | Should -BeLike '*Could not install HardeningKitty 0.9.4*injected copy failure*'
        "$warnings" | Should -Match 'Could not restore the previous HardeningKitty destination'
        $remainingFolders = @(Get-ChildItem -LiteralPath $script:TempRoot -Directory)
        $remainingFolders.Count | Should -Be 1
        $preservedBackup = Join-Path -Path $remainingFolders[0].FullName -ChildPath 'previous'
        Test-Path -LiteralPath (Join-Path -Path $preservedBackup -ChildPath 'HardeningKitty.psd1') -PathType Leaf | Should -BeTrue
        "$warnings" | Should -Match ([regex]::Escape($preservedBackup))
    }

    It 'restricts the Windows staging folder ACL before writing any file' {
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
        $helper = @($ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Protect-HardeningKittyStagingFolder'
                }, $true))[0]
        $body = $helper.Body.Extent.Text

        $body | Should -Match 'OSVersion\.Platform\s*-ne\s*\[System\.PlatformID\]::Win32NT'
        $body | Should -Match 'SetAccessRuleProtection\(\$true, \$false\)'
        $body | Should -Match 'S-1-5-32-544'
        $body | Should -Match 'S-1-5-18'
        $body | Should -Match 'FileSystemAccessRule'
        $body | Should -Match 'GetAccessRules\(\$true, \$true, \[System\.Security\.Principal\.SecurityIdentifier\]\)'
        $body | Should -Not -Match '\$acl\.Access\b'
        $body | Should -Match '\[System\.IO\.FileSystemAclExtensions\]::GetAccessControl\(\$directoryInfo\)'
        $body | Should -Match '\[System\.IO\.FileSystemAclExtensions\]::SetAccessControl\(\$directoryInfo, \$acl\)'
        $body | Should -Not -Match '\$directoryInfo\.(Get|Set)AccessControl\('
        $body | Should -Match 'ThrowTerminatingError'
        $scriptText = Get-Content -LiteralPath $script:ScriptPath -Raw
        $scriptText | Should -Match 'Protect-HardeningKittyStagingFolder -Path \$tempFolder -ErrorAction Stop'
        Mock Protect-HardeningKittyStagingFolder { throw 'injected ACL failure' }

        { Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false } | Should -Throw '*injected ACL failure*'

        Test-Path -LiteralPath $script:Destination | Should -BeFalse
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
        Should -Invoke Copy-Item -Times 0 -Exactly
        Should -Invoke Expand-Archive -Times 0 -Exactly
    }

    It 'restricts a TestDrive staging folder ACL on Windows' -Skip:(-not $IsWindows) {
        $folder = Join-Path -Path $TestDrive -ChildPath ('acl-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $folder -ItemType Directory -Force
        $existingAcl = [System.IO.FileSystemAclExtensions]::GetAccessControl([System.IO.DirectoryInfo]::new($folder))
        $extraSid = [System.Security.Principal.SecurityIdentifier]::new('S-1-1-0')
        $extraRule = [System.Security.AccessControl.FileSystemAccessRule]::new($extraSid, [System.Security.AccessControl.FileSystemRights]::Read, [System.Security.AccessControl.InheritanceFlags]::None, [System.Security.AccessControl.PropagationFlags]::None, [System.Security.AccessControl.AccessControlType]::Allow)
        $existingAcl.AddAccessRule($extraRule)
        [System.IO.FileSystemAclExtensions]::SetAccessControl([System.IO.DirectoryInfo]::new($folder), $existingAcl)

        Protect-HardeningKittyStagingFolder -Path $folder

        $acl = [System.IO.FileSystemAclExtensions]::GetAccessControl([System.IO.DirectoryInfo]::new($folder))
        $acl.AreAccessRulesProtected | Should -BeTrue
        $rules = @($acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))
        $actualSids = @($rules | ForEach-Object { $_.IdentityReference.Value } | Sort-Object -Unique)
        $expectedSids = @(([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value), 'S-1-5-32-544', 'S-1-5-18') | Sort-Object -Unique
        $actualSids | Should -Be $expectedSids
        foreach ($rule in $rules) {
            $rule.AccessControlType | Should -Be ([System.Security.AccessControl.AccessControlType]::Allow)
            $rule.FileSystemRights | Should -Be ([System.Security.AccessControl.FileSystemRights]::FullControl)
            $rule.InheritanceFlags | Should -Be ([System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit)
            $rule.PropagationFlags | Should -Be ([System.Security.AccessControl.PropagationFlags]::None)
        }
    }

    It 'cleans the temporary folder when rollback fails for a newly created destination' {
        Mock Remove-Item {
            if ([string]$LiteralPath -eq $script:Destination) { throw 'injected rollback remove failure' }
            if ([System.IO.Directory]::Exists($LiteralPath)) { [System.IO.Directory]::Delete($LiteralPath, $true) }
            if ([System.IO.File]::Exists($LiteralPath)) { [System.IO.File]::Delete($LiteralPath) }
        }
        $script:FailCopyOn = 3
        $caught = $null
        $warnings = $null
        try {
            Install-HardeningKittyPrerequisite -Source $script:SourceArchive -Confirm:$false -WarningAction Stop -WarningVariable warnings
        } catch {
            $caught = $_
        }

        $caught | Should -Not -BeNullOrEmpty
        $caught.Exception.Message | Should -BeLike '*injected copy failure*'
        "$warnings" | Should -Match 'Could not remove the partially installed HardeningKitty destination'
        "$warnings" | Should -Not -Match 'preserved'
        @(Get-ChildItem -LiteralPath $script:TempRoot -Directory).Count | Should -Be 0
    }

    It 'serializes installs for the same destination with a named mutex' {
        $base = Join-Path -Path $TestDrive -ChildPath ('mutex-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $base -ItemType Directory -Force
        $destinationPath = [System.IO.Path]::Combine($base, 'ProgramFiles', 'WindowsPowerShell', 'Modules', 'HardeningKitty', '0.9.4')
        $sha256 = [System.Security.Cryptography.SHA256]::Create()
        try {
            $key = [System.BitConverter]::ToString($sha256.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($destinationPath.ToLowerInvariant()))).Replace('-', '').Substring(0, 16)
        } finally {
            $sha256.Dispose()
        }
        $scriptText = Get-Content -LiteralPath $script:ScriptPath -Raw
        $scriptText | Should -Match 'Global\\HardeningKittyPrerequisite-'
        $scriptText | Should -Not -Match 'Local\\HardeningKittyPrerequisite-'
        $mutexName = 'Global\HardeningKittyPrerequisite-' + $key
        $child = Join-Path -Path $base -ChildPath 'mutex-child.ps1'
        Set-Content -LiteralPath $child -Value @'
param($ScriptPath, $HelpersPath, $Base)
Set-StrictMode -Version 3.0
Import-Module -Name $HelpersPath -Force
. (Get-ScriptFunctionDefinition -Path $ScriptPath)
$env:ProgramFiles = Join-Path -Path $Base -ChildPath 'ProgramFiles'
$null = New-Item -Path $env:ProgramFiles -ItemType Directory -Force
$script:TempRoot = Join-Path -Path $Base -ChildPath 'temp-root'
$null = New-Item -Path $script:TempRoot -ItemType Directory -Force
$env:TMPDIR = $script:TempRoot
$env:TEMP = $script:TempRoot
$env:TMP = $script:TempRoot
$script:LogFolder = Join-Path -Path $Base -ChildPath 'logs'
$archivePath = Join-Path -Path $Base -ChildPath 'HardeningKitty-v.0.9.4.zip'
[System.IO.File]::WriteAllText($archivePath, 'zip fixture')
function Test-BaselineAuditWindowsHost { $true }
function Test-BaselineAuditElevated { $true }
function Resolve-SupportPath { $script:LogFolder }
function Get-FileHash {
    [System.IO.File]::WriteAllText((Join-Path -Path $Base -ChildPath 'ready.marker'), 'ready')
    [pscustomobject]@{ Hash = 'cb1b9e8ec531de2e22f5dc0d178059e4a4836b54935dcd856ef4414a7ffdc14d' }
}
function Protect-HardeningKittyStagingFolder {
    param($Path)
    [System.IO.File]::WriteAllText((Join-Path -Path $Base -ChildPath 'lock-acquired.marker'), 'locked')
}
function Expand-Archive {
    param($LiteralPath, $DestinationPath)
    $extractRoot = Join-Path -Path $DestinationPath -ChildPath 'HardeningKitty-v.0.9.4'
    $null = New-Item -Path (Join-Path -Path $extractRoot -ChildPath 'lists') -ItemType Directory -Force
    [System.IO.File]::WriteAllText((Join-Path -Path $extractRoot -ChildPath 'HardeningKitty.psd1'), "@{ ModuleVersion = '0.9.4' }`n")
    [System.IO.File]::WriteAllText((Join-Path -Path $extractRoot -ChildPath 'HardeningKitty.psm1'), "# fixture`n")
    [System.IO.File]::WriteAllText((Join-Path -Path $extractRoot -ChildPath 'lists/finding_list.csv'), "ID`n1`n")
}
try {
    Install-HardeningKittyPrerequisite -Source $archivePath -Confirm:$false
    'DONE'
} catch {
    "CAUGHT:$($_.Exception.Message)"
}
'@
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $helpersPath = Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.psm1'
        $mutex = $null
        $process = $null
        try {
            $mutex = [System.Threading.Mutex]::new($false, $mutexName)
            $null = $mutex.WaitOne([TimeSpan]::FromSeconds(10))
            $startInfo = [System.Diagnostics.ProcessStartInfo]::new($shell)
            foreach ($argument in @('-NoProfile', '-File', $child, '-ScriptPath', $script:ScriptPath, '-HelpersPath', $helpersPath, '-Base', $base)) {
                $startInfo.ArgumentList.Add($argument)
            }
            $startInfo.UseShellExecute = $false
            $startInfo.RedirectStandardOutput = $true
            $startInfo.RedirectStandardError = $true
            $process = [System.Diagnostics.Process]::Start($startInfo)

            $deadline = [datetime]::UtcNow.AddSeconds(15)
            while (-not (Test-Path -LiteralPath (Join-Path -Path $base -ChildPath 'ready.marker')) -and [datetime]::UtcNow -lt $deadline) {
                Start-Sleep -Milliseconds 50
            }
            Test-Path -LiteralPath (Join-Path -Path $base -ChildPath 'ready.marker') | Should -BeTrue
            Start-Sleep -Milliseconds 500
            $process.HasExited | Should -BeFalse
            Test-Path -LiteralPath (Join-Path -Path $base -ChildPath 'lock-acquired.marker') | Should -BeFalse
            Test-Path -LiteralPath $destinationPath | Should -BeFalse

            $mutex.ReleaseMutex()
            $mutex.Dispose()
            $mutex = $null
            $process.WaitForExit(30000) | Should -BeTrue
            $stdout = $process.StandardOutput.ReadToEnd()
            $null = $process.StandardError.ReadToEnd()

            $stdout | Should -Match 'DONE'
            Test-Path -LiteralPath (Join-Path -Path $base -ChildPath 'lock-acquired.marker') | Should -BeTrue
            Test-Path -LiteralPath (Join-Path -Path $destinationPath -ChildPath 'HardeningKitty.psd1') -PathType Leaf | Should -BeTrue
        } finally {
            if ($null -ne $mutex) {
                try {
                    $mutex.ReleaseMutex()
                } catch {
                    Write-Verbose "Mutex release failed during test cleanup: $($_.Exception.Message)"
                }
                $mutex.Dispose()
            }
            if ($null -ne $process) {
                if (-not $process.HasExited) { $process.Kill() }
                $process.Dispose()
            }
        }
    }
}

Describe 'HardeningKitty destination ACL snapshot' {
    It 'captures and restores destination folder, file and empty-subfolder ACLs on Windows' -Skip:(-not $IsWindows) {
        $root = Join-Path -Path $TestDrive -ChildPath ('acl-snapshot-' + [guid]::NewGuid().ToString('N'))
        $lists = Join-Path -Path $root -ChildPath 'lists'
        $empty = Join-Path -Path $root -ChildPath 'empty'
        $null = New-Item -Path $lists, $empty -ItemType Directory -Force
        $rootFile = Join-Path -Path $root -ChildPath 'module.psm1'
        $listFile = Join-Path -Path $lists -ChildPath 'finding_list.csv'
        [System.IO.File]::WriteAllText($rootFile, "# fixture`n")
        [System.IO.File]::WriteAllText($listFile, "ID`n1`n")
        $items = @(
            @{ Path = $root; IsDirectory = $true }
            @{ Path = $lists; IsDirectory = $true }
            @{ Path = $empty; IsDirectory = $true }
            @{ Path = $rootFile; IsDirectory = $false }
            @{ Path = $listFile; IsDirectory = $false }
        )
        function Get-TestAclState {
            param([string]$Path, [bool]$IsDirectory)
            $info = if ($IsDirectory) { [System.IO.DirectoryInfo]::new($Path) } else { [System.IO.FileInfo]::new($Path) }
            $acl = [System.IO.FileSystemAclExtensions]::GetAccessControl($info)
            $rules = @($acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) | ForEach-Object {
                    '{0}|{1}|{2}|{3}|{4}|{5}' -f $_.IdentityReference.Value, [int]$_.FileSystemRights, $_.AccessControlType, $_.InheritanceFlags, $_.PropagationFlags, $_.IsInherited
                } | Sort-Object)
            return [pscustomobject]@{ Protected = [bool]$acl.AreAccessRulesProtected; Rules = @($rules) }
        }
        $expected = @{}
        foreach ($item in $items) { $expected[$item.Path] = Get-TestAclState -Path $item.Path -IsDirectory $item.IsDirectory }

        $snapshot = @(Get-HardeningKittyAclSnapshot -Path $root)
        (@($snapshot | ForEach-Object { $_.RelativePath } | Sort-Object) -join '|') | Should -Be '|empty|lists|lists\finding_list.csv|module.psm1'

        $currentSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
        foreach ($item in @($items | Sort-Object -Property @{ Expression = { $_.Path.Length } } -Descending)) {
            if ($item.IsDirectory) {
                $info = [System.IO.DirectoryInfo]::new($item.Path)
                $acl = [System.Security.AccessControl.DirectorySecurity]::new()
                $inherit = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
            } else {
                $info = [System.IO.FileInfo]::new($item.Path)
                $acl = [System.Security.AccessControl.FileSecurity]::new()
                $inherit = [System.Security.AccessControl.InheritanceFlags]::None
            }
            $acl.SetAccessRuleProtection($true, $false)
            $acl.AddAccessRule([System.Security.AccessControl.FileSystemAccessRule]::new($currentSid, [System.Security.AccessControl.FileSystemRights]::FullControl, $inherit, [System.Security.AccessControl.PropagationFlags]::None, [System.Security.AccessControl.AccessControlType]::Allow))
            [System.IO.FileSystemAclExtensions]::SetAccessControl($info, $acl)
        }

        Set-HardeningKittyAclSnapshot -Path $root -Snapshot $snapshot -Confirm:$false -WhatIf:$false

        foreach ($item in $items) {
            $actual = Get-TestAclState -Path $item.Path -IsDirectory $item.IsDirectory
            $actual.Protected | Should -Be $expected[$item.Path].Protected
            ($actual.Rules -join ';') | Should -Be ($expected[$item.Path].Rules -join ';')
        }
        Test-Path -LiteralPath (Join-Path -Path $empty -ChildPath 'missing') | Should -BeFalse
    }
}

Describe 'Install-HardeningKittyPrerequisite confirmation' {
    It 'declares High impact and asks once by default' {
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
        $function = @($ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Install-HardeningKittyPrerequisite'
                }, $true))[0]

        $function.Body.ParamBlock.Attributes.Extent.Text | Should -Match "ConfirmImpact\s*=\s*'High'"
        $function.Body.Extent.Text | Should -Match '\$PSCmdlet\.ShouldProcess\('
    }

    It 'asks before installing and installs nothing when declined, then installs when accepted' {
        $child = Join-Path -Path $TestDrive -ChildPath 'install-confirm-child.ps1'
        Set-Content -LiteralPath $child -Value @'
param($ScriptPath, $HelpersPath, $Base, $Mode)
Set-StrictMode -Version 3.0
Import-Module -Name $HelpersPath -Force
. (Get-ScriptFunctionDefinition -Path $ScriptPath)
$env:ProgramFiles = Join-Path -Path $Base -ChildPath 'ProgramFiles'
$null = New-Item -Path $env:ProgramFiles -ItemType Directory -Force
$script:TempRoot = Join-Path -Path $Base -ChildPath 'temp-root'
$null = New-Item -Path $script:TempRoot -ItemType Directory -Force
$script:LogFolder = Join-Path -Path $Base -ChildPath 'logs'
$archivePath = Join-Path -Path $Base -ChildPath 'HardeningKitty-v.0.9.4.zip'
[System.IO.File]::WriteAllText($archivePath, 'zip fixture')
function Test-BaselineAuditWindowsHost { $true }
function Test-BaselineAuditElevated { $true }
function Resolve-SupportPath { $script:LogFolder }
function Get-FileHash { [pscustomobject]@{ Hash = 'cb1b9e8ec531de2e22f5dc0d178059e4a4836b54935dcd856ef4414a7ffdc14d' } }
function Expand-Archive {
    param($LiteralPath, $DestinationPath)
    $extractRoot = Join-Path -Path $DestinationPath -ChildPath 'HardeningKitty-v.0.9.4'
    $null = New-Item -Path (Join-Path -Path $extractRoot -ChildPath 'lists') -ItemType Directory -Force
    [System.IO.File]::WriteAllText((Join-Path -Path $extractRoot -ChildPath 'HardeningKitty.psd1'), "@{ ModuleVersion = '0.9.4' }`n")
    [System.IO.File]::WriteAllText((Join-Path -Path $extractRoot -ChildPath 'HardeningKitty.psm1'), "# fixture`n")
    [System.IO.File]::WriteAllText((Join-Path -Path $extractRoot -ChildPath 'lists/finding_list.csv'), "ID`n1`n")
}
function Import-PowerShellDataFile { param($LiteralPath) @{ ModuleVersion = '0.9.4' } }
function Copy-Item {
    param($LiteralPath, $Destination, [switch]$Recurse, [switch]$Force)
    [Console]::Out.WriteLine("COPY:$([System.IO.Path]::GetFileName($LiteralPath))")
    if ($LiteralPath -like '*HardeningKitty.psd1' -and $Destination -like '*.staging-*') {
        [System.IO.File]::WriteAllText($Destination, "@{ ModuleVersion = '0.9.4' }`n")
    }
}
try {
    Install-HardeningKittyPrerequisite -Source $archivePath
    'DONE'
} catch {
    "CAUGHT:$($_.Exception.Message)"
}
$unread = 0
while ($unread -lt 5 -and $Host.UI.ReadLine()) { $unread++ }
"UNREAD:$unread"
'@
        $ErrorActionPreference = 'Continue'
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $helpersPath = Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.psm1'
        $declinedBase = Join-Path -Path $TestDrive -ChildPath 'confirm-declined'
        $acceptedBase = Join-Path -Path $TestDrive -ChildPath 'confirm-accepted'
        $null = New-Item -Path $declinedBase, $acceptedBase -ItemType Directory -Force

        $declined = @('N' | & $shell -NoProfile -File $child -ScriptPath $script:ScriptPath -HelpersPath $helpersPath -Base $declinedBase -Mode 'Decline' 2>$null) -join "`n"
        $accepted = @('Y' | & $shell -NoProfile -File $child -ScriptPath $script:ScriptPath -HelpersPath $helpersPath -Base $acceptedBase -Mode 'Accept' 2>$null) -join "`n"

        $declined | Should -Match 'DONE'
        $declined | Should -Not -Match 'COPY:'
        Test-Path -LiteralPath ([System.IO.Path]::Combine($declinedBase, 'ProgramFiles', 'WindowsPowerShell', 'Modules', 'HardeningKitty', '0.9.4')) | Should -BeFalse
        @(Get-ChildItem -LiteralPath (Join-Path -Path $declinedBase -ChildPath 'temp-root') -Directory).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path -Path $declinedBase -ChildPath 'logs/Invoke-HardeningKittyAudit.log') | Should -BeFalse

        $accepted | Should -Match 'DONE'
        $accepted | Should -Match 'COPY:HardeningKitty\.psd1'
        $accepted | Should -Match 'COPY:HardeningKitty\.psm1'
        $accepted | Should -Match 'COPY:lists'
        @(Get-ChildItem -LiteralPath (Join-Path -Path $acceptedBase -ChildPath 'temp-root') -Directory).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path -Path $acceptedBase -ChildPath 'logs/Invoke-HardeningKittyAudit.log') -PathType Leaf | Should -BeTrue
    }

    It 'reports a failed confirmation prompt without installing in a non-interactive session' {
        $child = Join-Path -Path $TestDrive -ChildPath 'install-confirm-failure-child.ps1'
        Set-Content -LiteralPath $child -Value @'
param($ScriptPath, $HelpersPath, $Base)
Set-StrictMode -Version 3.0
Import-Module -Name $HelpersPath -Force
. (Get-ScriptFunctionDefinition -Path $ScriptPath)
$env:ProgramFiles = Join-Path -Path $Base -ChildPath 'ProgramFiles'
$null = New-Item -Path $env:ProgramFiles -ItemType Directory -Force
$tempRoot = Join-Path -Path $Base -ChildPath 'temp-root'
$null = New-Item -Path $tempRoot -ItemType Directory -Force
$archivePath = Join-Path -Path $Base -ChildPath 'HardeningKitty-v.0.9.4.zip'
[System.IO.File]::WriteAllText($archivePath, 'zip fixture')
function Test-BaselineAuditWindowsHost { $true }
function Test-BaselineAuditElevated { $true }
function Get-FileHash { [pscustomobject]@{ Hash = 'cb1b9e8ec531de2e22f5dc0d178059e4a4836b54935dcd856ef4414a7ffdc14d' } }
try {
    Install-HardeningKittyPrerequisite -Source $archivePath -Confirm
    'DONE'
} catch {
    "CAUGHT:$($_.Exception.Message)"
}
'@
        $base = Join-Path -Path $TestDrive -ChildPath 'confirm-prompt-failure'
        $null = New-Item -Path $base -ItemType Directory -Force
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $helpersPath = Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.psm1'

        $output = @(& $shell -NoProfile -NonInteractive -File $child -ScriptPath $script:ScriptPath -HelpersPath $helpersPath -Base $base 2>$null) -join "`n"

        $output | Should -Match 'CAUGHT:HardeningKitty was not installed because the confirmation prompt failed'
        $output | Should -Not -Match 'DONE'
        Test-Path -LiteralPath ([System.IO.Path]::Combine($base, 'ProgramFiles', 'WindowsPowerShell', 'Modules', 'HardeningKitty', '0.9.4')) | Should -BeFalse
        @(Get-ChildItem -LiteralPath (Join-Path -Path $base -ChildPath 'temp-root') -Directory).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path -Path $base -ChildPath 'logs') | Should -BeFalse
    }
}

Describe 'ConvertFrom-HardeningKittyReport' {
    It 'maps all four NotRead and Failed cases to the contract' {
        $listPath = Write-Fixture -Name 'mapping-list.csv' -Content $script:ListCsv
        $reportPath = Write-Fixture -Name 'mapping-report.csv' -Content $script:ReportCsv

        $rows = @(ConvertFrom-HardeningKittyReport -FindingListPath $listPath -Path $reportPath -Benchmark 'CIS Microsoft Windows 11 Enterprise' -BenchmarkVersion '4.0.0')

        $rows.Count | Should -Be 6
        @($rows | Where-Object { $_.Result -eq 'Passed' }).Count | Should -Be 1
        @($rows | Where-Object { $_.Result -eq 'Failed' }).Count | Should -Be 2
        @($rows | Where-Object { $_.Result -eq 'NotRead' }).Count | Should -Be 3
        @($rows | Where-Object { $_.Result -eq 'NotRead' -and $null -ne $_.CurrentValue }).Count | Should -Be 0

        $passed = $rows | Where-Object { $_.Id -eq '1.1.1' }
        $passed.Result | Should -Be 'Passed'
        $passed.CurrentValue | Should -Be '24'
        $passed.Severity | Should -Be 'Low'

        $failedRead = $rows | Where-Object { $_.Id -eq '1.2.1' }
        $failedRead.Result | Should -Be 'Failed'
        $failedRead.CurrentValue | Should -Be '30'
        $failedRead.Severity | Should -Be 'High'

        $failedDefault = $rows | Where-Object { $_.Id -eq '1.2.2' }
        $failedDefault.Result | Should -Be 'Failed'
        ($null -eq $failedDefault.CurrentValue) | Should -BeTrue -Because 'a missing setting is Failed with no current value, never the default'

        $passedDefault = $rows | Where-Object { $_.Id -eq '1.2.3' }
        $passedDefault.Result | Should -Be 'NotRead'
        ($null -eq $passedDefault.CurrentValue) | Should -BeTrue -Because 'a pass on a value that was not read is never Passed'

        $missing = $rows | Where-Object { $_.Id -eq '2.3.1' }
        $missing.Result | Should -Be 'NotRead'
        ($null -eq $missing.CurrentValue) | Should -BeTrue
        $missing.RecommendedValue | Should -Be '4'

        $secedit = $rows | Where-Object { $_.Id -eq '3.1.1' }
        $secedit.Result | Should -Be 'NotRead'
        ($null -eq $secedit.CurrentValue) | Should -BeTrue
    }

    It 'keeps two rows that share an ID but not a category and name' {
        $listPath = Write-Fixture -Name 'duplicate-list.csv' -Content @'
ID,Category,Name,Method,RecommendedValue,Severity
5.23.1,System Services,Server (LanmanServer),Registry,2,Medium
5.23.1,System Services,Server (LanmanServer) (Service Startup type),service,4,Medium
'@
        $reportPath = Write-Fixture -Name 'duplicate-report.csv' -Content @'
ID,Category,Name,Severity,Result,Recommended,TestResult,SeverityFinding,DefaultValue
5.23.1,System Services,Server (LanmanServer),Passed,2,2,Passed,Medium,False
5.23.1,System Services,Server (LanmanServer) (Service Startup type),Medium,4,4,Failed,Medium,False
'@

        $rows = @(ConvertFrom-HardeningKittyReport -FindingListPath $listPath -Path $reportPath -Benchmark 'CIS Microsoft Windows 11 Enterprise' -BenchmarkVersion '4.0.0')

        $rows.Count | Should -Be 2
        ($rows | Where-Object { $_.Name -eq 'Server (LanmanServer)' }).Result | Should -Be 'Passed'
        ($rows | Where-Object { $_.Name -eq 'Server (LanmanServer) (Service Startup type)' }).Result | Should -Be 'Failed'
    }

    It 'reports an unknown verdict as NotRead' {
        $listPath = Write-Fixture -Name 'unknown-list.csv' -Content @'
ID,Category,Name,Method,RecommendedValue,Severity
1.1.1,Account Policies,Length of password history maintained,accountpolicy,24,Low
'@
        $reportPath = Write-Fixture -Name 'unknown-report.csv' -Content @'
ID,Category,Name,Severity,Result,Recommended,TestResult,SeverityFinding,DefaultValue
1.1.1,Account Policies,Length of password history maintained,Low,24,24,Manual,Low,False
'@

        $rows = @(ConvertFrom-HardeningKittyReport -FindingListPath $listPath -Path $reportPath -Benchmark 'CIS Microsoft Windows 11 Enterprise' -BenchmarkVersion '4.0.0')

        $rows[0].Result | Should -Be 'NotRead'
    }

    It 'drops a report row that is not in the finding list with a warning' {
        $listPath = Write-Fixture -Name 'extra-list.csv' -Content @'
ID,Category,Name,Method,RecommendedValue,Severity
1.1.1,Account Policies,Length of password history maintained,accountpolicy,24,Low
'@
        $reportPath = Write-Fixture -Name 'extra-report.csv' -Content @'
ID,Category,Name,Severity,Result,Recommended,TestResult,SeverityFinding,DefaultValue
1.1.1,Account Policies,Length of password history maintained,Passed,24,24,Passed,Low,False
9.9.9,Other,Not in the finding list,Passed,1,1,Passed,Low,False
'@

        $warnings = @()
        $rows = @(ConvertFrom-HardeningKittyReport -FindingListPath $listPath -Path $reportPath -Benchmark 'CIS Microsoft Windows 11 Enterprise' -BenchmarkVersion '4.0.0' -WarningVariable warnings)

        $rows.Count | Should -Be 1
        $warnings.Count | Should -BeGreaterThan 0
    }
}

Describe 'ConvertFrom-HardeningKittyReport operator' {
    It 'carries the finding list operator on each row, after the recommended value' {
        $listPath = Write-Fixture -Name 'operator-list.csv' -Content $script:OperatorListCsv
        $reportPath = Write-Fixture -Name 'operator-report.csv' -Content $script:OperatorReportCsv

        $rows = @(ConvertFrom-HardeningKittyReport -FindingListPath $listPath -Path $reportPath -Benchmark 'CIS Microsoft Windows 11 Enterprise' -BenchmarkVersion '4.0.0')

        $rename = $rows | Where-Object { $_.Id -eq '2.3.1.3' }
        $rename.Operator | Should -BeExactly '!='
        $rename.RecommendedValue | Should -BeExactly 'Administrator'
        $rename.Result | Should -Be 'Failed'
        @($rename.PSObject.Properties.Name)[4] | Should -Be 'Operator'
        ($rows | Where-Object { $_.Id -eq '1.1.2' }).Operator | Should -BeExactly '<=!0'
        ($rows | Where-Object { $_.Id -eq '2.2.1' }).Operator | Should -BeExactly 'contains'
        ($rows | Where-Object { $_.Id -eq '2.3.1.5' }).Operator | Should -BeExactly '='
        $null -eq ($rows | Where-Object { $_.Id -eq '2.3.1.6' }).PSObject.Properties['Operator'] | Should -BeTrue -Because 'a blank operator is written as none, which means equality'
    }

    It 'writes no Operator for a list without an Operator column' {
        $listPath = Write-Fixture -Name 'no-operator-list.csv' -Content $script:ListCsv
        $reportPath = Write-Fixture -Name 'no-operator-report.csv' -Content $script:ReportCsv

        $rows = @(ConvertFrom-HardeningKittyReport -FindingListPath $listPath -Path $reportPath -Benchmark 'CIS' -BenchmarkVersion '4.0.0')

        @($rows | Where-Object { $null -ne $_.PSObject.Properties['Operator'] }).Count | Should -Be 0
    }

    It 'writes rows with every known operator that the reader accepts' {
        $listPath = Write-Fixture -Name 'roundtrip-list.csv' -Content $script:OperatorListCsv
        $reportPath = Write-Fixture -Name 'roundtrip-report.csv' -Content $script:OperatorReportCsv
        $rows = @(ConvertFrom-HardeningKittyReport -FindingListPath $listPath -Path $reportPath -Benchmark 'CIS' -BenchmarkVersion '4.0.0')
        $document = [pscustomobject][ordered]@{
            SchemaVersion = 1; Tool = 'HardeningKitty'; ToolVersion = '0.9.4'; Benchmark = 'CIS'; BenchmarkVersion = '4.0.0'
            ComputerName = 'HOST01'; OSCaption = 'Microsoft Windows 11 Enterprise'; OSVersion = '10.0.26100'; OSBuild = 26100
            StartedUtc = '2026-12-14T21:00:00Z'; FinishedUtc = '2026-12-14T21:03:10Z'; Results = $rows
        }
        $path = Join-Path -Path $TestDrive -ChildPath 'roundtrip.json'

        Write-BaselineAuditResultJson -Document $document -Path $path
        $read = Read-BaselineAuditResult -Path $path

        @($read.Results | ForEach-Object { if ($null -ne $_.PSObject.Properties['Operator']) { $_.Operator } } | Sort-Object -Unique -CaseSensitive) | Should -Be @('!=', '<=', '<=!0', '=', '=|0', '>=', 'contains', 'notcontains')
    }
}

Describe 'ConvertFrom-HardeningKittyReport -Path' {
    It 'names the report parameter Path and keeps ReportPath as an alias' {
        (Get-Command ConvertFrom-HardeningKittyReport).Parameters['Path'].Aliases | Should -Contain 'ReportPath'
        (Get-Command ConvertFrom-HardeningKittyReport).Parameters.ContainsKey('ReportPath') | Should -BeFalse
    }

    It 'reads the same report through the old -ReportPath name' {
        $listPath = Write-Fixture -Name 'alias-list.csv' -Content $script:ListCsv
        $reportPath = Write-Fixture -Name 'alias-report.csv' -Content $script:ReportCsv

        $viaPath = @(ConvertFrom-HardeningKittyReport -FindingListPath $listPath -Path $reportPath -Benchmark 'CIS' -BenchmarkVersion '4.0.0')
        $viaAlias = @(ConvertFrom-HardeningKittyReport -FindingListPath $listPath -ReportPath $reportPath -Benchmark 'CIS' -BenchmarkVersion '4.0.0')

        $viaAlias.Count | Should -BeGreaterThan 0
        ($viaAlias | ConvertTo-Json -Depth 5) | Should -Be ($viaPath | ConvertTo-Json -Depth 5)
    }
}

Describe 'Write-BaselineAuditResultJson' {
    It 'writes UTF-8 without a byte order mark and keeps a null current value' {
        $document = [pscustomobject][ordered]@{
            SchemaVersion    = 1
            Tool             = 'HardeningKitty'
            ToolVersion      = '0.9.4'
            Benchmark        = 'CIS Microsoft Windows 11 Enterprise'
            BenchmarkVersion = '4.0.0'
            ComputerName     = 'HOST01'
            OSCaption        = 'Microsoft Windows 11 Enterprise'
            OSVersion        = '10.0.26100'
            OSBuild          = 26100
            StartedUtc       = '2026-12-14T21:00:00Z'
            FinishedUtc      = '2026-12-14T21:03:10Z'
            Results          = @([pscustomobject][ordered]@{
                    Id               = '2.3.10.7'
                    Name             = 'Network access: Remotely accessible registry paths'
                    CurrentValue     = $null
                    RecommendedValue = ''
                    Result           = 'NotRead'
                    Severity         = 'Medium'
                    Tool             = 'HardeningKitty'
                    Benchmark        = 'CIS Microsoft Windows 11 Enterprise'
                    BenchmarkVersion = '4.0.0'
                })
        }
        $path = Join-Path -Path $TestDrive -ChildPath 'written.json'

        Write-BaselineAuditResultJson -Document $document -Path $path

        $bytes = [System.IO.File]::ReadAllBytes($path)
        $hasBom = $bytes.Count -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
        $hasBom | Should -BeFalse
        $read = Read-BaselineAuditResult -Path $path
        $read.Results.Count | Should -Be 1
        ($null -eq $read.Results[0].CurrentValue) | Should -BeTrue
    }

    It 'refuses a folder that does not exist' {
        $document = [pscustomobject]@{ Results = @() }
        $path = Join-Path -Path $TestDrive -ChildPath 'missing/result.json'

        { Write-BaselineAuditResultJson -Document $document -Path $path } | Should -Throw -ExpectedMessage '*does not exist*'
    }
}

Describe 'Invoke-HardeningKittyAuditRun' {
    BeforeAll {
        $script:ModuleBase = Join-Path -Path $TestDrive -ChildPath 'HardeningKitty'
        $script:ListsFolder = Join-Path -Path $script:ModuleBase -ChildPath 'lists'
        $null = New-Item -Path $script:ListsFolder -ItemType Directory -Force
        $null = New-Item -Path (Join-Path -Path $script:ListsFolder -ChildPath 'finding_list_cis_microsoft_windows_11_enterprise_24h2_machine.csv') -ItemType File -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $script:ListsFolder -ChildPath 'finding_list_cis_microsoft_windows_11_enterprise_24h2_machine.csv'), $script:ListCsv, [System.Text.UTF8Encoding]::new($false))
    }

    It 'runs only Audit mode and writes the JSON and HTML results' {
        Mock Invoke-HardeningKitty {
            $script:CapturedParameters = @{
                Mode                  = $Mode
                FileFindingList       = $FileFindingList
                Report                = $Report.IsPresent
                ReportFile            = $ReportFile
                SkipMachineInformation = $SkipMachineInformation.IsPresent
                SkipUserInformation   = $SkipUserInformation.IsPresent
            }
            Set-Content -LiteralPath $ReportFile -Value $script:ReportCsv -ErrorAction Stop
        }
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Get-BaselineAuditTarget { New-TestTarget }
        Mock Resolve-HardeningKittyModule { [pscustomobject]@{ ManifestPath = 'C:\fake\HardeningKitty.psd1'; Version = '0.9.4' } }
        Mock Import-HardeningKittyModule { [pscustomobject]@{ ModuleBase = $script:ModuleBase; Version = '0.9.4' } }

        $output = Join-Path -Path $TestDrive -ChildPath 'audit.json'
        $rows = @(Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath $output)

        $rows.Count | Should -Be 6
        $script:CapturedParameters.Mode | Should -Be 'Audit'
        $script:CapturedParameters.Report | Should -BeTrue
        $script:CapturedParameters.SkipMachineInformation | Should -BeTrue
        $script:CapturedParameters.SkipUserInformation | Should -BeTrue
        $script:CapturedParameters.FileFindingList | Should -Match '24h2_machine\.csv$'
        Should -Invoke Invoke-HardeningKitty -Times 1 -Exactly -ParameterFilter { $Mode -eq 'Audit' }

        $document = Read-BaselineAuditResult -Path $output
        $document.Tool | Should -Be 'HardeningKitty'
        $document.BenchmarkVersion | Should -Be '4.0.0'
        $document.Results.Count | Should -Be 6
        Test-Path -LiteralPath ([System.IO.Path]::ChangeExtension($output, '.html')) | Should -BeTrue
    }

    It 'writes a != rule so that the JSON and the HTML report read correctly' {
        $moduleBase = Join-Path -Path $TestDrive -ChildPath 'HardeningKittyOperators'
        $null = New-Item -Path (Join-Path -Path $moduleBase -ChildPath 'lists') -ItemType Directory -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $moduleBase -ChildPath 'lists/finding_list_cis_microsoft_windows_11_enterprise_24h2_machine.csv'), $script:OperatorListCsv, [System.Text.UTF8Encoding]::new($false))
        Mock Invoke-HardeningKitty { Set-Content -LiteralPath $ReportFile -Value $script:OperatorReportCsv -ErrorAction Stop }
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Get-BaselineAuditTarget { New-TestTarget }
        Mock Resolve-HardeningKittyModule { [pscustomobject]@{ ManifestPath = 'C:\fake\HardeningKitty.psd1'; Version = '0.9.4' } }
        Mock Import-HardeningKittyModule { [pscustomobject]@{ ModuleBase = $moduleBase; Version = '0.9.4' } }
        $output = Join-Path -Path $TestDrive -ChildPath 'operator-audit.json'

        $null = Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath $output

        $raw = Get-Content -LiteralPath $output -Raw
        $raw | Should -Match '"RecommendedValue": "Administrator",\s*"Operator": "!="'
        $html = Get-Content -LiteralPath ([System.IO.Path]::ChangeExtension($output, '.html')) -Raw
        $html | Should -Match '<td>Accounts: Rename administrator account</td><td>Administrator</td><td>anything except Administrator</td>'
    }

    It 'stops before HardeningKitty runs when the list has an unknown operator' {
        $moduleBase = Join-Path -Path $TestDrive -ChildPath 'HardeningKittyBadOperator'
        $null = New-Item -Path (Join-Path -Path $moduleBase -ChildPath 'lists') -ItemType Directory -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $moduleBase -ChildPath 'lists/finding_list_cis_microsoft_windows_11_enterprise_24h2_machine.csv'), ($script:OperatorListCsv -replace ',<=,', ',=<,'), [System.Text.UTF8Encoding]::new($false))
        Mock Invoke-HardeningKitty { }
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Get-BaselineAuditTarget { New-TestTarget }
        Mock Resolve-HardeningKittyModule { [pscustomobject]@{ ManifestPath = 'C:\fake\HardeningKitty.psd1'; Version = '0.9.4' } }
        Mock Import-HardeningKittyModule { [pscustomobject]@{ ModuleBase = $moduleBase; Version = '0.9.4' } }

        { Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath (Join-Path -Path $TestDrive -ChildPath 'bad-operator.json') } | Should -Throw -ExpectedMessage "*operator '=<'*"
        Should -Invoke Invoke-HardeningKitty -Times 0 -Exactly
    }

    It 'refuses the Machine scope without an elevated session' {
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $false }

        { Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath (Join-Path -Path $TestDrive -ChildPath 'x.json') } | Should -Throw -ExpectedMessage '*Start PowerShell 7 as administrator*'
    }

    It 'asks for an administrator account on the target when a remote session is not elevated under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $false }
        $PSSenderInfo = 'a remote session'
        $ErrorActionPreference = $Preference

        { Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath (Join-Path -Path $TestDrive -ChildPath 'x.json') } | Should -Throw -ExpectedMessage "*elevated session on $([Environment]::MachineName)*administrator on the target*UAC remote restrictions*"
    }

    It 'refuses the User scope in an elevated session' {
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }

        { Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'User' -OutputPath (Join-Path -Path $TestDrive -ChildPath 'x.json') } | Should -Throw -ExpectedMessage '*normal PowerShell session*'
    }

    It 'refuses a non-Windows host' {
        Mock Test-BaselineAuditWindowsHost { $false }

        { Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath (Join-Path -Path $TestDrive -ChildPath 'x.json') } | Should -Throw -ExpectedMessage '*Windows only*'
    }

    It 'refuses an -OutputPath that does not end in .json under -WhatIf before any run' {
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Invoke-HardeningKitty { }

        { Invoke-BaselineAuditCommand -Benchmark 'CIS' -Scope 'Machine' -OutputPath (Join-Path -Path $TestDrive -ChildPath 'result.html') -WhatIf } | Should -Throw -ExpectedMessage '*json*'
        Should -Invoke Test-BaselineAuditWindowsHost -Times 0 -Exactly
        Should -Invoke Invoke-HardeningKitty -Times 0 -Exactly
    }

    It 'refuses an -OutputPath in a missing folder before the audit runs' {
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Get-BaselineAuditTarget { New-TestTarget }
        Mock Invoke-HardeningKitty { }

        $output = Join-Path -Path $TestDrive -ChildPath 'missing-folder/audit.json'

        { Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath $output } | Should -Throw -ExpectedMessage '*does not exist*'
        Should -Invoke Get-BaselineAuditTarget -Times 0 -Exactly
        Should -Invoke Invoke-HardeningKitty -Times 0 -Exactly
    }

    It 'refuses an -OutputPath in a missing folder under -WhatIf' {
        Mock Test-BaselineAuditWindowsHost { $true }

        $output = Join-Path -Path $TestDrive -ChildPath 'missing-folder/audit.json'

        { Invoke-BaselineAuditCommand -Benchmark 'CIS' -Scope 'Machine' -OutputPath $output -WhatIf } | Should -Throw -ExpectedMessage '*does not exist*'
        Should -Invoke Test-BaselineAuditWindowsHost -Times 0 -Exactly
    }

    It 'does not run the audit under -WhatIf for a valid path' {
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Invoke-HardeningKitty { }

        $output = Join-Path -Path $TestDrive -ChildPath 'whatif.json'
        $null = Invoke-BaselineAuditCommand -Benchmark 'CIS' -Scope 'Machine' -OutputPath $output -WhatIf

        Should -Invoke Test-BaselineAuditWindowsHost -Times 0 -Exactly
        Should -Invoke Invoke-HardeningKitty -Times 0 -Exactly
        Test-Path -LiteralPath $output | Should -BeFalse
    }

    It 'writes invariant timestamps that the reader accepts under fi-FI' {
        if (-not (Test-CultureData -Name 'fi-FI')) {
            Set-ItResult -Skipped -Because 'this host has no fi-FI culture data (globalization-invariant mode)'
            return
        }
        Mock Invoke-HardeningKitty {
            Set-Content -LiteralPath $ReportFile -Value $script:ReportCsv -ErrorAction Stop
        }
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Get-BaselineAuditTarget { New-TestTarget }
        Mock Resolve-HardeningKittyModule { [pscustomobject]@{ ManifestPath = 'C:\fake\HardeningKitty.psd1'; Version = '0.9.4' } }
        Mock Import-HardeningKittyModule { [pscustomobject]@{ ModuleBase = $script:ModuleBase; Version = '0.9.4' } }

        $output = Join-Path -Path $TestDrive -ChildPath 'fi-fi.json'
        $previousCulture = [System.Globalization.CultureInfo]::CurrentCulture
        try {
            [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('fi-FI')
            $null = Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath $output
        } finally {
            [System.Globalization.CultureInfo]::CurrentCulture = $previousCulture
        }

        $raw = Get-Content -LiteralPath $output -Raw
        $raw | Should -Match '"StartedUtc": "\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z"'
        { Read-BaselineAuditResult -Path $output } | Should -Not -Throw
    }

    It 'stops with the install steps when HardeningKitty is missing without -InstallPrerequisites' {
        Mock Invoke-HardeningKitty { }
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Get-BaselineAuditTarget { New-TestTarget }
        Mock Resolve-HardeningKittyModule { throw 'HardeningKitty 0.9.4 is not installed in a PSModulePath folder. Download https://github.com/scipag/HardeningKitty/archive/refs/tags/v.0.9.4.zip and copy the files.' }
        Mock Install-HardeningKittyPrerequisite { throw 'must not install without the switch' }

        { Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath (Join-Path -Path $TestDrive -ChildPath 'missing.json') } | Should -Throw '*not installed*Download*'
        Should -Invoke Install-HardeningKittyPrerequisite -Times 0 -Exactly
        Should -Invoke Invoke-HardeningKitty -Times 0 -Exactly
    }

    It 'rethrows an invalid explicit -HardeningKittyModulePath without installing or downloading' {
        Mock Invoke-HardeningKitty { }
        Mock Invoke-WebRequest { throw 'must not download' }
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Get-BaselineAuditTarget { New-TestTarget }
        Mock Resolve-HardeningKittyModule { throw "HardeningKitty 0.9.4 was not found at 'C:\Bad\Path'. Download the release." }
        Mock Install-HardeningKittyPrerequisite { throw 'must not install for an explicit path' }

        { Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath (Join-Path -Path $TestDrive -ChildPath 'bad-explicit.json') -HardeningKittyModulePath 'C:\Bad\Path' -InstallPrerequisites -Confirm:$false } | Should -Throw "*was not found at 'C:\Bad\Path'*"

        Should -Invoke Install-HardeningKittyPrerequisite -Times 0 -Exactly
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
        Should -Invoke Invoke-HardeningKitty -Times 0 -Exactly
    }

    It 'installs missing prerequisites with -InstallPrerequisites and then runs the audit' {
        $script:ResolveCalls = 0
        Mock Invoke-HardeningKitty {
            Set-Content -LiteralPath $ReportFile -Value $script:ReportCsv -ErrorAction Stop
        }
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Get-BaselineAuditTarget { New-TestTarget }
        Mock Resolve-HardeningKittyModule {
            $script:ResolveCalls++
            if ($script:ResolveCalls -eq 1) { throw 'HardeningKitty 0.9.4 is not installed in a PSModulePath folder.' }
            [pscustomobject]@{ ManifestPath = 'C:\fake\HardeningKitty.psd1'; Version = '0.9.4' }
        }
        Mock Install-HardeningKittyPrerequisite {
            $script:InstallSource = $Source
            $script:InstallConfirm = if ($PesterBoundParameters.ContainsKey('Confirm')) { [bool]$PesterBoundParameters['Confirm'] } else { 'absent' }
        }
        Mock Import-HardeningKittyModule { [pscustomobject]@{ ModuleBase = $script:ModuleBase; Version = '0.9.4' } }
        $output = Join-Path -Path $TestDrive -ChildPath 'installed-audit.json'

        $rows = @(Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath $output -InstallPrerequisites -PrerequisiteSource 'C:\Packages\HardeningKitty-v.0.9.4.zip' -Confirm:$false)

        $rows.Count | Should -Be 6
        $script:ResolveCalls | Should -Be 2
        $script:InstallSource | Should -Be 'C:\Packages\HardeningKitty-v.0.9.4.zip'
        $script:InstallConfirm | Should -BeFalse
        Should -Invoke Install-HardeningKittyPrerequisite -Times 1 -Exactly
        Should -Invoke Invoke-HardeningKitty -Times 1 -Exactly
    }

    It 'stops when HardeningKitty is still not valid after -InstallPrerequisites' {
        Mock Invoke-HardeningKitty { }
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Get-BaselineAuditTarget { New-TestTarget }
        Mock Resolve-HardeningKittyModule { throw 'HardeningKitty 0.9.4 is not installed in a PSModulePath folder.' }
        Mock Install-HardeningKittyPrerequisite { }

        { Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath (Join-Path -Path $TestDrive -ChildPath 'still-missing.json') -InstallPrerequisites -Confirm:$false } | Should -Throw '*still missing or not valid*not installed*'

        Should -Invoke Install-HardeningKittyPrerequisite -Times 1 -Exactly
        Should -Invoke Invoke-HardeningKitty -Times 0 -Exactly
    }

    It 'does not install when HardeningKitty 0.9.4 is already valid' {
        Mock Invoke-HardeningKitty {
            Set-Content -LiteralPath $ReportFile -Value $script:ReportCsv -ErrorAction Stop
        }
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Get-BaselineAuditTarget { New-TestTarget }
        Mock Resolve-HardeningKittyModule { [pscustomobject]@{ ManifestPath = 'C:\fake\HardeningKitty.psd1'; Version = '0.9.4' } }
        Mock Install-HardeningKittyPrerequisite { throw 'must not install a valid module' }
        Mock Import-HardeningKittyModule { [pscustomobject]@{ ModuleBase = $script:ModuleBase; Version = '0.9.4' } }

        $null = Invoke-HardeningKittyAuditRun -Benchmark 'CIS' -Scope 'Machine' -OutputPath (Join-Path -Path $TestDrive -ChildPath 'already-valid.json') -InstallPrerequisites -Confirm:$false

        Should -Invoke Install-HardeningKittyPrerequisite -Times 0 -Exactly
        Should -Invoke Invoke-HardeningKitty -Times 1 -Exactly
    }
}

Describe 'Invoke-BaselineAuditCommand output folder' {
    BeforeEach {
        $script:Temp = Join-Path -Path $TestDrive -ChildPath 'user-temp'
        $null = New-Item -Path $script:Temp -ItemType Directory -Force
        Mock Invoke-HardeningKittyAuditRun { }
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp)
        Mock Test-SystemIdentity -ModuleName SupportPath { $false }
    }

    It 'writes a generated file name to the machine SUPPORT_PATH when -OutputPath is omitted' {
        $machine = Join-Path -Path $TestDrive -ChildPath 'machine-support'
        $null = New-Item -Path $machine -ItemType Directory -Force
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp -SupportPath $machine)

        Invoke-BaselineAuditCommand -Benchmark 'CIS' -Scope 'Machine'

        Should -Invoke Invoke-HardeningKittyAuditRun -Times 1 -Exactly -ParameterFilter {
            [System.IO.Path]::GetDirectoryName($OutputPath) -eq $machine -and [System.IO.Path]::GetFileName($OutputPath) -like 'baseline-audit-*-CIS-*.json'
        }
    }

    It 'falls back to the user TEMP, not the current folder, when no variable is set' {
        $current = Join-Path -Path $TestDrive -ChildPath 'current'
        $null = New-Item -Path $current -ItemType Directory -Force
        Push-Location -LiteralPath $current
        try {
            Invoke-BaselineAuditCommand -Benchmark 'Microsoft' -Scope 'User'
        } finally {
            Pop-Location
        }

        Should -Invoke Invoke-HardeningKittyAuditRun -Times 1 -Exactly -ParameterFilter {
            [System.IO.Path]::GetDirectoryName($OutputPath) -eq $script:Temp -and [System.IO.Path]::GetFileName($OutputPath) -like 'baseline-audit-*-Microsoft-*.json'
        }
    }

    It 'falls back to the machine TEMP under SYSTEM' {
        $machineTemp = Join-Path -Path $TestDrive -ChildPath 'machine-temp'
        $null = New-Item -Path $machineTemp -ItemType Directory -Force
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp -MachineTemp $machineTemp)
        Mock Test-SystemIdentity -ModuleName SupportPath { $true }

        Invoke-BaselineAuditCommand -Benchmark 'CIS' -Scope 'Machine'

        Should -Invoke Invoke-HardeningKittyAuditRun -Times 1 -Exactly -ParameterFilter {
            [System.IO.Path]::GetDirectoryName($OutputPath) -eq $machineTemp
        }
    }

    It 'uses -OutputPath as given, ahead of the machine variable' {
        $machine = Join-Path -Path $TestDrive -ChildPath 'machine-support'
        $null = New-Item -Path $machine -ItemType Directory -Force
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp -SupportPath $machine)
        $given = Join-Path -Path $TestDrive -ChildPath 'given.json'

        Invoke-BaselineAuditCommand -Benchmark 'CIS' -Scope 'Machine' -OutputPath $given

        Should -Invoke Invoke-HardeningKittyAuditRun -Times 1 -Exactly -ParameterFilter { $OutputPath -eq $given }
    }
}

Describe 'Invoke-HardeningKittyAudit.ps1 -Confirm forwarding' {
    BeforeAll {
        # Run the local branch's statements after its module import inside a function that has
        # the script's parameters, so $PSBoundParameters behaves as it does for the script.
        $scriptAst = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $branch = @($scriptAst.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.IfStatementAst] })[-1]
        $topLevel = @($branch.Clauses[0].Item2.Statements)
        $importIndex = [array]::FindLastIndex($topLevel, [Predicate[object]] { param($Statement) $Statement.Extent.Text -like 'Import-Module*' })
        $body = ($topLevel[($importIndex + 1)..($topLevel.Count - 1)] | ForEach-Object { $_.Extent.Text }) -join [Environment]::NewLine
        $script:ForwardingBlock = [scriptblock]::Create("[CmdletBinding(SupportsShouldProcess)] param([string]`$Benchmark, [string]`$Scope, [string]`$OutputPath, [string]`$HardeningKittyModulePath, [switch]`$InstallPrerequisites, [string]`$PrerequisiteSource)`n$body")
    }

    It 'forwards -Confirm:<Given> as <Expected>' -TestCases @(
        @{ Given = '$false'; Value = $false; Expected = 'False' }
        @{ Given = '$true'; Value = $true; Expected = 'True' }
    ) {
        param($Given, $Value, $Expected)
        # A Pester mock does not see common parameters in $PSBoundParameters, so a local function
        # in the test scope stands in for the real command.
        function Invoke-BaselineAuditCommand {
            [CmdletBinding(SupportsShouldProcess)]
            param($Benchmark, $Scope, $OutputPath, $HardeningKittyModulePath, [switch]$InstallPrerequisites, [string]$PrerequisiteSource)
            $script:ForwardedConfirm = if ($PSBoundParameters.ContainsKey('Confirm')) { [string][bool]$PSBoundParameters['Confirm'] } else { 'absent' }
        }

        & $script:ForwardingBlock -Benchmark 'CIS' -Scope 'Machine' -Confirm:$Value

        $script:ForwardedConfirm | Should -Be $Expected
    }

    It 'does not forward -Confirm when the caller did not give it' {
        # A Pester mock does not see common parameters in $PSBoundParameters, so a local function
        # in the test scope stands in for the real command.
        function Invoke-BaselineAuditCommand {
            [CmdletBinding(SupportsShouldProcess)]
            param($Benchmark, $Scope, $OutputPath, $HardeningKittyModulePath, [switch]$InstallPrerequisites, [string]$PrerequisiteSource)
            $script:ForwardedConfirm = if ($PSBoundParameters.ContainsKey('Confirm')) { [string][bool]$PSBoundParameters['Confirm'] } else { 'absent' }
        }

        & $script:ForwardingBlock -Benchmark 'CIS' -Scope 'Machine'

        $script:ForwardedConfirm | Should -Be 'absent'
    }

    It 'forwards -InstallPrerequisites and -PrerequisiteSource to the audit command' {
        function Invoke-BaselineAuditCommand {
            [CmdletBinding(SupportsShouldProcess)]
            param($Benchmark, $Scope, $OutputPath, $HardeningKittyModulePath, [switch]$InstallPrerequisites, [string]$PrerequisiteSource)
            $script:ForwardedInstall = [bool]$InstallPrerequisites
            $script:ForwardedSource = $PrerequisiteSource
        }

        & $script:ForwardingBlock -Benchmark 'CIS' -Scope 'Machine' -InstallPrerequisites -PrerequisiteSource 'C:\Packages\HardeningKitty-v.0.9.4.zip'

        $script:ForwardedInstall | Should -BeTrue
        $script:ForwardedSource | Should -Be 'C:\Packages\HardeningKitty-v.0.9.4.zip'
    }
}

Describe 'Invoke-HardeningKittyAudit.ps1 on remote targets' {
    BeforeAll {
        Import-Module -Name (Join-Path -Path $script:RepoRoot -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
        $script:RemoteModuleBase = Join-Path -Path $TestDrive -ChildPath 'remote/HardeningKitty'
        $null = New-Item -Path (Join-Path -Path $script:RemoteModuleBase -ChildPath 'lists') -ItemType Directory -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $script:RemoteModuleBase -ChildPath 'lists/finding_list_cis_microsoft_windows_11_enterprise_24h2_machine.csv'), $script:ListCsv, [System.Text.UTF8Encoding]::new($false))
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
        $targetFolder = Join-Path -Path $TestDrive -ChildPath "target-$([guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $targetFolder -ItemType Directory -Force
        $moduleBase = $script:RemoteModuleBase
        $reportCsv = $script:ReportCsv
        Mock New-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Get-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Remove-PSSession -ModuleName RemoteTarget {}
        Mock Test-SshRemotingSupport -ModuleName RemoteTarget { $true }
        # Runs the sent text here, as the target would, and adds PSComputerName as Invoke-Command
        # does. The modules are already imported in this session, so only their names are kept.
        Mock Invoke-Command -ModuleName RemoteTarget {
            foreach ($entry in $ArgumentList[0]) { $sentModules.Add($entry.Name) }
            $sentArguments.Add($ArgumentList[2][0])
            try {
                & ([scriptblock]::Create($ArgumentList[1])) -Arguments $ArgumentList[2][0] | Add-Member -NotePropertyName PSComputerName -NotePropertyValue 'PC01' -PassThru
            } catch {
                # Invoke-Command reports a throw on the target as a RemoteException.
                throw [System.Management.Automation.RemoteException]::new($_.Exception.Message)
            }
        }
        # Stand-ins for the target. Mocks are aliases, which win over the functions the sent text defines.
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Get-BaselineAuditTarget { New-TestTarget }
        Mock Resolve-SupportPath { $targetFolder }
        Mock Import-HardeningKittyModule { [pscustomobject]@{ ModuleBase = $moduleBase; Version = '0.9.4' } }
        Mock Invoke-HardeningKitty { Set-Content -LiteralPath $ReportFile -Value $reportCsv -ErrorAction Stop }
    }

    It 'audits the target with the modules it sends and returns its rows under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Resolve-HardeningKittyModule { [pscustomobject]@{ ManifestPath = 'C:\fake\HardeningKitty.psd1'; Version = '0.9.4' } }
        $ErrorActionPreference = $Preference

        $rows = @(& $script:ScriptPath -Benchmark CIS -ComputerName 'PC01')

        $sentModules | Should -BeExactly @('BaselineAudit', 'SupportPath')
        $rows.Count | Should -Be 6
        $rows[1].Id | Should -Be '1.2.1'
        $rows[1].Result | Should -Be 'Failed'
        $json = @(Get-ChildItem -LiteralPath $targetFolder -Filter 'baseline-audit-*-CIS-*.json')
        $json.Count | Should -Be 1
        (Read-BaselineAuditResult -Path $json[0].FullName).Results.Count | Should -Be 6
        Test-Path -LiteralPath ([System.IO.Path]::ChangeExtension($json[0].FullName, '.html')) | Should -BeTrue
    }

    It 'keeps -Benchmark, -Scope, -OutputPath and -HardeningKittyModulePath at positions 0 to 3 in every parameter set' {
        $command = Get-Command -Name $script:ScriptPath
        $expected = [ordered]@{ Benchmark = 0; Scope = 1; OutputPath = 2; HardeningKittyModulePath = 3 }
        foreach ($set in $command.ParameterSets) {
            foreach ($name in $expected.Keys) {
                ($set.Parameters | Where-Object { $_.Name -eq $name }).Position | Should -Be $expected[$name] -Because "$name in the $($set.Name) set"
            }
        }
    }

    It 'binds the four audit parameters by position in a local run' {
        Mock Resolve-HardeningKittyModule { [pscustomobject]@{ ManifestPath = 'C:\fake\HardeningKitty.psd1'; Version = '0.9.4' } }
        $output = Join-Path -Path $targetFolder -ChildPath 'positional.json'

        $rows = @(& $script:ScriptPath CIS Machine $output 'C:\fake\HardeningKitty.psd1')

        $rows.Count | Should -Be 6
        Test-Path -LiteralPath $output | Should -BeTrue
        Should -Invoke Resolve-HardeningKittyModule -Times 1 -Exactly -ParameterFilter { $ModulePath -eq 'C:\fake\HardeningKitty.psd1' }
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'still audits this computer in this process with no target parameter' {
        Mock Resolve-HardeningKittyModule { [pscustomobject]@{ ManifestPath = 'C:\fake\HardeningKitty.psd1'; Version = '0.9.4' } }
        $output = Join-Path -Path $targetFolder -ChildPath 'local.json'
        # The script imports both modules itself on the local path; this file's imports must not hide that.
        Remove-Module -Name BaselineAudit, SupportPath -Force

        $rows = @(& $script:ScriptPath -Benchmark CIS -OutputPath $output)

        @(Get-Module -Name BaselineAudit, SupportPath).Count | Should -Be 2

        $rows.Count | Should -Be 6
        $rows[0].PSObject.Properties.Name | Should -Not -Contain 'PSComputerName'
        Test-Path -LiteralPath $output | Should -BeTrue
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'reports a target without HardeningKitty with the install steps under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Get-Module -ParameterFilter { $Name -eq 'HardeningKitty' } { }
        $ErrorActionPreference = $Preference

        if ($Preference -eq 'Stop') {
            { & $script:ScriptPath -Benchmark CIS -ComputerName 'PC01' } | Should -Throw '*HardeningKitty 0.9.4 is not installed*Download*'
        } else {
            $failures = $null
            $rows = @(& $script:ScriptPath -Benchmark CIS -ComputerName 'PC01' -ErrorVariable failures 2>$null)
            $rows.Count | Should -Be 0
            "$failures" | Should -BeLike '*HardeningKitty 0.9.4 is not installed*Download*'
        }
        Should -Invoke Invoke-HardeningKitty -Times 0 -Exactly
    }

    It 'installs on the target when HardeningKitty is missing with -InstallPrerequisites -Confirm:$false' {
        $resolveAttempts = [System.Collections.Generic.List[string]]::new()
        $installCalls = [System.Collections.Generic.List[object]]::new()
        Mock Resolve-HardeningKittyModule {
            $resolveAttempts.Add('call')
            if ($resolveAttempts.Count -eq 1) { throw 'HardeningKitty 0.9.4 is not installed in a PSModulePath folder.' }
            [pscustomobject]@{ ManifestPath = 'C:\fake\HardeningKitty.psd1'; Version = '0.9.4' }
        }
        Mock Install-HardeningKittyPrerequisite {
            $installCalls.Add([pscustomobject]@{
                    Source       = $Source
                    ConfirmBound = $PesterBoundParameters.ContainsKey('Confirm')
                    Confirm      = if ($PesterBoundParameters.ContainsKey('Confirm')) { [bool]$PesterBoundParameters['Confirm'] } else { $null }
                })
        }

        $rows = @(& $script:ScriptPath -Benchmark CIS -ComputerName 'PC01' -InstallPrerequisites -PrerequisiteSource 'D:\Packages\HardeningKitty-v.0.9.4.zip' -Confirm:$false)

        $rows.Count | Should -Be 6
        $resolveAttempts.Count | Should -Be 2
        $installCalls.Count | Should -Be 1
        $installCalls[0].Source | Should -Be 'D:\Packages\HardeningKitty-v.0.9.4.zip'
        $installCalls[0].ConfirmBound | Should -BeTrue
        $installCalls[0].Confirm | Should -BeFalse
    }

    It 'forwards -InstallPrerequisites and -PrerequisiteSource to the target with -Confirm:$false' {
        Mock Resolve-HardeningKittyModule { [pscustomobject]@{ ManifestPath = 'C:\fake\HardeningKitty.psd1'; Version = '0.9.4' } }

        $null = & $script:ScriptPath -Benchmark CIS -ComputerName 'PC01' -InstallPrerequisites -PrerequisiteSource 'D:\Packages\HardeningKitty-v.0.9.4.zip' -Confirm:$false

        $sentArguments[0]['InstallPrerequisites'] | Should -BeTrue
        $sentArguments[0]['PrerequisiteSource'] | Should -Be 'D:\Packages\HardeningKitty-v.0.9.4.zip'
        $sentArguments[0]['Confirm'] | Should -BeFalse
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'refuses remote -InstallPrerequisites without -Confirm:$false before any session opens under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference

        { & $script:ScriptPath -Benchmark CIS -ComputerName 'PC01' -InstallPrerequisites } | Should -Throw '*High-impact confirmation*Confirm:$false*'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'allows remote -InstallPrerequisites with -WhatIf without -Confirm:$false' {
        $null = & $script:ScriptPath -Benchmark CIS -ComputerName 'PC01' -InstallPrerequisites -WhatIf

        $sentArguments[0]['WhatIf'] | Should -BeTrue
        $sentArguments[0]['Confirm'] | Should -BeFalse
        Should -Invoke Invoke-HardeningKitty -Times 0 -Exactly
    }

    It 'refuses a remote -PrerequisiteSource that is not a local full path on the target under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference

        { & $script:ScriptPath -Benchmark CIS -ComputerName 'PC01' -InstallPrerequisites -Confirm:$false -PrerequisiteSource '.\HardeningKitty-v.0.9.4.zip' } | Should -Throw '*-PrerequisiteSource must be a local full path on the target*'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'refuses -PrerequisiteSource without -InstallPrerequisites before any session opens under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference

        { & $script:ScriptPath -Benchmark CIS -ComputerName 'PC01' -PrerequisiteSource 'D:\Packages\HardeningKitty-v.0.9.4.zip' } | Should -Throw '*-PrerequisiteSource requires -InstallPrerequisites*'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'refuses -Scope User with <Case> before any session opens under <Preference>' -ForEach @(
        @{ Case = '-ComputerName'; Target = @{ ComputerName = 'PC01' }; Preference = 'Stop' }
        @{ Case = '-ComputerName'; Target = @{ ComputerName = 'PC01' }; Preference = 'Continue' }
        @{ Case = '-HostName'; Target = @{ HostName = 'admin@srv01' }; Preference = 'Continue' }
        @{ Case = '-Session'; Target = @{ Session = 'caller session' }; Preference = 'Continue' }
    ) {
        if ($Target.ContainsKey('Session')) { $Target.Session = New-MockObject -Type System.Management.Automation.Runspaces.PSSession }
        $ErrorActionPreference = $Preference

        { & $script:ScriptPath -Benchmark CIS -Scope User @Target } | Should -Throw '*-Scope User is refused*connecting account*'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'refuses -<Name> <Value> that is not a local full path on the target under <Preference>' -ForEach @(
        @{ Name = 'OutputPath'; Value = 'cis.json'; Preference = 'Stop' }
        @{ Name = 'OutputPath'; Value = '.\Audit\cis.json'; Preference = 'Continue' }
        @{ Name = 'OutputPath'; Value = '\\server\share\cis.json'; Preference = 'Continue' }
        @{ Name = 'HardeningKittyModulePath'; Value = 'Modules\HardeningKitty'; Preference = 'Stop' }
        @{ Name = 'HardeningKittyModulePath'; Value = '\\server\share\HardeningKitty'; Preference = 'Continue' }
    ) {
        $given = @{ $Name = $Value }
        $ErrorActionPreference = $Preference

        { & $script:ScriptPath -Benchmark CIS -ComputerName 'PC01' @given } | Should -Throw "*-$Name must be a local full path on the target*'$Value'*"
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'refuses an -OutputPath that does not end in .json before any session opens under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference

        { & $script:ScriptPath -Benchmark CIS -ComputerName 'PC01', 'PC02' -OutputPath 'D:\Audit\cis.txt' } | Should -Throw '*-OutputPath must name a .json file*'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'sends -Verbose only when the caller asked, so the target reports where it saved the files, under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Resolve-HardeningKittyModule { [pscustomobject]@{ ManifestPath = 'C:\fake\HardeningKitty.psd1'; Version = '0.9.4' } }
        $ErrorActionPreference = $Preference

        $records = @(& $script:ScriptPath -Benchmark CIS -ComputerName 'PC01' -Verbose 4>&1)
        $null = & $script:ScriptPath -Benchmark CIS -ComputerName 'PC01'

        $sentArguments[0]['Verbose'] | Should -BeTrue
        $sentArguments[1].ContainsKey('Verbose') | Should -BeFalse
        @($records | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] -and $_.Message -like "Saved the audit result to '*baseline-audit-*.json'*" }).Count | Should -Be 1
    }

    It 'opens no session for a refused argument under SilentlyContinue outside a try (<Mode>), under <Preference>' -ForEach @(
        @{ Mode = 'Parameter'; Preference = 'Stop' }
        @{ Mode = 'Preference'; Preference = 'Continue' }
    ) {
        # Pester runs each test inside a try, where any throw stops; a console run has no try, so
        # the script runs at the top level of a child process. The session cmdlets are replaced
        # inside RemoteTarget there; the last case is valid and shows the stand-ins are reached.
        $child = Join-Path -Path $TestDrive -ChildPath 'silent.ps1'
        Set-Content -LiteralPath $child -Value @'
param($ScriptPath, $RemoteTarget, $Mode)
$m = Import-Module -Name $RemoteTarget -Force -PassThru
& $m {
    $script:log = [System.Collections.Generic.List[string]]::new()
    function script:New-PSSession { $script:log.Add('New-PSSession'); [pscustomobject]@{ Name = 'fake' } }
    function script:Get-PSSession { @() }
    function script:Remove-PSSession { }
    function script:Invoke-Command { $script:log.Add('Invoke-Command') }
}
$common = @{ ErrorAction = 'SilentlyContinue' }
if ($Mode -eq 'Preference') { $ErrorActionPreference = 'SilentlyContinue'; $common = @{} }
foreach ($case in @(@{ Scope = 'User' }, @{ OutputPath = 'rel.json' }, @{ HardeningKittyModulePath = 'Modules\HardeningKitty' }, @{ OutputPath = 'D:\Audit\cis.txt' }, @{})) {
    $Error.Clear()
    & $ScriptPath -Benchmark CIS -ComputerName PC01 @case @common
    $message = if ($Error.Count -gt 0) { $Error[0].Exception.Message } else { '' }
    "$(& $m { $script:log -join ','; $script:log.Clear() })|$message"
}
'@
        $ErrorActionPreference = $Preference
        $shell = (Get-Process -Id $PID).Path
        $remoteTarget = Join-Path -Path $script:RepoRoot -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1'

        $lines = @(& $shell -NoProfile -NonInteractive -File $child -ScriptPath $script:ScriptPath -RemoteTarget $remoteTarget -Mode $Mode 2>$null) # each refusal also prints its error

        $lines.Count | Should -Be 5
        $lines[0] | Should -BeLike '|*-Scope User is refused*'
        $lines[1] | Should -BeLike '|*-OutputPath must be a local full path*'
        $lines[2] | Should -BeLike '|*-HardeningKittyModulePath must be a local full path*'
        $lines[3] | Should -BeLike '|*must name a .json file*'
        $lines[4] | Should -BeLike 'New-PSSession,Invoke-Command|*'
    }

    It 'sends full and blank paths to the target as given' {
        Mock Invoke-Command -ModuleName RemoteTarget { $sentModules.Add(($ArgumentList[2][0] | ConvertTo-Json -Compress)) }

        $null = & $script:ScriptPath -Benchmark CIS -ComputerName 'PC01' -OutputPath 'D:\Audit\cis.json' -HardeningKittyModulePath 'C:/Tools/HardeningKitty'
        $null = & $script:ScriptPath -Benchmark CIS -ComputerName 'PC01' -OutputPath '' -HardeningKittyModulePath ' '

        $first = $sentModules[0] | ConvertFrom-Json
        $first.OutputPath | Should -BeExactly 'D:\Audit\cis.json'
        $first.HardeningKittyModulePath | Should -BeExactly 'C:/Tools/HardeningKitty'
        $second = $sentModules[1] | ConvertFrom-Json
        $second.OutputPath | Should -BeExactly ''
        $second.HardeningKittyModulePath | Should -BeExactly ' '
    }
}

Describe 'Invoke-HardeningKittyAudit.ps1 local refusal under SilentlyContinue' {
    It 'refuses -PrerequisiteSource without -InstallPrerequisites on a local run under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference

        { & $script:ScriptPath -Benchmark CIS -PrerequisiteSource 'C:\Packages\HardeningKitty-v.0.9.4.zip' } | Should -Throw '*-PrerequisiteSource requires -InstallPrerequisites*'
    }

    It 'stops at -PrerequisiteSource without -InstallPrerequisites under SilentlyContinue outside a try (<Mode>)' -ForEach @(
        @{ Mode = 'Parameter' }
        @{ Mode = 'Preference' }
    ) {
        $child = Join-Path -Path $TestDrive -ChildPath 'source-silent.ps1'
        Set-Content -LiteralPath $child -Value @'
param($ScriptPath, $Mode)
$common = @{ ErrorAction = 'SilentlyContinue' }
if ($Mode -eq 'Preference') { $ErrorActionPreference = 'SilentlyContinue'; $common = @{} }
$Error.Clear()
& $ScriptPath -Benchmark CIS -PrerequisiteSource 'C:\Packages\HardeningKitty-v.0.9.4.zip' @common
"ERROR|$(if ($Error.Count -gt 0) { $Error[0].Exception.Message })"
'@
        $shell = (Get-Process -Id $PID).Path

        $lines = @(& $shell -NoProfile -NonInteractive -File $child -ScriptPath $script:ScriptPath -Mode $Mode 2>$null) # the refusal also prints its error

        $lines[-1] | Should -BeLike 'ERROR|*-PrerequisiteSource requires -InstallPrerequisites*'
    }

    It 'stops at a refusal inside the audit function (<Mode>), under <Preference>' -ForEach @(
        @{ Mode = 'Parameter'; Preference = 'Stop' }
        @{ Mode = 'Preference'; Preference = 'Continue' }
    ) {
        # Pester runs each test inside a try, where any throw stops; a console run has no try, so
        # the script runs at the top level of a child process. Without the guard, the .json refusal
        # in Assert-BaselineAuditOutputPath is passed over and -WhatIf then describes the run.
        $child = Join-Path -Path $TestDrive -ChildPath 'local-silent.ps1'
        Set-Content -LiteralPath $child -Value @'
param($ScriptPath, $OutputPath, $Mode)
$common = @{ ErrorAction = 'SilentlyContinue' }
if ($Mode -eq 'Preference') { $ErrorActionPreference = 'SilentlyContinue'; $common = @{} }
$Error.Clear()
& $ScriptPath -Benchmark CIS -OutputPath $OutputPath -WhatIf @common
"ERROR|$(if ($Error.Count -gt 0) { $Error[0].Exception.Message })"
'@
        $ErrorActionPreference = $Preference
        $shell = (Get-Process -Id $PID).Path

        $lines = @(& $shell -NoProfile -NonInteractive -File $child -ScriptPath $script:ScriptPath -OutputPath (Join-Path -Path $TestDrive -ChildPath 'result.html') -Mode $Mode 2>$null) # the refusal also prints its error

        ($lines -join "`n") | Should -Not -Match 'What if'
        $lines[-1] | Should -BeLike 'ERROR|*must name a .json file*'
    }
}

Describe 'EXTERNAL_REPOS.txt' {
    It 'lists HardeningKitty at the pinned version' {
        $externalRepos = Get-Content -LiteralPath (Join-Path -Path $script:RepoRoot -ChildPath 'EXTERNAL_REPOS.txt') -Raw

        $externalRepos | Should -Match 'HardeningKitty'
        $externalRepos | Should -Match '0\.9\.4'
    }
}
