#Requires -Version 5.1
#Requires -PSEdition Desktop

<#
.SYNOPSIS
    Checks chosen DISA STIG registry rules against an audit report and compiles a reduced PowerSTIG
    configuration for them. This release changes no settings.
.DESCRIPTION
    Reads a JSON report from Invoke-PowerStigAudit.ps1 and the rule IDs to set, then checks the
    report against the local computer: schema 1, PowerSTIG 4.30.0, the same computer name, OS
    version, OS build, benchmark and benchmark version. Each rule must be in the report, automated,
    not a duplicate of another rule, with no skipped sub-rule, and every sub-rule must be a
    PowerSTIG Registry or RegistryPolicyFile setting that writes a String or DWord value under
    HKEY_LOCAL_MACHINE with Ensure Present, a value name and value data. A rule that shares its key
    and value name with any other registry rule is refused. A rule listed twice in the report is
    refused. Any failed check stops the script before anything is compiled.

    The script then prints a warning for each setting that can cut off remote access (WinRM, Remote
    Desktop, network logon, the firewall, UAC remote token filtering, remote RPC or hardened UNC
    paths), asks for confirmation once, and compiles the PowerSTIG baseline with every other rule
    given to SkipRule. PowerSTIG skips a rule whose full ID, or the part before the dot, is in
    SkipRule; it never matches by prefix, so V-2532 does not skip V-253291. The script reads the
    compiled MOF and keeps only the selected Registry and RegistryPolicyFile resources and the
    configuration document. PowerSTIG always adds a RefreshRegistryPolicy resource, which runs
    gpupdate /force after a RegistryPolicyFile change; it is kept only when a RegistryPolicyFile
    rule is selected. The script drops PowerSTIG skip resources of unselected rules and stops on any
    other resource, on a value that differs from the STIG data, or on a missing selected sub-rule.
    The reduced MOF is parsed and checked again, and returned as text with the list of settings.

    This release compiles and inspects only. It never calls Start-DscConfiguration and writes
    nothing outside the temp folder, which it removes. Applying the reduced MOF, saving a backup of
    the current values and auditing again come in a later release.
.PARAMETER AuditPath
    Path of the JSON report that Invoke-PowerStigAudit.ps1 wrote on this computer.
.PARAMETER RuleId
    One or more STIG rule IDs to set, such as V-253291. Sub-rule IDs such as V-253260.a are refused;
    give the rule ID and all of its sub-rules are included. Accepts pipeline input by value and by
    property name (Id or RuleId), so rows of an Invoke-PowerStigAudit.ps1 report can be piped in.
    Piped IDs are collected first, a duplicate is counted once, and the check, the single
    confirmation, the compile and the result cover all of them together. Without pipeline input a
    rule ID given twice is refused. If something is piped but no rule ID arrives (an empty
    pipeline), or any ID is blank or null, the script stops with an error and selects nothing; it
    never falls back to other rules. An object with neither property is refused when its text is
    not a rule ID. Do not combine piped IDs with -RuleId.
.INPUTS
    System.String
    Rule IDs, or objects with an Id or RuleId property such as the Results rows of an
    Invoke-PowerStigAudit.ps1 report.
.EXAMPLE
    .\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291 -WhatIf

    Checks the rule against the report and the computer, and lists the settings without compiling.
.EXAMPLE
    $plan = .\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291, V-253260
    $plan.Changes | Format-Table

    Compiles the reduced configuration after one confirmation and lists the settings it holds.
.EXAMPLE
    $report = Get-Content -LiteralPath C:\Temp\stig-audit.json -Raw | ConvertFrom-Json
    $report.Results | Where-Object { $_.Id -in 'V-253291', 'V-253260' } |
        .\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -WhatIf

    Pipes two report rows in. Both rules are checked and listed together, with one confirmation.
