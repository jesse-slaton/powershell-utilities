#Requires -Version 5.1
#Requires -PSEdition Desktop

<#
.SYNOPSIS
    Checks chosen DISA STIG registry rules against an audit report and compiles a reduced PowerSTIG
    configuration for them, on the local computer or over WinRM; with -Apply it applies and audits
    them again on the local computer only.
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

    With -Apply the script then applies the reduced MOF on the local computer. Before applying it
    writes its own backup of the current value of every chosen setting to -BackupPath and reads the
    backup back, stopping before anything is applied when the write or the read-back fails. It
    refuses to apply when the DSC Local Configuration Manager already has an applied configuration,
    unless -ReplaceExistingDscConfiguration is given. It applies once with
    Start-DscConfiguration -Wait, then audits the chosen settings again with Test-DscConfiguration,
    reporting what changed, what failed and whether a restart is needed. By default it removes the
    DSC documents afterward so the configuration does not apply itself again; -Enforce instead
    leaves the applied configuration active in the Local Configuration Manager when the apply and
    the re-audit both complete without error. That retains the configuration under the LCM's
    existing mode: ApplyOnly does not check later drift, ApplyAndMonitor detects drift without
    correcting it, and automatic correction requires ApplyAndAutoCorrect, which the script does not
    set.

    With no target parameter it runs on this computer and returns the plan object, as before.
    With -ComputerName or -Session it runs the same functions on each target over WinRM through
    Invoke-ScriptOnTarget (Modules/RemoteTarget), which sends this repository's DisaStig module
    into the session, so DisaStig is not installed there. Each target checks its own edition,
    architecture and prerequisites (PowerSTIG 4.30.0 and its modules), reads its own audit report
    at -AuditPath, checks the report against itself, prints the remote access warnings, which
    reach this console, and compiles, all in one call, so the plan cannot change between the check
    and the compile. The temp folder is removed on the target, and nothing is applied there.
    Each target returns a plan with the same properties as a local run, with PSComputerName set
    to the target: the Changes rows are custom objects, which keep every property across remoting
    (the remoting serialization depth cuts down only the properties of other object types). A target
    whose check fails writes an error and the others still run; -ErrorAction Stop makes it stop
    the run.

    A remote session cannot show the confirmation prompt, so a run against remote targets is
    refused before any session opens unless -Confirm:$false is given; -WhatIf runs every check on
    each target and returns the plan with the settings list, compiling nothing. Applying is
    supported only on the local computer: -Apply, -Enforce, -ReplaceExistingDscConfiguration and
    -BackupPath are local-only parameters, so a remote target always compiles and inspects, never
    applies.
.PARAMETER AuditPath
    Path of the JSON report that Invoke-PowerStigAudit.ps1 wrote on this computer. With a remote
    target it is the report on that target, and must be a local full path there, such as
    D:\Audit\stig.json; a relative or UNC path is refused before any session opens.
.PARAMETER RuleId
    One or more STIG rule IDs to set, such as V-253291. Sub-rule IDs such as V-253260.a are refused;
    give the rule ID and all of its sub-rules are included. Accepts pipeline input by value and by
    property name (Id or RuleId), so rows of an Invoke-PowerStigAudit.ps1 report can be piped in.
    Piped IDs are collected first, a duplicate is counted once, and the check, the single
    confirmation, the compile and the result cover all of them together. Without pipeline input a
    rule ID given twice is refused. If something is piped but no rule ID arrives (an empty
    pipeline), or any ID is blank or null, the script stops with an error and selects nothing; it
    never falls back to other rules. An object with neither property is refused when its text is
    not a rule ID. Do not combine piped IDs with -RuleId. With remote targets every target gets
    the same rule IDs in one call.
.PARAMETER ComputerName
    The computers to compile on over WinRM. SSH is not offered: PowerSTIG needs Windows PowerShell
    5.1.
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
.PARAMETER Apply
    Applies the reduced configuration on the local computer after compiling it, then audits the
    chosen settings again. Requires -BackupPath. Local only: it is not available with -ComputerName
    or -Session. Without it the script compiles and inspects only, and changes nothing.
