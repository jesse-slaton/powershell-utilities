#Requires -Version 5.1

<#
.SYNOPSIS
    Reads the PowerSTIG processed STIG data and XCCDF benchmark for one target.
.DESCRIPTION
    DisaStig.psm1 dot-sources this file to define one exported function; the function body has the
    parameter help. Running the file on its own only defines the function.
.EXAMPLE
    Import-Module ./Modules/DisaStig/DisaStig.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Part of the DisaStig module. Windows PowerShell 5.1 (Desktop edition): the manifest
    declares Desktop, and Test-StigAuditHost enforces Windows PowerShell 5.1 at run time. Running
    the file changes nothing.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Get-StigDefinition {
    <#
    .SYNOPSIS
        Reads the PowerSTIG processed STIG data and XCCDF benchmark for one target.

    .DESCRIPTION
        Loads the processed STIG XML, its organizational defaults and the archived XCCDF from the
        PowerSTIG StigData folder. Returns the benchmark name and version, release info, title, XCCDF
        path and one rule per XCCDF group. Each rule has its severity, whether it is manual, its
        sub-rules with resource name and expected properties, the skipped sub-rules, its DuplicateOf
        target and its recommended value. Throws when a file is missing or when a rule mixes independent
        sub-rules with a DuplicateOf target.

    .PARAMETER ModuleBase
        Folder of PowerSTIG 4.30.0, from Get-StigPowerStigModuleBase.

    .PARAMETER Target
        Target from Resolve-StigAuditTarget, with Technology, OsVersion, OsRole and Benchmark.

    .PARAMETER StigVersion
        STIG version from Select-StigRelease.

    .EXAMPLE
        Get-StigDefinition -ModuleBase (Get-StigPowerStigModuleBase) -Target $target -StigVersion '2.3'

        Returns the definition of the 2.3 STIG for the target.

    .EXAMPLE
        (Get-StigDefinition -ModuleBase $moduleBase -Target $target -StigVersion $stigVersion).Rules.Count

        Counts the rules of the selected STIG.

    .NOTES
        Part of the DisaStig module. Reads the PowerSTIG data files only.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/DisaStig/Get-StigDefinition/
    #>
    param([string]$ModuleBase, $Target, [string]$StigVersion)
    $rolePart = ''
    if ($Target.OsRole) { $rolePart = '-' + $Target.OsRole }
    $stigData = Join-Path -Path $ModuleBase -ChildPath 'StigData'
    $processedPath = Join-Path -Path (Join-Path -Path $stigData -ChildPath 'Processed') -ChildPath ('{0}-{1}{2}-{3}.xml' -f $Target.Technology, $Target.OsVersion, $rolePart, $StigVersion)
    if (-not (Test-Path -LiteralPath $processedPath -PathType Leaf)) { throw "PowerSTIG processed STIG data was not found: $processedPath" }
    $processedXml = [xml](Get-Content -LiteralPath $processedPath -Raw -Encoding UTF8 -ErrorAction Stop)
    $root = $processedXml.DocumentElement
    $archiveFolder = 'Windows.Client'; if ($Target.Technology -eq 'WindowsServer') { $archiveFolder = 'Windows.Server.' + $Target.OsVersion }
    $xccdfPath = Join-Path -Path (Join-Path -Path (Join-Path -Path $stigData -ChildPath 'Archive') -ChildPath $archiveFolder) -ChildPath ([string]$root.GetAttribute('filename'))
    if (-not (Test-Path -LiteralPath $xccdfPath -PathType Leaf)) { throw "PowerSTIG archive XCCDF was not found: $xccdfPath" }
    $orgDefaults = @{}; $orgPath = $processedPath -replace '\.xml$', '.org.default.xml'
    if (Test-Path -LiteralPath $orgPath -PathType Leaf) {
        $orgXml = [xml](Get-Content -LiteralPath $orgPath -Raw -Encoding UTF8 -ErrorAction Stop)
        foreach ($setting in @($orgXml.SelectNodes('//OrganizationalSetting'))) {
            $attributes = @{}
            foreach ($attribute in $setting.Attributes) { $attributes[[string]$attribute.Name] = [string]$attribute.Value }
            $orgDefaults[[string]$setting.GetAttribute('id')] = $attributes
        }
    }
    $xccdfXml = [xml](Get-Content -LiteralPath $xccdfPath -Raw -Encoding UTF8 -ErrorAction Stop)
    $namespaces = New-Object -TypeName System.Xml.XmlNamespaceManager -ArgumentList $xccdfXml.NameTable
    $namespaces.AddNamespace('x', 'http://checklists.nist.gov/xccdf/1.1')
    $groups = @($xccdfXml.SelectNodes('//x:Benchmark/x:Group', $namespaces))
    $xccdfNames = @{}
    foreach ($group in $groups) {
        $groupId = [string]$group.GetAttribute('id'); $name = $groupId
        $ruleNode = $group.SelectSingleNode('x:Rule', $namespaces)
        if ($null -ne $ruleNode) {
            $titleNode = $ruleNode.SelectSingleNode('x:title', $namespaces)
            if ($null -ne $titleNode -and $titleNode.InnerText) { $name = $titleNode.InnerText.Trim() }
        }
        $xccdfNames[$groupId] = $name
    }
    $rulesByBase = @{}; $manualBases = @{}
    foreach ($container in $processedXml.DocumentElement.ChildNodes) {
        if ($container.NodeType -ne [System.Xml.XmlNodeType]::Element -or $container.LocalName -notlike '*Rule') { continue }
        $isManualType = $container.LocalName -eq 'ManualRule' -or $container.LocalName -eq 'DocumentRule'
        foreach ($ruleNode in @($container.SelectNodes('Rule'))) {
            $ruleId = [string]$ruleNode.GetAttribute('id')
            $baseId = $ruleId -replace '\.[a-z]$', ''
            $duplicateNode = $ruleNode.SelectSingleNode('DuplicateOf')
            $duplicateOf = ''
            if ($null -ne $duplicateNode -and $duplicateNode.InnerText) { $duplicateOf = $duplicateNode.InnerText.Trim() }
            $isManual = $isManualType -or $ruleNode.GetAttribute('dscresource') -eq 'None'
            if ($isManual) { $manualBases[$baseId] = $true }
            # PowerSTIG 4.30.0 turns a rule whose required organizational value is empty into a [Skip]
            # Script resource whose test always returns true, so its result says nothing.
            $isSkipped = $false
            $orgRequiredNode = $ruleNode.SelectSingleNode('OrganizationValueRequired')
            if (-not $isManual -and $null -ne $orgRequiredNode -and $orgRequiredNode.InnerText.Trim() -eq 'True' -and $orgDefaults.ContainsKey($ruleId)) {
                $isSkipped = @($orgDefaults[$ruleId].GetEnumerator() | Where-Object { $_.Key -ne 'id' -and -not $_.Value }).Count -gt 0
            }
            if (-not $rulesByBase.ContainsKey($baseId)) { $rulesByBase[$baseId] = @() }
            $rulesByBase[$baseId] += [pscustomobject]@{ RuleId = $ruleId; Container = $container.LocalName; RuleNode = $ruleNode; DuplicateOf = $duplicateOf; IsManual = $isManual; IsSkipped = $isSkipped; Severity = [string]$ruleNode.GetAttribute('severity') }
        }
    }
    $rules = @()
    foreach ($group in $groups) {
        $groupId = [string]$group.GetAttribute('id')
        $entries = @()
        if ($rulesByBase.ContainsKey($groupId)) { $entries = @($rulesByBase[$groupId]) }
        $isManual = $manualBases.ContainsKey($groupId)
        $severityRaw = ''
        if ($entries.Count -gt 0) { $severityRaw = $entries[0].Severity }
        $severity = switch ($severityRaw.ToLowerInvariant()) {
            'high' { 'High' }; 'medium' { 'Medium' }; 'low' { 'Low' }; default { 'Unknown' }
        }
        $subRuleIds = @(); $skippedSubRuleIds = @(); $duplicateOf = ''; $subRules = @()
        if (-not $isManual) {
            $independentEntries = @($entries | Where-Object { -not $_.DuplicateOf })
            $duplicateEntries = @($entries | Where-Object { $_.DuplicateOf })
            if ($independentEntries.Count -gt 0 -and $duplicateEntries.Count -gt 0) {
                $duplicateTargets = @($duplicateEntries | ForEach-Object { [string]$_.DuplicateOf } | Select-Object -Unique) -join ', '
                throw "Rule $groupId mixes independent sub-rules with DuplicateOf target $duplicateTargets in $processedPath. Refusing a partial DuplicateOf rule because using only the target result could report Passed while an own sub-rule fails."
            }
            $subRuleIds = @($independentEntries | ForEach-Object { $_.RuleId })
            $skippedSubRuleIds = @($independentEntries | Where-Object { $_.IsSkipped } | ForEach-Object { $_.RuleId })
            if ($duplicateEntries.Count -gt 0) { $duplicateOf = [string]$duplicateEntries[0].DuplicateOf }
            $skip = @('Description', 'DuplicateOf', 'IsNullOrEmpty', 'LegacyId', 'OrganizationValueRequired', 'OrganizationValueTestString', 'RawString')
            foreach ($entry in $independentEntries) {
                $properties = @{}
                $org = $null
                if ($orgDefaults.ContainsKey($entry.RuleId)) { $org = $orgDefaults[$entry.RuleId] }
                foreach ($node in @($entry.RuleNode.ChildNodes)) {
                    if ($node.NodeType -ne [System.Xml.XmlNodeType]::Element -or $skip -contains $node.LocalName) { continue }
                    $value = ([string]$node.InnerText).Trim()
                    if (-not $value -and $null -ne $org -and $org.ContainsKey($node.LocalName)) { $value = ([string]$org[$node.LocalName]).Trim() }
                    $properties[$node.LocalName] = $value
                }
                $resourceName = [string]$entry.RuleNode.GetAttribute('dscresource')
                # PowerSTIG's WindowsClient composite applies WindowsFeatureRule entries with
                # WindowsOptionalFeature (WindowsFeature is the server-only resource).
                if ($Target.Technology -eq 'WindowsClient' -and $resourceName -eq 'WindowsFeature') { $resourceName = 'WindowsOptionalFeature' }
                $principals = @()
                foreach ($principalNode in @($entry.RuleNode.SelectNodes('AccessControlEntry/Entry/Principal'))) {
                    $principal = ([string]$principalNode.InnerText).Trim()
                    if ($principal) { $principals += $principal }
                }
                $subRules += [pscustomobject]@{ Id = $entry.RuleId; ResourceName = $resourceName; Properties = $properties; Skipped = [bool]$entry.IsSkipped; AccessControlPrincipals = @($principals) }
            }
        }
        $recommended = ''
        if (-not $isManual) { $recommended = Get-StigRecommendedValue -Entry $entries -OrgDefaults $orgDefaults }
        $rules += [pscustomobject]@{ Id = $groupId; Name = [string]$xccdfNames[$groupId]; Severity = $severity; IsManual = $isManual; SubRuleIds = $subRuleIds; SkippedSubRuleIds = $skippedSubRuleIds; DuplicateOf = $duplicateOf; RecommendedValue = $recommended; SubRules = $subRules }
    }
    return [pscustomobject]@{ Benchmark = $Target.Benchmark; BenchmarkVersion = ConvertTo-StigBenchmarkVersion -FullVersion ([string]$root.GetAttribute('fullversion')); ReleaseInfo = [string]$root.GetAttribute('releaseinfo'); StigTitle = [string]$root.GetAttribute('title'); XccdfPath = $xccdfPath; Rules = @($rules) }
}
