#Requires -Version 5.1

<#
.SYNOPSIS
    Defines the private DisaStig helpers that build benchmark, recommended-value and configuration text.
.DESCRIPTION
    DisaStig.psm1 dot-sources this file to define ConvertTo-StigBenchmarkVersion,
    Get-StigRecommendedValue and Get-StigConfigurationText. Each function body has its own help.
    Running the file on its own only defines the functions.
.EXAMPLE
    Import-Module ./Modules/DisaStig/DisaStig.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Private to the DisaStig module. Windows PowerShell 5.1 (Desktop edition): the manifest
    declares Desktop, and Test-StigAuditHost enforces Windows PowerShell 5.1 at run time. Running
    the file changes nothing.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function ConvertTo-StigBenchmarkVersion {
    <#
    .SYNOPSIS
        Converts a STIG full version such as 2.3 to the benchmark form V2R3.

    .DESCRIPTION
        Splits the version on dots and returns V<major>R<minor>. A version without a dot is returned
        as V followed by the version.

    .PARAMETER FullVersion
        STIG version from the fullversion attribute of the processed STIG data.

    .EXAMPLE
        ConvertTo-StigBenchmarkVersion -FullVersion '2.3'

        Returns V2R3.

    .EXAMPLE
        ConvertTo-StigBenchmarkVersion -FullVersion '3'

        Returns V3.

    .NOTES
        Private to DisaStig. Reads nothing.
    #>
    param([string]$FullVersion)
    $parts = $FullVersion.Split('.')
    if ($parts.Count -lt 2) { return 'V' + $FullVersion }
    return 'V{0}R{1}' -f $parts[0], $parts[1]
}
function Get-StigRecommendedValue {
    <#
    .SYNOPSIS
        Builds the RecommendedValue text of a rule from its PowerSTIG sub-rules.

    .DESCRIPTION
        For each automated sub-rule, joins the Name=Value pairs of its rule node with ', ', taking an
        empty value from the organizational defaults, and joins the sub-rules with '; '. Manual
        sub-rules and metadata nodes such as Description and RawString are skipped. Returns an empty
        string when nothing is left.

    .PARAMETER Entry
        Sub-rule entries built by Get-StigDefinition, each with RuleId, RuleNode and IsManual.

    .PARAMETER OrgDefaults
        Organizational default values by rule id, each a hashtable of attribute name to value.
        Defaults to an empty hashtable.

    .EXAMPLE
        Get-StigRecommendedValue -Entry $entries -OrgDefaults $orgDefaults

        Returns, for example, 'ValueName=EnableLUA, ValueData=1'.

    .EXAMPLE
        Get-StigRecommendedValue -Entry $entries

        Builds the text without organizational defaults.

    .NOTES
        Private to DisaStig; Get-StigDefinition is the only caller. Reads nothing.
    #>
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
function Get-StigConfigurationText {
    <#
    .SYNOPSIS
        Returns the text of the DSC configuration that compiles the PowerSTIG baseline.

    .DESCRIPTION
        Builds a StigAuditConfiguration configuration for node localhost that imports PowerSTIG and
        declares the composite resource of the target with OsVersion, OsRole for a server, StigVersion
        and, when both are given, DomainName and ForestName. Single quotes in the domain and forest names
        are doubled. A SkipRule line is added only when SkipRule has IDs, so the default text is unchanged.

    .PARAMETER Target
        Target from Resolve-StigAuditTarget.

    .PARAMETER StigVersion
        STIG version from Select-StigRelease.

    .PARAMETER PowerStigVersion
        PowerSTIG module version to import. Defaults to 4.30.0.

    .PARAMETER DomainName
        Domain name to pass to PowerSTIG. Empty by default.

    .PARAMETER ForestName
        Forest name to pass to PowerSTIG. Empty by default.

    .PARAMETER SkipRule
        Rule IDs for PowerSTIG to skip. Empty by default. Throws when any ID, including an empty one,
        is not exactly V-<ASCII digits> with an optional .<letter> suffix, so no other text reaches
        the configuration.

    .PARAMETER Enforce
        Sets Enforce = $true on the PowerSTIG composite, which makes the DSC resources write the
        desired value even when another authority such as Group Policy manages it. Off by default.

    .EXAMPLE
        Get-StigConfigurationText -Target $target -StigVersion '2.3'

        Returns the configuration text without domain names.

    .EXAMPLE
        Get-StigConfigurationText -Target $target -StigVersion '2.3' -DomainName 'corp.example.com' -ForestName 'example.com'

        Returns the configuration text with the domain and forest names.

    .EXAMPLE
        Get-StigConfigurationText -Target $target -StigVersion '2.3' -Enforce

        Returns the configuration text with Enforce = $true, so settings managed by Group Policy are overwritten.

    .NOTES
        Private to DisaStig; Invoke-StigMofCompile is the only caller. Returns text only.
    #>
    param($Target, [string]$StigVersion, [string]$PowerStigVersion = '4.30.0', [string]$DomainName = '', [string]$ForestName = '', [string[]]$SkipRule = @(), [switch]$Enforce)
    $skipLine = ''
    if ($null -ne $SkipRule -and @($SkipRule).Count -gt 0) {
        foreach ($id in $SkipRule) {
            if ([string]$id -cnotmatch '\AV-[0-9]+(\.[a-z])?\z') { throw "SkipRule ID '$id' is not a rule ID such as V-253291." }
        }
        $skipLine = "            SkipRule = @('{0}')`n" -f ($SkipRule -join "', '")
    }
    $osRoleLine = ''
    if ($Target.Technology -eq 'WindowsServer') { $osRoleLine = "            OsRole = '$($Target.OsRole)'`n" }
    $enforceLine = ''
    if ($Enforce) { $enforceLine = "            Enforce = `$true`n" }
    $domainLines = ''
    if ($DomainName -and $ForestName) {
        $domainLines = "            DomainName = '{0}'`n            ForestName = '{1}'`n" -f ($DomainName -replace "'", "''"), ($ForestName -replace "'", "''")
    }
    return "configuration StigAuditConfiguration`n{`n    Import-DscResource -ModuleName PowerSTIG -ModuleVersion $PowerStigVersion`n    Node localhost`n    {`n        $($Target.Technology) Baseline`n        {`n            OsVersion = '$($Target.OsVersion)'`n$osRoleLine            StigVersion = '$StigVersion'`n$enforceLine$domainLines$skipLine        }`n    }`n}`n"
}
