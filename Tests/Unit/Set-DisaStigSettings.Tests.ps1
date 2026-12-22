#Requires -Version 5.1
Set-StrictMode -Version 3.0

BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-CimInstance -Parameter ClassName, Filter, Property
    Register-CommandStub -Name Get-DscResource -Parameter Name
    Register-CommandStub -Name Get-ExecutionPolicy -Switch List
    Register-CommandStub -Name Get-Service -Parameter Name
    Register-CommandStub -Name Get-Stig -Parameter Technology
    Register-CommandStub -Name Start-DscConfiguration -Parameter Path, ComputerName -Switch Wait, Force
    Register-CommandStub -Name Test-DscConfiguration -Parameter ReferenceConfiguration, ComputerName
    Register-CommandStub -Name Get-DscConfigurationStatus -Switch All
    Register-CommandStub -Name Remove-DscConfigurationDocument -Parameter Stage -Switch Confirm, WhatIf
    Register-CommandStub -Name New-DscChecksum -Parameter Path -Switch Force, Confirm, WhatIf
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
    $script:PolicyFile = 'instance of MSFT_RegistryPolicyFile as $MSFT_RegistryPolicyFile1ref' + "`r`n{`r`nResourceID = ""[RegistryPolicyFile][V-200.a][high][SRG-OS-2]::[WindowsClient]Baseline"";`r`n ValueName = ""Mode"";`r`n Ensure = ""Present"";`r`n Key = ""SOFTWARE\\Policies\\Test"";`r`n ValueData = {`r`n    ""2""`r`n};`r`n ValueType = ""Dword"";`r`n ModuleName = ""GPRegistryPolicyDsc"";`r`n TargetType = ""ComputerConfiguration"";`r`n ModuleVersion = ""1.3.1"";`r`n ConfigurationName = ""StigAuditConfiguration"";`r`n};"
    $script:Refresh = 'instance of MSFT_RefreshRegistryPolicy as $MSFT_RefreshRegistryPolicy1ref' + "`r`n{`r`nModuleName = ""GPRegistryPolicyDsc"";`r`n IsSingleInstance = ""Yes"";`r`n ModuleVersion = ""1.3.1"";`r`n ResourceID = ""[RefreshRegistryPolicy]PowerSTIGRefreshRegistryPolicy::[WindowsClient]Baseline"";`r`n ConfigurationName = ""StigAuditConfiguration"";`r`n};"
    $script:SkipScript = 'instance of MSFT_ScriptResource as $MSFT_ScriptResource1ref' + "`r`n{`r`nResourceID = ""[Script][V-300][medium][[Skip] SRG-OS-3]::[WindowsClient]Baseline"";`r`n TestScript = ""\n  return `$true\n"";`r`n SourceInfo = ""C:\\x\\windows.Script.skip.ps1::10::5::Script"";`r`n SetScript = "" "";`r`n};"
    $script:Document = "instance of OMI_ConfigurationDocument`r`n`r`n {`r`n Version=""2.0.0"";`r`n CompatibleVersionAdditionalProperties= {""Omi_BaseResource:ConfigurationName""};`r`n Name=""StigAuditConfiguration"";`r`n };`r`n"
    function New-TestMof { param([string[]]$Instance) $script:Header + ($Instance -join "`r`n`r`n") }
    function Get-TestChange { param([string[]]$RuleId) Resolve-StigRuleSelection -RuleId $RuleId -Report (New-TestReport) -Definition (New-TestDefinition) }
}
AfterAll {
    # The module may already be gone; cleanup must not fail the run.
    Remove-Module -Name DisaStig -Force -ErrorAction SilentlyContinue
    Remove-CommandStub -Name Get-CimInstance, Get-DscResource, Get-ExecutionPolicy, Get-Service, Get-Stig, Start-DscConfiguration, Test-DscConfiguration, Get-DscConfigurationStatus, Remove-DscConfigurationDocument, New-DscChecksum
}

