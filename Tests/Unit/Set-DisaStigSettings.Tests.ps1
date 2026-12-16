#Requires -Version 5.1
Set-StrictMode -Version 3.0

BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-CimInstance -Parameter ClassName, Filter, Property
    Register-CommandStub -Name Get-DscResource -Parameter Name
    Register-CommandStub -Name Get-ExecutionPolicy -Switch List
    Register-CommandStub -Name Get-Service -Parameter Name
    Register-CommandStub -Name Get-Stig -Parameter Technology
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/DisaStig/DisaStig.psd1') -Force
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
    function New-TestDefinition {
        $sub = { param($Id, $Resource, $Key, $Name, $Type, $Data) [pscustomobject]@{ Id = $Id; ResourceName = $Resource; Skipped = $false; Properties = @{ Key = $Key; ValueName = $Name; ValueType = $Type; ValueData = $Data; Ensure = 'Present' } } }
        $rule = { param($Id, $SubRules) [pscustomobject]@{ Id = $Id; IsManual = $false; DuplicateOf = ''; SubRuleIds = @($SubRules | ForEach-Object { $_.Id }); SkippedSubRuleIds = @(); SubRules = @($SubRules) } }
        [pscustomobject]@{ Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'; Rules = @(
                & $rule 'V-100' @(& $sub 'V-100' 'Registry' 'HKEY_LOCAL_MACHINE\SOFTWARE\Test' 'Enabled' 'DWord' '1')
                & $rule 'V-200' @(& $sub 'V-200.a' 'RegistryPolicyFile' 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test' 'Mode' 'Dword' '2')
                & $rule 'V-300' @(& $sub 'V-300' 'Registry' 'HKEY_LOCAL_MACHINE\SOFTWARE\Other' 'Level' 'String' 'High')
                [pscustomobject]@{ Id = 'V-400'; IsManual = $true; DuplicateOf = ''; SubRuleIds = @(); SkippedSubRuleIds = @(); SubRules = @() }
            )
        }
    }
    function New-TestReport {
        $rows = @('V-100', 'V-200', 'V-300') | ForEach-Object { [pscustomobject]@{ Id = $_; Result = 'Failed' } }
        [pscustomobject]@{ SchemaVersion = 1; Tool = 'PowerSTIG'; ToolVersion = '4.30.0'; ComputerName = 'HOST01'; OSVersion = '10.0.26100'; OSBuild = 26100; Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'; Results = @($rows) + [pscustomobject]@{ Id = 'V-400'; Result = 'Manual' } }
    }
    $script:Header = "/*`r`n@TargetNode='localhost'`r`n*/`r`n`r`n"
    $script:Registry = 'instance of MSFT_RegistryResource as $MSFT_RegistryResource1ref' + "`r`n{`r`nResourceID = ""[Registry][V-100][medium][SRG-OS-1]::[WindowsClient]Baseline"";`r`n ValueName = ""Enabled"";`r`n Key = ""HKEY_LOCAL_MACHINE\\SOFTWARE\\Test"";`r`n Ensure = ""Present"";`r`n Force = True;`r`n SourceInfo = ""C:\\x\\windows.Registry.ps1::71::17::Registry"";`r`n ValueType = ""DWord"";`r`n ModuleName = ""PSDscResources"";`r`n ValueData = {`r`n    ""1""`r`n};`r`n ModuleVersion = ""2.12.0.0"";`r`n ConfigurationName = ""StigAuditConfiguration"";`r`n};"
    $script:PolicyFile = 'instance of MSFT_RegistryPolicyFile as $MSFT_RegistryPolicyFile1ref' + "`r`n{`r`nResourceID = ""[RegistryPolicyFile][V-200.a][high][SRG-OS-2]::[WindowsClient]Baseline"";`r`n ValueName = ""Mode"";`r`n Ensure = ""Present"";`r`n Key = ""SOFTWARE\\Policies\\Test"";`r`n ValueData = {`r`n    ""2""`r`n};`r`n ValueType = ""Dword"";`r`n ModuleName = ""GPRegistryPolicyDsc"";`r`n TargetType = ""ComputerConfiguration"";`r`n ModuleVersion = ""1.3.1"";`r`n};"
    $script:Refresh = 'instance of MSFT_RefreshRegistryPolicy as $MSFT_RefreshRegistryPolicy1ref' + "`r`n{`r`nModuleName = ""GPRegistryPolicyDsc"";`r`n IsSingleInstance = ""Yes"";`r`n ModuleVersion = ""1.3.1"";`r`n ResourceID = ""[RefreshRegistryPolicy]PowerSTIGRefreshRegistryPolicy::[WindowsClient]Baseline"";`r`n};"
    $script:SkipScript = 'instance of MSFT_ScriptResource as $MSFT_ScriptResource1ref' + "`r`n{`r`nResourceID = ""[Script][V-300][medium][[Skip] SRG-OS-3]::[WindowsClient]Baseline"";`r`n TestScript = ""\n  return `$true\n"";`r`n SourceInfo = ""C:\\x\\windows.Script.skip.ps1::10::5::Script"";`r`n SetScript = "" "";`r`n};"
    $script:Document = "instance of OMI_ConfigurationDocument`r`n`r`n {`r`n Version=""2.0.0"";`r`n CompatibleVersionAdditionalProperties= {""Omi_BaseResource:ConfigurationName""};`r`n Name=""StigAuditConfiguration"";`r`n };`r`n"
    function New-TestMof { param([string[]]$Instance) $script:Header + ($Instance -join "`r`n`r`n") }
    function Get-TestChange { param([string[]]$RuleId) Resolve-StigRuleSelection -RuleId $RuleId -Report (New-TestReport) -Definition (New-TestDefinition) }
}
AfterAll {
    # The module may already be gone; cleanup must not fail the run.
    Remove-Module -Name DisaStig -Force -ErrorAction SilentlyContinue
    Remove-CommandStub -Name Get-CimInstance, Get-DscResource, Get-ExecutionPolicy, Get-Service, Get-Stig
}

