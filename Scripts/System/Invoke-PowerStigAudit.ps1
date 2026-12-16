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
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$OutputPath,
    [string]$ChecklistPath
)
Set-StrictMode -Version 3.0
function Test-StigAuditHost {
    param(
        [string]$Edition = $PSVersionTable.PSEdition,
        [version]$PSVersion = $PSVersionTable.PSVersion,
        [bool]$Is64BitOperatingSystem = [Environment]::Is64BitOperatingSystem,
        [bool]$Is64BitProcess = [Environment]::Is64BitProcess
    )
    if ($Edition -ne 'Desktop' -or $PSVersion.Major -ne 5 -or $PSVersion.Minor -ne 1) {
        throw ("This script requires Windows PowerShell 5.1 (Desktop edition). The current host is PowerShell {0} ({1} edition)." -f $PSVersion, $Edition)
    }
    if ($Is64BitOperatingSystem -and -not $Is64BitProcess) {
        throw 'This script requires 64-bit Windows PowerShell 5.1: a 32-bit process on 64-bit Windows reads a WOW64-redirected HKLM\SOFTWARE\Microsoft\PowerShell\1\ShellIds key. Run the 64-bit Windows PowerShell 5.1 host.'
    }
}
function Test-StigAuditElevated {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList $identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Get-StigMachineExecutionPolicy {
    try {
        $scopes = @(Get-ExecutionPolicy -List -ErrorAction Stop)
    } catch {
        return [pscustomobject]@{ Policy = ''; Source = ''; Detail = $_.Exception.Message }
    }
    $byScope = @{}
    foreach ($entry in $scopes) {
        if ($null -eq $entry) { continue }
        $scopeName = ''
        $policyName = ''
        if ($null -ne $entry.PSObject.Properties['Scope']) { $scopeName = [string]$entry.Scope }
        if ($null -ne $entry.PSObject.Properties['ExecutionPolicy']) { $policyName = [string]$entry.ExecutionPolicy }
        if ($scopeName -and $policyName) { $byScope[$scopeName] = $policyName }
    }
    foreach ($scope in @('MachinePolicy', 'LocalMachine')) {
        if ($byScope.ContainsKey($scope) -and $byScope[$scope] -notin @('Undefined', 'Default')) {
            return [pscustomobject]@{ Policy = $byScope[$scope]; Source = $scope; Detail = '' }
        }
    }
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        if ($null -eq $os -or $null -eq $os.PSObject.Properties['ProductType']) { throw 'Win32_OperatingSystem did not return ProductType.' }
        $productType = [int]$os.ProductType
        switch ($productType) {
            1 { $defaultPolicy = 'Restricted' }
            2 { $defaultPolicy = 'RemoteSigned' }
            3 { $defaultPolicy = 'RemoteSigned' }
            default { throw "Unsupported Windows ProductType $productType." }
        }
        return [pscustomobject]@{ Policy = $defaultPolicy; Source = 'Windows default'; Detail = '' }
    } catch {
        return [pscustomobject]@{ Policy = ''; Source = ''; Detail = $_.Exception.Message }
    }
}
function Get-StigRequiredModule {
    $defs = 'AuditPolicyDsc|1.4.0.0', 'AuditSystemDsc|1.1.0', 'AccessControlDsc|1.4.3', 'ComputerManagementDsc|8.4.0', 'FileContentDsc|1.3.0.151', 'GPRegistryPolicyDsc|1.3.1', 'PSDscResources|2.12.0.0', 'SecurityPolicyDsc|2.10.0.0', 'SqlServerDsc|15.1.1', 'WindowsDefenderDsc|2.2.0', 'xDnsServer|1.16.0.0', 'xWebAdministration|3.2.0', 'CertificateDsc|5.0.0', 'nx|1.0'
    return @($defs | ForEach-Object { $parts = $_.Split('|'); [pscustomobject]@{ Name = $parts[0]; Version = $parts[1] } })
}
function Get-StigAuditOperatingSystem {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $system = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    return [pscustomobject]@{ Caption = [string]$os.Caption; Version = [string]$os.Version; BuildNumber = [int]$os.BuildNumber; ProductType = [int]$os.ProductType; OperatingSystemSKU = [int]$os.OperatingSystemSKU; CSName = [string]$os.CSName; DomainRole = [int]$system.DomainRole; PartOfDomain = [bool]$system.PartOfDomain; Domain = [string]$system.Domain }
}
function Resolve-StigAuditTarget {
    param([string]$Caption, [string]$Version, [int]$BuildNumber, [int]$ProductType, [int]$DomainRole, [int]$OperatingSystemSKU = 0)
    $unsupported = "PowerSTIG 4.30.0 has no STIG for $Caption (version $Version, build $BuildNumber). Supported: Windows 10, Windows 11, Windows Server 2016, Windows Server 2019, Windows Server 2022, Windows Server 2025."
    if ($ProductType -eq 1) {
        if ($BuildNumber -ge 22000) { return [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = ''; Benchmark = 'Windows 11 STIG' } }
        if ($BuildNumber -ge 10240 -and $BuildNumber -le 19045) { return [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '10'; OsRole = ''; Benchmark = 'Windows 10 STIG' } }
        throw $unsupported
    }
    if ($ProductType -in @(2, 3)) {
        if ($OperatingSystemSKU -eq 175 -or $Caption -match 'Windows (10|11)') {
            throw "PowerSTIG 4.30.0 has no STIG mapping for Windows multi-session: $Caption (version $Version, build $BuildNumber, SKU $OperatingSystemSKU)."
        }
        switch ($BuildNumber) {
            14393 { $osVersion = '2016' }
            17763 { $osVersion = '2019' }
            20348 { $osVersion = '2022' }
            26100 { $osVersion = '2025' }
            default { throw $unsupported }
        }
        $osRole = 'MS'
        if ($DomainRole -eq 4 -or $DomainRole -eq 5) { $osRole = 'DC' }
        return [pscustomobject]@{ Technology = 'WindowsServer'; OsVersion = $osVersion; OsRole = $osRole; Benchmark = "Windows Server $osVersion $osRole STIG" }
    }
    throw $unsupported
}
function Get-StigMissingPrerequisite {
    $missing = @()
    if (-not (Test-StigAuditElevated)) { $missing += 'Administrator elevation (run Windows PowerShell 5.1 as Administrator)' }
    $winRm = $null
    try { $winRm = Get-Service -Name WinRM -ErrorAction Stop } catch { $missing += 'WinRM service (not installed)' }
    if ($null -ne $winRm -and $winRm.Status -ne 'Running') { $missing += "WinRM service (status $($winRm.Status))" }
    $machinePolicy = Get-StigMachineExecutionPolicy
    if (-not $machinePolicy.Policy) {
        $detail = $machinePolicy.Detail
        if (-not $detail) { $detail = 'no error detail from Get-ExecutionPolicy or Win32_OperatingSystem' }
        $missing += "Machine execution policy (could not be determined: $detail)"
    } elseif ($machinePolicy.Policy -notin @('RemoteSigned', 'Unrestricted', 'Bypass')) {
        if ($machinePolicy.Source -eq 'MachinePolicy') {
            $missing += "Machine execution policy $($machinePolicy.Policy) (MachinePolicy Group Policy); ask an administrator to set the computer execution policy GPO to RemoteSigned (Set-ExecutionPolicy -Scope LocalMachine cannot override Group Policy)"
        } else {
            $missing += "Machine execution policy $($machinePolicy.Policy) ($($machinePolicy.Source)); run Set-ExecutionPolicy -Scope LocalMachine RemoteSigned from an elevated 64-bit Windows PowerShell 5.1 session"
        }
    }
    $moduleRoot = Join-Path -Path $env:ProgramFiles -ChildPath 'WindowsPowerShell\Modules'
    $powerStig = @(Get-Module -ListAvailable -Name PowerSTIG)
    $exactPowerStig = @($powerStig | Where-Object { $_.Version -eq [version]'4.30.0' })
    if (@($exactPowerStig | Where-Object { Test-StigModuleBaseUnderRoot -ModuleBase $_.ModuleBase -Root $moduleRoot }).Count -eq 0) {
        if ($exactPowerStig.Count -gt 0) {
            $paths = @($exactPowerStig | ForEach-Object { [string]$_.ModuleBase }) -join ', '
            $missing += "PowerSTIG 4.30.0 (found outside ${moduleRoot}: $paths)"
        } else {
            $found = @($powerStig | ForEach-Object { $_.Version.ToString() }) -join ', '
            if ($found) { $missing += "PowerSTIG 4.30.0 (found: $found)" } else { $missing += 'PowerSTIG 4.30.0 (not installed)' }
        }
    } else {
        # Import-Module, Get-Stig and Import-DscResource resolve PowerSTIG by name, and a per-user
        # copy comes first on PSModulePath, so a second 4.30.0 copy would be loaded instead.
        $shadowing = @($exactPowerStig | Where-Object { -not (Test-StigModuleBaseUnderRoot -ModuleBase $_.ModuleBase -Root $moduleRoot) })
        if ($shadowing.Count -gt 0) {
            $paths = @($shadowing | ForEach-Object { [string]$_.ModuleBase }) -join ', '
            $missing += "PowerSTIG 4.30.0 only in ${moduleRoot} (another copy is at $paths; remove it so the audit cannot load it)"
        }
    }
    foreach ($required in Get-StigRequiredModule) {
        $installed = @(Get-Module -ListAvailable -Name $required.Name)
        $exact = @($installed | Where-Object { $_.Version -eq [version]$required.Version })
        if (@($exact | Where-Object { Test-StigModuleBaseUnderRoot -ModuleBase $_.ModuleBase -Root $moduleRoot }).Count -eq 0) {
            if ($exact.Count -gt 0) {
                $paths = @($exact | ForEach-Object { [string]$_.ModuleBase }) -join ', '
                $missing += "$($required.Name) $($required.Version) (found outside ${moduleRoot}: $paths)"
            } else {
                $found = @($installed | ForEach-Object { $_.Version.ToString() }) -join ', '
                if ($found) { $missing += "$($required.Name) $($required.Version) (found: $found)" } else { $missing += "$($required.Name) $($required.Version) (not installed)" }
            }
        }
    }
    return $missing
}
function Test-StigModuleBaseUnderRoot {
    param([string]$ModuleBase, [string]$Root)
    if (-not $ModuleBase -or -not $Root) { return $false }
    # GetFullPath resolves '..' segments so a path cannot climb out of the root; 8.3 short names
    # and \\?\ paths are not expanded and are refused, which is the safe direction.
    try {
        $fullRoot = [System.IO.Path]::GetFullPath($Root)
        $fullBase = [System.IO.Path]::GetFullPath($ModuleBase)
    } catch {
        return $false
    }
    $normalizedRoot = $fullRoot.Replace('/', '\').TrimEnd('\') + '\'
    $normalizedBase = $fullBase.Replace('/', '\').TrimEnd('\')
    return $normalizedBase.StartsWith($normalizedRoot, [System.StringComparison]::OrdinalIgnoreCase)
}
function Get-StigPowerStigModuleBase {
    $moduleRoot = Join-Path -Path $env:ProgramFiles -ChildPath 'WindowsPowerShell\Modules'
    $module = @(Get-Module -ListAvailable -Name PowerSTIG | Where-Object { $_.Version -eq [version]'4.30.0' -and (Test-StigModuleBaseUnderRoot -ModuleBase $_.ModuleBase -Root $moduleRoot) }) | Select-Object -First 1
    if ($null -eq $module) { throw "PowerSTIG 4.30.0 is not installed in $moduleRoot." }
    return [string]$module.ModuleBase
}
function Select-StigRelease {
    param([string]$Technology, [string]$OsVersion, [string]$OsRole)
    $available = @(Get-Stig -Technology $Technology -ErrorAction Stop)
    $matching = @($available | Where-Object { $_.TechnologyVersion -eq $OsVersion -and ($Technology -eq 'WindowsClient' -or $_.TechnologyRole -eq $OsRole) })
    if ($matching.Count -eq 0) {
        $roleText = ''
        if ($OsRole) { $roleText = " $OsRole" }
        throw "PowerSTIG 4.30.0 has no STIG data for $Technology $OsVersion$roleText."
    }
    return [string](($matching | Sort-Object -Property Version -Descending | Select-Object -First 1).Version)
}
function ConvertTo-StigBenchmarkVersion {
    param([string]$FullVersion)
    $parts = $FullVersion.Split('.')
    if ($parts.Count -lt 2) { return 'V' + $FullVersion }
    return 'V{0}R{1}' -f $parts[0], $parts[1]
}
function Get-StigRecommendedValue {
    param([object[]]$Entry, [hashtable]$OrgDefaults = @{})
    $skip = @('Description', 'DuplicateOf', 'IsNullOrEmpty', 'LegacyId', 'OrganizationValueRequired', 'OrganizationValueTestString', 'RawString')
    $values = @()
    foreach ($item in $Entry) {
        if ($item.IsManual) { continue }
        $org = $null
        if ($OrgDefaults.ContainsKey($item.RuleId)) { $org = $OrgDefaults[$item.RuleId] }
        $parts = @()
        foreach ($node in @($item.RuleNode.ChildNodes)) {
            if ($node.NodeType -ne [System.Xml.XmlNodeType]::Element -or $skip -contains $node.LocalName) { continue }
            $value = ([string]$node.InnerText).Trim()
            if (-not $value -and $null -ne $org -and $org.ContainsKey($node.LocalName)) { $value = ([string]$org[$node.LocalName]).Trim() }
            if ($value) { $parts += ('{0}={1}' -f $node.LocalName, $value) }
        }
        if ($parts.Count -gt 0) { $values += ($parts -join ', ') }
    }
    return ($values -join '; ')
}
function Get-StigDefinition {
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
                $subRules += [pscustomobject]@{ Id = $entry.RuleId; ResourceName = $resourceName; Properties = $properties; Skipped = [bool]$entry.IsSkipped }
            }
        }
        $recommended = ''
        if (-not $isManual) { $recommended = Get-StigRecommendedValue -Entry $entries -OrgDefaults $orgDefaults }
        $rules += [pscustomobject]@{ Id = $groupId; Name = [string]$xccdfNames[$groupId]; Severity = $severity; IsManual = $isManual; SubRuleIds = $subRuleIds; SkippedSubRuleIds = $skippedSubRuleIds; DuplicateOf = $duplicateOf; RecommendedValue = $recommended; SubRules = $subRules }
    }
    return [pscustomobject]@{ Benchmark = $Target.Benchmark; BenchmarkVersion = ConvertTo-StigBenchmarkVersion -FullVersion ([string]$root.GetAttribute('fullversion')); ReleaseInfo = [string]$root.GetAttribute('releaseinfo'); StigTitle = [string]$root.GetAttribute('title'); XccdfPath = $xccdfPath; Rules = @($rules) }
}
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
function Get-StigAuditForestName {
    return [System.DirectoryServices.ActiveDirectory.Domain]::GetComputerDomain().Forest.Name
}
function Resolve-StigAuditDomain {
    param([bool]$PartOfDomain, [string]$Domain)
    if (-not $PartOfDomain -or -not $Domain) { return [pscustomobject]@{ DomainName = ''; ForestName = '' } }
    $forest = ''
    try { $forest = [string](Get-StigAuditForestName) } catch { $forest = '' }
    if (-not $forest) {
        Write-Warning "Could not read the forest of domain '$Domain'; using the domain name as the forest name."
        $forest = $Domain
    }
    return [pscustomobject]@{ DomainName = $Domain; ForestName = $forest }
}
function Get-StigConfigurationText {
    param($Target, [string]$StigVersion, [string]$PowerStigVersion = '4.30.0', [string]$DomainName = '', [string]$ForestName = '')
    $osRoleLine = ''
    if ($Target.Technology -eq 'WindowsServer') { $osRoleLine = "            OsRole = '$($Target.OsRole)'`n" }
    $domainLines = ''
    if ($DomainName -and $ForestName) {
        $domainLines = "            DomainName = '{0}'`n            ForestName = '{1}'`n" -f ($DomainName -replace "'", "''"), ($ForestName -replace "'", "''")
    }
    return "configuration StigAuditConfiguration`n{`n    Import-DscResource -ModuleName PowerSTIG -ModuleVersion $PowerStigVersion`n    Node localhost`n    {`n        $($Target.Technology) Baseline`n        {`n            OsVersion = '$($Target.OsVersion)'`n$osRoleLine            StigVersion = '$StigVersion'`n$domainLines        }`n    }`n}`n"
}
function Invoke-StigMofCompile {
    param($Target, [string]$StigVersion, [string]$DomainName = '', [string]$ForestName = '')
    $tempDirectory = Join-Path -Path $env:TEMP -ChildPath ('StigAudit-' + [guid]::NewGuid().ToString('N'))
    $configFile = Join-Path -Path $tempDirectory -ChildPath 'StigAuditConfiguration.ps1'
    $utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
    try {
        $null = New-Item -ItemType Directory -Path $tempDirectory -Force -ErrorAction Stop
        [System.IO.File]::WriteAllText($configFile, (Get-StigConfigurationText -Target $Target -StigVersion $StigVersion -DomainName $DomainName -ForestName $ForestName), $utf8NoBom)
        . $configFile
        $null = StigAuditConfiguration -OutputPath $tempDirectory
        $mofPath = Join-Path -Path $tempDirectory -ChildPath 'localhost.mof'
        if (-not (Test-Path -LiteralPath $mofPath -PathType Leaf)) { throw "PowerSTIG configuration did not produce $mofPath." }
        return [pscustomobject]@{ MofPath = $mofPath; TempDirectory = $tempDirectory }
    } catch {
        if (Test-Path -LiteralPath $tempDirectory) { Remove-Item -LiteralPath $tempDirectory -Recurse -Force -ErrorAction SilentlyContinue }  # keep the original compile error
        throw
    }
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
    $domain = Resolve-StigAuditDomain -PartOfDomain $hostInfo.PartOfDomain -Domain $hostInfo.Domain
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