.PARAMETER Enforce
    Leaves the applied configuration active in the DSC Local Configuration Manager instead of
    removing its documents after the apply. This retains the configuration under the Local
    Configuration Manager's existing mode; automatic correction is not enabled by this switch:
    ApplyOnly does not check later drift, ApplyAndMonitor detects drift without correcting it, and
    automatic correction requires ApplyAndAutoCorrect, which the script does not set. Requires
    -Apply; when an existing DSC configuration is present, -ReplaceExistingDscConfiguration is
    also required. Local only. The switch is honored only when the apply and the re-audit complete
    without error; a failed apply still removes the documents. The script never changes the Local
    Configuration Manager, so its RebootNodeIfNeeded setting keeps its current value. If that value
    is already true, DSC can still reboot automatically when a setting requests a restart; the
    report includes the restart request in NeedsRestart.
.PARAMETER ReplaceExistingDscConfiguration
    Applies even when the DSC Local Configuration Manager already has an applied configuration.
    Requires -Apply. Local only. Without it, an existing configuration refuses the apply and
    changes nothing.
.PARAMETER BackupPath
    Path of the JSON backup the script writes before applying. It overwrites an existing file at
    this path, so use a distinct path for each apply if you need to keep earlier backups. It records
    the current value of every chosen HKEY_LOCAL_MACHINE setting only; it does not preserve prior
    Registry.pol entries, other Group Policy or registry state, or the DSC configuration documents
    removed after the apply. Restoring from the backup is not part of this release. Required with
    -Apply and refused without it. Local only.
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
.EXAMPLE
    .\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291 -Apply -BackupPath C:\Temp\stig-backup-v253291.json

    Backs up the current value, applies the reduced configuration after one confirmation, removes
    the DSC documents, audits again and reports what changed, what failed and whether a restart is
    needed.
.EXAMPLE
    .\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291 -Apply -BackupPath C:\Temp\stig-backup-enforce.json -Enforce -ReplaceExistingDscConfiguration

    Applies the reduced configuration and retains it in the DSC Local Configuration Manager under
    that manager's existing mode instead of removing the documents afterward; automatic correction
    depends on the Local Configuration Manager mode and is not enabled by this script.
.EXAMPLE
    .\Set-DisaStigSettings.ps1 -ComputerName PC01, PC02 -AuditPath D:\Audit\stig.json -RuleId V-253291 -Confirm:$false

    Compiles the reduced configuration on PC01 and PC02 over WinRM, each from the report at
    D:\Audit\stig.json on itself, and returns one plan per target with PSComputerName set.
    -Confirm:$false is required: a remote session cannot ask.
.EXAMPLE
    $session = New-PSSession -ComputerName SRV01
    .\Set-DisaStigSettings.ps1 -Session $session -AuditPath D:\Audit\stig.json -RuleId V-253291, V-253260 -WhatIf

    Checks both rules against the report and SRV01 in a session you opened, prints the warnings,
    and returns the settings list without compiling; the session stays open.