Describe 'Set-DisaStigSettings source' {
    It 'needs Desktop 5.1, asks before compiling and calls no command that applies or changes settings' {
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty
        $text = [System.IO.File]::ReadAllText($script:ScriptPath)
        $text | Should -Match '#Requires -PSEdition Desktop'
        $text | Should -Match "SupportsShouldProcess = \`$true, ConfirmImpact = 'High'"
        $commands = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
        $banned = 'Start-DscConfiguration', 'Invoke-DscResource', 'Set-DscLocalConfigurationManager', 'Remove-DscConfigurationDocument', 'Set-ItemProperty', 'New-ItemProperty', 'Set-Content', 'Out-File'
        @($commands | Where-Object { $banned -contains $_ }) | Should -BeNullOrEmpty
    }
}

Describe 'Read-StigAuditReport and Assert-StigReportHost' {
    It 'refuses a report whose <Name> is <Value>' -ForEach @(
        @{ Name = 'SchemaVersion'; Value = 2 }, @{ Name = 'Tool'; Value = 'HardeningKitty' }, @{ Name = 'ToolVersion'; Value = '4.29.0' }
    ) {
        $report = New-TestReport; $report.$Name = $Value
        $path = Join-Path -Path $TestDrive -ChildPath 'report.json'
        [System.IO.File]::WriteAllText($path, ($report | ConvertTo-Json -Depth 5))
        { Read-StigAuditReport -Path $path } | Should -Throw "*$Name*"
    }
    It 'refuses a missing file and text that is not JSON' {
        { Read-StigAuditReport -Path (Join-Path -Path $TestDrive -ChildPath 'none.json') } | Should -Throw '*not found*'
        $path = Join-Path -Path $TestDrive -ChildPath 'bad.json'
        [System.IO.File]::WriteAllText($path, '{ not json')
        { Read-StigAuditReport -Path $path } | Should -Throw '*not valid JSON*'
    }
    It 'refuses a report whose <Name> differs from this computer' -ForEach @(
        @{ Name = 'ComputerName'; Value = 'OTHER' }, @{ Name = 'OSVersion'; Value = '10.0.22631' }, @{ Name = 'OSBuild'; Value = 22631 }
        @{ Name = 'Benchmark'; Value = 'Windows 10 STIG' }, @{ Name = 'BenchmarkVersion'; Value = 'V2R6' }
    ) {
        $report = New-TestReport; $report.$Name = $Value
        $hostInfo = [pscustomobject]@{ CSName = 'HOST01'; Version = '10.0.26100'; BuildNumber = 26100 }
        { Assert-StigReportHost -Report $report -HostInfo $hostInfo -Definition (New-TestDefinition) } | Should -Throw "*$Name*"
    }
    It 'accepts the computer name in another case' {
        $report = New-TestReport; $report.ComputerName = 'host01'
        { Assert-StigReportHost -Report $report -HostInfo ([pscustomobject]@{ CSName = 'HOST01'; Version = '10.0.26100'; BuildNumber = 26100 }) -Definition (New-TestDefinition) } | Should -Not -Throw
    }
}

