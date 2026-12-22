#Requires -Version 5.1
#Requires -PSEdition Desktop

<#
.SYNOPSIS
    Audits the local computer, or remote computers over WinRM, against a DISA STIG with PowerSTIG and writes the shared audit JSON report.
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
    refuses others. Rules whose Windows feature is unavailable on this host, and ACL rules whose
    principal cannot be resolved on this host, are skipped during compilation and reported NotRead
    instead of stopping the whole audit; manual rules are also left out of the compiled MOF.

    With no target parameter it runs on this computer and returns the report object, as before.
    -WhatIf runs every check and then stops before compiling or writing anything; -Confirm asks
    once, at that point.

    With -InstallPrerequisites, when a prerequisite is missing the script installs PowerSTIG 4.30.0
    and its required modules into $env:ProgramFiles\WindowsPowerShell\Modules (for all users, where
    the LCM running as SYSTEM searches) before it audits. The install is opt-in and High impact: it
    asks once before installing, -WhatIf installs nothing, and -Confirm:$false installs without a
    prompt. Without the switch nothing is ever installed; a missing prerequisite still stops the
    audit with the install steps. The install uses Install-PSResource (PSResourceGet) and falls back
    to Install-Module (PowerShellGet v2) where PSResourceGet is absent; -PrerequisiteSource names a
    registered repository for both, such as an offline one, and empty uses PSGallery for both. What
    is installed is logged to the support logs folder.

    With -ComputerName or -Session it runs the same functions on each target over WinRM through
    Invoke-ScriptOnTarget (Modules/RemoteTarget), which sends this repository's DisaStig module
    into the session, so DisaStig is not installed there. Each target checks its own edition,
    architecture and prerequisites (PowerSTIG 4.30.0 and its modules) before it compiles or writes
    anything, then audits itself and writes the JSON report, and the checklist when asked, on the
    target; the files are not copied back. Each rule row of the report comes back on the pipeline
    with PSComputerName set to the target. Read a report later with
    Invoke-Command -ComputerName PC01 { Get-Content -LiteralPath D:\Audit\stig.json -Raw }, or
    copy it with Copy-Item -FromSession. A target that cannot be reached, or whose audit stops with
    an error, writes an error and the others still run; -ErrorAction Stop makes it stop the run.
    -WhatIf and -Confirm apply to each target, and the preview or question names the target.
.PARAMETER OutputPath
    Path of the shared contract JSON report file. With a remote target it must be a local full
    path on the target, such as D:\Audit\stig.json; a UNC path cannot be reached from a remote
    session.
.PARAMETER ChecklistPath
    Optional path of a STIG Viewer .ckl checklist to create with New-StigCheckList. Must differ from
    OutputPath. With a remote target it must be a local full path on the target, such as
    D:\Audit\stig.ckl; omit it, or pass an empty string, for no checklist.
.PARAMETER ComputerName
    The computers to audit over WinRM. SSH is not offered: PowerSTIG needs Windows PowerShell 5.1.
.PARAMETER Credential
    The account for the WinRM connection. Defaults to the current user.
.PARAMETER Port
    The port for the WinRM connection. Defaults to the WinRM default port.
.PARAMETER UseSSL
    Connects over WinRM with HTTPS.
.PARAMETER ConfigurationName
    The WinRM session configuration (endpoint) on the target. Defaults to Microsoft.PowerShell,
    the 64-bit Windows PowerShell 5.1 endpoint that PowerSTIG needs.
.PARAMETER Session
    WinRM sessions you opened with New-PSSession. They are used as they are and left open; a
    session that is not WinRM is refused before anything runs.
.PARAMETER ThrottleLimit
    The most targets to connect to and run on at once. Defaults to 32.
.PARAMETER InstallPrerequisites
    Installs PowerSTIG 4.30.0 and its required modules, for all users, when any is missing, before
    the audit runs. Opt-in and High impact: without it the audit only checks and reports what is
    missing. -WhatIf installs nothing; -Confirm:$false installs without a prompt. With a remote
    target the install runs on the target, and -Confirm:$false is required unless -WhatIf is given,
    because a remote session cannot show the High-impact confirmation. Windows PowerShell 5.1 does
    not ship PSResourceGet, so where Install-PSResource is absent the Install-Module fallback needs
    NuGet provider 2.8.5.201 or later and the named repository already installed; the script never
    bootstraps NuGet or registers a repository.