.NOTES
    Windows PowerShell 5.1 (Desktop edition, 64-bit) only, elevated, with the same PowerSTIG 4.30.0
    prerequisites as Invoke-PowerStigAudit.ps1. Run the audit first on the same computer.

    Group Policy can undo these settings. A RegistryPolicyFile rule writes the local policy file
    (Registry.pol); a domain Group Policy Object that sets the same value wins at the next Group
    Policy refresh, and a Registry rule under a Policies key can be overwritten the same way. Change
    the Group Policy Object instead when one manages the setting.

    A setting that blocks remote access can lock you out. Keep local console access, such as a
    hypervisor console or an out-of-band management port, when you apply settings.

    Applying records the current value of every chosen setting in the JSON backup at -BackupPath
    before anything is applied, and refuses to apply when that backup cannot be written or read
    back. The backup covers only those selected effective HKEY_LOCAL_MACHINE values: it does not
    preserve prior Registry.pol entries, other Group Policy or registry state, or the DSC
    configuration documents removed after the apply. The file at -BackupPath is overwritten if it
    already exists. Restoring from that backup is not part of this release: the script cannot undo
    an apply, so keep a virtual machine snapshot or another recovery point before you apply. A
    restart may be needed for some settings to take effect;
    the report reads the reboot request from the DSC Local Configuration Manager's status
    (RebootRequested). The script does not change the Local Configuration Manager, so its
    RebootNodeIfNeeded setting keeps its current value; if that value is already true, DSC can
    reboot automatically when a setting requests a restart. By default the applied configuration
    is removed from the Local Configuration Manager afterward, so it applies once and does not
    come back; with -Enforce the configuration is retained there under the Local Configuration
    Manager's existing mode (ApplyOnly does not check later drift, ApplyAndMonitor detects drift
    without correcting it, and automatic correction requires ApplyAndAutoCorrect, which the script
    does not set). A Group Policy Object that manages a setting can still reapply it at its next
    refresh.

    Not standalone: the script imports this repository's DisaStig module from
    ../../Modules/DisaStig relative to the script, so copy that folder with it. Remote targets
    also need ../../Modules/RemoteTarget on this computer.

    Remote targets: WinRM only, on the default Microsoft.PowerShell endpoint (64-bit Windows
    PowerShell 5.1) unless -ConfigurationName names another; a PowerShell 7 or 32-bit endpoint is
    refused on the target before any work. -Confirm:$false is required (or -WhatIf), because a
    remote session cannot show the confirmation prompt. The audit report must be on the target,
    written there by Invoke-PowerStigAudit.ps1 (its -ComputerName runs do that). PowerSTIG 4.30.0
    and its required modules must be installed on each target; this script does not install them,
    and a target without them reports what is missing. The connecting account must be an
    administrator on the target. Nothing is applied on a target: the MOF is compiled, checked and
    returned as text, as in a local run; -Apply is local-only and cannot be combined with a remote
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Set-DisaStigSettings/
#>
[CmdletBinding(DefaultParameterSetName = 'Local', SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param(
    # Positions 0 and 1 are explicit: before the target parameter sets these two were positional
    # by declaration order, and an existing call such as .\Set-DisaStigSettings.ps1 C:\a.json V-1
    # must keep binding.
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$AuditPath,
    # The Allow attributes let a blank or null piped ID reach the process block, which stops with
    # an error; otherwise the binder drops that record with a non-terminating error and the
    # script goes on with the other IDs.
    [Parameter(Mandatory = $true, Position = 1, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
    [Alias('Id')]
    [AllowNull()]
    [AllowEmptyString()]
    [AllowEmptyCollection()]
    [string[]]$RuleId,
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
    # Applying is local-only: these parameters exist only in the Local set, so a remote run never
    # binds them and cannot apply.
    [Parameter(ParameterSetName = 'Local')]
    [switch]$Apply,
    [Parameter(ParameterSetName = 'Local')]
    [switch]$Enforce,
    [Parameter(ParameterSetName = 'Local')]
    [switch]$ReplaceExistingDscConfiguration,
    [Parameter(ParameterSetName = 'Local')]
    [string]$BackupPath
)
begin {
    Set-StrictMode -Version 3.0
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
        param([string]$AuditPath, [string[]]$RuleId, [switch]$Apply, [switch]$Enforce, [switch]$ReplaceExistingDscConfiguration, [string]$BackupPath)
        # Modules read the global preference; with -File -WhatIf, the modules loaded here would print
        # What if lines for their own Set-Alias calls. The preflight only reads, and ShouldProcess below
        # still sees -WhatIf.
        $whatIf = $global:WhatIfPreference
        try {
            $global:WhatIfPreference = $false
            Test-StigAuditHost
            $report = Read-StigAuditReport -Path $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($AuditPath)
            $missing = @(Get-StigMissingPrerequisite)
            if (Test-Path -LiteralPath 'Variable:PSSenderInfo') {
                # Starting PowerShell as administrator is no remedy for a remote session.
                $missing = @($missing | ForEach-Object { if ("$_" -like 'Administrator elevation*') { "Administrator elevation on $([Environment]::MachineName) (connect with an account that is an administrator on the target: over WinRM, UAC remote restrictions filter a local administrator's token unless it is the built-in Administrator or a domain account)" } else { $_ } })
            }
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
            Applied = $false; BackupPath = ''; AppliedChanges = @(); Changed = @(); Failed = @(); NeedsRestart = $false
        }
        # A prompt that cannot ask throws. The catch keeps that from going on to the compile under
        # -ErrorAction SilentlyContinue, where a throw in a catch does not stop the function.
        $verb = if ($Apply) { 'Apply' } else { 'Compile a reduced STIG configuration for' }
        $proceed = $false
        try {
            $proceed = $PSCmdlet.ShouldProcess($result.ComputerName, "$verb $($changes.Count) $(if ($changes.Count -eq 1) { 'setting' } else { 'settings' }) in $($selectedIds -join ', ')")
        } catch {
            throw "The run did not start because the confirmation prompt failed: $($_.Exception.Message)"
        }
        if (-not $proceed) { return $result }
        $compile = $null
        try {
            $domain = Resolve-StigAuditDomain -PartOfDomain $hostInfo.PartOfDomain -DomainName $hostInfo.Domain -WarningAction $WarningPreference
            $compile = Invoke-StigMofCompile -Target $target -StigVersion $stigVersion -DomainName $domain.DomainName -ForestName $domain.ForestName -SkipRule (Get-StigSkipRule -Definition $definition -SelectedRuleId $selectedIds) -Definition $definition
            $reduced = Get-StigReducedMof -Text ([System.IO.File]::ReadAllText($compile.MofPath)) -Changes $changes -SelectedRuleId $selectedIds
            $result.Compiled = $true; $result.MofText = $reduced.Text; $result.KeptResourceIds = $reduced.Kept; $result.DroppedResourceIds = $reduced.Dropped
            if (-not $Apply) { return $result }
            # Write the reduced MOF over the compiled one in the compiler's own encoding, then give it
            # a checksum, so the apply pushes exactly the selected resources and the checksum covers
            # the same bytes Start-DscConfiguration reads.
            $mofBytes = [System.IO.File]::ReadAllBytes($compile.MofPath)
            $mofEncoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
            if ($mofBytes.Length -ge 2 -and $mofBytes[0] -eq 0xFF -and $mofBytes[1] -eq 0xFE) { $mofEncoding = [System.Text.Encoding]::Unicode }
            elseif ($mofBytes.Length -ge 3 -and $mofBytes[0] -eq 0xEF -and $mofBytes[1] -eq 0xBB -and $mofBytes[2] -eq 0xBF) { $mofEncoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true }
            [System.IO.File]::WriteAllText($compile.MofPath, $reduced.Text, $mofEncoding)
            New-DscChecksum -Path $compile.MofPath -Force -Confirm:$false -WhatIf:$false -ErrorAction Stop
            # A configuration already on the node applies itself again at the next consistency check.
            # Refuse it unless the caller said to replace it, before anything is backed up or applied.
            if ((Test-StigExistingDscDocument) -and -not $ReplaceExistingDscConfiguration) {
                throw 'The DSC Local Configuration Manager already has an applied configuration. Pass -ReplaceExistingDscConfiguration to replace it, or remove it first; nothing was applied.'
            }
            $resolvedBackup = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($BackupPath)
            $result.BackupPath = Write-StigSettingsBackup -Changes $changes -BackupPath $resolvedBackup -ComputerName $result.ComputerName -Benchmark $definition.Benchmark -BenchmarkVersion $definition.BenchmarkVersion
            # Capture actual compliance immediately before applying; the saved audit report can be stale.
            $beforeRows = @(Get-StigSettingState -MofPath $compile.MofPath -Changes $changes)
            $afterRows = $null; $applySucceeded = $false; $rebootRequested = $false
            $applyFailure = $null; $cleanupFailure = $null
            try {
                Start-DscConfiguration -Wait -Path $compile.TempDirectory -ErrorAction Stop
                $rebootRequested = [bool](Get-StigObjectValue -InputObject (Get-DscConfigurationStatus -ErrorAction Stop | Select-Object -First 1) -Name 'RebootRequested')
                $afterRows = @(Get-StigSettingState -MofPath $compile.MofPath -Changes $changes)
                $applySucceeded = $true
            } catch {
                $applyFailure = $_
            } finally {
                # Leave no configuration that applies itself again, unless -Enforce asked to keep it
                # and the apply and re-audit both completed without error. This stays in finally so
                # pipeline cancellation still attempts cleanup.
                if (-not $Enforce -or -not $applySucceeded) {
                    try {
                        Remove-DscConfigurationDocument -Stage Current, Pending, Previous -Confirm:$false -WhatIf:$false -ErrorAction Stop
                        if (Test-StigDscDocumentPresent) { throw 'The DSC configuration documents are still present after removal' }
                    } catch {
                        $cleanupFailure = $_
                    }
                }
            }
            if ($null -ne $applyFailure) {
                $failureMessage = "Applying the selected rules ($($selectedIds -join ', ')) failed: $($applyFailure.Exception.Message)."
                if ($null -eq $cleanupFailure) {
                    $failureMessage += ' The DSC configuration documents were removed.'
                } else {
                    $failureMessage += " Removing the DSC configuration documents also failed: $($cleanupFailure.Exception.Message)."
                }
                $failureMessage += " The previous values are in the backup at '$($result.BackupPath)' or a snapshot."
                throw $failureMessage
            }
            if ($null -ne $cleanupFailure) {
                throw "The selected rules ($($selectedIds -join ', ')) were applied and audited, but removing the DSC configuration documents failed: $($cleanupFailure.Exception.Message). The backup is at '$($result.BackupPath)'; remove the documents manually or use a snapshot."
            }
            $applied = @(); $changedIds = @(); $failedIds = @()
            foreach ($selectedId in $selectedIds) {
                $ruleBefore = @($beforeRows | Where-Object { $_.RuleId -eq $selectedId })
                $beforeState = 'Passed'
                if (@($ruleBefore | Where-Object { $_.State -ne 'Passed' }).Count -gt 0) { $beforeState = 'Failed' }
                $ruleAfter = @($afterRows | Where-Object { $_.RuleId -eq $selectedId })
                $afterState = 'Passed'
                if (@($ruleAfter | Where-Object { $_.State -ne 'Passed' }).Count -gt 0) { $afterState = 'Failed' }
                $applied += [pscustomobject]@{ RuleId = $selectedId; Before = $beforeState; After = $afterState }
                if ($afterState -ne 'Passed') { $failedIds += $selectedId } elseif ($beforeState -ne 'Passed') { $changedIds += $selectedId }
            }
            $result.Applied = $true
            $result.AppliedChanges = @($applied)
            $result.Changed = @($changedIds)
            $result.Failed = @($failedIds)
            $result.NeedsRestart = $rebootRequested
            return $result
        } finally {
            if ($null -ne $compile -and (Test-Path -LiteralPath $compile.TempDirectory)) { Remove-Item -LiteralPath $compile.TempDirectory -Recurse -Force -ErrorAction Continue -WhatIf:$false -Confirm:$false }
        }
    }
    function Get-StigResourceRuleId {
        # Maps a DSC result entry's ResourceId to its sub-rule ID (V-253291 or V-253291.a). Returns
        # an empty string for the configuration document and RefreshRegistryPolicy, which no rule owns.
        param($Resource)
        if ($null -eq $Resource) { return '' }
        $property = $Resource.PSObject.Properties | Where-Object { $_.Name -ieq 'ResourceId' } | Select-Object -First 1
        if ($null -eq $property) { return '' }
        $match = [regex]::Match([string]$property.Value, '\[(V-\d+(?:\.[a-z])?)\]')
        if ($match.Success) { return $match.Groups[1].Value }
        return ''
    }
    function Get-StigRegistryValue {
        # Reads the current value of a chosen setting from the registry for the backup. Registry keys
        # are full HKEY_LOCAL_MACHINE paths; a RegistryPolicyFile key is relative to HKEY_LOCAL_MACHINE.
        param([string]$Key, [string]$ValueName)
        $subKey = $Key
        if ($subKey -match '^HKEY_LOCAL_MACHINE\\(?<rest>.+)$') { $subKey = $Matches['rest'] }
        $registryKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($subKey)
        if ($null -eq $registryKey) { return [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null } }
        try {
            if (@($registryKey.GetValueNames()) -notcontains $ValueName) { return [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null } }
            $value = $registryKey.GetValue($ValueName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            $kind = $registryKey.GetValueKind($ValueName).ToString()
            return [pscustomobject]@{ Exists = $true; ValueType = $kind; ValueData = $value }
        } finally { $registryKey.Dispose() }
    }
    function Test-StigDscDocumentPresent {
        # Windows stores the current, pending and previous DSC configuration as Current.mof,
        # Pending.mof and Previous.mof under $env:windir\System32\Configuration.
        $configurationFolder = Join-Path -Path $env:windir -ChildPath 'System32\Configuration'
        foreach ($name in 'Current.mof', 'Pending.mof', 'Previous.mof') {
            if (Test-Path -LiteralPath (Join-Path -Path $configurationFolder -ChildPath $name) -PathType Leaf) { return $true }
        }
        return $false
    }
    function Test-StigExistingDscDocument {
        # Detects an applied DSC configuration from the Local Configuration Manager's documents rather
        # than its consistency history (which survives Remove-DscConfigurationDocument); any of the
        # three documents means a configuration is (or was) applied.
        return (Test-StigDscDocumentPresent)
    }
    function Write-StigSettingsBackup {
        # Writes the script's own JSON backup of the chosen values and reads it back. Stops (throws)
        # when the write or the read-back fails, so the caller never applies without a verified backup.
        param([object[]]$Changes, [string]$BackupPath, [string]$ComputerName, [string]$Benchmark, [string]$BenchmarkVersion)
        $values = @()
        foreach ($change in @($Changes)) {
            $current = Get-StigRegistryValue -Key $change.Key -ValueName $change.ValueName
            $values += [pscustomobject]@{ RuleId = $change.RuleId; SubRuleId = $change.SubRuleId; ResourceName = $change.ResourceName; Key = $change.Key; ValueName = $change.ValueName; ValueType = $change.ValueType; Existed = $current.Exists; CurrentValueType = $current.ValueType; ValueData = $current.ValueData }
        }
        $backup = [pscustomobject][ordered]@{
            Tool = 'Set-DisaStigSettings'; SchemaVersion = 1; ComputerName = $ComputerName
            Benchmark = $Benchmark; BenchmarkVersion = $BenchmarkVersion
            CreatedUtc = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
            Values = @($values)
        }
        $json = ConvertTo-Json -InputObject $backup -Depth 5
        $utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
        [System.IO.File]::WriteAllText($BackupPath, $json, $utf8NoBom)
        # Verify the backup by reading it back: a chosen setting missing from it stops the apply.
        try {
            $check = Get-Content -LiteralPath $BackupPath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        } catch {
            throw "The backup at '$BackupPath' could not be read back; nothing was applied. $($_.Exception.Message)"
        }
        $recorded = @{}
        foreach ($entry in @($check.Values)) { $recorded[[string]$entry.SubRuleId] = $true }
        foreach ($change in @($Changes)) {
            if (-not $recorded.ContainsKey($change.SubRuleId)) { throw "The backup at '$BackupPath' does not record sub-rule $($change.SubRuleId); nothing was applied." }
        }
        return $BackupPath
    }
    function Get-StigSettingState {
        # Audits the chosen settings against the reduced MOF and returns one row per sub-rule with
        # its State (Passed or Failed). A sub-rule with no DSC result entry is Failed.
        param([string]$MofPath, [object[]]$Changes)
        $dscResult = Test-DscConfiguration -ReferenceConfiguration $MofPath -ErrorAction Stop
        $states = @{}
        foreach ($resource in @($dscResult.ResourcesInDesiredState)) {
            if ($null -eq $resource) { continue }
            $id = Get-StigResourceRuleId -Resource $resource
            if ($id -and -not $states.ContainsKey($id)) { $states[$id] = 'Passed' }
        }
        foreach ($resource in @($dscResult.ResourcesNotInDesiredState)) {
            if ($null -eq $resource) { continue }
            $id = Get-StigResourceRuleId -Resource $resource
            if ($id) { $states[$id] = 'Failed' }
        }
        $rows = @()
        foreach ($change in @($Changes)) {
            $state = 'Failed'
            if ($states.ContainsKey($change.SubRuleId)) { $state = $states[$change.SubRuleId] }
            $rows += [pscustomobject]@{ RuleId = $change.RuleId; SubRuleId = $change.SubRuleId; State = $state }
        }
        return @($rows)
    }
    # The rule ID refusals below are raised with ThrowTerminatingError: under -ErrorAction
    # SilentlyContinue a plain throw in the process block moves on to the next piped record, and the
    # end block would then run, or send to the targets, the IDs that remain.
    $ruleIdError = { param([string]$Message, [string]$ErrorId) New-Object -TypeName System.Management.Automation.ErrorRecord -ArgumentList (New-Object -TypeName System.ArgumentException -ArgumentList $Message), $ErrorId, ([System.Management.Automation.ErrorCategory]::InvalidArgument), $null }
    $applyError = { param([string]$Message, [string]$ErrorId) New-Object -TypeName System.Management.Automation.ErrorRecord -ArgumentList (New-Object -TypeName System.ArgumentException -ArgumentList $Message), $ErrorId, ([System.Management.Automation.ErrorCategory]::InvalidArgument), $null }
    $collectedRuleIds = New-Object -TypeName System.Collections.Generic.List[string]
    $seenRuleIds = New-Object -TypeName System.Collections.Generic.HashSet[string] -ArgumentList ([System.StringComparer]::OrdinalIgnoreCase)
}
process {
    $pipelineInput = $PSCmdlet.MyInvocation.ExpectingInput
    $blankMessage = 'RuleId has a blank or null value. Give rule IDs such as V-253291; nothing was selected.'
    if ($null -eq $RuleId) { $PSCmdlet.ThrowTerminatingError((& $ruleIdError $blankMessage 'RuleIdBlank')) }
    if (@($RuleId).Count -eq 0) { $PSCmdlet.ThrowTerminatingError((& $ruleIdError 'RuleId is empty. Give at least one rule ID such as V-253291.' 'RuleIdEmpty')) }
    foreach ($id in $RuleId) {
        $blank = if ($pipelineInput) { [string]::IsNullOrWhiteSpace($id) } else { [string]::IsNullOrEmpty($id) }
        if ($blank) { $PSCmdlet.ThrowTerminatingError((& $ruleIdError $blankMessage 'RuleIdBlank')) }
        if (-not $pipelineInput) { $collectedRuleIds.Add($id) } elseif ($seenRuleIds.Add($id)) { $collectedRuleIds.Add($id) }
    }
}
end {
    # Repeated from begin: Tests/Test-PowerShellStandards.ps1 looks for it in the end block.
    Set-StrictMode -Version 3.0
    if ($collectedRuleIds.Count -eq 0) {
        if ($PSCmdlet.MyInvocation.ExpectingInput) { $PSCmdlet.ThrowTerminatingError((& $ruleIdError 'No rule IDs arrived from the pipeline, so no settings were selected. Pipe rule IDs, or objects with an Id or RuleId property.' 'RuleIdNone')) }
        $PSCmdlet.ThrowTerminatingError((& $ruleIdError 'RuleId is empty. Give at least one rule ID such as V-253291.' 'RuleIdEmpty'))
    }
    if ($PSCmdlet.ParameterSetName -eq 'Local') {
        # Apply refusals raised before any work, with ThrowTerminatingError so -ErrorAction
        # SilentlyContinue cannot carry on into the apply.
        if ($Apply -and [string]::IsNullOrWhiteSpace($BackupPath)) {
            $PSCmdlet.ThrowTerminatingError((& $applyError '-Apply needs -BackupPath: the script writes its own backup of the chosen values before applying, and it refuses to apply without a place to write it.' 'ApplyNeedsBackupPath'))
        }
        if (-not $Apply -and $PSBoundParameters.ContainsKey('BackupPath') -and -not [string]::IsNullOrWhiteSpace($BackupPath)) {
            $PSCmdlet.ThrowTerminatingError((& $applyError '-BackupPath needs -Apply: nothing is backed up when the script only compiles and inspects.' 'BackupPathNeedsApply'))
        }
        if (-not $Apply -and $ReplaceExistingDscConfiguration) {
            $PSCmdlet.ThrowTerminatingError((& $applyError '-ReplaceExistingDscConfiguration needs -Apply: nothing is applied or replaced when the script only compiles and inspects.' 'ReplaceNeedsApply'))
        }
        if (-not $Apply -and $Enforce) {
            $PSCmdlet.ThrowTerminatingError((& $applyError '-Enforce needs -Apply: it keeps a configuration applied by -Apply active, and nothing is applied when the script only compiles and inspects.' 'EnforceNeedsApply'))
        }
        # The remote path sends DisaStig with -Module instead, so a target does not need it installed.
        Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/DisaStig/DisaStig.psd1') -ErrorAction Stop
        # The try matters, as in the remote probe: under -ErrorAction SilentlyContinue a throw from a
        # failed check would otherwise carry on to the next step.
        try { Set-StigSetting -AuditPath $AuditPath -RuleId $collectedRuleIds.ToArray() -Apply:$Apply -Enforce:$Enforce -ReplaceExistingDscConfiguration:$ReplaceExistingDscConfiguration -BackupPath $BackupPath } catch { throw }
        return
    }
    # Checked before any session opens, and raised with ThrowTerminatingError: a plain throw outside
    # a try does not stop a script run with -ErrorAction SilentlyContinue, which would then open the
    # sessions anyway.
    $refusal = $null
    foreach ($candidate in @($Session)) {
        # SSH and other transports are refused: PowerSTIG needs the WinRM Windows PowerShell 5.1 host.
        $connection = $null
        if ($null -ne $candidate -and $null -ne $candidate.Runspace) { $connection = $candidate.Runspace.ConnectionInfo }
        if ($null -eq $refusal -and $null -ne $candidate -and $connection -isnot [System.Management.Automation.Runspaces.WSManConnectionInfo]) {
            $kind = 'no connection'
            if ($null -ne $connection) { $kind = $connection.GetType().Name }
            $refusal = "With -Session, every session must be a WinRM session: PowerSTIG runs on Windows PowerShell 5.1 over WinRM only. Session '$($candidate.Name)' uses $kind. Open it with New-PSSession -ComputerName."
        }
    }
    # On a target, the current location is the connecting user's own folder, so the report path
    # must be a local full path there.
    if ($null -eq $refusal -and $AuditPath -notmatch '^[A-Za-z]:[\\/]') {
        $refusal = "With a remote target, -AuditPath must be a local full path on the target, such as D:\Audit\stig.json (a UNC path cannot be reached from a remote session), not '$AuditPath'."
    }
    # Decision 8 of #304: this script is ConfirmImpact High and a remote session cannot show the
    # confirmation prompt, so a remote run needs -Confirm:$false, or -WhatIf, which compiles nothing.
    $approved = [bool]$WhatIfPreference -or ($PSBoundParameters.ContainsKey('Confirm') -and -not [bool]$PSBoundParameters['Confirm'])
    if ($null -eq $refusal -and -not $approved) {
        $refusal = 'A run against remote targets needs -Confirm:$false: this script asks before it compiles (ConfirmImpact High), and a remote session cannot show the confirmation prompt. Pass -Confirm:$false to compile, or -WhatIf to see the plan; nothing was run.'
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
    # run, sent -ErrorAction SilentlyContinue, would otherwise carry on past a failed check.
    $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments)
Set-StrictMode -Version 3.0
function Get-StigObjectValue {${function:Get-StigObjectValue}}
function Read-StigAuditReport {${function:Read-StigAuditReport}}
function Assert-StigReportHost {${function:Assert-StigReportHost}}
function ConvertTo-StigRegistryTarget {${function:ConvertTo-StigRegistryTarget}}
function Resolve-StigRuleSelection {${function:Resolve-StigRuleSelection}}
function Get-StigSkipRule {${function:Get-StigSkipRule}}
function Get-StigCutOffWarning {${function:Get-StigCutOffWarning}}
function ConvertFrom-StigMofString {${function:ConvertFrom-StigMofString}}
function ConvertFrom-StigMofText {${function:ConvertFrom-StigMofText}}
function Get-StigMofProperty {${function:Get-StigMofProperty}}
function Assert-StigMofResourceProperty {${function:Assert-StigMofResourceProperty}}
function Select-StigMofInstance {${function:Select-StigMofInstance}}
function Get-StigReducedMof {${function:Get-StigReducedMof}}
function Set-StigSetting {${function:Set-StigSetting}}
try { Set-StigSetting @Arguments } catch { throw }
"@)
    # The target does not see -WhatIf, -ErrorAction, -WarningAction or the preferences behind them,
    # so the values in effect here are sent: the target's own warning preference must not decide
    # whether the remote access warnings show. Confirm is always off there: a run that gets this
    # far was given -Confirm:$false or -WhatIf.
    $arguments = @{ AuditPath = $AuditPath; RuleId = $collectedRuleIds.ToArray(); WhatIf = [bool]$WhatIfPreference; Confirm = $false; ErrorAction = "$ErrorActionPreference"; WarningAction = "$WarningPreference" }
    if ("$VerbosePreference" -eq 'Continue') { $arguments['Verbose'] = $true }
    $modules = @(Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/DisaStig/DisaStig.psd1')
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: a failing target
    # then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -Module $modules -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
