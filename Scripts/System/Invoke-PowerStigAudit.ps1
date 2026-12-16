#Requires -Version 5.1
#Requires -PSEdition Desktop

<#
.SYNOPSIS
    Audits the local computer against a DISA STIG with PowerSTIG and writes the shared audit JSON report.
.DESCRIPTION
    Resolves the running Windows version and role to the matching PowerSTIG 4.30.0 STIG, compiles a
    DSC configuration to a unique temp folder, and tests the computer with
    Test-DscConfiguration -ReferenceConfiguration. For supported automated rules (Registry,
    WindowsFeature, and WindowsOptionalFeature) it reads the current value with
    Invoke-DscResource -Method Get using the module name and version from that sub-rule's DSC
    result entry, and leaves CurrentValue null for other resource types or when no module metadata
    is available; it never asks for Method Set. CurrentValue lists only the sub-rule's compared
    Name=Value pairs sorted by name and joined by '; '; a value containing ';', '=', or a double
    quote is wrapped in double quotes with embedded quotes doubled, and array values are joined
    with ', '. It never calls Start-DscConfiguration and changes no settings. The shared contract
    JSON is UTF-8 without a BOM; an optional STIG Viewer checklist
    is created with New-StigCheckList, and each automated rule's checklist status is then set from
    the report's result. Manual rules are Manual, missing results NotRead, and nothing unread is
    Passed. A rule PowerSTIG skips because its organizational value is empty is NotRead. On a
    domain-joined computer the domain and forest names are passed to PowerSTIG so user-rights rules
    include the domain groups. Supports Windows 10, Windows 11, and Server 2016 through 2025;
    refuses others.
.PARAMETER OutputPath
    Path of the shared contract JSON report file.
.PARAMETER ChecklistPath
    Optional path of a STIG Viewer .ckl checklist to create with New-StigCheckList. Must differ from
    OutputPath.
.EXAMPLE
    .\Invoke-PowerStigAudit.ps1 -OutputPath C:\Temp\stig-audit.json

    Audits the local computer and writes the JSON report.
.EXAMPLE
    .\Invoke-PowerStigAudit.ps1 -OutputPath C:\Temp\stig-audit.json -ChecklistPath C:\Temp\stig-audit.ckl -Verbose

    Also writes a STIG Viewer checklist and prints the STIG version and release.