.PARAMETER PrerequisiteSource
    Name of a registered PSResourceGet or PowerShellGet repository to install the prerequisites
    from, such as an offline repository. Requires -InstallPrerequisites; the script refuses it
    without the switch. Empty (the default) uses PSGallery. An offline repository must contain the
    full package dependency closure.
.EXAMPLE
    .\Invoke-PowerStigAudit.ps1 -OutputPath C:\Temp\stig-audit.json

    Audits the local computer and writes the JSON report.
.EXAMPLE
    .\Invoke-PowerStigAudit.ps1 -OutputPath C:\Temp\stig-audit.json -ChecklistPath C:\Temp\stig-audit.ckl -Verbose

    Also writes a STIG Viewer checklist and prints the STIG version and release.
.EXAMPLE
    .\Invoke-PowerStigAudit.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential) -OutputPath D:\Audit\stig.json

    Audits PC01 and PC02 over WinRM on their Microsoft.PowerShell endpoint. Each target writes
    D:\Audit\stig.json on itself, and every rule row comes back with PSComputerName set to it.
.EXAMPLE
    $session = New-PSSession -ComputerName SRV01
    .\Invoke-PowerStigAudit.ps1 -Session $session -OutputPath D:\Audit\stig.json -ChecklistPath D:\Audit\stig.ckl
    Copy-Item -FromSession $session -Path D:\Audit\stig.json, D:\Audit\stig.ckl -Destination C:\Reports

    Audits SRV01 in a session you opened, then copies the report and checklist back; the session
    stays open.
.EXAMPLE
    .\Invoke-PowerStigAudit.ps1 -OutputPath C:\Temp\stig-audit.json -InstallPrerequisites -Confirm:$false

    Installs PowerSTIG 4.30.0 and its required modules, for all users, without a prompt, then runs
    the audit. Use -PrerequisiteSource LocalPsRepo to install from an offline repository instead of
    the PowerShell Gallery.
.NOTES
    Windows PowerShell 5.1 (Desktop edition, 64-bit) only; PowerShell 7 and a 32-bit process on
    64-bit Windows are refused. Requires administrator elevation, a running WinRM service, and
    PowerSTIG 4.30.0 with its 14 required modules installed at exactly the listed versions under
    $env:ProgramFiles\WindowsPowerShell\Modules (outside this repository). Newer versions and
    copies in other folders do not satisfy the check: the composite resources import fixed module
    versions, and the LCM runs as SYSTEM, which does not see per-user module folders; the check
    accepts only that folder. From an elevated
    PowerShell 7 session, save PowerSTIG and those exact versions listed in the 4.30.0 manifest
    RequiredModules with Save-PSResource -Path "$env:ProgramFiles\WindowsPowerShell\Modules", or
    run this script with -InstallPrerequisites to install them from an elevated 64-bit Windows
    PowerShell 5.1 session instead.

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
    ../../Modules/DisaStig relative to the script, so copy that folder with it. Remote targets
    also need ../../Modules/RemoteTarget on this computer.

    Remote targets: WinRM only, on the default Microsoft.PowerShell endpoint (64-bit Windows
    PowerShell 5.1) unless -ConfigurationName names another; a PowerShell 7 or 32-bit endpoint is
    refused on the target before any change. Every requirement above applies on each target:
    PowerSTIG 4.30.0 and its required modules installed there (a target without them reports what
    is missing unless -InstallPrerequisites installs them there), a running WinRM service and the
    machine execution policy. The connecting account must be an administrator on the target; over
    WinRM, UAC remote restrictions filter a local administrator's token unless it is the built-in
    Administrator or a domain account. With -InstallPrerequisites the target installs the missing
    modules itself, but a remote session cannot show the High-impact confirmation, so a run against
    remote targets with -InstallPrerequisites is refused before any session opens unless
    -Confirm:$false is given (or -WhatIf, which installs nothing).

    Windows PowerShell 5.1 does not ship PSResourceGet. Where Install-PSResource is absent, the
    script falls back to Install-Module (PowerShellGet v2), which needs NuGet provider 2.8.5.201 or
    later and the named repository (PSGallery by default) already registered; the script never
    bootstraps NuGet or registers repositories. An offline repository must contain the package's
    full dependency closure, including Vmware.vSphereDsc.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Invoke-PowerStigAudit/