Describe 'Resolve-StigRuleSelection' {
    It 'returns one change per sub-rule and accepts Dword in any case' {
        $changes = @(Get-TestChange -RuleId 'v-100', 'V-200')
        $changes.SubRuleId | Should -Be @('V-100', 'V-200.a')
        $changes[1].ValueType | Should -Be 'Dword'
        $changes[1].Target | Should -Be 'software\policies\test|mode'
    }
    It 'refuses <Case>' -ForEach @(
        @{ Case = 'an empty RuleId'; RuleId = @(); Edit = { }; Message = '*empty*' }
        @{ Case = 'a sub-rule ID'; RuleId = 'V-200.a'; Edit = { }; Message = '*not a rule ID*' }
        @{ Case = 'a duplicate ID'; RuleId = 'V-100', 'v-100'; Edit = { }; Message = '*more than once*' }
        @{ Case = 'an ID not in the report'; RuleId = 'V-999'; Edit = { }; Message = '*not in the audit report*' }
        @{ Case = 'a Manual report row'; RuleId = 'V-400'; Edit = { }; Message = '*Manual in the audit report*' }
        @{ Case = 'a rule missing from the catalog'; RuleId = 'V-100'; Edit = { param($d) $d.Rules = @($d.Rules | Where-Object { $_.Id -ne 'V-100' }) }; Message = '*not in the PowerSTIG data*' }
        @{ Case = 'a manual catalog rule'; RuleId = 'V-100'; Edit = { param($d) $d.Rules[0].IsManual = $true }; Message = '*manual rule*' }
        @{ Case = 'a DuplicateOf rule'; RuleId = 'V-100'; Edit = { param($d) $d.Rules[0].DuplicateOf = 'V-300' }; Message = '*select V-300 instead*' }
        @{ Case = 'a rule with no sub-rules'; RuleId = 'V-100'; Edit = { param($d) $d.Rules[0].SubRuleIds = @() }; Message = '*no automated sub-rules*' }
        @{ Case = 'a skipped sub-rule'; RuleId = 'V-100'; Edit = { param($d) $d.Rules[0].SkippedSubRuleIds = @('V-100') }; Message = '*organizational value*' }
        @{ Case = 'another resource'; RuleId = 'V-100'; Edit = { param($d) $d.Rules[0].SubRules[0].ResourceName = 'AccountPolicy' }; Message = '*AccountPolicy*' }
        @{ Case = 'an HKCU key'; RuleId = 'V-100'; Edit = { param($d) $d.Rules[0].SubRules[0].Properties.Key = 'HKEY_CURRENT_USER\Software\Test' }; Message = '*per-user*' }
        @{ Case = 'an empty value name'; RuleId = 'V-100'; Edit = { param($d) $d.Rules[0].SubRules[0].Properties.ValueName = '' }; Message = '*no value name*' }
        @{ Case = 'a MultiString value'; RuleId = 'V-100'; Edit = { param($d) $d.Rules[0].SubRules[0].Properties.ValueType = 'MultiString' }; Message = '*MultiString*' }
        @{ Case = 'Ensure Absent'; RuleId = 'V-100'; Edit = { param($d) $d.Rules[0].SubRules[0].Properties.Ensure = 'Absent' }; Message = '*Ensure*' }
        @{ Case = 'empty value data'; RuleId = 'V-100'; Edit = { param($d) $d.Rules[0].SubRules[0].Properties.ValueData = '' }; Message = '*no value data*' }
        @{ Case = 'a target another rule also sets'; RuleId = 'V-100'; Edit = { param($d) $d.Rules[2].SubRules[0].Properties.Key = 'HKEY_LOCAL_MACHINE\software\TEST\'; $d.Rules[2].SubRules[0].Properties.ValueName = 'enabled' }; Message = '*V-300 also sets*' }
    ) {
        $definition = New-TestDefinition
        & $Edit $definition
        { Resolve-StigRuleSelection -RuleId $RuleId -Report (New-TestReport) -Definition $definition } | Should -Throw $Message
    }
    It 'gives every unselected rule to SkipRule' {
        Get-StigSkipRule -Definition (New-TestDefinition) -SelectedRuleId 'V-100' | Should -Be @('V-200', 'V-300', 'V-400')
    }
    It 'warns about remote-access settings and always about console access' {
        $winRm = [pscustomobject]@{ SubRuleId = 'V-1'; Key = 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WinRM\Service'; ValueName = 'AllowBasic'; ValueData = '0' }
        $warnings = @(Get-StigCutOffWarning -Changes (@($winRm) + @(Get-TestChange -RuleId 'V-100')))
        $warnings.Count | Should -Be 2
        $warnings[0] | Should -Match 'WinRM'
        $warnings[1] | Should -Match 'console'
    }
}

Describe 'ConvertFrom-StigMofText' {
    It 'reads escapes, comments and arrays that end with a brace before the semicolon' {
        $text = "/* c */ instance of A as `$A1ref { S = ""a\""b\\c\n""; // note`n W = True; L = { ""x"", `$B1ref }; };"
        $instance = @(ConvertFrom-StigMofText -Text $text)
        $instance.Count | Should -Be 1
        $instance[0].Properties['S'].Value | Should -Be "a""b\c`n"
        $instance[0].Properties['W'].Value | Should -Be 'True'
        $instance[0].Properties['L'].Value[1].Kind | Should -Be 'Reference'
        $text.Substring($instance[0].Start, $instance[0].End - $instance[0].Start) | Should -BeLike 'instance of A*};'
    }
    It 'refuses <Case>' -ForEach @(
        @{ Case = 'an unknown escape'; Text = 'instance of A { S = "\q"; };' }
        @{ Case = 'an unterminated string'; Text = 'instance of A { S = "abc; };' }
        @{ Case = 'text outside an instance'; Text = '#pragma x instance of A { };' }
        @{ Case = 'a property set twice'; Text = 'instance of A { S = "a"; S = "b"; };' }
        @{ Case = 'a missing semicolon'; Text = 'instance of A { S = "a" }' }
    ) {
        { ConvertFrom-StigMofText -Text $Text } | Should -Throw
    }
}

Describe 'Get-StigReducedMof' {
    It 'keeps the selected resources and RefreshRegistryPolicy, and drops skip resources' {
        $mof = New-TestMof -Instance $script:SkipScript, $script:Registry, $script:PolicyFile, $script:Refresh, $script:Document
        $reduced = Get-StigReducedMof -Text $mof -Changes (Get-TestChange -RuleId 'V-100', 'V-200') -SelectedRuleId 'V-100', 'V-200'
        $reduced.Kept.Count | Should -Be 3
        $reduced.Dropped | Should -Be '[Script][V-300][medium][[Skip] SRG-OS-3]::[WindowsClient]Baseline'
        $reduced.Text | Should -BeLike "/*`r`n@TargetNode='localhost'*"
        $reduced.Text | Should -Not -Match 'MSFT_ScriptResource'
        $reduced.Text | Should -Match 'OMI_ConfigurationDocument'
    }
    It 'drops RefreshRegistryPolicy when no RegistryPolicyFile rule is selected' {
        $mof = New-TestMof -Instance $script:Registry, $script:Refresh, $script:Document
        $reduced = Get-StigReducedMof -Text $mof -Changes (Get-TestChange -RuleId 'V-100') -SelectedRuleId 'V-100'
        $reduced.Kept | Should -Be '[Registry][V-100][medium][SRG-OS-1]::[WindowsClient]Baseline'
        $reduced.Text | Should -Not -Match 'RefreshRegistryPolicy'
    }
    It 'refuses <Case>' -ForEach @(
        @{ Case = 'a resource of an unselected rule'; Edit = { param($r, $p) ($r -replace 'V-100\]', 'V-300]'), $p }; Message = '*not selected*' }
        @{ Case = 'a skip resource of a selected rule'; Edit = { param($r, $p) $r, $p, ($script:SkipScript -replace 'V-300', 'V-100') }; Message = '*skipped selected*' }
        @{ Case = 'another resource class'; Edit = { param($r, $p) ($r -replace 'MSFT_RegistryResource', 'MSFT_AccountPolicy'), $p }; Message = '*only Registry*' }
        @{ Case = 'an instance without a ResourceID'; Edit = { param($r, $p) $r, $p, 'instance of NTFSAccessControlEntry as $N1ref { Ensure = "Present"; };' }; Message = '*without a ResourceID*' }
        @{ Case = 'other value data'; Edit = { param($r, $p) ($r -replace '"1"', '"0"'), $p }; Message = '*value data*' }
        @{ Case = 'a per-user policy file'; Edit = { param($r, $p) $r, ($p -replace 'ComputerConfiguration', 'UserConfiguration') }; Message = '*TargetType*' }
        @{ Case = 'a DependsOn property'; Edit = { param($r, $p) ($r -replace ' Force = True;', ' DependsOn = {"[Script]x"};'), $p }; Message = '*DependsOn*' }
        @{ Case = 'a missing selected sub-rule'; Edit = { param($r, $p) , $r }; Message = '*no resource for selected sub-rule V-200.a*' }
        @{ Case = 'a duplicate ResourceID'; Edit = { param($r, $p) $r, $r, $p }; Message = '*twice*' }
    ) {
        $mof = New-TestMof -Instance (@(& $Edit $script:Registry $script:PolicyFile) + $script:Refresh + $script:Document)
        { Get-StigReducedMof -Text $mof -Changes (Get-TestChange -RuleId 'V-100', 'V-200') -SelectedRuleId 'V-100', 'V-200' } | Should -Throw $Message
    }
}

Describe 'Set-StigSetting' {
    BeforeEach {
        $script:AuditPath = Join-Path -Path $TestDrive -ChildPath 'audit.json'
        [System.IO.File]::WriteAllText($script:AuditPath, ((New-TestReport) | ConvertTo-Json -Depth 5))
        $script:TempDirectory = Join-Path -Path $TestDrive -ChildPath ('compile-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:TempDirectory -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $script:TempDirectory -ChildPath 'localhost.mof'), (New-TestMof -Instance $script:SkipScript, $script:Registry, $script:Refresh, $script:Document), [System.Text.Encoding]::Unicode)
        Mock Test-StigAuditHost { }
        Mock Get-StigMissingPrerequisite { @() }
        Mock Import-Module { }
        Mock Get-StigPowerStigModuleBase { 'C:\PowerSTIG\4.30.0' }
        Mock Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = 'Microsoft Windows 11 Enterprise'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; OperatingSystemSKU = 4; CSName = 'HOST01'; DomainRole = 1; PartOfDomain = $false; Domain = 'WORKGROUP' } }
        Mock Resolve-StigAuditTarget { [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = ''; Benchmark = 'Windows 11 STIG' } }
        Mock Select-StigRelease { '2.7' }
        Mock Get-StigDefinition { New-TestDefinition }
        Mock Resolve-StigAuditDomain { [pscustomobject]@{ DomainName = ''; ForestName = '' } }
        Mock Invoke-StigMofCompile { [pscustomobject]@{ MofPath = (Join-Path -Path $script:TempDirectory -ChildPath 'localhost.mof'); TempDirectory = $script:TempDirectory } }
        Mock Write-Warning { }
    }
    It 'lists the changes and compiles nothing under -WhatIf' {
        $result = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -WhatIf
        $result.Compiled | Should -BeFalse
        $result.Changes.SubRuleId | Should -Be 'V-100'
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
        Should -Invoke Write-Warning -Times 1 -Exactly
    }
    It 'refuses before compiling when the report does not match this computer' {
        Mock Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = 'x'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; OperatingSystemSKU = 4; CSName = 'OTHER'; DomainRole = 1; PartOfDomain = $false; Domain = 'WORKGROUP' } }
        $previous = $env:COMPUTERNAME
        try {
            $env:COMPUTERNAME = 'OTHER'
            { Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Confirm:$false } | Should -Throw '*not this computer*'
        } finally { $env:COMPUTERNAME = $previous }
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
    }
    It 'compiles with every other rule skipped, returns the reduced MOF and removes the temp folder' {
        $result = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Confirm:$false
        Should -Invoke Invoke-StigMofCompile -Times 1 -Exactly -ParameterFilter { ($SkipRule -join ',') -eq 'V-200,V-300,V-400' }
        $result.Compiled | Should -BeTrue
        $result.KeptResourceIds | Should -Be '[Registry][V-100][medium][SRG-OS-1]::[WindowsClient]Baseline'
        $result.MofText | Should -Not -Match 'RefreshRegistryPolicy|MSFT_ScriptResource'
        Test-Path -LiteralPath $script:TempDirectory | Should -BeFalse
    }
    It 'removes the temp folder when the compiled MOF is refused' {
        { Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-300' -Confirm:$false } | Should -Throw '*skipped selected*'
        Test-Path -LiteralPath $script:TempDirectory | Should -BeFalse
    }
    It 'asks once under -Confirm, and the answer <Answer> gives: <Expected>' -ForEach @(
        @{ Answer = 'N'; Expected = '' }
        @{ Answer = 'Y'; Expected = 'compile' }
    ) {
        # A child process reads the answer from standard input, so the real prompt is used.
        $child = Join-Path -Path $TestDrive -ChildPath 'confirm.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
foreach ($name in 'Test-StigAuditHost', 'Import-Module', 'Get-StigPowerStigModuleBase', 'Resolve-StigAuditTarget', 'Select-StigRelease', 'Get-StigDefinition', 'Assert-StigReportHost', 'Resolve-StigAuditDomain') { Set-Item -Path "function:$name" -Value { } }
function Read-StigAuditReport { [pscustomobject]@{ ComputerName = 'HOST01' } }
function Get-StigMissingPrerequisite { @() }
function Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = ''; Version = ''; BuildNumber = 1; ProductType = 1; DomainRole = 1; OperatingSystemSKU = 4; PartOfDomain = $false; Domain = '' } }
function Resolve-StigRuleSelection { [pscustomobject]@{ RuleId = 'V-100'; SubRuleId = 'V-100'; ResourceName = 'Registry'; Key = 'K'; ValueName = 'N'; ValueType = 'DWord'; ValueData = '1' } }
function Get-StigCutOffWarning { @() }
function Get-StigSkipRule { @() }
function Invoke-StigMofCompile { [Console]::Out.WriteLine('CALL:compile'); throw 'stop after compile' }
try { $null = Set-StigSetting -AuditPath 'x' -RuleId 'V-100' -Confirm } catch { 'stopped' }
'@
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $output = @($Answer, 'N', 'N' | & $shell -NoProfile -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath) -join "`n"
        ([regex]::Matches($output, 'CALL:(\w+)') | ForEach-Object { $_.Groups[1].Value }) -join ',' | Should -Be $Expected
    }
}