.NOTES
    Windows PowerShell 5.1 (Desktop edition, 64-bit) only; PowerShell 7 and a 32-bit process on
    64-bit Windows are refused. Requires administrator elevation, a running WinRM service, and
    PowerSTIG 4.30.0 with its 14 required modules installed at exactly the listed versions under
    $env:ProgramFiles\WindowsPowerShell\Modules (outside this repository). Newer versions and
    copies in other folders do not satisfy the check: the composite resources import fixed module
    versions, and the LCM runs as SYSTEM, which does not see per-user module folders; the check
    accepts only that folder. From an elevated
    PowerShell 7 session, save PowerSTIG and those exact versions listed in the 4.30.0 manifest
    RequiredModules with Save-PSResource -Path "$env:ProgramFiles\WindowsPowerShell\Modules".

    The DSC Local Configuration Manager runs as SYSTEM and uses the machine-wide execution policy
    (MachinePolicy Group Policy first, then LocalMachine), not the caller's Process or CurrentUser
    policy. A scope value of Default counts as unset. On a client with both machine scopes unset
    the policy is Restricted. The audit stops before compiling when that effective machine policy
    cannot be determined or is anything other than RemoteSigned, Unrestricted, or Bypass. Fix
    LocalMachine with Set-ExecutionPolicy -Scope LocalMachine RemoteSigned from an elevated 64-bit
    Windows PowerShell 5.1 session; when MachinePolicy Group Policy sets it, have an administrator
    change the computer Group Policy to allow the modules (Set-ExecutionPolicy -Scope LocalMachine
    cannot override it). SYSTEM's own CurrentUser policy and a machine-wide
    PSExecutionPolicyPreference environment variable are not checked; a mismatch shows as a DSC
    error, never a false Passed. Applies no configuration. Standalone servers use the MS STIG. The
    report names the STIG version used.

    Not standalone: the script imports this repository's DisaStig module from
    ../../Modules/DisaStig relative to the script, so copy that folder with it.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Invoke-PowerStigAudit/
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$OutputPath,
    [string]$ChecklistPath
)
Set-StrictMode -Version 3.0
Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/DisaStig/DisaStig.psd1') -ErrorAction Stop
function Get-StigResultRuleId {
    param($Resource)
    $property = $Resource.PSObject.Properties | Where-Object { $_.Name -ieq 'ResourceId' } | Select-Object -First 1
    if ($null -eq $property) { return '' }
    $match = [regex]::Match([string]$property.Value, '\[(V-\d+(?:\.[a-z])?)\]')
    if ($match.Success) { return $match.Groups[1].Value }
    return ''
}
# CurrentValue text joins 'Name=Value' pairs with '; '. When PropertyNames is given, only those
# compared properties are printed. Base-resource members and null values are skipped; a value
# containing ';', '=', a double quote, or a newline is wrapped in double quotes with embedded
# double quotes doubled so the text stays unambiguous.
function ConvertTo-StigCurrentValueText {
    param($Value, [string[]]$PropertyNames)
    if ($null -eq $Value) { return $null }
    $filterNames = $null
    if ($PSBoundParameters.ContainsKey('PropertyNames')) {
        $filterNames = @($PropertyNames | ForEach-Object { [string]$_ })
    }
    $pairs = @()
    if ($Value -is [System.Collections.IDictionary]) {
        foreach ($key in @($Value.Keys)) { $pairs += [pscustomobject]@{ Name = [string]$key; Value = $Value[$key] } }
    } elseif ($Value -is [System.Array] -or $Value -is [string] -or $Value -is [ValueType]) {
        return $null
    } else {
        $cimProperties = $Value.PSObject.Properties['CimInstanceProperties']
        if ($null -ne $cimProperties -and $null -ne $cimProperties.Value) {
            foreach ($item in @($cimProperties.Value)) {
                $name = ''
                $itemValue = $null
                if ($null -ne $item.PSObject.Properties['Name']) { $name = [string]$item.Name }
                if ($null -ne $item.PSObject.Properties['Value']) { $itemValue = $item.Value }
                if ($name) { $pairs += [pscustomobject]@{ Name = $name; Value = $itemValue } }
            }
        } elseif ($Value -is [System.Management.Automation.PSCustomObject]) {
            foreach ($property in @($Value.PSObject.Properties)) {
                $pairs += [pscustomobject]@{ Name = [string]$property.Name; Value = $property.Value }
            }
        } else {
            return $null
        }
    }
    $skipNames = @('PSComputerName', 'PSShowComputerName', 'CimClass', 'CimInstanceProperties', 'CimSystemProperties', 'CimOptions', 'CimInstanceId', 'IgnoredProperties', 'ConfigurationName', 'DependsOn', 'ModuleName', 'ModuleVersion', 'PsDscRunAsCredential', 'ResourceId', 'SourceInfo')
    $selected = @()
    foreach ($pair in $pairs) {
        if ($skipNames -contains $pair.Name -or $null -eq $pair.Value) { continue }
        if ($null -ne $filterNames) {
            $matched = $false
            foreach ($name in $filterNames) { if ($name -ieq $pair.Name) { $matched = $true; break } }
            if (-not $matched) { continue }
            # Print the rule's own property name, so CurrentValue reads like RecommendedValue even
            # when the resource returns another case (PSDscResources Registry returns 'key').
            $pair = [pscustomobject]@{ Name = $name; Value = $pair.Value }
        }
        $selected += $pair
    }
    $parts = @()
    foreach ($pair in @($selected | Sort-Object -Property Name)) {
        $text = ''
        if ($pair.Value -is [System.Array]) { $text = (@($pair.Value) | ForEach-Object { [string]$_ }) -join ', ' }
        else { $text = [string]$pair.Value }
        if ($text -match '[;="\r\n]') { $text = '"' + ($text -replace '"', '""') + '"' }
        $parts += ('{0}={1}' -f $pair.Name, $text)
    }
    if ($parts.Count -eq 0) { return $null }
    return ($parts -join '; ')
}
function Get-StigResourceCurrentValue {
    param($Resource, $ResultEntry)
    if ($null -eq $Resource) { return $null }
    $resourceName = ''
    $nameProperty = $Resource.PSObject.Properties['ResourceName']
    if ($null -ne $nameProperty) { $resourceName = [string]$nameProperty.Value }
    if (-not $resourceName) { return $null }
    # PowerSTIG 4.30.0 passes the processed XML properties unchanged only for these resource
    # types; RegistryPolicyFile, AccountPolicy, SecurityOption, Service, and CertificateImport
    # transform or rename them, so they keep CurrentValue null instead of calling Get with the
    # wrong properties. AuditSetting is left out too: its Get echoes DesiredValue rather than
    # reporting the observed value, so it would show the target as the current state.
    if (@('Registry', 'WindowsFeature', 'WindowsOptionalFeature') -notcontains $resourceName) { return $null }
    if ($null -eq $ResultEntry) { return $null }
    $moduleName = ''
    $moduleVersion = ''
    $moduleNameProperty = $ResultEntry.PSObject.Properties | Where-Object { $_.Name -ieq 'ModuleName' } | Select-Object -First 1
    if ($null -ne $moduleNameProperty -and $null -ne $moduleNameProperty.Value) { $moduleName = [string]$moduleNameProperty.Value }
    $moduleVersionProperty = $ResultEntry.PSObject.Properties | Where-Object { $_.Name -ieq 'ModuleVersion' } | Select-Object -First 1
    if ($null -ne $moduleVersionProperty -and $null -ne $moduleVersionProperty.Value) { $moduleVersion = [string]$moduleVersionProperty.Value }
    if (-not $moduleName -or -not $moduleVersion) { return $null }
    $properties = @{}
    $propertiesProperty = $Resource.PSObject.Properties['Properties']
    if ($null -eq $propertiesProperty -or $propertiesProperty.Value -isnot [System.Collections.IDictionary]) { return $null }
    foreach ($key in @($propertiesProperty.Value.Keys)) { $properties[[string]$key] = $propertiesProperty.Value[$key] }
    # Registry Get needs ValueData to bind as string[]; Get does not read it, so dropping empty
    # strings only keeps the binding valid.
    if ($resourceName -eq 'Registry' -and $properties.ContainsKey('ValueData')) {
        $valueData = @($properties['ValueData'] | Where-Object { $null -ne $_ -and [string]$_ -ne '' })
        $properties['ValueData'] = [string[]]$valueData
    }
    $comparedNames = @($properties.Keys | ForEach-Object { [string]$_ } | Sort-Object)
    try {
        $moduleSpecification = @{ ModuleName = $moduleName; RequiredVersion = $moduleVersion }
        $result = Invoke-DscResource -Name $resourceName -ModuleName $moduleSpecification -Method Get -Property $properties -ErrorAction Stop
        return ConvertTo-StigCurrentValueText -Value $result -PropertyNames $comparedNames
    } catch {
        return $null
    }
}
# Test-DscConfiguration -ReferenceConfiguration returns one result object with
# ResourcesInDesiredState and ResourcesNotInDesiredState lists; entries expose ResourceId,
# ModuleName, and ModuleVersion. The read-only Get path calls Invoke-DscResource -Method Get only
# for the allow-listed resource types above, using the module name and version from the
# sub-rule's DSC result entry and printing only its compared property names. Any Get failure
# leaves CurrentValue null (or '<id>: (unread)' for a multi-sub-rule), and Invoke-DscResource is
# only ever called with Method Get.
function ConvertFrom-StigDscResult {
    param($DscResult, $Definition)
    $states = @{}
    $resultEntries = @{}
    if ($null -ne $DscResult) {
        $entry = @($DscResult) | Select-Object -First 1
        if ($null -ne $entry) {
            foreach ($pair in @(@('ResourcesNotInDesiredState', 'Failed'), @('ResourcesInDesiredState', 'Passed'))) {
                $property = $entry.PSObject.Properties | Where-Object { $_.Name -ieq $pair[0] } | Select-Object -First 1
                if ($null -eq $property) { continue }
                foreach ($resource in @($property.Value)) {
                    if ($null -eq $resource) { continue }
                    $ruleId = Get-StigResultRuleId -Resource $resource
                    if ($ruleId) {
                        if (-not $states.ContainsKey($ruleId)) { $states[$ruleId] = $pair[1] }
                        if (-not $resultEntries.ContainsKey($ruleId)) { $resultEntries[$ruleId] = $resource }
                    }
                }
            }
        }
    }
    $computed = @{}; $current = @{}
    foreach ($rule in $Definition.Rules) {
        if ($rule.IsManual -or $rule.DuplicateOf) { continue }
        $result = 'NotRead'
        $expected = @($rule.SubRuleIds)
        $skipped = @()
        if ($rule.PSObject.Properties['SkippedSubRuleIds']) { $skipped = @($rule.SkippedSubRuleIds) }
        if ($expected.Count -gt 0) {
            $failed = $false; $allPassed = $true
            foreach ($subId in $expected) {
                $state = ''
                if ($states.ContainsKey($subId) -and $skipped -notcontains $subId) { $state = $states[$subId] }
                if ($state -eq 'Failed') { $failed = $true }
                if ($state -ne 'Passed') { $allPassed = $false }
            }
            if ($failed) { $result = 'Failed' } elseif ($allPassed) { $result = 'Passed' }
        }
        $computed[$rule.Id] = $result
        $currentText = $null
        $subResources = @()
        if ($rule.PSObject.Properties['SubRules']) { $subResources = @($rule.SubRules) }
        if ($expected.Count -gt 0 -and $subResources.Count -gt 0) {
            $texts = @()
            foreach ($subId in $expected) {
                if ($skipped -contains $subId) { continue }
                $subResource = @($subResources | Where-Object { $_.Id -eq $subId } | Select-Object -First 1)
                $valueText = $null
                if ($subResource.Count -gt 0) {
                    $resultEntry = $null
                    if ($resultEntries.ContainsKey($subId)) { $resultEntry = $resultEntries[$subId] }
                    $valueText = Get-StigResourceCurrentValue -Resource $subResource[0] -ResultEntry $resultEntry
                }
                if ($null -ne $valueText) {
                    if ($expected.Count -eq 1) { $texts += $valueText } else { $texts += ('{0}: {1}' -f $subId, $valueText) }
                } elseif ($expected.Count -gt 1) {
                    $texts += ('{0}: (unread)' -f $subId)
                }
            }
            if ($texts.Count -gt 0) { $currentText = $texts -join '; ' }
        }
        $current[$rule.Id] = $currentText
    }
    $results = @()
    foreach ($rule in $Definition.Rules) {
        $result = 'NotRead'; $currentValue = $null
        if ($rule.IsManual) { $result = 'Manual' }
        elseif ($rule.DuplicateOf) {
            if ($computed.ContainsKey($rule.DuplicateOf)) { $result = $computed[$rule.DuplicateOf] }
            if ($current.ContainsKey($rule.DuplicateOf)) { $currentValue = $current[$rule.DuplicateOf] }
        } elseif ($computed.ContainsKey($rule.Id)) {
            $result = $computed[$rule.Id]
            $currentValue = $current[$rule.Id]
        }
        $results += [pscustomobject][ordered]@{ Id = $rule.Id; Name = $rule.Name; CurrentValue = $currentValue; RecommendedValue = $rule.RecommendedValue; Result = $result; Severity = $rule.Severity; Tool = 'PowerSTIG'; Benchmark = $Definition.Benchmark; BenchmarkVersion = $Definition.BenchmarkVersion }
    }
    return $results
}
function Save-StigAuditReport {
    param($Report, [string]$Path)
    $json = ConvertTo-Json -InputObject $Report -Depth 5
    $utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
    [System.IO.File]::WriteAllText($Path, $json, $utf8NoBom)
}
function Clear-StigChecklistCache {
    # PowerSTIG 4.30.0 caches the first DSC result in $script:allResources and reuses it for every
    # later checklist in the session; re-importing the module does not reset it.
    # Set-Variable keeps PowerSTIG's own camelCase variable name out of this script's casing rule.
    foreach ($module in @(Get-Module -Name PowerSTIG)) { & $module { Set-Variable -Name 'allResources' -Scope Script -Value $null } }  # relative-import-ok: runs a script block in the PowerSTIG module scope, loads nothing
}
function Update-StigChecklistStatus {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([string]$Path, [object[]]$Results)
    # PowerSTIG marks a split rule NotAFinding when any one part passes; set each automated rule's
    # status from the report's result, which requires every part to pass.
    $statusMap = @{ Passed = 'NotAFinding'; Failed = 'Open'; NotRead = 'Not_Reviewed' }
    $byId = @{}
    foreach ($result in @($Results)) { if ($statusMap.ContainsKey([string]$result.Result)) { $byId[[string]$result.Id] = [string]$result.Result } }
    $checklist = New-Object -TypeName System.Xml.XmlDocument
    $checklist.PreserveWhitespace = $true
    $checklist.Load($Path)
    foreach ($vuln in @($checklist.SelectNodes('//VULN'))) {
        $vulnNum = $vuln.SelectSingleNode("STIG_DATA[VULN_ATTRIBUTE='Vuln_Num']/ATTRIBUTE_DATA")
        $statusNode = $vuln.SelectSingleNode('STATUS')
        if ($null -eq $vulnNum -or $null -eq $statusNode -or -not $byId.ContainsKey($vulnNum.InnerText.Trim())) { continue }
        $result = $byId[$vulnNum.InnerText.Trim()]
        $status = $statusMap[$result]
        if ($statusNode.InnerText -ceq $status) { continue }
        $commentsNode = $vuln.SelectSingleNode('COMMENTS')
        if ($null -ne $commentsNode) { $commentsNode.InnerText = "Status set from the audit report result $result; PowerSTIG reported $($statusNode.InnerText)." }
        $statusNode.InnerText = $status
    }
    try {
        if (-not $PSCmdlet.ShouldProcess($Path, 'Set checklist statuses from the audit report')) { return }
        $settings = New-Object -TypeName System.Xml.XmlWriterSettings
        $settings.Encoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
        $writer = [System.Xml.XmlWriter]::Create($Path, $settings)
        try { $checklist.Save($writer) } finally { $writer.Dispose() }
    } catch {
        throw "Could not set checklist statuses in '$Path': $($_.Exception.Message)"
    }
}
function Invoke-StigAudit {
    param([string]$OutputPath, [string]$ChecklistPath)
    Test-StigAuditHost
    $resolvedOutput = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
    $outputParent = Split-Path -Parent $resolvedOutput
    if (-not (Test-Path -LiteralPath $outputParent -PathType Container)) { throw "Output folder was not found: $outputParent" }
    $resolvedChecklist = ''
    if ($ChecklistPath) {
        if ($ChecklistPath -notmatch '\.ckl$') { throw "ChecklistPath must end in .ckl: $ChecklistPath" }
        $resolvedChecklist = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ChecklistPath)
        $checklistParent = Split-Path -Parent $resolvedChecklist
        if (-not (Test-Path -LiteralPath $checklistParent -PathType Container)) { throw "Checklist folder was not found: $checklistParent" }
        if ([string]::Equals($resolvedOutput, $resolvedChecklist, [System.StringComparison]::OrdinalIgnoreCase)) { throw "ChecklistPath must differ from OutputPath: $resolvedChecklist" }
    }
    $missing = @(Get-StigMissingPrerequisite)
    if ($missing.Count -gt 0) { throw ('Cannot run the PowerSTIG audit. Missing: ' + ($missing -join '; ')) }
    Import-Module -Name PowerSTIG -RequiredVersion 4.30.0 -ErrorAction Stop
    $moduleBase = Get-StigPowerStigModuleBase; $hostInfo = Get-StigAuditOperatingSystem
    $target = Resolve-StigAuditTarget -Caption $hostInfo.Caption -Version $hostInfo.Version -BuildNumber $hostInfo.BuildNumber -ProductType $hostInfo.ProductType -DomainRole $hostInfo.DomainRole -OperatingSystemSKU $hostInfo.OperatingSystemSKU
    $stigVersion = Select-StigRelease -Technology $target.Technology -OsVersion $target.OsVersion -OsRole $target.OsRole
    $definition = Get-StigDefinition -ModuleBase $moduleBase -Target $target -StigVersion $stigVersion
    $startedUtc = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
    $domain = Resolve-StigAuditDomain -PartOfDomain $hostInfo.PartOfDomain -DomainName $hostInfo.Domain -WarningAction $WarningPreference
    $compile = Invoke-StigMofCompile -Target $target -StigVersion $stigVersion -DomainName $domain.DomainName -ForestName $domain.ForestName
    try {
        $dscResult = Test-DscConfiguration -ReferenceConfiguration $compile.MofPath -ErrorAction Stop
        $results = @(ConvertFrom-StigDscResult -DscResult $dscResult -Definition $definition)
        $finishedUtc = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
        $computerName = $hostInfo.CSName; if (-not $computerName) { $computerName = $env:COMPUTERNAME }
        $report = [pscustomobject][ordered]@{
            SchemaVersion = 1; Tool = 'PowerSTIG'; ToolVersion = '4.30.0'; Benchmark = $definition.Benchmark; BenchmarkVersion = $definition.BenchmarkVersion
            ComputerName = $computerName; OSCaption = $hostInfo.Caption; OSVersion = $hostInfo.Version; OSBuild = [int]$hostInfo.BuildNumber
            StartedUtc = $startedUtc; FinishedUtc = $finishedUtc; Results = @($results)
        }
        Write-Verbose ('STIG: {0} {1}; {2}' -f $definition.StigTitle, $definition.BenchmarkVersion, $definition.ReleaseInfo)
        Save-StigAuditReport -Report $report -Path $resolvedOutput
        if ($resolvedChecklist) {
            Clear-StigChecklistCache
            New-StigCheckList -DscResults $dscResult -XccdfPath $definition.XccdfPath -OutputPath $resolvedChecklist -ErrorAction Stop
            Update-StigChecklistStatus -Path $resolvedChecklist -Results $results
        }
        return $report
    } finally {
        if (Test-Path -LiteralPath $compile.TempDirectory) { Remove-Item -LiteralPath $compile.TempDirectory -Recurse -Force -ErrorAction Continue }
    }
}
Invoke-StigAudit -OutputPath $OutputPath -ChecklistPath $ChecklistPath