#>
[CmdletBinding(DefaultParameterSetName = 'Local', SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
param(
    # Positions 0 and 1 are explicit: before the target parameter sets these two were positional
    # by declaration order, and an existing call such as .\Invoke-PowerStigAudit.ps1 C:\a.json
    # must keep binding.
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$OutputPath,
    [Parameter(Position = 1)]
    [string]$ChecklistPath,
    # WinRM only: PowerSTIG needs Windows PowerShell 5.1, and SSH remoting needs PowerShell 7.
    [Parameter(Mandatory = $true, ParameterSetName = 'ComputerName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$ComputerName,
    [Parameter(ParameterSetName = 'ComputerName')]
    [pscredential]$Credential,
    [Parameter(ParameterSetName = 'ComputerName')]
    [ValidateRange(1, 65535)]
    [int]$Port,
    [Parameter(ParameterSetName = 'ComputerName')]
    [switch]$UseSSL,
    [Parameter(ParameterSetName = 'ComputerName')]
    [ValidateNotNullOrEmpty()]
    [string]$ConfigurationName,
    [Parameter(Mandatory = $true, ParameterSetName = 'Session')]
    [ValidateNotNullOrEmpty()]
    [System.Management.Automation.Runspaces.PSSession[]]$Session,
    [Parameter(ParameterSetName = 'ComputerName')]
    [Parameter(ParameterSetName = 'Session')]
    [ValidateRange(1, 2147483647)]
    [int]$ThrottleLimit,
    [Parameter()]
    [switch]$InstallPrerequisites,
    [Parameter()]
    [string]$PrerequisiteSource
)
Set-StrictMode -Version 3.0
function Test-StigWindowsFeatureNameAvailable {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return $false }
    # A missing Get-WindowsFeature means client Windows or a non-server host; do not skip the rule.
    if ($null -eq (Get-Command -Name 'Get-WindowsFeature' -ErrorAction SilentlyContinue)) { return $true }
    try {
        $feature = Get-WindowsFeature -Name $Name -ErrorAction Stop
        return ($null -ne $feature)
    } catch {
        return $false
    }
}
function Test-StigIdentityResolvable {
    param([string]$Identity)
    try {
        if ($Identity -match '^S-\d-(\d+-){1,14}\d+$') {
            if ($Identity.StartsWith('S-1-15-3-')) { return $true }
            $sid = [System.Security.Principal.SecurityIdentifier]$Identity
        } else {
            $sid = ([System.Security.Principal.NTAccount]$Identity).Translate([System.Security.Principal.SecurityIdentifier])
        }
        $null = $sid.Translate([System.Security.Principal.NTAccount])
        return $true
    } catch {
        try {
            $sid = ([System.Security.Principal.NTAccount]('NT Service\' + $Identity)).Translate([System.Security.Principal.SecurityIdentifier])
            $null = $sid.Translate([System.Security.Principal.NTAccount])
            return $true
        } catch {
            return $false
        }
    }
}
function Get-StigCompatibilitySkipRule {
    param($Definition)
    $skip = New-Object -TypeName System.Collections.Generic.List[string]
    foreach ($rule in @($Definition.Rules)) {
        $manualProperty = $rule.PSObject.Properties['IsManual']
        $duplicateProperty = $rule.PSObject.Properties['DuplicateOf']
        if (($null -ne $manualProperty -and [bool]$manualProperty.Value) -or ($null -ne $duplicateProperty -and [string]$duplicateProperty.Value)) { continue }
        $subRules = @()
        if ($null -ne $rule.PSObject.Properties['SubRules']) { $subRules = @($rule.SubRules) }
        foreach ($subRule in $subRules) {
            $resourceName = ''
            if ($null -ne $subRule.PSObject.Properties['ResourceName']) { $resourceName = [string]$subRule.ResourceName }
            if ($resourceName -eq 'WindowsFeature') {
                $featureName = ''
                if ($null -ne $subRule.PSObject.Properties['Properties'] -and $null -ne $subRule.Properties -and $subRule.Properties.ContainsKey('Name')) { $featureName = [string]$subRule.Properties['Name'] }
                if ($featureName -and -not (Test-StigWindowsFeatureNameAvailable -Name $featureName)) { $skip.Add([string]$subRule.Id) }
            } elseif (@('RegistryAccessEntry', 'NTFSAccessEntry') -contains $resourceName) {
                $principals = @()
                if ($null -ne $subRule.PSObject.Properties['AccessControlPrincipals']) { $principals = @($subRule.AccessControlPrincipals) }
                foreach ($principal in $principals) {
                    if ([string]::IsNullOrWhiteSpace([string]$principal)) { continue }
                    if (-not (Test-StigIdentityResolvable -Identity ([string]$principal))) { $skip.Add([string]$subRule.Id); break }
                }
            }
        }
    }
    return @($skip | Select-Object -Unique)
}
function Get-StigResultRuleId {
    param($Resource)
    $property = $Resource.PSObject.Properties | Where-Object { $_.Name -ieq 'ResourceId' } | Select-Object -First 1
    if ($null -eq $property) { return '' }
    $resourceId = [string]$property.Value
    if ($resourceId -match '\[\[Skip\]') { return '' }
    $match = [regex]::Match($resourceId, '\[(V-\d+(?:\.[a-z])?)\]')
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
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    param([string]$OutputPath, [string]$ChecklistPath, [switch]$InstallPrerequisites, [string]$PrerequisiteSource)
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
    $remote = Test-Path -LiteralPath 'Variable:PSSenderInfo'
    $remoteElevation = "Administrator elevation on $([Environment]::MachineName) (connect with an account that is an administrator on the target: over WinRM, UAC remote restrictions filter a local administrator's token unless it is the built-in Administrator or a domain account)"
    if ($remote) {
        # Starting PowerShell as administrator is no remedy for a remote session.
        $missing = @($missing | ForEach-Object { if ("$_" -like 'Administrator elevation*') { $remoteElevation } else { $_ } })
    }
    if ($missing.Count -gt 0 -and $InstallPrerequisites) {
        # Opt-in install, gated by its own High-impact ShouldProcess inside DisaStig. -WhatIf and an
        # explicit -Confirm:$false propagate as preferences to the nested call, so -WhatIf installs
        # nothing and -Confirm:$false never prompts. It stops when a blocker remains or when the
        # re-check still fails; a declined confirmation returns without installing, so the check
        # below still reports what is missing.
        $installParameters = @{ Source = $PrerequisiteSource }
        if ($PSBoundParameters.ContainsKey('Confirm')) { $installParameters['Confirm'] = [bool]$PSBoundParameters['Confirm'] }
        if ($WhatIfPreference) { $installParameters['WhatIf'] = $true }
        try {
            Install-StigPrerequisite @installParameters
        } catch {
            if ($remote -and $_.Exception.Message -like '*Administrator elevation (run Windows PowerShell 5.1 as Administrator)*') {
                $message = $_.Exception.Message.Replace('Administrator elevation (run Windows PowerShell 5.1 as Administrator)', $remoteElevation)
                $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'StigPrerequisiteBlocker', [System.Management.Automation.ErrorCategory]::InvalidOperation, $null))
            }
            throw
        }
        $missing = @(Get-StigMissingPrerequisite)
    }
    if ($missing.Count -gt 0) { throw ('Cannot run the PowerSTIG audit. Missing: ' + ($missing -join '; ')) }
    # Asked after every check, so -WhatIf never describes a run that would be refused; with several
    # remote targets, the preview and the question name the one they mean.
    # The operating system check is read-only, so it runs before the approval point: -WhatIf then
    # refuses an unsupported build as a real run does.
    $hostInfo = Get-StigAuditOperatingSystem
    $target = Resolve-StigAuditTarget -Caption $hostInfo.Caption -Version $hostInfo.Version -BuildNumber $hostInfo.BuildNumber -ProductType $hostInfo.ProductType -DomainRole $hostInfo.DomainRole -OperatingSystemSKU $hostInfo.OperatingSystemSKU
    $auditTarget = $resolvedOutput
    if ($remote) { $auditTarget += " on $([Environment]::MachineName)" }
    $action = 'Run the read-only PowerSTIG audit and write the JSON report'
    if ($resolvedChecklist) { $action += " and the checklist $resolvedChecklist" }
    $proceed = $false
    try {
        $proceed = $PSCmdlet.ShouldProcess($auditTarget, $action)
    } catch {
        throw "The audit did not start because the confirmation prompt failed: $($_.Exception.Message)"
    }
    if (-not $proceed) { return }
    Import-Module -Name PowerSTIG -RequiredVersion 4.30.0 -ErrorAction Stop
    $moduleBase = Get-StigPowerStigModuleBase
    $stigVersion = Select-StigRelease -Technology $target.Technology -OsVersion $target.OsVersion -OsRole $target.OsRole
    $definition = Get-StigDefinition -ModuleBase $moduleBase -Target $target -StigVersion $stigVersion
    $startedUtc = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
    $domain = Resolve-StigAuditDomain -PartOfDomain $hostInfo.PartOfDomain -DomainName $hostInfo.Domain -WarningAction $WarningPreference
    $compatibilitySkip = @(Get-StigCompatibilitySkipRule -Definition $definition)
    $compile = Invoke-StigMofCompile -Target $target -StigVersion $stigVersion -DomainName $domain.DomainName -ForestName $domain.ForestName -SkipRule $compatibilitySkip -Definition $definition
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
            # The run was approved once above; the checklist write must not ask again.
            Update-StigChecklistStatus -Path $resolvedChecklist -Results $results -Confirm:$false
        }
        return $report
    } finally {
        if (Test-Path -LiteralPath $compile.TempDirectory) { Remove-Item -LiteralPath $compile.TempDirectory -Recurse -Force -ErrorAction Continue -WhatIf:$false -Confirm:$false }  # the run was approved once; its cleanup must not ask again
    }
}
if (-not [string]::IsNullOrWhiteSpace($PrerequisiteSource) -and -not $InstallPrerequisites) {
    $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.ArgumentException]::new('-PrerequisiteSource requires -InstallPrerequisites; it names the registered repository to install the missing PowerSTIG modules from.'), 'PrerequisiteSourceRequiresInstall', [System.Management.Automation.ErrorCategory]::InvalidArgument, $null))
}
if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # The remote path sends DisaStig with -Module instead, so a target does not need it installed.
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/DisaStig/DisaStig.psd1') -ErrorAction Stop
    # Forward -Confirm only when the caller gave it, and with the value given, so -Confirm:$false
    # suppresses the prompt instead of turning it on.
    $confirmParameter = @{}
    if ($PSBoundParameters.ContainsKey('Confirm')) { $confirmParameter['Confirm'] = [bool]$PSBoundParameters['Confirm'] }
    # The try matters, as in the remote probe: under -ErrorAction SilentlyContinue a throw from a
    # failed check would otherwise carry on into the PowerSTIG import and the compile.
    try { Invoke-StigAudit -OutputPath $OutputPath -ChecklistPath $ChecklistPath -InstallPrerequisites:$InstallPrerequisites -PrerequisiteSource $PrerequisiteSource -WhatIf:$WhatIfPreference @confirmParameter } catch { throw }
} else {
    # Checked before any session opens, and raised with ThrowTerminatingError: a plain throw outside
    # a try does not stop a script run with -ErrorAction SilentlyContinue, which would then open the
    # sessions anyway.
    $refusal = $null
    foreach ($candidate in @($Session)) {
        # SSH and other transports are refused: the audit needs the WinRM Windows PowerShell 5.1 host.
        $connection = $null
        if ($null -ne $candidate -and $null -ne $candidate.Runspace) { $connection = $candidate.Runspace.ConnectionInfo }
        if ($null -eq $refusal -and $null -ne $candidate -and $connection -isnot [System.Management.Automation.Runspaces.WSManConnectionInfo]) {
            $kind = 'no connection'
            if ($null -ne $connection) { $kind = $connection.GetType().Name }
            $refusal = "With -Session, every session must be a WinRM session: the PowerSTIG audit runs on Windows PowerShell 5.1 over WinRM only. Session '$($candidate.Name)' uses $kind. Open it with New-PSSession -ComputerName."
        }
    }
    # On a target, the current location is the connecting user's own folder, so a path must be a
    # local full path there. A blank -ChecklistPath means "not given"; -OutputPath is mandatory,
    # so a blank one is refused like a relative one.
    $pathExamples = [ordered]@{ OutputPath = 'D:\Audit\stig.json'; ChecklistPath = 'D:\Audit\stig.ckl' }
    foreach ($name in $pathExamples.Keys) {
        if ($null -eq $refusal -and $PSBoundParameters.ContainsKey($name) -and ($name -eq 'OutputPath' -or -not [string]::IsNullOrWhiteSpace($PSBoundParameters[$name])) -and $PSBoundParameters[$name] -notmatch '^[A-Za-z]:[\\/]') {
            $refusal = "With a remote target, -$name must be a local full path on the target, such as $($pathExamples[$name]) (a UNC path cannot be reached from a remote session), not '$($PSBoundParameters[$name])'."
        }
    }
    # The extension needs nothing from the target, so a wrong one fails here, not once per target.
    if ($null -eq $refusal -and -not [string]::IsNullOrWhiteSpace($ChecklistPath) -and $ChecklistPath -notmatch '\.ckl$') {
        $refusal = "ChecklistPath must end in .ckl: $ChecklistPath"
    }
    # The install is High impact and a remote session cannot show its confirmation; require an
    # explicit -Confirm:$false (or -WhatIf, which installs nothing) before any session opens.
    if ($null -eq $refusal -and $InstallPrerequisites -and -not $WhatIfPreference -and -not ($PSBoundParameters.ContainsKey('Confirm') -and -not [bool]$PSBoundParameters['Confirm'])) {
        $refusal = 'With a remote target, -InstallPrerequisites installs the missing PowerSTIG modules on the target with a High-impact confirmation that a remote session cannot show; run with -Confirm:$false to approve the install, or -WhatIf to preview it.'
    }
    if ($null -ne $refusal) {
        $PSCmdlet.ThrowTerminatingError((New-Object -TypeName System.Management.Automation.ErrorRecord -ArgumentList (New-Object -TypeName System.ArgumentException -ArgumentList $refusal), 'RemoteTargetArgumentRefused', ([System.Management.Automation.ErrorCategory]::InvalidArgument), $null))
    }
    if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
        # Named, not left to New-PSSession: a $PSSessionConfigurationName preference could pick another.
        $PSBoundParameters['ConfigurationName'] = 'Microsoft.PowerShell'
    }
    # The target receives the functions as text, so it needs nothing that exists only here. DisaStig
    # travels with -Module (its manifest is Desktop 5.1 only, which the wrapper checks on the
    # target); PowerSTIG and its modules must already be there. The try matters: a throw inside the
    # audit, sent -ErrorAction SilentlyContinue, would otherwise carry on past a failed check.
    $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments)