Describe 'Set-DisaStigSettings source' {
    It 'needs Desktop 5.1, asks before compiling, and never calls a command that changes settings except the gated apply path' {
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty
        $text = [System.IO.File]::ReadAllText($script:ScriptPath)
        $text | Should -Match '#Requires -PSEdition Desktop'
        $text | Should -Match "SupportsShouldProcess = \`$true, ConfirmImpact = 'High'"
        $commands = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
        # Invoke-DscResource would apply one setting outside Start-DscConfiguration,
        # Set-DscLocalConfigurationManager changes the LCM itself, and the property and file
        # write commands would bypass DSC. The apply path may call Start-DscConfiguration,
        # Remove-DscConfigurationDocument, New-DscChecksum, Test-DscConfiguration and
        # Get-DscConfigurationStatus, but only when -Apply is given.
        $banned = 'Invoke-DscResource', 'Set-DscLocalConfigurationManager', 'Set-ItemProperty', 'New-ItemProperty', 'Set-Content', 'Out-File'
        @($commands | Where-Object { $banned -contains $_ }) | Should -BeNullOrEmpty
    }
    It 'keeps its #Requires lines' {
        $text = [System.IO.File]::ReadAllText($script:ScriptPath)
        $text | Should -Match '(?m)^#Requires -Version 5\.1\r?$'
        $text | Should -Match '(?m)^#Requires -PSEdition Desktop\r?$'
    }
    It 'reads raw registry values, suppresses nested prompts, and terminates apply-stage errors' {
        $text = [System.IO.File]::ReadAllText($script:ScriptPath)
        $text | Should -Match '\[Microsoft\.Win32\.RegistryValueOptions\]::DoNotExpandEnvironmentNames'
        $text | Should -Not -Match '\[Microsoft\.Win32\.RegistryValueOptions\]::None'
        $text | Should -Match 'Start-DscConfiguration -Wait -Path \$compile\.TempDirectory -ErrorAction Stop'
        $text | Should -Not -Match 'Start-DscConfiguration[^\r\n]*-Confirm'
        $text | Should -Match 'New-DscChecksum -Path \$compile\.MofPath -Force -Confirm:\$false -WhatIf:\$false -ErrorAction Stop'
        $text | Should -Match 'Get-DscConfigurationStatus -ErrorAction Stop'
        $text | Should -Match 'Remove-DscConfigurationDocument -Stage Current, Pending, Previous -Confirm:\$false -WhatIf:\$false -ErrorAction Stop'
    }
    It 'binds only RuleId from the pipeline, by value and by the Id and RuleId names' {
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
        $parameters = @($ast.ParamBlock.Parameters)
        $parameters.Name.VariablePath.UserPath | Should -Be @('AuditPath', 'RuleId', 'ComputerName', 'Credential', 'Port', 'UseSSL', 'ConfigurationName', 'Session', 'ThrottleLimit', 'Apply', 'Enforce', 'ReplaceExistingDscConfiguration', 'BackupPath')
        $pipelineArguments = {
            param($Parameter)
            @($Parameter.Attributes | Where-Object { $_.TypeName.Name -eq 'Parameter' } | ForEach-Object { $_.NamedArguments } | Where-Object { $_.ArgumentName -like 'ValueFromPipeline*' })
        }
        foreach ($other in @($parameters | Where-Object { $_.Name.VariablePath.UserPath -ne 'RuleId' })) { @(& $pipelineArguments $other) | Should -BeNullOrEmpty }
        @(& $pipelineArguments $parameters[1]).ArgumentName | Should -Be @('ValueFromPipeline', 'ValueFromPipelineByPropertyName')
        $alias = @($parameters[1].Attributes | Where-Object { $_.TypeName.Name -eq 'Alias' })
        $alias.PositionalArguments.Value | Should -Be 'Id'
        @($parameters | Where-Object { $_.Name.VariablePath.UserPath -ne 'RuleId' } | ForEach-Object { $_.Attributes } | Where-Object { $_.TypeName.Name -eq 'Alias' }) | Should -BeNullOrEmpty
    }
    It 'runs everything in begin, process and end blocks, with the work in end' {
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
        $ast.BeginBlock | Should -Not -BeNullOrEmpty
        $ast.ProcessBlock | Should -Not -BeNullOrEmpty
        $ast.EndBlock | Should -Not -BeNullOrEmpty
        @($ast.ProcessBlock.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Set-StigSetting' }, $true)) | Should -BeNullOrEmpty
        $calls = @($ast.EndBlock.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Set-StigSetting' }, $true))
        $calls.Count | Should -Be 1
        # The local call sits in a try that rethrows, as the remote probe does. Set-StigSetting's own
        # try/finally already stops a failed check today, so only the source shows a lost guard.
        "$($calls[0].Parent.Parent.Parent)" | Should -BeExactly 'try { Set-StigSetting -AuditPath $AuditPath -RuleId $collectedRuleIds.ToArray() -Apply:$Apply -Enforce:$Enforce -ReplaceExistingDscConfiguration:$ReplaceExistingDscConfiguration -BackupPath $BackupPath } catch { throw }'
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
    It 'refuses a report that matches only an overridden COMPUTERNAME, not the CIM computer name' {
        $report = New-TestReport; $report.ComputerName = 'OTHER'
        $previous = $env:COMPUTERNAME
        try {
            $env:COMPUTERNAME = 'OTHER'
            { Assert-StigReportHost -Report $report -HostInfo ([pscustomobject]@{ CSName = 'HOST01'; Version = '10.0.26100'; BuildNumber = 26100 }) -Definition (New-TestDefinition) } | Should -Throw '*ComputerName*'
        } finally { $env:COMPUTERNAME = $previous }
    }
    It 'uses COMPUTERNAME only when CIM gives no computer name' {
        $report = New-TestReport; $report.ComputerName = 'HOST01'
        $previous = $env:COMPUTERNAME
        try {
            $env:COMPUTERNAME = 'HOST01'
            { Assert-StigReportHost -Report $report -HostInfo ([pscustomobject]@{ CSName = ''; Version = '10.0.26100'; BuildNumber = 26100 }) -Definition (New-TestDefinition) } | Should -Not -Throw
        } finally { $env:COMPUTERNAME = $previous }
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
        @{ Case = 'an ID with a trailing newline'; RuleId = "V-100`n"; Edit = { }; Message = '*not a rule ID*' }
        @{ Case = 'an ID with non-ASCII digits'; RuleId = "V-$([char]0x0661)00"; Edit = { }; Message = '*not a rule ID*' }
        @{ Case = 'a rule listed twice in the report'; RuleId = 'V-400'; Edit = { param($d, $r) $r.Results = @($r.Results) + [pscustomobject]@{ Id = 'V-400'; Result = 'Failed' } }; Message = '*report has rule V-400 more than once*' }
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
        $definition = New-TestDefinition; $report = New-TestReport
        & $Edit $definition $report
        { Resolve-StigRuleSelection -RuleId $RuleId -Report $report -Definition $definition } | Should -Throw $Message
    }
    It 'gives every unselected rule to SkipRule' {
        Get-StigSkipRule -Definition (New-TestDefinition) -SelectedRuleId 'V-100' | Should -Be @('V-200', 'V-300', 'V-400')
    }
    It 'warns that <Key>\<ValueName> affects <Expected>' -ForEach @(
        @{ Key = 'SOFTWARE\Policies\Microsoft\Windows\WinRM\Service'; ValueName = 'AllowBasic'; Expected = 'WinRM' }
        @{ Key = 'SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services'; ValueName = 'fDisableCdm'; Expected = 'Remote Desktop' }
        @{ Key = 'SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters'; ValueName = 'RequireSecuritySignature'; Expected = 'network logon' }
        @{ Key = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Kerberos\Parameters'; ValueName = 'SupportedEncryptionTypes'; Expected = 'network logon' }
        @{ Key = 'SOFTWARE\Policies\Microsoft\WindowsFirewall\DomainProfile'; ValueName = 'EnableFirewall'; Expected = 'Windows Firewall' }
        @{ Key = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'; ValueName = 'LocalAccountTokenFilterPolicy'; Expected = 'UAC' }
        @{ Key = 'SOFTWARE\Policies\Microsoft\Windows NT\Rpc'; ValueName = 'RestrictRemoteClients'; Expected = 'remote RPC' }
        @{ Key = 'SOFTWARE\Policies\Microsoft\Windows\NetworkProvider\HardenedPaths'; ValueName = '\\*\SYSVOL'; Expected = 'SYSVOL' }
        @{ Key = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'; ValueName = 'LegalNoticeText'; Expected = 'only console access' }
    ) {
        $warnings = @(Get-StigCutOffWarning -Changes ([pscustomobject]@{ SubRuleId = 'V-1'; Key = "HKEY_LOCAL_MACHINE\$Key"; ValueName = $ValueName; ValueData = '1' }))
        $warnings[-1] | Should -Match 'console'
        if ($Expected -eq 'only console access') { $warnings.Count | Should -Be 1 } else { $warnings.Count | Should -Be 2; $warnings[0] | Should -Match $Expected }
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
        @{ Case = 'a resource of an unselected rule'; Edit = { param($r, $p, $f, $d) ($r -replace 'V-100\]', 'V-300]'), $p, $f, $d }; Message = '*not selected*' }
        @{ Case = 'a skip resource of a selected rule'; Edit = { param($r, $p, $f, $d) $r, $p, ($script:SkipScript -replace 'V-300', 'V-100'), $f, $d }; Message = '*skipped selected*' }
        @{ Case = 'another resource class'; Edit = { param($r, $p, $f, $d) ($r -replace 'MSFT_RegistryResource', 'MSFT_AccountPolicy'), $p, $f, $d }; Message = '*only Registry*' }
        @{ Case = 'a Registry resource with a RegistryPolicyFile ResourceID'; Edit = { param($r, $p, $f, $d) ($r -replace '\[Registry\]\[V-100\]', '[RegistryPolicyFile][V-100]'), $p, $f, $d }; Message = '*only Registry*' }
        @{ Case = 'an instance without a ResourceID'; Edit = { param($r, $p, $f, $d) $r, $p, 'instance of NTFSAccessControlEntry as $N1ref { Ensure = "Present"; };', $f, $d }; Message = '*without a ResourceID*' }
        @{ Case = 'other value data'; Edit = { param($r, $p, $f, $d) ($r -replace '"1"', '"0"'), $p, $f, $d }; Message = '*value data*' }
        @{ Case = 'another value name'; Edit = { param($r, $p, $f, $d) ($r -replace '"Enabled"', '"Other"'), $p, $f, $d }; Message = '*key or value name*' }
        @{ Case = 'a Registry key without the hive'; Edit = { param($r, $p, $f, $d) ($r -replace '"HKEY_LOCAL_MACHINE\\\\', '"'), $p, $f, $d }; Message = '*key or value name*' }
        @{ Case = 'a policy file key with a hive'; Edit = { param($r, $p, $f, $d) $r, ($p -replace '"SOFTWARE\\\\Policies', '"HKEY_LOCAL_MACHINE\\SOFTWARE\\Policies'), $f, $d }; Message = '*key or value name*' }
        @{ Case = 'another value type'; Edit = { param($r, $p, $f, $d) ($r -replace '"DWord"', '"String"'), $p, $f, $d }; Message = '*value type*' }
        @{ Case = 'another module version'; Edit = { param($r, $p, $f, $d) ($r -replace '2\.12\.0\.0', '2.11.0.0'), $p, $f, $d }; Message = '*module*' }
        @{ Case = 'Ensure Absent'; Edit = { param($r, $p, $f, $d) ($r -replace '"Present"', '"Absent"'), $p, $f, $d }; Message = '*Ensure*' }
        @{ Case = 'a per-user policy file'; Edit = { param($r, $p, $f, $d) $r, ($p -replace 'ComputerConfiguration', 'UserConfiguration'), $f, $d }; Message = '*TargetType*' }
        @{ Case = 'a DependsOn property'; Edit = { param($r, $p, $f, $d) ($r -replace ' Force = True;', ' DependsOn = {"[Script]x"};'), $p, $f, $d }; Message = '*DependsOn*' }
        @{ Case = 'an unquoted value'; Edit = { param($r, $p, $f, $d) ($r -replace '"DWord"', 'DWord'), $p, $f, $d }; Message = '*not a quoted string*' }
        @{ Case = 'a ResourceID array'; Edit = { param($r, $p, $f, $d) ($r -replace 'ResourceID = ("[^"]*");', 'ResourceID = {$1};'), $p, $f, $d }; Message = '*not a quoted string*' }
        @{ Case = 'a SourceInfo reference'; Edit = { param($r, $p, $f, $d) ($r -replace 'SourceInfo = "[^"]*";', 'SourceInfo = $X1ref;'), $p, $f, $d }; Message = '*not a quoted string*' }
        @{ Case = 'Force that is not a boolean'; Edit = { param($r, $p, $f, $d) ($r -replace 'Force = True', 'Force = "True"'), $p, $f, $d }; Message = '*Force*' }
        @{ Case = 'another ConfigurationName'; Edit = { param($r, $p, $f, $d) ($r -replace '"StigAuditConfiguration"', '"Other"'), $p, $f, $d }; Message = '*ConfigurationName*' }
        @{ Case = 'a duplicate alias'; Edit = { param($r, $p, $f, $d) $r, ($p -replace 'MSFT_RegistryPolicyFile1ref', 'MSFT_RegistryResource1ref'), $f, $d }; Message = '*alias*twice*' }
        @{ Case = 'a missing selected sub-rule'; Edit = { param($r, $p, $f, $d) $r, $f, $d }; Message = '*no resource for selected sub-rule V-200.a*' }
        @{ Case = 'a duplicate ResourceID'; Edit = { param($r, $p, $f, $d) $r, ($r -replace 'Resource1ref', 'Resource2ref'), $p, $f, $d }; Message = '*ResourceID*twice*' }
        @{ Case = 'the same target under another ResourceID'; Edit = { param($r, $p, $f, $d) $r, ($r -replace 'SRG-OS-1', 'SRG-OS-9' -replace 'Resource1ref', 'Resource2ref'), $p, $f, $d }; Message = '*sets*twice*' }
        @{ Case = 'no configuration document'; Edit = { param($r, $p, $f, $d) $r, $p, $f }; Message = '*no configuration document*' }
        @{ Case = 'two configuration documents'; Edit = { param($r, $p, $f, $d) $r, $p, $f, $d, $d }; Message = '*unexpected configuration document*' }
        @{ Case = 'an extra configuration document property'; Edit = { param($r, $p, $f, $d) $r, $p, $f, ($d -replace 'Version="2\.0\.0";', 'Version="2.0.0"; Evil="x";') }; Message = '*unexpected configuration document*' }
        @{ Case = 'no RefreshRegistryPolicy for a policy file rule'; Edit = { param($r, $p, $f, $d) $r, $p, $d }; Message = '*no RefreshRegistryPolicy*' }
        @{ Case = 'a RefreshRegistryPolicy DependsOn'; Edit = { param($r, $p, $f, $d) $r, $p, ($f -replace 'IsSingleInstance', 'DependsOn = {"[Script]x"}; IsSingleInstance'), $d }; Message = '*RefreshRegistryPolicy*unexpected*' }
        @{ Case = 'a RefreshRegistryPolicy that is not single instance'; Edit = { param($r, $p, $f, $d) $r, $p, ($f -replace '"Yes"', '"No"'), $d }; Message = '*RefreshRegistryPolicy*unexpected*' }
    ) {
        $mof = New-TestMof -Instance @(& $Edit $script:Registry $script:PolicyFile $script:Refresh $script:Document)
        { Get-StigReducedMof -Text $mof -Changes (Get-TestChange -RuleId 'V-100', 'V-200') -SelectedRuleId 'V-100', 'V-200' } | Should -Throw $Message
    }
    It 'refuses a Registry resource for a sub-rule that PowerSTIG data lists as RegistryPolicyFile' {
        $changes = @(Get-TestChange -RuleId 'V-100'); $changes[0].ResourceName = 'RegistryPolicyFile'
        { Get-StigReducedMof -Text (New-TestMof -Instance $script:Registry, $script:Document) -Changes $changes -SelectedRuleId 'V-100' } | Should -Throw '*resource type*'
    }
    It 'refuses a reduced MOF that keeps a different set on the second check' {
        $script:SelectCalls = 0
        Mock Select-StigMofInstance { $script:SelectCalls++; [pscustomobject]@{ Kept = @(@($Instances)[0..(2 - $script:SelectCalls)]); Dropped = @() } }
        { Get-StigReducedMof -Text (New-TestMof -Instance $script:Registry, $script:Document) -Changes (Get-TestChange -RuleId 'V-100') -SelectedRuleId 'V-100' } | Should -Throw '*second check*'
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
    It 'loads modules with WhatIfPreference off under a global -WhatIf, then restores it for ShouldProcess' {
        Mock Import-Module { $script:ImportWhatIf = $global:WhatIfPreference }
        $previous = $global:WhatIfPreference
        try {
            $global:WhatIfPreference = $true
            $result = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Confirm:$false
            $after = $global:WhatIfPreference
        } finally { $global:WhatIfPreference = $previous }
        $script:ImportWhatIf | Should -BeFalse
        $after | Should -BeTrue
        $result.Compiled | Should -BeFalse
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

    Context 'applying with -Apply' {
        BeforeEach {
            $script:BackupPath = Join-Path -Path $TestDrive -ChildPath ('stig-backup-' + [guid]::NewGuid().ToString('N') + '.json')
            Mock Get-StigRegistryValue { [pscustomobject]@{ Exists = $true; ValueType = 'DWord'; ValueData = 0 } }
            Mock Get-DscConfigurationStatus { @() }
            Mock Test-StigExistingDscDocument { $false }
            Mock Test-StigDscDocumentPresent { $false }
            Mock New-DscChecksum { }
            Mock Start-DscConfiguration { }
            Mock Remove-DscConfigurationDocument { }
            $script:TestDscCalls = 0
            Mock Test-DscConfiguration {
                $script:TestDscCalls++
                if ($script:TestDscCalls -eq 1) {
                    [pscustomobject]@{ ResourcesInDesiredState = @(); ResourcesNotInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }) }
                } else {
                    [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = @() }
                }
            }
        }
        It 'backs up, applies once, cleans up the documents and reports the change' {
            $result = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false

            $result.Applied | Should -BeTrue
            $result.Compiled | Should -BeTrue
            $result.Changed | Should -Be @('V-100')
            $result.Failed | Should -Be @()
            $result.NeedsRestart | Should -BeFalse
            $result.BackupPath | Should -Be $script:BackupPath
            @($result.AppliedChanges).Count | Should -Be 1
            $result.AppliedChanges[0].Before | Should -Be 'Failed'
            $result.AppliedChanges[0].After | Should -Be 'Passed'
            Should -Invoke Start-DscConfiguration -Times 1 -Exactly -ParameterFilter { $Wait -and "$Path" -eq $script:TempDirectory }
            # The real Windows cmdlet exposes -Stage as a generated enum type; its string may carry
            # spaces around the comma-separated stages, unlike the array accepted by the Unix stub.
            Should -Invoke Remove-DscConfigurationDocument -Times 1 -Exactly -ParameterFilter { (((@($Stage) | ForEach-Object { [string]$_ }) -join ',') -replace '\s', '') -eq 'Current,Pending,Previous' }
            Should -Invoke New-DscChecksum -Times 1 -Exactly
            Should -Invoke Test-DscConfiguration -Times 2 -Exactly
            Test-Path -LiteralPath $script:TempDirectory | Should -BeFalse
        }
        It 'uses pre-apply compliance rather than a stale saved audit result for Before and Changed' {
            $report = New-TestReport
            $row = @($report.Results | Where-Object { $_.Id -eq 'V-100' })[0]
            $row.Result = 'Passed'
            [System.IO.File]::WriteAllText($script:AuditPath, ($report | ConvertTo-Json -Depth 5))

            $result = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false

            $result.AppliedChanges[0].Before | Should -Be 'Failed'
            $result.AppliedChanges[0].After | Should -Be 'Passed'
            $result.Changed | Should -Be @('V-100')
        }
        It 'does not report a change when the setting was already compliant before applying' {
            Mock Test-DscConfiguration { [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = @() } }

            $result = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false

            $result.AppliedChanges[0].Before | Should -Be 'Passed'
            $result.AppliedChanges[0].After | Should -Be 'Passed'
            $result.Changed | Should -Be @()
        }
        It 'still removes DSC documents when the post-apply re-audit throws' {
            $script:ReauditCalls = 0
            Mock Test-DscConfiguration {
                $script:ReauditCalls++
                if ($script:ReauditCalls -eq 1) {
                    return [pscustomobject]@{ ResourcesInDesiredState = @(); ResourcesNotInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }) }
                }
                throw 'reaudit boom'
            }

            { Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false } | Should -Throw '*reaudit boom*'
            Should -Invoke Start-DscConfiguration -Times 1 -Exactly
            Should -Invoke Remove-DscConfigurationDocument -Times 1 -Exactly
        }
        It 'handles null DSC result resource lists before and after applying' {
            $script:DscNullCalls = 0
            Mock Test-DscConfiguration {
                $script:DscNullCalls++
                if ($script:DscNullCalls -eq 1) {
                    [pscustomobject]@{ ResourcesInDesiredState = $null; ResourcesNotInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }) }
                } else {
                    [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = $null }
                }
            }

            $result = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false

            $result.Applied | Should -BeTrue
            $result.AppliedChanges[0].Before | Should -Be 'Failed'
            $result.AppliedChanges[0].After | Should -Be 'Passed'
            $result.Changed | Should -Be @('V-100')
        }
        It 'reports a cleanup failure with the backup path instead of returning success' {
            Mock Remove-DscConfigurationDocument { throw 'cleanup boom' }

            { Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false } | Should -Throw "*removing the DSC configuration documents failed: cleanup boom*backup is at '$($script:BackupPath)'*"
            Should -Invoke Start-DscConfiguration -Times 1 -Exactly
            Should -Invoke Test-DscConfiguration -Times 2 -Exactly
        }
        It 'fails when DSC documents remain after cleanup' {
            Mock Test-StigDscDocumentPresent { $true }

            { Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false } | Should -Throw "*still present after removal*backup is at '$($script:BackupPath)'*"
        }
        It 'reports apply and cleanup failures together with the backup path' {
            Mock Start-DscConfiguration { throw 'apply boom' }
            Mock Remove-DscConfigurationDocument { throw 'cleanup boom' }

            { Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false } | Should -Throw "*apply boom*also failed: cleanup boom*backup at '$($script:BackupPath)'*"
        }
        It 'writes the reduced MOF back in the compiler encoding before checksumming: <Case>' -ForEach @(
            @{ Case = 'UTF-16 LE'; Encoding = [System.Text.Encoding]::Unicode }
            @{ Case = 'UTF-8 with BOM'; Encoding = (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true) }
            @{ Case = 'UTF-8 without BOM'; Encoding = (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false) }
        ) {
            $script:MofBytes = $null
            Mock Test-DscConfiguration { [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = @() } }
            # New-DscChecksum runs right after the reduced MOF is written, so it sees those bytes.
            Mock New-DscChecksum { $script:MofBytes = [System.IO.File]::ReadAllBytes($Path) }
            $mofPath = Join-Path -Path $script:TempDirectory -ChildPath 'localhost.mof'
            [System.IO.File]::WriteAllText($mofPath, (New-TestMof -Instance $script:SkipScript, $script:Registry, $script:Refresh, $script:Document), $Encoding)

            $result = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false

            $expected = @($Encoding.GetPreamble()) + @($Encoding.GetBytes($result.MofText))
            $script:MofBytes | Should -Be $expected
        }
        It 'writes a backup that records every chosen sub-rule before applying' {
            $mofPath = Join-Path -Path $script:TempDirectory -ChildPath 'localhost.mof'
            [System.IO.File]::WriteAllText($mofPath, (New-TestMof -Instance $script:SkipScript, $script:Registry, $script:PolicyFile, $script:Refresh, $script:Document), [System.Text.Encoding]::Unicode)
            Mock Test-DscConfiguration { [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }, [pscustomobject]@{ ResourceId = '[RegistryPolicyFile][V-200.a][high][SRG-OS-2]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = @() } }

            $result = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100', 'V-200' -Apply -BackupPath $script:BackupPath -Confirm:$false

            $backup = Get-Content -LiteralPath $script:BackupPath -Raw | ConvertFrom-Json
            $backup.Tool | Should -Be 'Set-DisaStigSettings'
            @($backup.Values).Count | Should -Be 2
            @($backup.Values.SubRuleId) | Should -Be @('V-100', 'V-200.a')
            $backup.Values[0].Existed | Should -BeTrue
            $backup.Values[0].Key | Should -Be 'HKEY_LOCAL_MACHINE\SOFTWARE\Test'
            Should -Invoke Get-StigRegistryValue -Times 2 -Exactly
        }
        It 'stops before applying when reading the current values for the backup fails' {
            Mock Get-StigRegistryValue { throw 'registry read failed' }

            { Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false } | Should -Throw '*registry read failed*'
            Should -Invoke Start-DscConfiguration -Times 0 -Exactly
            Should -Invoke Remove-DscConfigurationDocument -Times 0 -Exactly
            Test-Path -LiteralPath $script:BackupPath -PathType Leaf | Should -BeFalse
        }
        It 'stops before applying when the written backup cannot be read back' {
            Mock Test-DscConfiguration { [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = @() } }
            Mock Get-Content -ParameterFilter { "$LiteralPath" -eq "$($script:BackupPath)" } { throw 'backup read-back failed' }

            { Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false } | Should -Throw '*could not be read back*'
            Should -Invoke Start-DscConfiguration -Times 0 -Exactly
        }
        It 'refuses an existing DSC configuration unless -ReplaceExistingDscConfiguration is given' {
            Mock Test-StigExistingDscDocument { $true }
            Mock Test-DscConfiguration { [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = @() } }

            { Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false } | Should -Throw '*already has an applied configuration*'
            Should -Invoke Start-DscConfiguration -Times 0 -Exactly
            Test-Path -LiteralPath $script:BackupPath -PathType Leaf | Should -BeFalse
        }
        It 'applies an existing DSC configuration when -ReplaceExistingDscConfiguration is given' {
            Mock Test-StigExistingDscDocument { $true }
            Mock Test-DscConfiguration { [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = @() } }

            $result = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -ReplaceExistingDscConfiguration -Confirm:$false

            $result.Applied | Should -BeTrue
            Should -Invoke Start-DscConfiguration -Times 1 -Exactly
        }
        It 'removes the DSC documents by default after a successful apply' {
            Mock Test-DscConfiguration { [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = @() } }

            $null = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false

            Should -Invoke Remove-DscConfigurationDocument -Times 1 -Exactly
        }
        It 'keeps the DSC configuration active with -Enforce after a successful apply' {
            Mock Test-DscConfiguration { [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = @() } }

            $null = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Enforce -Confirm:$false

            Should -Invoke Remove-DscConfigurationDocument -Times 0 -Exactly
        }
        It 'still removes the DSC documents with -Enforce when the apply throws' {
            Mock Test-DscConfiguration { [pscustomobject]@{ ResourcesInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }); ResourcesNotInDesiredState = @() } }
            Mock Start-DscConfiguration { throw 'apply boom' }

            { Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Enforce -Confirm:$false } | Should -Throw '*apply boom*'
            Should -Invoke Remove-DscConfigurationDocument -Times 1 -Exactly
        }
        It 'names the selected rules and the backup when the apply throws' {
            Mock Start-DscConfiguration { throw 'apply boom' }

            { Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false } | Should -Throw "*Applying the selected rules (V-100) failed*backup at '$($script:BackupPath)'*"
        }
        It 'reports a failed setting and a required restart' {
            Mock Test-DscConfiguration { [pscustomobject]@{ ResourcesInDesiredState = @(); ResourcesNotInDesiredState = @([pscustomobject]@{ ResourceId = '[Registry][V-100][high][SRG-OS-1]::[WindowsClient]Baseline' }) } }
            Mock Get-DscConfigurationStatus { [pscustomobject]@{ RebootRequested = $true } }

            $result = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -Confirm:$false

            $result.Changed | Should -Be @()
            $result.Failed | Should -Be @('V-100')
            $result.NeedsRestart | Should -BeTrue
            $result.AppliedChanges[0].After | Should -Be 'Failed'
        }
        It 'applies nothing under -WhatIf' {
            Mock Test-DscConfiguration { throw 'Test-DscConfiguration must not be called.' }

            $result = Set-StigSetting -AuditPath $script:AuditPath -RuleId 'V-100' -Apply -BackupPath $script:BackupPath -WhatIf

            $result.Applied | Should -BeFalse
            $result.Compiled | Should -BeFalse
            Should -Invoke Start-DscConfiguration -Times 0 -Exactly
            Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
            Test-Path -LiteralPath $script:BackupPath -PathType Leaf | Should -BeFalse
        }
    }

    Context 'RuleId from the pipeline' {
        BeforeAll {
            $script:HarnessPath = Join-Path -Path $TestDrive -ChildPath 'Set-DisaStigSettings.ps1'
            # The script cannot run on this OS because of its #Requires -PSEdition Desktop line,
            # so the tests run a copy without #Requires lines; everything else is the real script.
            [System.IO.File]::WriteAllText($script:HarnessPath, ([System.IO.File]::ReadAllText($script:ScriptPath) -replace '(?m)^#Requires[^\r\n]*\r?\n', ''))
            function New-TestRow {
                param([string]$Id, [hashtable]$Extra = @{})
                $row = [ordered]@{ Id = $Id; Name = "Rule $Id"; CurrentValue = '0'; RecommendedValue = '1'; Result = 'Failed'; Severity = 'medium'; Tool = 'PowerSTIG'; Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7' }
                foreach ($key in $Extra.Keys) { $row[$key] = $Extra[$key] }
                [pscustomobject]$row
            }
        }
        BeforeEach {
            $mofPath = Join-Path -Path $script:TempDirectory -ChildPath 'localhost.mof'
            [System.IO.File]::WriteAllText($mofPath, (New-TestMof -Instance $script:SkipScript, $script:Registry, $script:PolicyFile, $script:Refresh, $script:Document), [System.Text.Encoding]::Unicode)
            # The script runs in its own script scope, so the mock cannot read $script:TempDirectory.
            $compiled = "[pscustomobject]@{ MofPath = '$($mofPath -replace "'", "''")'; TempDirectory = '$($script:TempDirectory -replace "'", "''")' }"
            Mock Invoke-StigMofCompile -MockWith ([scriptblock]::Create($compiled))
        }
        It 'collects two piped rule ID strings into one plan with both rules' {
            $result = @('V-100', 'V-200' | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false)
            $result.Count | Should -Be 1
            $result[0].RuleIds | Should -Be @('V-100', 'V-200')
            $result[0].Changes.SubRuleId | Should -Be @('V-100', 'V-200.a')
            $result[0].Compiled | Should -BeTrue
            $result[0].KeptResourceIds.Count | Should -Be 3
            Should -Invoke Invoke-StigMofCompile -Times 1 -Exactly -ParameterFilter { ($SkipRule -join ',') -eq 'V-300,V-400' }
            Should -Invoke Write-Warning -Times 1 -Exactly
        }
        It 'collects two piped report rows, whatever else the rows carry, into one plan with both rules' {
            $rows = @((New-TestRow -Id 'V-100'), (New-TestRow -Id 'V-200'))
            $result = @($rows | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false)
            $result.Count | Should -Be 1
            $result[0].RuleIds | Should -Be @('V-100', 'V-200')
            Should -Invoke Invoke-StigMofCompile -Times 1 -Exactly -ParameterFilter { ($SkipRule -join ',') -eq 'V-300,V-400' }
        }
        It 'reads the Id of rows that ConvertFrom-Json made of a written report' {
            $report = New-TestReport
            $report.Results = @('V-100', 'V-200', 'V-300' | ForEach-Object { New-TestRow -Id $_ })
            $path = Join-Path -Path $TestDrive -ChildPath 'rows.json'
            [System.IO.File]::WriteAllText($path, ($report | ConvertTo-Json -Depth 5))
            $rows = @((Get-Content -LiteralPath $path -Raw | ConvertFrom-Json).Results | Where-Object { $_.Id -ne 'V-300' })
            $result = @($rows | & $script:HarnessPath -AuditPath $path -Confirm:$false)
            $result[0].RuleIds | Should -Be @('V-100', 'V-200')
        }
        It 'accepts objects with a RuleId property' {
            $result = @([pscustomobject]@{ RuleId = 'V-100' }, [pscustomobject]@{ RuleId = 'V-200' } | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false)
            $result[0].RuleIds | Should -Be @('V-100', 'V-200')
        }
        It 'binds no other parameter from the properties of a piped row' {
            $other = Join-Path -Path $TestDrive -ChildPath 'other.json'
            $rows = @((New-TestRow -Id 'V-100' -Extra @{ AuditPath = $other; WhatIf = $true; Confirm = $true; Verbose = $true }), (New-TestRow -Id 'V-200'))
            $result = @($rows | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false)
            $result[0].Compiled | Should -BeTrue
            Should -Invoke Invoke-StigMofCompile -Times 1 -Exactly
            Test-Path -LiteralPath $other | Should -BeFalse
        }
        It 'counts a piped rule ID once, whatever its case and how often it arrives' {
            $result = @('V-100', 'v-100', 'V-200', 'V-100' | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false)
            $result.Count | Should -Be 1
            $result[0].RuleIds | Should -Be @('V-100', 'V-200')
            $result[0].Changes.Count | Should -Be 2
            Should -Invoke Invoke-StigMofCompile -Times 1 -Exactly
        }
        It 'lists both rules and compiles nothing under -WhatIf' {
            $result = @('V-100', 'V-200' | & $script:HarnessPath -AuditPath $script:AuditPath -WhatIf)
            $result.Count | Should -Be 1
            $result[0].Compiled | Should -BeFalse
            $result[0].RuleIds | Should -Be @('V-100', 'V-200')
            Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
            Should -Invoke Write-Warning -Times 1 -Exactly
        }
        It 'selects nothing and compiles nothing when <Case>, with ErrorActionPreference <Preference>' -ForEach @(
            foreach ($preference in 'Continue', 'Stop') {
                @{ Preference = $preference; Case = 'the pipeline is empty'; Pipe = { @() | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false }; Message = '*No rule IDs arrived from the pipeline*' }
                @{ Preference = $preference; Case = 'a filtered report leaves no rows'; Pipe = { @((New-TestRow -Id 'V-100')) | Where-Object { $_.Id -eq 'none' } | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false }; Message = '*No rule IDs arrived from the pipeline*' }
                @{ Preference = $preference; Case = 'the pipeline is empty and -RuleId is given'; Pipe = { @() | & $script:HarnessPath -AuditPath $script:AuditPath -RuleId 'V-100' -Confirm:$false }; Message = '*No rule IDs arrived from the pipeline*' }
                @{ Preference = $preference; Case = 'only an empty array arrives'; Pipe = { , @() | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false }; Message = '*RuleId is empty*' }
                @{ Preference = $preference; Case = 'only a null arrives'; Pipe = { $null | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false }; Message = '*blank or null*' }
                @{ Preference = $preference; Case = 'only an empty string arrives'; Pipe = { '' | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false }; Message = '*blank or null*' }
                @{ Preference = $preference; Case = 'a blank string follows a good ID'; Pipe = { 'V-100', '   ', 'V-200' | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false }; Message = '*blank or null*' }
                @{ Preference = $preference; Case = 'a null follows a good ID'; Pipe = { 'V-100', $null, 'V-200' | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false }; Message = '*blank or null*' }
                @{ Preference = $preference; Case = 'a row has an empty Id'; Pipe = { (New-TestRow -Id 'V-100'), (New-TestRow -Id ''), (New-TestRow -Id 'V-200') | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false }; Message = '*blank or null*' }
                @{ Preference = $preference; Case = 'a row has a null Id'; Pipe = { (New-TestRow -Id 'V-100'), ([pscustomobject]@{ Id = $null }), (New-TestRow -Id 'V-200') | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false }; Message = '*blank or null*' }
                @{ Preference = $preference; Case = 'an object has neither an Id nor a RuleId property'; Pipe = { (New-TestRow -Id 'V-100'), ([pscustomobject]@{ Name = 'V-200' }) | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false }; Message = "*RuleId '@{Name=V-200}' is not a rule ID*" }
                @{ Preference = $preference; Case = 'only objects with neither property arrive'; Pipe = { [pscustomobject]@{ Result = 'Failed' } | & $script:HarnessPath -AuditPath $script:AuditPath -Confirm:$false }; Message = '*is not a rule ID*' }
                @{ Preference = $preference; Case = 'a rule ID is piped and -RuleId is given'; Pipe = { 'V-100' | & $script:HarnessPath -AuditPath $script:AuditPath -RuleId 'V-200' -Confirm:$false }; Message = $(if ($preference -eq 'Stop') { '*cannot be bound*' } else { '*No rule IDs arrived from the pipeline*' }) }
            }
        ) {
            $previous = $ErrorActionPreference
            try {
                $ErrorActionPreference = $Preference
                { $null = & $Pipe 2>$null } | Should -Throw $Message
            } finally { $ErrorActionPreference = $previous }
            Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
        }
        It 'keeps the non-pipeline result with -RuleId <Case>' -ForEach @(
            @{ Case = 'V-100, V-200'; RuleId = @('V-100', 'V-200') }
            @{ Case = 'v-200, v-100'; RuleId = @('v-200', 'v-100') }
        ) {
            $result = @(& $script:HarnessPath -AuditPath $script:AuditPath -RuleId $RuleId -Confirm:$false)
            $result.Count | Should -Be 1
            $result[0].RuleIds | Should -Be @($RuleId.ToUpperInvariant())
            $result[0].Compiled | Should -BeTrue
            Should -Invoke Invoke-StigMofCompile -Times 1 -Exactly -ParameterFilter { ($SkipRule -join ',') -eq 'V-300,V-400' }
        }
        It 'keeps the non-pipeline result with a single -RuleId' {
            [System.IO.File]::WriteAllText($mofPath, (New-TestMof -Instance $script:SkipScript, $script:Registry, $script:Document), [System.Text.Encoding]::Unicode)
            $result = @(& $script:HarnessPath -AuditPath $script:AuditPath -RuleId 'V-100' -Confirm:$false)
            $result.Count | Should -Be 1
            $result[0].RuleIds | Should -Be 'V-100'
            $result[0].Compiled | Should -BeTrue
            Should -Invoke Invoke-StigMofCompile -Times 1 -Exactly -ParameterFilter { ($SkipRule -join ',') -eq 'V-200,V-300,V-400' }
        }
        It 'keeps refusing -RuleId <Case> without pipeline input' -ForEach @(
            @{ Case = 'given twice'; RuleId = @('V-100', 'v-100'); Message = '*more than once*' }
            @{ Case = 'a blank string'; RuleId = @(''); Message = '*blank or null*' }
            @{ Case = 'a blank string after a good ID'; RuleId = @('V-100', ''); Message = '*blank or null*' }
            @{ Case = 'a null'; RuleId = $null; Message = '*blank or null*' }
            @{ Case = 'an empty array'; RuleId = @(); Message = '*RuleId is empty*' }
            @{ Case = 'a space'; RuleId = @(' '); Message = '*not a rule ID*' }
            @{ Case = 'a sub-rule ID'; RuleId = @('V-200.a'); Message = '*not a rule ID*' }
            @{ Case = 'an ID that is not in the report'; RuleId = @('V-999'); Message = '*not in the audit report*' }
        ) {
            { $null = & $script:HarnessPath -AuditPath $script:AuditPath -RuleId $RuleId -Confirm:$false } | Should -Throw $Message
            Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
        }
        It 'asks once for two piped rules, and the child process <Scenario> shows <Expected>' -ForEach @(
            @{ Scenario = 'confirm'; Mode = 'Confirm'; Answers = @('Y', 'N', 'N'); Pattern = 'UNREAD:2\b'; Expected = 1 }
            @{ Scenario = 'confirm'; Mode = 'Confirm'; Answers = @('Y', 'N', 'N'); Pattern = 'CALL:compile'; Expected = 1 }
            @{ Scenario = 'decline'; Mode = 'Confirm'; Answers = @('N', 'N', 'N'); Pattern = 'CALL:compile'; Expected = 0 }
            @{ Scenario = 'whatif'; Mode = 'WhatIf'; Answers = @(); Pattern = 'What if: Performing the operation'; Expected = 1 }
            @{ Scenario = 'whatif'; Mode = 'WhatIf'; Answers = @(); Pattern = 'CALL:compile'; Expected = 0 }
        ) {
            # A child process reads the answers from standard input, so the real prompt is used.
            # Windows writes the prompt to the console, not to the redirected output, so prompts are
            # counted by the answers left unread. The host has to read them: 5.1 buffers its input.
            $definition = Join-Path -Path $TestDrive -ChildPath 'definition.clixml'
            New-TestDefinition | Export-Clixml -LiteralPath $definition -Depth 6
            $child = Join-Path -Path $TestDrive -ChildPath 'pipeline-confirm.ps1'
            Set-Content -LiteralPath $child -Value @'
param($Script, $Audit, $Definition, $Mode)
foreach ($name in 'Test-StigAuditHost', 'Import-Module', 'Get-StigPowerStigModuleBase') { Set-Item -Path "function:$name" -Value { } }
function Get-StigMissingPrerequisite { @() }
function Resolve-StigAuditTarget { [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = '' } }
function Select-StigRelease { '2.7' }
function Resolve-StigAuditDomain { [pscustomobject]@{ DomainName = ''; ForestName = '' } }
function Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = ''; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; DomainRole = 1; OperatingSystemSKU = 4; PartOfDomain = $false; Domain = ''; CSName = 'HOST01' } }
function Get-StigDefinition { Import-Clixml -LiteralPath $Definition }
function Write-Warning { }
function Invoke-StigMofCompile { [Console]::Out.WriteLine('CALL:compile'); throw 'stop after compile' }
try {
    if ($Mode -eq 'WhatIf') { 'V-100', 'v-200', 'V-100' | & $Script -AuditPath $Audit -WhatIf | Out-Null } else { 'V-100', 'v-200', 'V-100' | & $Script -AuditPath $Audit -Confirm | Out-Null }
} catch { 'stopped' }
if ($Mode -eq 'Confirm') {
    $unread = 0
    while ($unread -lt 5 -and $Host.UI.ReadLine()) { $unread++ }
    "UNREAD:$unread"
}
'@
            $report = New-TestReport
            [System.IO.File]::WriteAllText($script:AuditPath, ($report | ConvertTo-Json -Depth 5))
            $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
            $output = @($Answers | & $shell -NoProfile -File $child $script:HarnessPath $script:AuditPath $definition $Mode) -join "`n"
            [regex]::Matches($output, $Pattern).Count | Should -Be $Expected
        }
        It 'still asks for a missing -RuleId and compiles nothing when nothing is piped and nothing can answer' {
            $child = Join-Path -Path $TestDrive -ChildPath 'pipeline-missing.ps1'
            Set-Content -LiteralPath $child -Value @'
param($Script, $Audit)
$ErrorActionPreference = 'Continue'
foreach ($name in 'Test-StigAuditHost', 'Import-Module', 'Get-StigPowerStigModuleBase', 'Resolve-StigAuditTarget', 'Select-StigRelease', 'Resolve-StigAuditDomain', 'Get-StigDefinition') { Set-Item -Path "function:$name" -Value { } }
function Get-StigMissingPrerequisite { @() }
function Invoke-StigMofCompile { [Console]::Out.WriteLine('CALL:compile') }
try { & $Script -AuditPath $Audit -Confirm:$false } catch { "CAUGHT: $($_.Exception.Message)" }
'@
            $ErrorActionPreference = 'Continue'
            $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
            $output = @(& $shell -NoProfile -NonInteractive -File $child $script:HarnessPath $script:AuditPath 2>&1) -join "`n"
            $output | Should -Match 'RuleId'
            $output | Should -Not -Match 'CALL:compile'
        }
    }
}

Describe 'Set-DisaStigSettings.ps1 apply refusals' {
    BeforeAll {
        $script:ApplyHarness = Join-Path -Path $TestDrive -ChildPath 'Set-DisaStigSettings-apply.ps1'
        # The script cannot run under PowerShell 7 because of its #Requires -PSEdition Desktop line,
        # so these tests run a copy without #Requires lines; everything else is the real script.
        [System.IO.File]::WriteAllText($script:ApplyHarness, ([System.IO.File]::ReadAllText($script:ScriptPath) -replace '(?m)^#Requires[^\r\n]*\r?\n', ''))
    }
    It 'refuses <Case> before any work, under <Preference>' -ForEach @(
        foreach ($preference in 'Stop', 'Continue') {
            @{ Preference = $preference; Case = '-Apply without -BackupPath'; Extra = @{ Apply = $true }; Message = '*-Apply needs -BackupPath*' }
            @{ Preference = $preference; Case = '-BackupPath without -Apply'; Extra = @{ BackupPath = 'C:\Temp\backup.json' }; Message = '*-BackupPath needs -Apply*' }
            @{ Preference = $preference; Case = '-ReplaceExistingDscConfiguration without -Apply'; Extra = @{ ReplaceExistingDscConfiguration = $true }; Message = '*-ReplaceExistingDscConfiguration needs -Apply*' }
            @{ Preference = $preference; Case = '-Enforce without -Apply'; Extra = @{ Enforce = $true }; Message = '*-Enforce needs -Apply*' }
        }
    ) {
        $given = @{ AuditPath = 'C:\Temp\stig-audit.json'; RuleId = 'V-100'; Confirm = $false }
        foreach ($key in $Extra.Keys) { $given[$key] = $Extra[$key] }
        $ErrorActionPreference = $Preference

        { & $script:ApplyHarness @given } | Should -Throw $Message
    }
    It 'stops a run at -Apply without -BackupPath under -ErrorAction SilentlyContinue outside a try' {
        $child = Join-Path -Path $TestDrive -ChildPath 'apply-refusal-child.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Script)
# The refusal runs before Import-Module DisaStig, so a missing CALL:import proves the end block stopped.
function global:Import-Module { [Console]::Out.WriteLine('CALL:import') }
& $Script -AuditPath 'C:\Temp\stig-audit.json' -RuleId 'V-100' -Apply -Confirm:$false -ErrorAction SilentlyContinue
'@
        $ErrorActionPreference = 'Continue'
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $output = @(& $shell -NoProfile -NonInteractive -File $child $script:ApplyHarness 2>&1) -join "`n"
        $output | Should -Match 'needs -BackupPath'
        $output | Should -Not -Match 'CALL:import'
    }
}

Describe 'Set-DisaStigSettings.ps1 on remote targets' {
    BeforeAll {
        # The script cannot run under PowerShell 7 because of its #Requires -PSEdition Desktop line,
        # so these tests run a copy without #Requires lines, with $PSScriptRoot fixed to the real
        # script folder so the repository modules resolve; everything else is the real script.
        $script:Harness = Join-Path -Path $TestDrive -ChildPath 'Set-DisaStigSettings-remote.ps1'
        $scriptFolder = (Split-Path -Parent $script:ScriptPath) -replace "'", "''"
        $text = [System.IO.File]::ReadAllText($script:ScriptPath) -replace '(?m)^#Requires[^\r\n]*\r?\n', ''
        [System.IO.File]::WriteAllText($script:Harness, $text.Replace('$PSScriptRoot', "'$scriptFolder'"))
        $script:RemoteTargetPath = Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1'
        Import-Module -Name $script:RemoteTargetPath -Force
        function New-TestSession {
            param($Connection)
            New-MockObject -Type System.Management.Automation.Runspaces.PSSession -Properties @{ Name = 'caller session'; Runspace = [pscustomobject]@{ ConnectionInfo = $Connection } }
        }
        function Get-TestWarning { param($Output) @($Output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] } | ForEach-Object { $_.Message }) }
        function Get-TestPlan { param($Output) @($Output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] }) }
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
        $compileFolder = Join-Path -Path $targetFolder -ChildPath 'compile'
        $null = New-Item -Path $compileFolder -ItemType Directory -Force
        $mofPath = Join-Path -Path $compileFolder -ChildPath 'localhost.mof'
        [System.IO.File]::WriteAllText($mofPath, (New-TestMof -Instance $script:SkipScript, $script:Registry, $script:Refresh, $script:Document), [System.Text.Encoding]::Unicode)
        $report = New-TestReport; $report.ComputerName = 'PC01'
        [System.IO.File]::WriteAllText((Join-Path -Path $targetFolder -ChildPath 'stig.json'), ($report | ConvertTo-Json -Depth 5))
        Mock New-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Get-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Remove-PSSession -ModuleName RemoteTarget {}
        # Runs the sent text here, as the target would, and returns its output as remoting does:
        # serialized at depth 1 (the remoting default) and given PSComputerName. DisaStig is already
        # imported in this session, so only the module names are kept. The target's D:\Audit folder
        # is $targetFolder here, so the paths work on any test host.
        Mock Invoke-Command -ModuleName RemoteTarget {
            foreach ($entry in $ArgumentList[0]) { $sentModules.Add($entry.Name) }
            $sentText.Add($ArgumentList[1])
            $sent = $ArgumentList[2][0]
            $sentArguments.Add($sent.Clone())
            if ("$($sent['AuditPath'])" -like 'D:\Audit\*') { $sent['AuditPath'] = Join-Path -Path $targetFolder -ChildPath $sent['AuditPath'].Substring(9) }
            $PSSenderInfo = 'a remote session'
            # The target's own preferences, its defaults, whatever the caller's are: a High-impact
            # script asks there unless -Confirm:$false arrives.
            $WarningPreference = 'Continue'
            Set-Variable -Name ConfirmPreference -Value 'High'
            try {
                $output = & ([scriptblock]::Create($ArgumentList[1])) -Arguments $sent
            } catch {
                # Invoke-Command reports a throw on the target as a RemoteException.
                throw (New-Object -TypeName System.Management.Automation.RemoteException -ArgumentList $_.Exception.Message)
            }
            foreach ($item in $output) {
                [System.Management.Automation.PSSerializer]::Deserialize([System.Management.Automation.PSSerializer]::Serialize($item, 1)) | Add-Member -NotePropertyName PSComputerName -NotePropertyValue 'PC01' -PassThru
            }
        }
        # Stand-ins for the target. Mocks are aliases, which win over the functions the sent text defines.
        Mock Test-StigAuditHost { }
        Mock Get-StigMissingPrerequisite { @() }
        Mock Import-Module -ParameterFilter { $Name -eq 'PowerSTIG' } { }
        Mock Get-StigPowerStigModuleBase { 'C:\Program Files\WindowsPowerShell\Modules\PowerSTIG\4.30.0' }
        Mock Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = 'Microsoft Windows 11 Enterprise'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; OperatingSystemSKU = 4; CSName = 'PC01'; DomainRole = 1; PartOfDomain = $false; Domain = 'WORKGROUP' } }
        Mock Resolve-StigAuditTarget { [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = ''; Benchmark = 'Windows 11 STIG' } }
        Mock Select-StigRelease { '2.7' }
        Mock Get-StigDefinition { New-TestDefinition }
        Mock Resolve-StigAuditDomain { [pscustomobject]@{ DomainName = ''; ForestName = '' } }
        Mock Invoke-StigMofCompile { [pscustomobject]@{ MofPath = $mofPath; TempDirectory = $compileFolder } }
        Mock Start-DscConfiguration { throw 'Start-DscConfiguration must not be called.' }
        $target = @{ ComputerName = 'PC01'; AuditPath = 'D:\Audit\stig.json'; RuleId = 'V-100' }
    }

    It 'compiles on the target with DisaStig sent by -Module, applies nothing and returns the whole plan under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference

        $output = @(& $script:Harness @target -Confirm:$false 3>&1)

        $sentModules | Should -BeExactly @('DisaStig')
        $sentArguments[0]['ErrorAction'] | Should -Be "$ErrorActionPreference"
        $sentArguments[0].ContainsKey('Confirm') | Should -BeTrue
        $sentArguments[0]['Confirm'] | Should -BeExactly $false
        $sentArguments[0]['WhatIf'] | Should -BeFalse
        $plans = @(Get-TestPlan -Output $output)
        $plans.Count | Should -Be 1
        # The plan comes back in the local shape after the depth 1 serialization: the Changes rows
        # are custom objects, so every property survives.
        $plans[0].PSComputerName | Should -Be 'PC01'
        $plans[0].ComputerName | Should -Be 'PC01'
        $plans[0].Compiled | Should -BeTrue
        @($plans[0].RuleIds) | Should -Be @('V-100')
        $change = @($plans[0].Changes)[0]
        @($change.PSObject.Properties.Name) | Should -Be @('RuleId', 'SubRuleId', 'ResourceName', 'Key', 'ValueName', 'ValueType', 'ValueData')
        $change.Key | Should -Be 'HKEY_LOCAL_MACHINE\SOFTWARE\Test'
        $change.ValueData | Should -Be '1'
        @($plans[0].KeptResourceIds) | Should -Be @('[Registry][V-100][medium][SRG-OS-1]::[WindowsClient]Baseline')
        @($plans[0].DroppedResourceIds).Count | Should -Be 2
        $plans[0].MofText | Should -BeOfType [string]
        $plans[0].MofText | Should -Match 'MSFT_RegistryResource'
        @(Get-TestWarning -Output $output)[-1] | Should -Match 'console access'
        Test-Path -LiteralPath $compileFolder | Should -BeFalse
        Should -Invoke Start-DscConfiguration -Times 0 -Exactly
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'sends every compile function the script defines, unchanged, and none of the local-only apply functions, then runs Set-StigSetting inside a try' {
        # This test file already defines the functions, so only the sent text shows a missing one.
        $null = & $script:Harness @target -Confirm:$false 3>$null

        $isFunction = { $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }
        $compileNames = @('Get-StigObjectValue', 'Read-StigAuditReport', 'Assert-StigReportHost', 'ConvertTo-StigRegistryTarget', 'Resolve-StigRuleSelection', 'Get-StigSkipRule', 'Get-StigCutOffWarning', 'ConvertFrom-StigMofString', 'ConvertFrom-StigMofText', 'Get-StigMofProperty', 'Assert-StigMofResourceProperty', 'Select-StigMofInstance', 'Get-StigReducedMof', 'Set-StigSetting')
        $local = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $expected = @($local.FindAll($isFunction, $false) | Where-Object { $compileNames -contains $_.Name } | ForEach-Object { "$($_.Name) $($_.Body)" })
        $sentAst = [scriptblock]::Create($sentText[0]).Ast
        $sentFunctions = @($sentAst.FindAll($isFunction, $false))
        $actual = @($sentFunctions | ForEach-Object { "$($_.Name) $($_.Body)" })
        @($sentFunctions.Name) | Should -BeExactly $compileNames
        $actual | Should -BeExactly $expected
        "$($sentAst.EndBlock.Statements[0])" | Should -BeExactly 'Set-StrictMode -Version 3.0'
        "$($sentAst.EndBlock.Statements[-1])" | Should -BeExactly 'try { Set-StigSetting @Arguments } catch { throw }'
    }

    It 'sends piped rule IDs and report rows to each target in one call' {
        $target.Remove('RuleId')

        $plans = @('V-100', [pscustomobject]@{ Id = 'v-200' }, [pscustomobject]@{ RuleId = 'V-100' } | & $script:Harness @target -WhatIf 3>$null)

        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly
        @($sentArguments[0]['RuleId']) | Should -Be @('V-100', 'v-200')
        $plans.Count | Should -Be 1
        @($plans[0].Changes.SubRuleId) | Should -Be @('V-100', 'V-200.a')
    }

    It 'passes -Credential, -Port, -UseSSL and -ThrottleLimit on to the WinRM connection' {
        # Not named $credential: a ParameterFilter would read that test variable when -Credential is missing.
        $stigAccount = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList 'stig-admin', (New-Object -TypeName System.Security.SecureString)

        $null = & $script:Harness @target -Confirm:$false -Credential $stigAccount -Port 5986 -UseSSL -ThrottleLimit 4 3>$null

        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey('Credential') -and $Credential.UserName -eq 'stig-admin' -and $Port -eq 5986 -and $UseSSL -and $ThrottleLimit -eq 4 }
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $ThrottleLimit -eq 4 }
    }

    It 'opens the WinRM session on <Expected> for <Case>' -ForEach @(
        @{ Case = 'no -ConfigurationName'; Given = @{}; Expected = 'Microsoft.PowerShell' }
        @{ Case = 'an explicit -ConfigurationName'; Given = @{ ConfigurationName = 'Stig.Settings' }; Expected = 'Stig.Settings' }
    ) {
        $null = & $script:Harness @target -Confirm:$false @Given 3>$null

        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $ConfigurationName -eq $Expected -and "$ComputerName" -eq 'PC01' }
    }

    It 'runs in a supplied WinRM session and leaves it open' {
        $session = New-TestSession -Connection (New-Object -TypeName System.Management.Automation.Runspaces.WSManConnectionInfo)

        $plans = @(& $script:Harness -Session $session -AuditPath 'D:\Audit\stig.json' -RuleId 'V-100' -Confirm:$false 3>$null)

        $plans.Count | Should -Be 1
        $plans[0].Compiled | Should -BeTrue
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { @($Session).Count -eq 1 -and $Session[0].Name -eq 'caller session' }
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'refuses <Case> before any session opens under <Preference>' -ForEach @(
        foreach ($preference in 'Stop', 'Continue') {
            @{ Preference = $preference; Case = 'an SSH session'; Session = 'SSH'; Extra = @{ Confirm = $false }; Expected = "*every session must be a WinRM session*Session 'caller session' uses*" }
            @{ Preference = $preference; Case = 'a relative -AuditPath'; Extra = @{ AuditPath = 'stig.json'; Confirm = $false }; Expected = '*-AuditPath must be a local full path on the target*' }
            @{ Preference = $preference; Case = 'a UNC -AuditPath'; Extra = @{ AuditPath = '\\server\share\stig.json'; WhatIf = $true }; Expected = '*-AuditPath must be a local full path on the target*' }
            @{ Preference = $preference; Case = 'a drive-relative -AuditPath'; Extra = @{ AuditPath = 'D:stig.json'; Confirm = $false }; Expected = '*-AuditPath must be a local full path on the target*' }
            @{ Preference = $preference; Case = 'no -Confirm:$false'; Extra = @{}; Expected = '*needs -Confirm:$false*remote session cannot show the confirmation prompt*' }
            @{ Preference = $preference; Case = '-Confirm'; Extra = @{ Confirm = $true }; Expected = '*needs -Confirm:$false*' }
        }
        @{ Preference = 'Continue'; Case = 'a session without a connection'; Session = 'None'; Extra = @{ Confirm = $false }; Expected = '*every session must be a WinRM session*' }
        @{ Preference = 'Continue'; Case = 'no -Confirm:$false at a $ConfirmPreference of None'; Extra = @{}; ConfirmPreference = 'None'; Expected = '*needs -Confirm:$false*' }
    ) {
        $given = $target.Clone()
        foreach ($key in $Extra.Keys) { $given[$key] = $Extra[$key] }
        if ($_.ContainsKey('Session')) {
            $connection = $null
            if ($Session -eq 'SSH') {
                # Windows PowerShell 5.1 has no SSH type; any connection that is not WinRM is refused the same way.
                $connection = [pscustomobject]@{ Transport = 'SSH' }
                if ('System.Management.Automation.Runspaces.SSHConnectionInfo' -as [type]) { $connection = New-Object -TypeName System.Management.Automation.Runspaces.SSHConnectionInfo -ArgumentList 'admin', 'srv01', '' }
            }
            $given.Remove('ComputerName')
            $given['Session'] = @((New-TestSession -Connection (New-Object -TypeName System.Management.Automation.Runspaces.WSManConnectionInfo)), (New-TestSession -Connection $connection))
        }
        $confirm = 'High'
        if ($_.ContainsKey('ConfirmPreference')) { $confirm = $_.ConfirmPreference }
        $ErrorActionPreference = $Preference

        # Pester's own Mock setup also honors ConfirmPreference, so it is set only in a child scope.
        { & { Set-Variable -Name ConfirmPreference -Value $confirm; & $script:Harness @given } } | Should -Throw $Expected
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'reports <Case> on the target before any work, under <Preference>' -ForEach @(
        @{ Case = 'PowerShell 7'; Preference = 'Stop'; Expected = '*requires Windows PowerShell 5.1 (Desktop edition)*' }
        @{ Case = 'PowerShell 7'; Preference = 'Continue'; Expected = '*requires Windows PowerShell 5.1 (Desktop edition)*' }
        @{ Case = '32-bit'; Preference = 'Continue'; Expected = '*requires 64-bit Windows PowerShell 5.1*' }
        @{ Case = 'missing PowerSTIG'; Preference = 'Stop'; Expected = '*Missing: PowerSTIG 4.30.0 (not installed)*' }
        @{ Case = 'missing PowerSTIG'; Preference = 'Continue'; Expected = '*Missing: PowerSTIG 4.30.0 (not installed)*' }
        @{ Case = 'a report from another computer'; Preference = 'Stop'; Expected = "*ComputerName is 'PC01', not this computer (PC02)*" }
        @{ Case = 'a report from another computer'; Preference = 'Continue'; Expected = "*ComputerName is 'PC01', not this computer (PC02)*" }
        # A preview refuses what a real run refuses: every check runs before the approval point.
        @{ Case = 'PowerShell 7'; Preference = 'Stop'; Expected = '*requires Windows PowerShell 5.1 (Desktop edition)*'; Approval = @{ WhatIf = $true } }
        @{ Case = 'missing PowerSTIG'; Preference = 'Continue'; Expected = '*Missing: PowerSTIG 4.30.0 (not installed)*'; Approval = @{ WhatIf = $true } }
        @{ Case = 'a report from another computer'; Preference = 'Stop'; Expected = "*ComputerName is 'PC01', not this computer (PC02)*"; Approval = @{ WhatIf = $true } }
    ) {
        $approval = @{ Confirm = $false }
        if ($_.ContainsKey('Approval')) { $approval = $_.Approval }
        switch ($Case) {
            'PowerShell 7' { Mock Test-StigAuditHost { & (Get-Module -Name DisaStig) { Test-StigAuditHost -Edition 'Core' -PSVersion '7.4.0' } } }
            '32-bit' { Mock Test-StigAuditHost { & (Get-Module -Name DisaStig) { Test-StigAuditHost -Edition 'Desktop' -PSVersion '5.1.19041.1' -Is64BitOperatingSystem $true -Is64BitProcess $false } } }
            'missing PowerSTIG' { Mock Get-StigMissingPrerequisite { @('PowerSTIG 4.30.0 (not installed)') } }
            default { Mock Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = 'x'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; OperatingSystemSKU = 4; CSName = 'PC02'; DomainRole = 1; PartOfDomain = $false; Domain = 'WORKGROUP' } } }
        }
        $ErrorActionPreference = $Preference

        if ($Preference -eq 'Stop') {
            { & $script:Harness @target @approval } | Should -Throw $Expected
        } else {
            $failures = $null
            $plans = @(& $script:Harness @target @approval -ErrorVariable failures 2>$null 3>$null)
            $plans.Count | Should -Be 0
            "$failures" | Should -BeLike $Expected
        }
        if ($Case -ne 'a report from another computer') { Should -Invoke Import-Module -Times 0 -Exactly -ParameterFilter { $Name -eq 'PowerSTIG' } }
        if ($Case -in 'PowerShell 7', '32-bit') { Should -Invoke Get-StigMissingPrerequisite -Times 0 -Exactly }
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
    }

    It 'asks for an administrator account on the target when the remote session is not elevated' {
        Mock Get-StigMissingPrerequisite { @('Administrator elevation (start PowerShell as administrator)') }

        { & $script:Harness @target -Confirm:$false -ErrorAction Stop } | Should -Throw "*Administrator elevation on $([Environment]::MachineName) (connect with an account that is an administrator on the target*"
    }

    It 'refuses -Apply with a remote target, opening no session and applying nothing' {
        # -Apply is a Local-only parameter, so combining it with a remote target fails parameter
        # binding before any session opens and before anything is applied.
        { & $script:Harness @target -Apply -Confirm:$false } | Should -Throw
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Start-DscConfiguration -Times 0 -Exactly
    }

    It 'sends -WhatIf, checks the target and returns the settings list with the warnings, compiling nothing, under <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $definition = New-TestDefinition
        $definition.Rules[0].SubRules[0].Properties.Key = 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WinRM\Service'
        Mock Get-StigDefinition { $definition }
        $ErrorActionPreference = $Preference

        $output = @(& $script:Harness @target -WhatIf 3>&1)

        $sentArguments[0]['WhatIf'] | Should -BeTrue
        $sentArguments[0]['Confirm'] | Should -BeFalse
        $plans = @(Get-TestPlan -Output $output)
        $plans.Count | Should -Be 1
        $plans[0].Compiled | Should -BeFalse
        $plans[0].MofText | Should -Be ''
        @($plans[0].Changes)[0].Key | Should -Match 'WinRM'
        $warnings = @(Get-TestWarning -Output $output)
        $warnings.Count | Should -Be 2
        $warnings[0] | Should -Match 'WinRM remote management'
        Should -Invoke Invoke-StigMofCompile -Times 0 -Exactly
    }

    It 'sends the caller''s warning preference <Action>, so the target''s own does not decide' -ForEach @(
        @{ Action = 'Continue'; Shown = 2 }
        @{ Action = 'SilentlyContinue'; Shown = 0 }
    ) {
        $definition = New-TestDefinition
        $definition.Rules[0].SubRules[0].Properties.Key = 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WinRM\Service'
        Mock Get-StigDefinition { $definition }

        $output = @(& $script:Harness @target -WhatIf -WarningAction $Action 3>&1)

        $sentArguments[0]['WarningAction'] | Should -Be $Action
        @(Get-TestWarning -Output $output).Count | Should -Be $Shown
    }

    It 'sends -Verbose only when the caller asked' {
        $null = & $script:Harness @target -WhatIf -Verbose 3>$null 4>$null
        $null = & $script:Harness @target -WhatIf 3>$null

        $sentArguments[0]['Verbose'] | Should -BeTrue
        $sentArguments[1].ContainsKey('Verbose') | Should -BeFalse
    }

    It 'keeps -AuditPath and -RuleId at positions 0 and 1, and RuleId pipeline input, in every parameter set' {
        $command = Get-Command -Name $script:Harness
        @($command.ParameterSets.Name | Sort-Object) | Should -Be @('ComputerName', 'Local', 'Session')
        $common = @([System.Management.Automation.Cmdlet]::CommonParameters) + @([System.Management.Automation.Cmdlet]::OptionalCommonParameters)
        $expectedNames = @{
            Local = 'Apply', 'AuditPath', 'BackupPath', 'Enforce', 'ReplaceExistingDscConfiguration', 'RuleId'
            ComputerName = 'AuditPath', 'ComputerName', 'ConfigurationName', 'Credential', 'Port', 'RuleId', 'ThrottleLimit', 'UseSSL'
            Session = 'AuditPath', 'RuleId', 'Session', 'ThrottleLimit'
        }
        foreach ($set in $command.ParameterSets) {
            @($set.Parameters.Name | Where-Object { $common -notcontains $_ } | Sort-Object) | Should -Be $expectedNames[$set.Name] -Because "the $($set.Name) set"
            ($set.Parameters | Where-Object { $_.Name -eq 'AuditPath' }).Position | Should -Be 0 -Because "AuditPath in the $($set.Name) set"
            $ruleId = $set.Parameters | Where-Object { $_.Name -eq 'RuleId' }
            $ruleId.Position | Should -Be 1 -Because "RuleId in the $($set.Name) set"
            $ruleId.ValueFromPipeline -and $ruleId.ValueFromPipelineByPropertyName | Should -BeTrue -Because "RuleId in the $($set.Name) set"
        }
    }

    It 'still compiles on this computer in this process, importing DisaStig itself, with no target parameter' {
        # The script imports DisaStig itself on the local path; this file's import must not hide that.
        Remove-Module -Name DisaStig -Force

        $plans = @(& $script:Harness (Join-Path -Path $targetFolder -ChildPath 'stig.json') 'V-100' -Confirm:$false 3>$null)

        @(Get-Module -Name DisaStig).Count | Should -Be 1
        $plans.Count | Should -Be 1
        $plans[0].Compiled | Should -BeTrue
        @($plans[0].Changes)[0].GetType().FullName | Should -Be 'System.Management.Automation.PSCustomObject'
        $plans[0].PSObject.Properties.Name | Should -Not -Contain 'PSComputerName'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'in a child process, <Case>' -ForEach @(
        @{ Case = 'opens no session for a refused run, and a target stops at a failed check, under -ErrorAction SilentlyContinue outside a try'; Mode = 'Silent' }
        @{ Case = 'stops a local run at a failed check under -ErrorAction SilentlyContinue outside a try'; Mode = 'LocalSilent' }
        @{ Case = 'opens no session when a blank rule ID is piped between good ones, under -ErrorAction SilentlyContinue outside a try'; Mode = 'PipedBlank' }
        @{ Case = 'compiles nothing locally when a null rule ID is piped between good ones, under -ErrorAction SilentlyContinue outside a try'; Mode = 'LocalPipedBlank' }
        @{ Case = 'compiles nothing locally when an empty pipeline arrives, under -ErrorAction SilentlyContinue outside a try'; Mode = 'LocalPipedNone' }
    ) {
        # Pester runs each test inside a try, where any throw stops; a child process runs the script
        # at its top level. The session cmdlets are replaced inside RemoteTarget there, and the sent
        # text runs in that process as the target would.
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
        $sent['AuditPath'] = Join-Path -Path $Folder -ChildPath 'stig.json'
        $script:sent = @($ArgumentList[1], $sent)
        if ($script:capture) { return }
        & ([scriptblock]::Create($ArgumentList[1])) -Arguments $sent
    }
} $Folder
function global:Test-StigAuditHost { }
$global:StandInMissing = @()
function global:Get-StigMissingPrerequisite { $global:StandInMissing }
# RemoteTarget is already imported above, so only the PowerSTIG import is marked, and DisaStig is
# replaced: this computer is OTHER-HOST, so the report fails the cross-host check that follows the
# checks' try/finally. Resolve-StigAuditDomain is the first call after the approval point; it marks
# a run that went on past a failed check.
function global:Import-Module { [CmdletBinding()] param($Name, $RequiredVersion) if ("$Name" -eq 'PowerSTIG') { [Console]::Out.WriteLine('CALL:import') } }
function global:Get-StigPowerStigModuleBase { 'C:\fake\PowerSTIG\4.30.0' }
function global:Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = 'Microsoft Windows 11 Enterprise'; Version = '10.0.26100'; BuildNumber = 26100; ProductType = 1; OperatingSystemSKU = 4; CSName = 'OTHER-HOST'; DomainRole = 1; PartOfDomain = $false; Domain = 'WORKGROUP' } }
function global:Resolve-StigAuditTarget { [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = '' } }
function global:Select-StigRelease { '2.7' }
function global:Get-StigDefinition { [pscustomobject]@{ Benchmark = 'Windows 11 STIG'; BenchmarkVersion = 'V2R7'; Rules = @() } }
function global:Resolve-StigAuditDomain { [Console]::Out.WriteLine('CALL:afterapproval'); throw 'stop after the approval' }
$target = @{ ComputerName = 'PC01'; AuditPath = 'D:\Audit\stig.json'; RuleId = 'V-100'; Confirm = $false }
if ($Mode -eq 'PipedBlank') {
    # A blank string reaches the per-ID check; the local case below pipes a null Id, which the
    # check before it refuses.
    'V-100', '   ', 'V-200' | & $ScriptPath -ComputerName 'PC01' -AuditPath 'D:\Audit\stig.json' -Confirm:$false -ErrorAction SilentlyContinue
    "LOG:$(& $m { $script:log -join ',' })|$(if ($Error.Count -gt 0) { $Error[0].Exception.Message })"
    return
}
if ($Mode -eq 'LocalPipedNone') {
    @() | & $ScriptPath -AuditPath (Join-Path -Path $Folder -ChildPath 'stig.json') -Confirm:$false -ErrorAction SilentlyContinue
    return
}
if ($Mode -eq 'LocalPipedBlank') {
    'V-100', [pscustomobject]@{ Id = $null }, 'V-200' | & $ScriptPath -AuditPath (Join-Path -Path $Folder -ChildPath 'stig.json') -Confirm:$false -ErrorAction SilentlyContinue
    return
}
if ($Mode -eq 'LocalSilent') {
    & $ScriptPath -AuditPath (Join-Path -Path $Folder -ChildPath 'stig.json') -RuleId 'V-100' -Confirm:$false -ErrorAction SilentlyContinue
    return
}
foreach ($case in @(@{ AuditPath = 'rel.json' }, @{ Confirm = $null }, @{})) {
    $Error.Clear()
    $given = $target.Clone()
    foreach ($key in $case.Keys) { if ($null -eq $case[$key]) { $given.Remove($key) } else { $given[$key] = $case[$key] } }
    & $ScriptPath @given -ErrorAction SilentlyContinue
    $message = if ($Error.Count -gt 0) { $Error[-1].Exception.Message } else { '' }
    "LOG:$(& $m { $script:log -join ','; $script:log.Clear() })|$message"
}
# A target whose check fails must stop there even when the caller silences errors. Here the
# helper's own try would hide a missing one in the sent text, so that text runs as a target runs
# it: at the top level of its own process, outside any try. The check that fails is the
# cross-host one, after the checks' own try/finally, where only the guard stops the run.
& $m { $script:capture = $true }
& $ScriptPath @target -ErrorAction SilentlyContinue
$probe, $sent = & $m { $script:sent }
$PSSenderInfo = 'a remote session'
& ([scriptblock]::Create($probe)) -Arguments $sent
'@
        $ErrorActionPreference = 'Continue'
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName

        $output = @(& $shell -NoProfile -NonInteractive -File $child $script:Harness $script:RemoteTargetPath $Mode $targetFolder 2>$null 3>$null) -join "`n"

        switch ($Mode) {
            'Silent' {
                $lines = @([regex]::Matches($output, '(?m)^LOG:.*$') | ForEach-Object { $_.Value })
                $lines.Count | Should -Be 3
                $lines[0] | Should -BeLike 'LOG:|*-AuditPath must be a local full path*'
                $lines[1] | Should -BeLike 'LOG:|*needs -Confirm:$false*'
                $lines[2] | Should -BeLike 'LOG:New-PSSession,Invoke-Command|*'
                # The valid run and the top-level target run both pass the checks' try/finally (the
                # PowerSTIG import), fail the cross-host check, and stop there.
                [regex]::Matches($output, 'CALL:import').Count | Should -Be 2
                $output | Should -Not -Match 'CALL:afterapproval'
            }
            'PipedBlank' {
                # The refusal comes before the end block, so no session is opened for the good IDs.
                $output | Should -Match '(?m)^LOG:\|.*blank or null'
                $output | Should -Not -Match 'CALL:import'
            }
            'LocalPipedBlank' {
                $output | Should -Not -Match 'CALL:import'
            }
            'LocalPipedNone' {
                $output | Should -Not -Match 'CALL:import'
            }
            default {
                $output | Should -Match 'CALL:import'
                $output | Should -Not -Match 'CALL:afterapproval'
            }
        }
    }
}