.NOTES
    Windows PowerShell 5.1 (Desktop edition, 64-bit) only, elevated, with the same PowerSTIG 4.30.0
    prerequisites as Invoke-PowerStigAudit.ps1. Run the audit first on the same computer.

    Group Policy can undo these settings. A RegistryPolicyFile rule writes the local policy file
    (Registry.pol); a domain Group Policy Object that sets the same value wins at the next Group
    Policy refresh, and a Registry rule under a Policies key can be overwritten the same way. Change
    the Group Policy Object instead when one manages the setting.

    A setting that blocks remote access can lock you out. Keep local console access, such as a
    hypervisor console or an out-of-band management port, when you apply settings later.

    Not standalone: the script imports this repository's DisaStig module from
    ../../Modules/DisaStig relative to the script, so copy that folder with it.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Set-DisaStigSettings/
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory = $true)]
    [string]$AuditPath,
    # The Allow attributes let a blank or null piped ID reach the process block, which stops with
    # an error; otherwise the binder drops that record with a non-terminating error and the
    # script goes on with the other IDs.
    [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
    [Alias('Id')]
    [AllowNull()]
    [AllowEmptyString()]
    [AllowEmptyCollection()]
    [string[]]$RuleId
)
begin {
    Set-StrictMode -Version 3.0
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/DisaStig/DisaStig.psd1') -ErrorAction Stop
    function Get-StigObjectValue {
        param($InputObject, [string]$Name)
        if ($null -eq $InputObject) { return $null }
        $property = $InputObject.PSObject.Properties[$Name]
        if ($null -eq $property) { return $null }
        return $property.Value
    }
    function Read-StigAuditReport {
        param([string]$Path)
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Audit report was not found: $Path" }
        try { $report = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop } catch { throw "Audit report is not valid JSON: $Path. $($_.Exception.Message)" }
        $expected = [ordered]@{ SchemaVersion = '1'; Tool = 'PowerSTIG'; ToolVersion = '4.30.0' }
        foreach ($name in $expected.Keys) {
            $value = [string](Get-StigObjectValue -InputObject $report -Name $name)
            if ($value -cne $expected[$name]) { throw "Audit report $name is '$value'; this script reads only $name $($expected[$name]) from Invoke-PowerStigAudit.ps1." }
        }
        if ($null -eq (Get-StigObjectValue -InputObject $report -Name 'Results')) { throw 'Audit report has no Results.' }
        return $report
    }
    function Assert-StigReportHost {
        param($Report, $HostInfo, $Definition)
        $reportName = [string](Get-StigObjectValue -InputObject $Report -Name 'ComputerName')
        # CIM's CSName wins, as in the audit writer; $env:COMPUTERNAME can be overridden, so it is only a fallback.
        $hostName = [string]$HostInfo.CSName; if (-not $hostName) { $hostName = [string]$env:COMPUTERNAME }
        if (-not $reportName -or $reportName -ne $hostName) { throw "Audit report ComputerName is '$reportName', not this computer ($hostName). Run the audit on this computer." }
        $checks = @(
            @('OSVersion', [string]$HostInfo.Version), @('OSBuild', [string][int]$HostInfo.BuildNumber),
            @('Benchmark', [string]$Definition.Benchmark), @('BenchmarkVersion', [string]$Definition.BenchmarkVersion)
        )
        foreach ($check in $checks) {
            $value = [string](Get-StigObjectValue -InputObject $Report -Name $check[0])
            if ($value -ne $check[1]) { throw "Audit report $($check[0]) is '$value' but this computer resolves to '$($check[1])'. Run the audit again on this computer." }
        }
    }
    function ConvertTo-StigRegistryTarget {
        param([string]$Key, [string]$ValueName)
        $path = ($Key -replace '^HKEY_LOCAL_MACHINE\\', '').TrimEnd('\').ToLowerInvariant()
        return $path + '|' + $ValueName.ToLowerInvariant()
    }
    function Resolve-StigRuleSelection {
        param([string[]]$RuleId, $Report, $Definition)
        if ($null -eq $RuleId -or @($RuleId).Count -eq 0) { throw 'RuleId is empty. Give at least one rule ID such as V-253291.' }
        $selected = @()
        foreach ($id in $RuleId) {
            if ([string]$id -cnotmatch '\A[Vv]-([0-9]+)\z') { throw "RuleId '$id' is not a rule ID such as V-253291. Sub-rule IDs such as V-253260.a are refused; give the rule ID." }
            $normalized = 'V-' + $Matches[1]
            if ($selected -contains $normalized) { throw "RuleId $normalized is given more than once." }
            $selected += $normalized
        }
        $rowsById = @{}
        foreach ($row in @($Report.Results)) {
            $rowId = [string](Get-StigObjectValue -InputObject $row -Name 'Id')
            if ($rowsById.ContainsKey($rowId)) { throw "Audit report has rule $rowId more than once." }
            $rowsById[$rowId] = $row
        }
        $rulesById = @{}
        foreach ($rule in @($Definition.Rules)) { $rulesById[[string]$rule.Id] = $rule }
        $targetOwners = @{}
        foreach ($rule in @($Definition.Rules)) {
            foreach ($subRule in @($rule.SubRules)) {
                if (@('Registry', 'RegistryPolicyFile') -notcontains [string]$subRule.ResourceName) { continue }
                $target = ConvertTo-StigRegistryTarget -Key ([string]$subRule.Properties['Key']) -ValueName ([string]$subRule.Properties['ValueName'])
                if (-not $targetOwners.ContainsKey($target)) { $targetOwners[$target] = @() }
                $targetOwners[$target] += [string]$subRule.Id
            }
        }
        $changes = @()
        foreach ($id in $selected) {
            if (-not $rowsById.ContainsKey($id)) { throw "Rule $id is not in the audit report." }
            if ([string](Get-StigObjectValue -InputObject $rowsById[$id] -Name 'Result') -eq 'Manual') { throw "Rule $id is Manual in the audit report; only automated rules can be set." }
            if (-not $rulesById.ContainsKey($id)) { throw "Rule $id is not in the PowerSTIG data for this STIG." }
            $rule = $rulesById[$id]
            if ($rule.IsManual) { throw "Rule $id is a manual rule in the PowerSTIG data; only automated rules can be set." }
            if ($rule.DuplicateOf) { throw "Rule $id is a duplicate of $($rule.DuplicateOf) in PowerSTIG; select $($rule.DuplicateOf) instead." }
            if (@($rule.SubRuleIds).Count -eq 0) { throw "Rule $id has no automated sub-rules in PowerSTIG." }
            if (@($rule.SkippedSubRuleIds).Count -gt 0) { throw "Rule $id has sub-rules PowerSTIG skips because an organizational value is empty: $(@($rule.SkippedSubRuleIds) -join ', ')." }
            foreach ($subRuleId in @($rule.SubRuleIds)) {
                $subRule = @($rule.SubRules | Where-Object { [string]$_.Id -ceq $subRuleId }) | Select-Object -First 1
                if ($null -eq $subRule) { throw "Sub-rule $subRuleId of rule $id is not in the PowerSTIG data." }
                $properties = $subRule.Properties
                $key = [string]$properties['Key']; $valueName = [string]$properties['ValueName']; $valueType = [string]$properties['ValueType']; $valueData = [string]$properties['ValueData']
                if ($subRule.Skipped) { throw "Sub-rule $subRuleId is skipped by PowerSTIG because an organizational value is empty." }
                if (@('Registry', 'RegistryPolicyFile') -notcontains [string]$subRule.ResourceName) { throw "Sub-rule $subRuleId uses the PowerSTIG $($subRule.ResourceName) resource; only Registry and RegistryPolicyFile rules can be set." }
                if ($key -notmatch '^HKEY_LOCAL_MACHINE\\.') { throw "Sub-rule $subRuleId sets '$key'; only HKEY_LOCAL_MACHINE keys can be set (per-user rules are refused)." }
                if (-not $valueName) { throw "Sub-rule $subRuleId has no value name; setting a key's default value is refused." }
                if (@('String', 'DWord') -notcontains $valueType) { throw "Sub-rule $subRuleId writes a $valueType value; only String and DWord values can be set." }
                if ([string]$properties['Ensure'] -ne 'Present') { throw "Sub-rule $subRuleId has Ensure '$($properties['Ensure'])'; only Ensure Present can be set." }
                if (-not $valueData) { throw "Sub-rule $subRuleId has no value data in the PowerSTIG data." }
                $target = ConvertTo-StigRegistryTarget -Key $key -ValueName $valueName
                $others = @($targetOwners[$target] | Where-Object { $_ -cne $subRuleId })
                if ($others.Count -gt 0) { throw "Sub-rule $subRuleId sets $key\$valueName, which rule $($others -join ', ') also sets; refusing a setting that more than one rule owns." }
                $changes += [pscustomobject]@{ RuleId = $id; SubRuleId = $subRuleId; ResourceName = [string]$subRule.ResourceName; Key = $key; ValueName = $valueName; ValueType = $valueType; ValueData = $valueData; Target = $target }
            }
        }
        return @($changes)
    }
    function Get-StigSkipRule {
        param($Definition, [string[]]$SelectedRuleId)
        return @(@($Definition.Rules) | ForEach-Object { [string]$_.Id } | Where-Object { $SelectedRuleId -notcontains $_ })
    }
    function Get-StigCutOffWarning {
        param([object[]]$Changes)
        $patterns = [ordered]@{
            '\\WinRM(\\|$)' = 'WinRM remote management'
            '\\Terminal Serv(ices|er)(\\|$)' = 'Remote Desktop'
            '\\Control\\Lsa(\\|$)|\\Services\\(Netlogon|LanmanServer|LanmanWorkstation)\\|\\Policies\\System\\Kerberos\\|\\CredentialsDelegation\\' = 'network logon (LSA, Netlogon, SMB, Kerberos or CredSSP)'
            '\\WindowsFirewall(\\|$)' = 'Windows Firewall'
            '\\Policies\\System\\(LocalAccountTokenFilterPolicy|FilterAdministratorToken|EnableLUA|ConsentPrompt\w*)$' = 'UAC and remote token filtering'
            '\\Windows NT\\Rpc(\\|$)' = 'remote RPC management'
            '\\NetworkProvider\\HardenedPaths(\\|$)' = 'domain logon and Group Policy (SYSVOL/NETLOGON)'
        }
        $warnings = @()
        foreach ($change in @($Changes)) {
            foreach ($pattern in $patterns.Keys) {
                if ("$($change.Key)\$($change.ValueName)" -match $pattern) { $warnings += "$($change.SubRuleId) sets $($change.Key)\$($change.ValueName) = $($change.ValueData), which affects $($patterns[$pattern]) and can cut off remote access." }
            }
        }
        return @($warnings + 'Keep local console access to this computer before you apply STIG settings; a wrong setting can block remote logon.')
    }
    function ConvertFrom-StigMofString {
        param([string]$Token)
        $evaluator = [System.Text.RegularExpressions.MatchEvaluator] {
            param($match)
            switch -CaseSensitive ($match.Groups[1].Value) {
                '\' { '\' }; '"' { '"' }; "'" { "'" }; 'n' { "`n" }; 'r' { "`r" }; 't' { "`t" }; 'b' { "`b" }; 'f' { "`f" }
                default { throw "MOF string has an unknown escape \$($match.Groups[1].Value)." }
            }
        }
        return [regex]::Replace($Token.Substring(1, $Token.Length - 2), '(?s)\\(.)', $evaluator)
    }
    function ConvertFrom-StigMofText {
        param([string]$Text)
        $tokenPattern = [regex]'\G(?:(?<skip>\s+|/\*[\s\S]*?\*/|//[^\n]*)|(?<string>"(?:[^"\\]|\\[\s\S])*")|(?<ref>\$\w+)|(?<word>[A-Za-z_]\w*)|(?<number>[-+]?\d[\w.]*)|(?<punct>[{};=,]))'
        $tokens = New-Object -TypeName System.Collections.Generic.List[object]
        $position = 0
        while ($position -lt $Text.Length) {
            $match = $tokenPattern.Match($Text, $position)
            if (-not $match.Success) { throw "MOF text has an unexpected character at offset $position." }
            $position += $match.Length
            if ($match.Groups['skip'].Success) { continue }
            $kind = ''
            foreach ($name in 'string', 'ref', 'word', 'number', 'punct') { if ($match.Groups[$name].Success) { $kind = $name; break } }
            $tokens.Add([pscustomobject]@{ Kind = $kind; Text = $match.Value; Start = $match.Index; End = $position })
        }
        $state = @{ Index = 0 }
        $next = {
            param([string]$Expected)
            if ($state.Index -ge $tokens.Count) { throw "MOF text ends early; expected '$Expected'." }
            $token = $tokens[$state.Index]; $state.Index++
            if ($Expected -and $token.Text -cne $Expected) { throw "MOF text has '$($token.Text)' at offset $($token.Start); expected '$Expected'." }
            return $token
        }
        $readValue = {
            $token = & $next ''
            switch ($token.Kind) {
                'string' { return [pscustomobject]@{ Kind = 'String'; Value = ConvertFrom-StigMofString -Token $token.Text } }
                'ref' { return [pscustomobject]@{ Kind = 'Reference'; Value = $token.Text } }
                'word' { return [pscustomobject]@{ Kind = 'Word'; Value = $token.Text } }
                'number' { return [pscustomobject]@{ Kind = 'Word'; Value = $token.Text } }
                default { throw "MOF text has '$($token.Text)' at offset $($token.Start) where a value was expected." }
            }
        }
        $instances = @()
        while ($state.Index -lt $tokens.Count) {
            $start = (& $next 'instance').Start
            $null = & $next 'of'
            $class = (& $next '').Text
            $alias = ''
            if ($state.Index -lt $tokens.Count -and $tokens[$state.Index].Text -ceq 'as') { $state.Index++; $alias = (& $next '').Text }
            $null = & $next '{'
            $properties = [ordered]@{}
            while ($state.Index -lt $tokens.Count -and $tokens[$state.Index].Text -cne '}') {
                $name = & $next ''
                if ($name.Kind -ne 'word') { throw "MOF text has '$($name.Text)' at offset $($name.Start) where a property name was expected." }
                if ($properties.Contains($name.Text)) { throw "MOF instance of $class sets $($name.Text) twice." }
                $null = & $next '='
                if ($state.Index -lt $tokens.Count -and $tokens[$state.Index].Text -ceq '{') {
                    $state.Index++
                    $items = @()
                    while ($state.Index -lt $tokens.Count -and $tokens[$state.Index].Text -cne '}') {
                        $items += & $readValue
                        if ($state.Index -lt $tokens.Count -and $tokens[$state.Index].Text -ceq ',') { $state.Index++ }
                        elseif ($state.Index -lt $tokens.Count -and $tokens[$state.Index].Text -cne '}') { throw "MOF text has '$($tokens[$state.Index].Text)' at offset $($tokens[$state.Index].Start); expected ',' or '}'." }
                    }
                    $null = & $next '}'
                    $properties[$name.Text] = [pscustomobject]@{ Kind = 'Array'; Value = @($items) }
                } else {
                    $properties[$name.Text] = & $readValue
                }
                $null = & $next ';'
            }
            $null = & $next '}'
            $end = (& $next ';').End
            $instances += [pscustomobject]@{ Class = $class; Alias = $alias; Start = $start; End = $end; Properties = $properties }
        }
        return @($instances)
    }
    function Get-StigMofProperty {
        param($Instance, [string]$Name, [switch]$Array)
        if (-not $Instance.Properties.Contains($Name)) { return $null }
        $value = $Instance.Properties[$Name]
        $items = @(if ($Array -and $value.Kind -eq 'Array') { $value.Value } else { $value })
        if (@($items | Where-Object { $_.Kind -cne 'String' }).Count -gt 0) { throw "Compiled MOF has $Name in $($Instance.Class) that is not a quoted string." }
        if ($Array) { return @($items | ForEach-Object { [string]$_.Value }) }
        return [string]$items[0].Value
    }
    function Assert-StigMofResourceProperty {
        param($Instance)
        foreach ($name in @($Instance.Properties.Keys)) {
            if ($name -cne 'Force') { $null = Get-StigMofProperty -Instance $Instance -Name $name -Array:($name -ceq 'ValueData') }
        }
        if ((Get-StigMofProperty -Instance $Instance -Name 'ConfigurationName') -cne 'StigAuditConfiguration') { throw "Compiled MOF has $(Get-StigMofProperty -Instance $Instance -Name 'ResourceID') without ConfigurationName StigAuditConfiguration." }
        if ($Instance.Properties.Contains('Force') -and ($Instance.Properties['Force'].Kind -cne 'Word' -or $Instance.Properties['Force'].Value -notmatch '\A(true|false)\z')) { throw "Compiled MOF has $(Get-StigMofProperty -Instance $Instance -Name 'ResourceID') with Force that is not True or False." }
    }
    function Select-StigMofInstance {
        param([object[]]$Instances, [object[]]$Changes, [string[]]$SelectedRuleId)
        $resources = @{
            MSFT_RegistryResource = @{ Type = 'Registry'; Module = 'PSDscResources'; Version = '2.12.0.0'; Hive = '\AHKEY_LOCAL_MACHINE\\'; Names = 'ResourceID', 'ValueName', 'Key', 'Ensure', 'Force', 'SourceInfo', 'ValueType', 'ModuleName', 'ValueData', 'ModuleVersion', 'ConfigurationName' }
            MSFT_RegistryPolicyFile = @{ Type = 'RegistryPolicyFile'; Module = 'GPRegistryPolicyDsc'; Version = '1.3.1'; Hive = '\A(?!HKEY_)'; Names = 'ResourceID', 'ValueName', 'Ensure', 'Key', 'ValueData', 'SourceInfo', 'ValueType', 'ModuleName', 'TargetType', 'ModuleVersion', 'ConfigurationName' }
        }
        $changeById = @{}
        foreach ($change in @($Changes)) { $changeById[$change.SubRuleId] = $change }
        $needRefresh = @($Changes | Where-Object { $_.ResourceName -eq 'RegistryPolicyFile' }).Count -gt 0
        $kept = @(); $dropped = @(); $seen = @{}; $aliases = @{}; $documents = 0; $refreshes = 0
        foreach ($instance in @($Instances)) {
            if ($instance.Alias) {
                if ($aliases.ContainsKey($instance.Alias)) { throw "Compiled MOF has alias $($instance.Alias) twice." }
                $aliases[$instance.Alias] = $true
            }
            $resourceId = Get-StigMofProperty -Instance $instance -Name 'ResourceID'
            if ($instance.Class -ceq 'OMI_ConfigurationDocument') {
                $extra = @($instance.Properties.Keys | Where-Object { @('Version', 'MinimumCompatibleVersion', 'CompatibleVersionAdditionalProperties', 'Author', 'GenerationDate', 'GenerationHost', 'Name') -notcontains $_ })
                $documents++
                if ($extra.Count -gt 0 -or $documents -gt 1) { throw 'Compiled MOF has an unexpected configuration document.' }
                $kept += $instance; continue
            }
            if (-not $resourceId) { throw "Compiled MOF has an instance of $($instance.Class) without a ResourceID; refusing a resource that no selected rule owns." }
            if ($seen.ContainsKey($resourceId)) { throw "Compiled MOF has ResourceID $resourceId twice." }
            $seen[$resourceId] = $true
            if ($instance.Class -ceq 'MSFT_RefreshRegistryPolicy' -and $resourceId -match '^\[RefreshRegistryPolicy\]PowerSTIGRefreshRegistryPolicy::\[Windows(Client|Server)\]Baseline$' -and (Get-StigMofProperty -Instance $instance -Name 'ModuleName') -eq 'GPRegistryPolicyDsc' -and (Get-StigMofProperty -Instance $instance -Name 'ModuleVersion') -eq '1.3.1') {
                $extra = @($instance.Properties.Keys | Where-Object { @('ResourceID', 'IsSingleInstance', 'ModuleName', 'ModuleVersion', 'SourceInfo', 'ConfigurationName') -notcontains $_ })
                if ($extra.Count -gt 0 -or (Get-StigMofProperty -Instance $instance -Name 'IsSingleInstance') -cne 'Yes') { throw "Compiled MOF has RefreshRegistryPolicy $resourceId with unexpected properties." }
                Assert-StigMofResourceProperty -Instance $instance
                $refreshes++
                if ($needRefresh) { $kept += $instance } else { $dropped += $instance }
                continue
            }
            $idMatch = [regex]::Match($resourceId, '^\[(\w+)\]\[(V-\d+)(\.[a-z])?\]')
            if (-not $idMatch.Success) { throw "Compiled MOF has resource $resourceId ($($instance.Class)), which no rule owns." }
            $baseId = $idMatch.Groups[2].Value; $subRuleId = $baseId + $idMatch.Groups[3].Value
            $isSelected = $SelectedRuleId -contains $baseId
            if ($instance.Class -ceq 'MSFT_ScriptResource' -and $resourceId -match '^\[Script\]\[V-\d+(\.[a-z])?\]\[[^\]]*\]\[\[Skip\] ' -and [string](Get-StigMofProperty -Instance $instance -Name 'SourceInfo') -match '\\windows\.Script\.skip\.ps1::') {
                if ($isSelected) { throw "PowerSTIG skipped selected sub-rule $subRuleId in the compiled MOF." }
                $dropped += $instance; continue
            }
            if (-not $isSelected) { throw "Compiled MOF would apply $resourceId ($($instance.Class)) for rule $baseId, which was not selected." }
            $spec = $resources[$instance.Class]
            if ($null -eq $spec -or $spec.Type -cne $idMatch.Groups[1].Value) { throw "Compiled MOF has $($instance.Class) for $resourceId; only Registry and RegistryPolicyFile resources can be set." }
            if (-not $changeById.ContainsKey($subRuleId)) { throw "Compiled MOF has sub-rule $subRuleId, which is not in the PowerSTIG data for rule $baseId." }
            $change = $changeById[$subRuleId]
            $extra = @($instance.Properties.Keys | Where-Object { $spec.Names -notcontains $_ })
            if ($extra.Count -gt 0) { throw "Compiled MOF resource $resourceId has unexpected properties: $($extra -join ', ')." }
            Assert-StigMofResourceProperty -Instance $instance
            $key = [string](Get-StigMofProperty -Instance $instance -Name 'Key')
            $valueData = @(Get-StigMofProperty -Instance $instance -Name 'ValueData' -Array)
            $mismatch = @()
            if ((Get-StigMofProperty -Instance $instance -Name 'ModuleName') -cne $spec.Module -or (Get-StigMofProperty -Instance $instance -Name 'ModuleVersion') -cne $spec.Version) { $mismatch += 'module' }
            if ($key -notmatch $spec.Hive -or (ConvertTo-StigRegistryTarget -Key $key -ValueName ([string](Get-StigMofProperty -Instance $instance -Name 'ValueName'))) -cne $change.Target) { $mismatch += 'key or value name' }
            if ($spec.Type -cne $change.ResourceName) { $mismatch += 'resource type' }
            if ((Get-StigMofProperty -Instance $instance -Name 'ValueType') -ne $change.ValueType) { $mismatch += 'value type' }
            if ($valueData.Count -ne 1 -or $valueData[0] -cne $change.ValueData) { $mismatch += 'value data' }
            if ((Get-StigMofProperty -Instance $instance -Name 'Ensure') -ne 'Present') { $mismatch += 'Ensure' }
            if ($spec.Type -eq 'RegistryPolicyFile' -and (Get-StigMofProperty -Instance $instance -Name 'TargetType') -ne 'ComputerConfiguration') { $mismatch += 'TargetType' }
            if ($mismatch.Count -gt 0) { throw "Compiled MOF resource $resourceId differs from the PowerSTIG data in: $($mismatch -join ', ')." }
            if ($seen.ContainsKey($change.Target)) { throw "Compiled MOF sets $($change.Key)\$($change.ValueName) twice." }
            $seen[$change.Target] = $true
            $kept += $instance
        }
        $missing = @($Changes | Where-Object { -not $seen.ContainsKey($_.Target) } | ForEach-Object { $_.SubRuleId })
        if ($missing.Count -gt 0) { throw "Compiled MOF has no resource for selected sub-rule $($missing -join ', ')." }
        if ($documents -ne 1) { throw 'Compiled MOF has no configuration document.' }
        if ($needRefresh -and $refreshes -ne 1) { throw 'Compiled MOF has no RefreshRegistryPolicy resource for the selected RegistryPolicyFile rules.' }
        return [pscustomobject]@{ Kept = @($kept); Dropped = @($dropped) }
    }
    function Get-StigReducedMof {
        param([string]$Text, [object[]]$Changes, [string[]]$SelectedRuleId)
        $instances = @(ConvertFrom-StigMofText -Text $Text)
        if ($instances.Count -eq 0) { throw 'Compiled MOF has no instances.' }
        $selection = Select-StigMofInstance -Instances $instances -Changes $Changes -SelectedRuleId $SelectedRuleId
        $reduced = $Text.Substring(0, $instances[0].Start) + ((@($selection.Kept) | ForEach-Object { $Text.Substring($_.Start, $_.End - $_.Start) }) -join "`r`n`r`n") + "`r`n"
        $check = Select-StigMofInstance -Instances @(ConvertFrom-StigMofText -Text $reduced) -Changes $Changes -SelectedRuleId $SelectedRuleId
        if ($check.Dropped.Count -gt 0 -or $check.Kept.Count -ne $selection.Kept.Count) { throw 'Reduced MOF did not pass the second check.' }
        return [pscustomobject]@{ Text = $reduced; Kept = @($selection.Kept | ForEach-Object { Get-StigMofProperty -Instance $_ -Name 'ResourceID' } | Where-Object { $_ }); Dropped = @($selection.Dropped | ForEach-Object { Get-StigMofProperty -Instance $_ -Name 'ResourceID' }) }
    }
    function Set-StigSetting {
        [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
        param([string]$AuditPath, [string[]]$RuleId)
        # Modules read the global preference; with -File -WhatIf, the modules loaded here would print
        # What if lines for their own Set-Alias calls. The preflight only reads, and ShouldProcess below
        # still sees -WhatIf.
        $whatIf = $global:WhatIfPreference
        try {
            $global:WhatIfPreference = $false
            Test-StigAuditHost
            $report = Read-StigAuditReport -Path $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($AuditPath)
            $missing = @(Get-StigMissingPrerequisite)
            if ($missing.Count -gt 0) { throw ('Cannot run PowerSTIG. Missing: ' + ($missing -join '; ')) }
            Import-Module -Name PowerSTIG -RequiredVersion 4.30.0 -ErrorAction Stop
            $moduleBase = Get-StigPowerStigModuleBase; $hostInfo = Get-StigAuditOperatingSystem
            $target = Resolve-StigAuditTarget -Caption $hostInfo.Caption -Version $hostInfo.Version -BuildNumber $hostInfo.BuildNumber -ProductType $hostInfo.ProductType -DomainRole $hostInfo.DomainRole -OperatingSystemSKU $hostInfo.OperatingSystemSKU
            $stigVersion = Select-StigRelease -Technology $target.Technology -OsVersion $target.OsVersion -OsRole $target.OsRole
            $definition = Get-StigDefinition -ModuleBase $moduleBase -Target $target -StigVersion $stigVersion
        } finally { $global:WhatIfPreference = $whatIf }
        Assert-StigReportHost -Report $report -HostInfo $hostInfo -Definition $definition
        $changes = @(Resolve-StigRuleSelection -RuleId $RuleId -Report $report -Definition $definition)
        $selectedIds = @($changes | ForEach-Object { $_.RuleId } | Select-Object -Unique)
        foreach ($warning in @(Get-StigCutOffWarning -Changes $changes)) { Write-Warning -Message $warning }
        $result = [pscustomobject][ordered]@{
            ComputerName = [string]$report.ComputerName; Benchmark = $definition.Benchmark; BenchmarkVersion = $definition.BenchmarkVersion
            RuleIds = $selectedIds; Changes = @($changes | Select-Object -Property RuleId, SubRuleId, ResourceName, Key, ValueName, ValueType, ValueData)
            Compiled = $false; MofText = ''; KeptResourceIds = @(); DroppedResourceIds = @()
        }
        $compile = $null
        try {
            if (-not $PSCmdlet.ShouldProcess($result.ComputerName, "Compile a reduced STIG configuration for $($changes.Count) $(if ($changes.Count -eq 1) { 'setting' } else { 'settings' }) in $($selectedIds -join ', ')")) { return $result }
            $domain = Resolve-StigAuditDomain -PartOfDomain $hostInfo.PartOfDomain -DomainName $hostInfo.Domain -WarningAction $WarningPreference
            $compile = Invoke-StigMofCompile -Target $target -StigVersion $stigVersion -DomainName $domain.DomainName -ForestName $domain.ForestName -SkipRule (Get-StigSkipRule -Definition $definition -SelectedRuleId $selectedIds)
            $reduced = Get-StigReducedMof -Text ([System.IO.File]::ReadAllText($compile.MofPath)) -Changes $changes -SelectedRuleId $selectedIds
            $result.Compiled = $true; $result.MofText = $reduced.Text; $result.KeptResourceIds = $reduced.Kept; $result.DroppedResourceIds = $reduced.Dropped
            return $result
        } finally {
            if ($null -ne $compile -and (Test-Path -LiteralPath $compile.TempDirectory)) { Remove-Item -LiteralPath $compile.TempDirectory -Recurse -Force -ErrorAction Continue -WhatIf:$false -Confirm:$false }
        }
    }
    $collectedRuleIds = New-Object -TypeName System.Collections.Generic.List[string]
    $seenRuleIds = New-Object -TypeName System.Collections.Generic.HashSet[string] -ArgumentList ([System.StringComparer]::OrdinalIgnoreCase)
}
process {
    $pipelineInput = $PSCmdlet.MyInvocation.ExpectingInput
    $blankMessage = 'RuleId has a blank or null value. Give rule IDs such as V-253291; nothing was selected.'
    if ($null -eq $RuleId) { throw $blankMessage }
    if (@($RuleId).Count -eq 0) { throw 'RuleId is empty. Give at least one rule ID such as V-253291.' }
    foreach ($id in $RuleId) {
        $blank = if ($pipelineInput) { [string]::IsNullOrWhiteSpace($id) } else { [string]::IsNullOrEmpty($id) }
        if ($blank) { throw $blankMessage }
        if (-not $pipelineInput) { $collectedRuleIds.Add($id) } elseif ($seenRuleIds.Add($id)) { $collectedRuleIds.Add($id) }
    }
}
end {
    # Repeated from begin: Tests/Test-PowerShellStandards.ps1 looks for it in the end block.
    Set-StrictMode -Version 3.0
    if ($collectedRuleIds.Count -eq 0) {
        if ($PSCmdlet.MyInvocation.ExpectingInput) { throw 'No rule IDs arrived from the pipeline, so no settings were selected. Pipe rule IDs, or objects with an Id or RuleId property.' }
        throw 'RuleId is empty. Give at least one rule ID such as V-253291.'
    }
    Set-StigSetting -AuditPath $AuditPath -RuleId $collectedRuleIds.ToArray()
}