Set-StrictMode -Version 3.0
function Test-StigWindowsFeatureNameAvailable {${function:Test-StigWindowsFeatureNameAvailable}}
function Test-StigIdentityResolvable {${function:Test-StigIdentityResolvable}}
function Get-StigCompatibilitySkipRule {${function:Get-StigCompatibilitySkipRule}}
function Get-StigResultRuleId {${function:Get-StigResultRuleId}}
function ConvertTo-StigCurrentValueText {${function:ConvertTo-StigCurrentValueText}}
function Get-StigResourceCurrentValue {${function:Get-StigResourceCurrentValue}}
function ConvertFrom-StigDscResult {${function:ConvertFrom-StigDscResult}}
function Save-StigAuditReport {${function:Save-StigAuditReport}}
function Clear-StigChecklistCache {${function:Clear-StigChecklistCache}}
function Update-StigChecklistStatus {${function:Update-StigChecklistStatus}}
function Invoke-StigAudit {${function:Invoke-StigAudit}}
try { `$report = Invoke-StigAudit @Arguments } catch { throw }
# The rows come back flat: a nested Results list would not survive the remoting serialization depth.
if (`$null -ne `$report) { `$report.Results }
"@)
    # The target does not see -WhatIf, -Confirm, -ErrorAction, -WarningAction or the preferences
    # behind them, so the values in effect here are sent. Like a local run of this Low-impact audit, it asks only
    # when $ConfirmPreference is Low, which -Confirm sets.
    # A blank -ChecklistPath means no checklist, so it is sent as empty rather than refused there.
    $checklistArgument = $ChecklistPath
    if ([string]::IsNullOrWhiteSpace($ChecklistPath)) { $checklistArgument = '' }
    $arguments = @{ OutputPath = $OutputPath; ChecklistPath = $checklistArgument; WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -eq 'Low'; ErrorAction = "$ErrorActionPreference"; WarningAction = "$WarningPreference"; InstallPrerequisites = [bool]$InstallPrerequisites; PrerequisiteSource = $PrerequisiteSource }
    if ("$VerbosePreference" -eq 'Continue') { $arguments['Verbose'] = $true }
    $modules = @(Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/DisaStig/DisaStig.psd1')
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an unreachable
    # target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -Module $modules -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
