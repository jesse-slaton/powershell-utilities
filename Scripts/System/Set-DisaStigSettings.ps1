#Requires -Version 5.1
#Requires -PSEdition Desktop

<#
.SYNOPSIS
    Checks chosen DISA STIG registry rules against an audit report and compiles a reduced PowerSTIG
    configuration for them, on the local computer or over WinRM; with -Apply it applies and audits
    them again on the local computer only, and with -Restore it puts back the values recorded in a
    backup.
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

    -Apply with a RegistryPolicyFile rule first checks the local policy file (Registry.pol).
    GPRegistryPolicyDsc 1.3.1, which PowerSTIG uses for these rules, writes the whole file again and
    cannot keep every entry. If any entry would change, or the file cannot be read, the script
    stops with an error before it asks, backs up, compiles or applies anything, also with -WhatIf.
    The error names the entries at risk, never their data. Entries that stop it include binary
    values, empty strings, text or names outside ASCII, a semicolon in a name, and data that does
    not fit its type. Some computers are refused for this reason, for example when certificate or
    Encrypting File System policies are set locally. There is no switch to go on anyway. Choose only
    Registry rules for -Apply on such a computer, and set the RegistryPolicyFile rules in the Local
    Group Policy Editor or a domain Group Policy Object. Compiling without -Apply is not affected.

    With -Restore the script puts back every value recorded in a backup that -Apply wrote, on the
    local computer only. It first checks the whole backup: the tool, schema 2, this computer's name,
    OS version and OS build, and that every value is a known kind under HKEY_LOCAL_MACHINE with data
    that fits. A schema 1 backup is refused, because it does not record the local policy file. It
    also stops when the Local Configuration Manager has an applied configuration, unless
    -ReplaceExistingDscConfiguration is given. It warns about a value that changed after the apply,
    then asks once for the whole restore. -WhatIf changes nothing and returns the plan in Values:
    the current value, the recorded value and the action for each setting.

    The restore removes the DSC documents if asked, puts back or removes the recorded entries in the
    local policy file (Registry.pol) without changing its other entries, refreshes the machine
    policy once with gpupdate, and writes the registry values. A value that did not exist before the
    apply is deleted. Then it reads everything back. A setting is in Restored only when its registry
    value, and its policy file entry if it has one, match the backup. A setting that failed does not
    stop the others: it is in Failed with the reason, and the script writes an error for it.
    PolicyRefresh has the result of the policy refresh. When the refresh fails, or the policy file
    cannot be edited, every RegistryPolicyFile setting is in Failed, because Windows can still
    change its value: fix the cause, then run the same -Restore again. PolicyFileCopy is empty
    unless the earlier policy file, which is kept beside the new one during the edit, could not be
    deleted afterwards; it then has that path.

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
    With -Apply, applies even when the DSC Local Configuration Manager already has an applied
    configuration, and so replaces it. With -Restore, removes that configuration's documents and
    checks that they are gone before it restores anything, because a kept configuration could set
    the values again. The removed documents are not backed up.
    Requires -Apply or -Restore. Local only. Without it, an existing configuration refuses the
    apply or the restore and changes nothing.
.PARAMETER BackupPath
    Path of the script's own JSON backup. With -Apply the script writes it before applying; it
    overwrites an existing file at this path, so use a distinct path for each apply if you need to
    keep earlier backups. With -Restore the script reads it and does not change it. Required with
    both. Local only. Keep it in a folder that only administrators can write to: a restore writes
    what the file says to HKEY_LOCAL_MACHINE.
.PARAMETER Restore
    Restores every value in the backup at -BackupPath. It does not accept -AuditPath, -RuleId or
    pipeline input. Local only: it is not available with -ComputerName or -Session. It needs
    administrator elevation, but not PowerSTIG or its modules. Check the list from -WhatIf first.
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
    .\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291 -Apply -BackupPath C:\StigBackup\v253291.json

    Backs up the current value, applies the reduced configuration after one confirmation, removes
    the DSC documents, audits again and reports what changed, what failed and whether a restart is
    needed. C:\StigBackup must exist, and only administrators should be able to write to it.
.EXAMPLE
    .\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291 -Apply -BackupPath C:\StigBackup\enforce.json -Enforce -ReplaceExistingDscConfiguration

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
.EXAMPLE
    .\Set-DisaStigSettings.ps1 -Restore -BackupPath C:\StigBackup\v253291.json -WhatIf | Select-Object -ExpandProperty Values
    .\Set-DisaStigSettings.ps1 -Restore -BackupPath C:\StigBackup\v253291.json

    Lists what a restore would change, then puts the recorded values back after one confirmation
    and reports what was restored and what failed.
.NOTES
    Windows PowerShell 5.1 (Desktop edition, 64-bit) only, elevated. Checking, compiling and applying
    also need the same PowerSTIG 4.30.0 prerequisites as Invoke-PowerStigAudit.ps1, and its audit
    report from the same computer. -Restore needs neither.

    Group Policy can undo these settings. A RegistryPolicyFile rule writes the local policy file
    (Registry.pol); a domain Group Policy Object that sets the same value wins at the next Group
    Policy refresh, and a Registry rule under a Policies key can be overwritten the same way. Change
    the Group Policy Object instead when one manages the setting.

    A setting that blocks remote access can lock you out. Keep local console access, such as a
    hypervisor console or an out-of-band management port, when you apply settings.

    Applying records the current value of every chosen setting in the JSON backup at -BackupPath
    before anything is applied, and refuses to apply when that backup cannot be written or read
    back. For each setting the backup records the STIG value, the HKEY_LOCAL_MACHINE value before
    the apply and, for a RegistryPolicyFile rule, the entry in the local policy file. Keep a virtual
    machine snapshot or another recovery point before you apply: -Restore is not a full undo.

    Keep the backup in a folder that only administrators can write to, not in C:\Temp. A restore
    runs elevated and writes the values in the file, so anyone who can change the file can choose
    them. Run the restore with -WhatIf first and check every row.

    A restore cannot undo:
    - other Group Policy or registry state, such as the version count in gpt.ini
    - entries of other policies in Registry.pol that an apply changed before this script checked
      for them
    - a domain Group Policy Object, which sets its values again at the next refresh
    - registry keys the apply created: a key left empty stays, and so does an empty policy file
    - DSC documents that the apply or the restore removed or replaced
    - what a setting did while it was active, such as a refused logon or a changed file
    Some restored settings need a restart or a new sign-in to take effect. The script cannot tell
    which, so it does not report it.

    A restart may be needed for some settings to take effect;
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
    # must keep binding. -AuditPath and -RuleId are not in the Restore set: a restore reads the
    # whole backup and neither requires nor accepts an audit report or rule IDs.
    [Parameter(Mandatory = $true, Position = 0, ParameterSetName = 'Local')]
    [Parameter(Mandatory = $true, Position = 0, ParameterSetName = 'ComputerName')]
    [Parameter(Mandatory = $true, Position = 0, ParameterSetName = 'Session')]
    [string]$AuditPath,
    # The Allow attributes let a blank or null piped ID reach the process block, which stops with
    # an error; otherwise the binder drops that record with a non-terminating error and the
    # script goes on with the other IDs.
    [Parameter(Mandatory = $true, Position = 1, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'Local')]
    [Parameter(Mandatory = $true, Position = 1, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'ComputerName')]
    [Parameter(Mandatory = $true, Position = 1, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'Session')]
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
    # -ReplaceExistingDscConfiguration also belongs to Restore, where it removes an existing DSC
    # configuration before restoring (a kept configuration could set the values again).
    [Parameter(ParameterSetName = 'Local')]
    [Parameter(ParameterSetName = 'Restore')]
    [switch]$ReplaceExistingDscConfiguration,
    [Parameter(ParameterSetName = 'Local')]
    [Parameter(Mandatory = $true, ParameterSetName = 'Restore')]
    [string]$BackupPath,
    [Parameter(Mandatory = $true, ParameterSetName = 'Restore')]
    [switch]$Restore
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
        param([object[]]$Changes, [switch]$Restore)
        $verb = if ($Restore) { 'restores' } else { 'sets' }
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
                if ("$($change.Key)\$($change.ValueName)" -match $pattern) { $warnings += "$($change.SubRuleId) $verb $($change.Key)\$($change.ValueName) = $($change.ValueData), which affects $($patterns[$pattern]) and can cut off remote access." }
            }
        }
        if ($Restore) {
            # A restore prints only what applies to its settings.
            if ($warnings.Count -eq 0) { return @() }
            return @($warnings + 'Keep local console access to this computer before you restore settings; a wrong setting can block remote logon.')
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
        # Before the prompt, so a policy file that the apply would damage stops the run, -WhatIf included.
        if ($Apply -and @($changes | Where-Object { $_.ResourceName -eq 'RegistryPolicyFile' }).Count -gt 0) { Assert-StigPolicyRewritable -Path (Get-StigPolicyFilePath) }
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
            $result.BackupPath = Write-StigSettingsBackup -Changes $changes -BackupPath $resolvedBackup -ComputerName $result.ComputerName -OSVersion ([string]$hostInfo.Version) -OSBuild ([int]$hostInfo.BuildNumber) -Benchmark $definition.Benchmark -BenchmarkVersion $definition.BenchmarkVersion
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
        # Writes the script's own schema 2 JSON backup of the chosen values and reads it back.
        # Stops (throws) when the write or the read-back fails, so the caller never applies without
        # a verified backup. The policy file is read first: a file that cannot be read stops the
        # apply before anything changes, and a file that does not exist means "no entry".
        param([object[]]$Changes, [string]$BackupPath, [string]$ComputerName, [string]$OSVersion, [int]$OSBuild, [string]$Benchmark, [string]$BenchmarkVersion)
        $policy = $null
        if (@($Changes | Where-Object { $_.ResourceName -eq 'RegistryPolicyFile' }).Count -gt 0) { $policy = Read-StigPolicyFile -Path (Get-StigPolicyFilePath) }
        $values = @()
        foreach ($change in @($Changes)) {
            $current = Get-StigRegistryValue -Key $change.Key -ValueName $change.ValueName
            $row = [pscustomobject][ordered]@{
                RuleId = $change.RuleId; SubRuleId = $change.SubRuleId; ResourceName = $change.ResourceName
                Key = $change.Key; ValueName = $change.ValueName; ValueType = $change.ValueType; StigValueData = $change.ValueData
                Existed = $current.Exists; CurrentValueType = $current.ValueType; ValueData = $current.ValueData
                PolicyEntryExisted = $null; PolicyEntryType = ''; PolicyEntryData = $null
            }
            if ($change.ResourceName -eq 'RegistryPolicyFile') {
                $entry = Get-StigPolicyEntry -Policy $policy -Key $change.Key -ValueName $change.ValueName
                $row.PolicyEntryExisted = $entry.Exists; $row.PolicyEntryType = $entry.ValueType; $row.PolicyEntryData = $entry.ValueData
            }
            # A fresh array: Windows PowerShell 5.1 writes an array that came through the pipeline as
            # an object with value and Count.
            foreach ($name in 'ValueData', 'PolicyEntryData') { if ($row.$name -is [array]) { $row.$name = @($row.$name) } }
            $values += $row
        }
        $backup = [pscustomobject][ordered]@{
            Tool = 'Set-DisaStigSettings'; SchemaVersion = 2; ComputerName = $ComputerName
            OSVersion = $OSVersion; OSBuild = $OSBuild
            Benchmark = $Benchmark; BenchmarkVersion = $BenchmarkVersion
            CreatedUtc = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
            Values = @($values)
        }
        $json = ConvertTo-Json -InputObject $backup -Depth 6
        $utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
        [System.IO.File]::WriteAllText($BackupPath, $json, $utf8NoBom)
        # The read-back runs the same checks a restore runs, then compares every recorded value.
        try {
            $check = Read-StigSettingsBackup -Path $BackupPath
            foreach ($name in 'ComputerName', 'OSVersion', 'OSBuild') { if ($check.$name -cne [string]$backup.$name) { throw "$name does not match what was written." } }
            $recorded = @{}
            foreach ($row in @($check.Values)) { $recorded[$row.SubRuleId] = $row }
            foreach ($row in $values) {
                if (-not $recorded.ContainsKey($row.SubRuleId)) { throw "It does not record sub-rule $($row.SubRuleId)." }
                $read = $recorded[$row.SubRuleId]
                foreach ($name in 'RuleId', 'ResourceName', 'Key', 'ValueName', 'ValueType', 'StigValueData') { if ([string]$read.$name -cne [string]$row.$name) { throw "$name of sub-rule $($row.SubRuleId) does not match what was written." } }
                if ((Get-StigValueText -Exists $read.Existed -Kind $read.CurrentValueType -Data $read.ValueData) -cne (Get-StigValueText -Exists $row.Existed -Kind $row.CurrentValueType -Data $row.ValueData)) { throw "The registry value of sub-rule $($row.SubRuleId) does not match what was written." }
                if ((Get-StigValueText -Exists ([bool]$read.PolicyEntryExisted) -Kind $read.PolicyEntryType -Data $read.PolicyEntryData) -cne (Get-StigValueText -Exists ([bool]$row.PolicyEntryExisted) -Kind $row.PolicyEntryType -Data $row.PolicyEntryData)) { throw "The policy file entry of sub-rule $($row.SubRuleId) does not match what was written." }
            }
        } catch {
            throw "The backup at '$BackupPath' could not be read back; nothing was applied. $($_.Exception.Message)"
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
    function Get-StigPolicyFilePath {
        # The file GPRegistryPolicyDsc writes for TargetType ComputerConfiguration.
        return (Join-Path -Path $env:SystemRoot -ChildPath 'System32\GroupPolicy\Machine\registry.pol')
    }
    function Get-StigPolicyTextEnd {
        # Returns the offset of the null character that ends the UTF-16 text at Index.
        param([byte[]]$Bytes, [int]$Index)
        for ($i = $Index; $i + 1 -lt $Bytes.Length; $i += 2) { if ($Bytes[$i] -eq 0 -and $Bytes[$i + 1] -eq 0) { return $i } }
        throw 'text without an end.'
    }
    function Assert-StigPolicyMark {
        param([byte[]]$Bytes, [int]$Index, [char]$Mark)
        if ($Index + 1 -ge $Bytes.Length -or $Bytes[$Index] -ne [int]$Mark -or $Bytes[$Index + 1] -ne 0) { throw "expected '$Mark'." }
    }
    function Read-StigPolicyFile {
        # Reads Registry.pol and returns its bytes with the byte range of each entry; a missing file
        # has no entries. The parser in GPRegistryPolicyDsc 1.3.1 is not used: it writes the whole
        # file again from decoded values, which changes unrelated REG_BINARY entries and drops the
        # data of types it does not know (GPRegistryPolicyFileParser.psm1, New-GPRegistrySettingsEntry),
        # after deleting the original file.
        param([string]$Path)
        $bytes = $null
        try { $bytes = [System.IO.File]::ReadAllBytes($Path) } catch [System.IO.FileNotFoundException], [System.IO.DirectoryNotFoundException] { return [pscustomobject]@{ Exists = $false; Bytes = [byte[]]@(); Entries = @() } }
        if ($bytes.Length -lt 8 -or [System.Text.Encoding]::ASCII.GetString($bytes, 0, 4) -cne 'PReg' -or [System.BitConverter]::ToInt32($bytes, 4) -ne 1) { throw "The policy file '$Path' does not start with a PReg version 1 header." }
        $entries = New-Object -TypeName System.Collections.Generic.List[object]
        $index = 8
        try {
            while ($index -lt $bytes.Length) {
                $start = $index
                Assert-StigPolicyMark -Bytes $bytes -Index $index -Mark '['; $index += 2
                $end = Get-StigPolicyTextEnd -Bytes $bytes -Index $index
                $key = [System.Text.Encoding]::Unicode.GetString($bytes, $index, $end - $index); $index = $end + 2
                Assert-StigPolicyMark -Bytes $bytes -Index $index -Mark ';'; $index += 2
                $end = Get-StigPolicyTextEnd -Bytes $bytes -Index $index
                $valueName = [System.Text.Encoding]::Unicode.GetString($bytes, $index, $end - $index); $index = $end + 2
                Assert-StigPolicyMark -Bytes $bytes -Index $index -Mark ';'; $index += 2
                $type = [System.BitConverter]::ToInt32($bytes, $index); $index += 4
                Assert-StigPolicyMark -Bytes $bytes -Index $index -Mark ';'; $index += 2
                $size = [System.BitConverter]::ToInt32($bytes, $index); $index += 4
                Assert-StigPolicyMark -Bytes $bytes -Index $index -Mark ';'; $index += 2
                if ($size -lt 0 -or $size -gt $bytes.Length - $index) { throw 'data that runs past the end of the file.' }
                $dataStart = $index; $index += $size
                Assert-StigPolicyMark -Bytes $bytes -Index $index -Mark ']'; $index += 2
                $entries.Add([pscustomobject]@{ Key = $key; ValueName = $valueName; Target = (ConvertTo-StigRegistryTarget -Key $key -ValueName $valueName); Type = $type; DataStart = $dataStart; Size = $size; Start = $start; End = $index })
            }
        } catch { throw "The policy file '$Path' is malformed at byte ${index}: $($_.Exception.Message)" }
        return [pscustomobject]@{ Exists = $true; Bytes = $bytes; Entries = $entries.ToArray() }
    }
    function Get-StigPolicyEntry {
        # Decodes one entry of a policy file that Read-StigPolicyFile read. The last entry wins when
        # the file has the value twice, as it does when Windows processes the file in order.
        param($Policy, [string]$Key, [string]$ValueName)
        $target = ConvertTo-StigRegistryTarget -Key $Key -ValueName $ValueName
        $entry = @($Policy.Entries | Where-Object { $_.Target -ceq $target }) | Select-Object -Last 1
        if ($null -eq $entry) { return [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null } }
        $sizes = @{ 4 = 4; 11 = 8 }
        if (@(1, 2, 3, 4, 7, 11) -notcontains $entry.Type -or ($sizes.ContainsKey($entry.Type) -and $entry.Size -ne $sizes[$entry.Type])) { throw "The policy file entry for $Key\$ValueName has type $($entry.Type) with $($entry.Size) bytes, which this script cannot record or compare." }
        # RegistryValueKind uses the same numbers as the REG_ types in the file.
        $result = [pscustomobject]@{ Exists = $true; ValueType = ([Microsoft.Win32.RegistryValueKind]$entry.Type).ToString(); ValueData = $null }
        $text = ''
        if (@(1, 2, 7) -contains $entry.Type) { $text = [System.Text.Encoding]::Unicode.GetString($Policy.Bytes, $entry.DataStart, $entry.Size).TrimEnd([char]0) }
        switch ($result.ValueType) {
            'DWord' { $result.ValueData = [System.BitConverter]::ToInt32($Policy.Bytes, $entry.DataStart) }
            'QWord' { $result.ValueData = [System.BitConverter]::ToInt64($Policy.Bytes, $entry.DataStart) }
            'Binary' { $data = [System.Array]::CreateInstance([byte], $entry.Size); [System.Array]::Copy($Policy.Bytes, $entry.DataStart, $data, 0, $entry.Size); $result.ValueData = $data }
            'MultiString' { $result.ValueData = if ($text) { , [string[]]$text.Split([char]0) } else { , [string[]]@() } }
            default { $result.ValueData = $text }
        }
        return $result
    }
    function Get-StigPolicyRewriteRisk {
        # Returns the entries that GPRegistryPolicyDsc 1.3.1 cannot read and write back unchanged,
        # with the reason. Everything not known to survive is a risk. The module decodes the file
        # as text in the system code page, so text must be ASCII, and with a code page that uses
        # more than one byte per character no byte of an entry may be above 0x7F.
        param($Policy, [bool]$SingleByteText = [System.Text.Encoding]::Default.IsSingleByte)
        $types = 'REG_NONE', 'REG_SZ', 'REG_EXPAND_SZ', 'REG_BINARY', 'REG_DWORD', 'REG_DWORD_BIG_ENDIAN', 'REG_LINK', 'REG_MULTI_SZ', 'REG_RESOURCE_LIST', 'REG_FULL_RESOURCE_DESCRIPTOR', 'REG_RESOURCE_REQUIREMENTS_LIST', 'REG_QWORD'
        foreach ($entry in $Policy.Entries) {
            $typeName = if ($entry.Type -ge 0 -and $entry.Type -lt $types.Count) { $types[$entry.Type] } else { "type $($entry.Type)" }
            $text = ''; $reason = ''
            if (@(1, 2, 7) -contains $entry.Type) { $text = [System.Text.Encoding]::Unicode.GetString($Policy.Bytes, $entry.DataStart, $entry.Size) }
            $badText = $entry.Size -lt 4 -or $entry.Size % 2 -ne 0 -or -not $text.EndsWith([string][char]0, [System.StringComparison]::Ordinal)
            switch ($typeName) {
                'REG_DWORD' { if ($entry.Size -ne 4) { $reason = 'its data is not 4 bytes' } }
                'REG_QWORD' { if ($entry.Size -ne 8) { $reason = 'its data is not 8 bytes' } }
                'REG_SZ' { if ($badText) { $reason = 'its text is empty or has no end mark' } }
                'REG_EXPAND_SZ' { if ($badText) { $reason = 'its text is empty or has no end mark' } }
                'REG_MULTI_SZ' { if ($entry.Size % 2 -ne 0 -or $text -cnotmatch '\A(\x00\x00|[\s\S]*[^\x00]\x00\x00)\z') { $reason = 'its list of strings does not end in the one form that is kept' } }
                'REG_BINARY' { $reason = 'binary data is written back as text' }
                default { if ($entry.Type -lt 0 -or $entry.Type -ge $types.Count) { $reason = 'its type is unknown' } elseif ($entry.Size -ne 0) { $reason = 'data of this type is dropped' } }
            }
            if ($text -cmatch '[^\x00-\x7F]') { $reason = 'its text has characters outside ASCII' }
            if (-not $entry.Key -or -not $entry.ValueName) { $reason = 'its key or value name is empty' }
            elseif ("$($entry.Key)$($entry.ValueName)" -cmatch '[^\x01-\x7F]|;') { $reason = 'its key or value name has a semicolon or characters outside ASCII' }
            if (-not $reason -and -not $SingleByteText) {
                for ($i = $entry.Start; $i -lt $entry.End; $i++) { if ($Policy.Bytes[$i] -gt 0x7F) { $reason = 'it has bytes above 0x7F, which the system code page reads as parts of longer characters'; break } }
            }
            if ($reason) { [pscustomobject]@{ Key = $entry.Key; ValueName = $entry.ValueName; Type = $typeName; Reason = $reason } }
        }
    }
    function Assert-StigPolicyRewritable {
        # Refuses an apply that would damage entries of other policies. The entry data is never
        # printed, because it can hold a secret.
        [CmdletBinding()]
        param([string]$Path)
        $message = ''
        try {
            $policy = Read-StigPolicyFile -Path $Path
            $risks = @(Get-StigPolicyRewriteRisk -Policy $policy)
            if ($risks.Count -gt 0) {
                $lines = @($risks | Select-Object -First 20 | ForEach-Object { ("- $($_.Key)\$(if ($_.ValueName) { $_.ValueName } else { '(no value name)' }) ($($_.Type)): $($_.Reason)") -replace '[\x00-\x1F\x7F-\x9F]', '?' })
                if ($risks.Count -gt 20) { $lines += "- and $($risks.Count - 20) more" }
                $message = "$($risks.Count) of the $($policy.Entries.Count) entries in the local policy file '$Path' would be changed or lost, because GPRegistryPolicyDsc 1.3.1 writes the whole file again for a RegistryPolicyFile rule and cannot keep them:`n$($lines -join "`n")`n"
            }
        } catch { $message = "The local policy file could not be checked, and GPRegistryPolicyDsc 1.3.1 writes the whole file again for a RegistryPolicyFile rule. $($_.Exception.Message) " }
        if (-not $message) { return }
        $message += 'Nothing was applied. Set the RegistryPolicyFile rules in the Local Group Policy Editor or a domain Group Policy Object instead, and use -Apply for Registry rules only.'
        $PSCmdlet.ThrowTerminatingError((New-Object -TypeName System.Management.Automation.ErrorRecord -ArgumentList (New-Object -TypeName System.InvalidOperationException -ArgumentList $message), 'PolicyFileNotRewritable', ([System.Management.Automation.ErrorCategory]::InvalidData), $Path))
    }
    function ConvertTo-StigPolicyEntry {
        # Encodes one entry as [key;name;type;size;data], the layout of MS-GPREG.
        param([string]$Key, [string]$ValueName, [string]$ValueType, $ValueData)
        $unicode = [System.Text.Encoding]::Unicode; $terminator = [string][char]0
        $data = switch ($ValueType) {
            'DWord' { , [System.BitConverter]::GetBytes([int]$ValueData) }
            'QWord' { , [System.BitConverter]::GetBytes([long]$ValueData) }
            'Binary' { , [byte[]]$ValueData }
            # An empty list still ends in two null characters.
            'MultiString' { , $unicode.GetBytes($(if (@($ValueData).Count -eq 0) { $terminator } else { @($ValueData | ForEach-Object { "$_$terminator" }) -join '' }) + $terminator) }
            default { , $unicode.GetBytes("$ValueData$terminator") }
        }
        $stream = New-Object -TypeName System.IO.MemoryStream
        $policyKey = ($Key -replace '^HKEY_LOCAL_MACHINE\\', '').TrimEnd('\')
        $parts = @(
            , $unicode.GetBytes("[$policyKey$terminator;$ValueName$terminator;"); , [System.BitConverter]::GetBytes([int][Microsoft.Win32.RegistryValueKind]$ValueType); , $unicode.GetBytes(';')
            , [System.BitConverter]::GetBytes([int]$data.Length); , $unicode.GetBytes(';'); , $data; , $unicode.GetBytes(']')
        )
        foreach ($part in $parts) { $stream.Write([byte[]]$part, 0, $part.Length) }
        return , $stream.ToArray()
    }
    function Switch-StigPolicyFile {
        # Replace keeps the permissions of the old file, and leaves that file at Saved.
        param([string]$New, [string]$Path, [string]$Saved)
        [System.IO.File]::Replace($New, $Path, $Saved)
    }
    function Test-StigFileContent {
        # True only when the file can be read and holds exactly these bytes.
        param([string]$Path, [byte[]]$Bytes)
        try { return [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($Path)) -ceq [Convert]::ToBase64String($Bytes) } catch { return $false }
    }
    function Clear-StigPolicyCopy {
        # Deletes the given files and returns the paths of those it could not delete.
        param([string[]]$Path)
        foreach ($item in $Path) { try { [System.IO.File]::Delete($item) } catch { $item } }
    }
    function Repair-StigPolicyFile {
        # After a failed swap: puts a missing policy file back, deletes the copies only when the
        # policy file is proven to hold its earlier bytes, and returns what the state is. ReplaceFile
        # can fail with the old file already renamed to Saved (Windows error 1177).
        param([string]$Path, [byte[]]$Bytes, [string]$Saved, [string]$New, [byte[]]$NewBytes)
        $usedNew = $false
        if (-not [System.IO.File]::Exists($Path)) {
            try { [System.IO.File]::Move($Saved, $Path) } catch {
                # The last resort, and only when the new file was written whole.
                if (Test-StigFileContent -Path $New -Bytes $NewBytes) { try { [System.IO.File]::Move($New, $Path); $usedNew = $true } catch { $usedNew = $false } }
            }
        }
        if (Test-StigFileContent -Path $Path -Bytes $Bytes) {
            $left = @(Clear-StigPolicyCopy -Path $Saved, $New)
            return "The policy file was not changed.$(if ($left.Count -gt 0) { " These copies could not be deleted: $($left -join ', ')." })"
        }
        $copies = @($Saved, $New | Where-Object { [System.IO.File]::Exists($_) })
        $kept = if ($copies.Count -gt 0) { "These copies were kept: $($copies -join ', ')." } else { 'No other copy was found.' }
        if ($usedNew) { return "The original policy file could not be put back, so the new file is now at '$Path'. $kept" }
        if (-not [System.IO.File]::Exists($Path)) { return "The policy file '$Path' is missing and could not be put back. $kept Put it back by hand before the next policy refresh." }
        return "The policy file '$Path' could not be read or does not have its earlier content. $kept"
    }
    function Restore-StigPolicyEntry {
        # Puts the recorded state of the given rows back in Registry.pol in one write. The bytes of
        # every other entry are copied as they are. The new file is written beside the old one and
        # then takes its place. The old file is kept beside it until that worked; its path is
        # returned when it could not be deleted afterwards.
        param([string]$Path, [object[]]$Rows)
        $policy = Read-StigPolicyFile -Path $Path
        $wanted = @{}
        foreach ($row in $Rows) {
            $wanted[$row.Target] = $null
            if ($row.PolicyEntryExisted) { $wanted[$row.Target] = ConvertTo-StigPolicyEntry -Key $row.Key -ValueName $row.ValueName -ValueType $row.PolicyEntryType -ValueData $row.PolicyEntryData }
        }
        if (-not $policy.Exists -and @($Rows | Where-Object { $_.PolicyEntryExisted }).Count -eq 0) { return }
        $stream = New-Object -TypeName System.IO.MemoryStream
        if ($policy.Exists) { $stream.Write($policy.Bytes, 0, 8) } else { $stream.Write([byte[]](0x50, 0x52, 0x65, 0x67, 1, 0, 0, 0), 0, 8) }
        foreach ($entry in $policy.Entries) { if (-not $wanted.ContainsKey($entry.Target)) { $stream.Write($policy.Bytes, $entry.Start, $entry.End - $entry.Start) } }
        foreach ($row in $Rows) { if ($null -ne $wanted[$row.Target]) { $stream.Write([byte[]]$wanted[$row.Target], 0, $wanted[$row.Target].Length) } }
        $newBytes = $stream.ToArray()
        $temporary = "$Path.$([guid]::NewGuid().ToString('N')).tmp"; $saved = [System.IO.Path]::ChangeExtension($temporary, 'bak')
        try {
            if (-not $policy.Exists) { $null = [System.IO.Directory]::CreateDirectory((Split-Path -Path $Path -Parent)) }
            [System.IO.File]::WriteAllBytes($temporary, $newBytes)
            if ($policy.Exists) { Switch-StigPolicyFile -New $temporary -Path $Path -Saved $saved } else { [System.IO.File]::Move($temporary, $Path) }
        } catch {
            $failure = $_.Exception.Message
            if ($policy.Exists) { $state = Repair-StigPolicyFile -Path $Path -Bytes $policy.Bytes -Saved $saved -New $temporary -NewBytes $newBytes }
            else {
                # There was no policy file, so the new file is no one's last copy.
                $left = @(Clear-StigPolicyCopy -Path $temporary)
                $state = "$(if ([System.IO.File]::Exists($Path)) { "There is now a policy file at '$Path' that this restore did not write." } else { 'No policy file was created.' })$(if ($left.Count -gt 0) { " This copy could not be deleted: $($left -join ', ')." })"
            }
            throw "$failure $state"
        }
        if ($policy.Exists) { Clear-StigPolicyCopy -Path $saved }
    }
    function Open-StigRegistryKey {
        param([string]$Key, [switch]$Create)
        $subKey = $Key -replace '^HKEY_LOCAL_MACHINE\\', ''
        if ($Create) { return [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey($subKey) }
        return [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($subKey, $true)
    }
    function Restore-StigRegistryValue {
        # Writes the recorded value with its original kind, or deletes a value that did not exist.
        # A key that is gone is created again for a write; a key left empty stays.
        param($Row)
        $registryKey = Open-StigRegistryKey -Key $Row.Key -Create:$Row.Existed
        if ($null -eq $registryKey) {
            if ($Row.Existed) { throw "The registry key '$($Row.Key)' could not be opened." }
            return
        }
        try {
            if (-not $Row.Existed) { $registryKey.DeleteValue($Row.ValueName, $false); return }
            $kind = [Microsoft.Win32.RegistryValueKind]$Row.CurrentValueType
            switch ($Row.CurrentValueType) {
                'DWord' { $registryKey.SetValue($Row.ValueName, [int]$Row.ValueData, $kind) }
                'QWord' { $registryKey.SetValue($Row.ValueName, [long]$Row.ValueData, $kind) }
                'Binary' { $registryKey.SetValue($Row.ValueName, [byte[]]$Row.ValueData, $kind) }
                'MultiString' { $registryKey.SetValue($Row.ValueName, [string[]]$Row.ValueData, $kind) }
                default { $registryKey.SetValue($Row.ValueName, [string]$Row.ValueData, $kind) }
            }
        } finally { $registryKey.Dispose() }
    }
    function Get-StigValueText {
        # One comparable text for a value: kind and data, or 'absent'. A DWord is compared as
        # unsigned, because .NET reads 0xFFFFFFFF as -1 and the STIG data writes it as 4294967295.
        param([bool]$Exists, [string]$Kind, $Data)
        if (-not $Exists) { return 'absent' }
        $text = switch ($Kind) {
            'DWord' { ([long]$Data -band 4294967295).ToString([Globalization.CultureInfo]::InvariantCulture) }
            'QWord' { ([long]$Data).ToString([Globalization.CultureInfo]::InvariantCulture) }
            'Binary' { [System.BitConverter]::ToString([byte[]]@($Data)) }
            'MultiString' { "$(@($Data).Count):$(@($Data) -join [char]0)" }
            default { [string]$Data }
        }
        return "$($Kind.ToLowerInvariant())|$text"
    }
    function ConvertTo-StigBackupData {
        # Turns JSON data back into the type its registry kind needs, and refuses data that does not
        # fit. Arrays are returned whole, so an empty MultiString or Binary value stays an array.
        param([string]$Kind, $Data, [string]$Label)
        $integer = $Data -is [int] -or $Data -is [long]
        switch ($Kind) {
            'DWord' {
                if (-not $integer -or $Data -lt -2147483648 -or $Data -gt 4294967295) { throw "$Label does not fit DWord." }
                if ($Data -gt 2147483647) { return [int]($Data - 4294967296) }
                return [int]$Data
            }
            'QWord' { if (-not $integer) { throw "$Label does not fit QWord." }; return [long]$Data }
            'Binary' {
                if ($Data -isnot [array] -or @($Data | Where-Object { ($_ -isnot [int] -and $_ -isnot [long]) -or $_ -lt 0 -or $_ -gt 255 }).Count -gt 0) { throw "$Label does not fit Binary." }
                return , [byte[]]$Data
            }
            'MultiString' {
                if ($Data -isnot [array] -or @($Data | Where-Object { $_ -isnot [string] }).Count -gt 0) { throw "$Label does not fit MultiString." }
                return , [string[]]$Data
            }
            default {
                if (@('String', 'ExpandString') -notcontains $Kind) { throw "$Label has the unknown registry kind '$Kind'." }
                if ($Data -isnot [string]) { throw "$Label does not fit $Kind." }
                return $Data
            }
        }
    }
    function Get-StigBackupState {
        # Reads one recorded state (whether it existed, kind, data) from a backup row. The data
        # property is read directly: Get-StigObjectValue would unroll an empty array to null.
        param($Entry, [string]$ExistedName, [string]$TypeName, [string]$DataName, [string]$Label)
        $existed = Get-StigObjectValue -InputObject $Entry -Name $ExistedName
        if ($existed -isnot [bool]) { throw "$Label has no true or false $ExistedName." }
        $state = [pscustomobject]@{ Existed = $existed; ValueType = ''; ValueData = $null }
        $property = $Entry.PSObject.Properties[$DataName]
        if (-not $existed) {
            if ($null -ne $property -and $null -ne $property.Value) { throw "$Label did not exist, but the backup has data for it." }
            return $state
        }
        if ($null -eq $property -or $null -eq $property.Value) { throw "$Label existed, but the backup has no data for it." }
        $state.ValueType = [string](Get-StigObjectValue -InputObject $Entry -Name $TypeName)
        $state.ValueData = ConvertTo-StigBackupData -Kind $state.ValueType -Data $property.Value -Label $Label
        return $state
    }
    function Read-StigSettingsBackup {
        # Reads and checks a whole schema 2 backup before the caller changes anything, and returns
        # its rows with the data in the types the registry needs.
        param([string]$Path)
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "The backup was not found: $Path" }
        try { $backup = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop } catch { throw "The backup is not valid JSON: $Path. $($_.Exception.Message)" }
        $tool = [string](Get-StigObjectValue -InputObject $backup -Name 'Tool')
        if ($tool -cne 'Set-DisaStigSettings') { throw "The backup Tool is '$tool'; only a backup that Set-DisaStigSettings.ps1 wrote can be restored." }
        $schema = [string](Get-StigObjectValue -InputObject $backup -Name 'SchemaVersion')
        if ($schema -ceq '1') { throw 'The backup is schema 1, which does not record the local policy file (Registry.pol): the next policy refresh could set a restored value again, so it is not restored. Put the values back by hand: the file lists the earlier registry value of each setting, and a RegistryPolicyFile setting also has to be changed in the Local Group Policy Editor.' }
        if ($schema -cne '2') { throw "The backup SchemaVersion is '$schema'; only schema 2 can be restored." }
        $entries = @(Get-StigObjectValue -InputObject $backup -Name 'Values')
        if ($entries.Count -eq 0 -or $null -eq $entries[0]) { throw 'The backup has no Values.' }
        $rows = @(); $seen = @{}
        foreach ($entry in $entries) {
            $row = [ordered]@{}
            foreach ($name in 'RuleId', 'SubRuleId', 'ResourceName', 'Key', 'ValueName', 'ValueType', 'StigValueData') {
                $row[$name] = [string](Get-StigObjectValue -InputObject $entry -Name $name)
                if (-not $row[$name]) { throw "The backup has a value without $name." }
            }
            $id = $row.SubRuleId
            if (@('Registry', 'RegistryPolicyFile') -notcontains $row.ResourceName) { throw "Sub-rule $id uses the resource '$($row.ResourceName)'; only Registry and RegistryPolicyFile values can be restored." }
            if ($row.Key -notmatch '\AHKEY_LOCAL_MACHINE\\[^\\\x00][^\x00]*\z' -or $row.ValueName.Contains([string][char]0)) { throw "Sub-rule $id has the key '$($row.Key)'; only values under HKEY_LOCAL_MACHINE can be restored." }
            $row.Target = ConvertTo-StigRegistryTarget -Key $row.Key -ValueName $row.ValueName
            foreach ($item in "rule $id", "value $($row.Target)") {
                if ($seen.ContainsKey($item)) { throw "The backup has $item more than once." }
                $seen[$item] = $true
            }
            # The apply writes only String and DWord settings, and the STIG data is text.
            switch ($row.ValueType) {
                'String' { }
                'DWord' { if ($row.StigValueData -notmatch '\A(-?[0-9]{1,10}|0x[0-9A-Fa-f]{1,8})\z' -or [long]$row.StigValueData -lt -2147483648 -or [long]$row.StigValueData -gt 4294967295) { throw "The STIG value of sub-rule $id does not fit DWord." } }
                default { throw "Sub-rule $id has the STIG value type '$($row.ValueType)'; the script applies only String and DWord." }
            }
            $state = Get-StigBackupState -Entry $entry -ExistedName 'Existed' -TypeName 'CurrentValueType' -DataName 'ValueData' -Label "The recorded value of sub-rule $id"
            $row.Existed = $state.Existed; $row.CurrentValueType = $state.ValueType; $row.ValueData = $state.ValueData
            $row.PolicyEntryExisted = $null; $row.PolicyEntryType = ''; $row.PolicyEntryData = $null
            if ($row.ResourceName -eq 'RegistryPolicyFile') {
                $state = Get-StigBackupState -Entry $entry -ExistedName 'PolicyEntryExisted' -TypeName 'PolicyEntryType' -DataName 'PolicyEntryData' -Label "The recorded policy file entry of sub-rule $id"
                $row.PolicyEntryExisted = $state.Existed; $row.PolicyEntryType = $state.ValueType; $row.PolicyEntryData = $state.ValueData
            }
            $rows += [pscustomobject]$row
        }
        return [pscustomobject]@{
            ComputerName = [string](Get-StigObjectValue -InputObject $backup -Name 'ComputerName')
            OSVersion = [string](Get-StigObjectValue -InputObject $backup -Name 'OSVersion'); OSBuild = [string](Get-StigObjectValue -InputObject $backup -Name 'OSBuild')
            Values = $rows
        }
    }
    function Assert-StigRestoreHost {
        param($Backup, $HostInfo)
        # The same rule as Assert-StigReportHost: CIM's CSName wins over $env:COMPUTERNAME.
        $hostName = [string]$HostInfo.CSName; if (-not $hostName) { $hostName = [string]$env:COMPUTERNAME }
        if (-not $Backup.ComputerName -or $Backup.ComputerName -ne $hostName) { throw "The backup ComputerName is '$($Backup.ComputerName)', not this computer ($hostName). Restore it on the computer that wrote it." }
        if ($Backup.OSVersion -cne [string]$HostInfo.Version) { throw "The backup OSVersion is '$($Backup.OSVersion)' but this computer has '$($HostInfo.Version)'. Windows changed after the backup, so its values may no longer fit." }
        if ($Backup.OSBuild -cne [string][int]$HostInfo.BuildNumber) { throw "The backup OSBuild is '$($Backup.OSBuild)' but this computer has '$($HostInfo.BuildNumber)'. Windows changed after the backup, so its values may no longer fit." }
    }
    function Test-StigRestoreElevated {
        # Get-StigMissingPrerequisite would also ask for all of PowerSTIG, which a restore does not need.
        return (New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    function Invoke-StigPolicyRefresh {
        # /force also processes a policy file whose gpt.ini version did not change. As in
        # GPRegistryPolicyDsc, N answers the questions about a restart or a sign-out. gpupdate returns
        # 0 when it stops waiting before the refresh is done, so /wait:-1 makes it wait to the end.
        $output = @('N', 'N' | & (Join-Path -Path $env:SystemRoot -ChildPath 'System32\gpupdate.exe') /target:computer /force /wait:-1)
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = (@($output | Where-Object { "$_".Trim() }) -join ' ') }
    }
    function Restore-StigSetting {
        [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
        param([string]$BackupPath, [switch]$ReplaceExistingDscConfiguration)
        Test-StigAuditHost
        if (-not (Test-StigRestoreElevated)) { throw 'A restore needs administrator elevation. Run Windows PowerShell 5.1 as Administrator.' }
        $resolvedBackup = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($BackupPath)
        $backup = Read-StigSettingsBackup -Path $resolvedBackup
        Assert-StigRestoreHost -Backup $backup -HostInfo (Get-StigAuditOperatingSystem)
        $policyRows = @($backup.Values | Where-Object { $_.ResourceName -eq 'RegistryPolicyFile' })
        $removeDocuments = Test-StigExistingDscDocument
        if ($removeDocuments -and -not $ReplaceExistingDscConfiguration) { throw 'The DSC Local Configuration Manager has an applied configuration, which could set the values again. Pass -ReplaceExistingDscConfiguration to remove it first; nothing was restored.' }
        # A policy file that cannot be read stops the run here, before anything changes.
        $policy = $null
        if ($policyRows.Count -gt 0) { try { $policy = Read-StigPolicyFile -Path (Get-StigPolicyFilePath) } catch { throw "$($_.Exception.Message) Nothing was restored." } }
        $plan = @()
        foreach ($row in $backup.Values) {
            # A value that cannot be read now is still restored: the read-back afterwards decides.
            $unread = @(); $absent = [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null }
            try { $current = Get-StigRegistryValue -Key $row.Key -ValueName $row.ValueName } catch { $current = $absent; $unread += "The current registry value could not be read: $($_.Exception.Message)" }
            $item = [pscustomobject][ordered]@{
                RuleId = $row.RuleId; SubRuleId = $row.SubRuleId; ResourceName = $row.ResourceName; Key = $row.Key; ValueName = $row.ValueName
                Action = $(if ($row.Existed) { 'Set' } else { 'Delete' }); CurrentValueType = $current.ValueType; CurrentValue = $current.ValueData; RecordedValueType = $row.CurrentValueType; RecordedValue = $row.ValueData
                PolicyAction = ''; CurrentPolicyType = ''; CurrentPolicyValue = $null; RecordedPolicyType = $row.PolicyEntryType; RecordedPolicyValue = $row.PolicyEntryData
                Outcome = 'NotRun'; Reason = ''
            }
            $stigText = Get-StigValueText -Exists $true -Kind $row.ValueType -Data $row.StigValueData
            $drift = @()
            if ($unread.Count -eq 0 -and @($stigText, (Get-StigValueText -Exists $row.Existed -Kind $row.CurrentValueType -Data $row.ValueData)) -cnotcontains (Get-StigValueText -Exists $current.Exists -Kind $current.ValueType -Data $current.ValueData)) { $drift += 'registry value' }
            if ($row.ResourceName -eq 'RegistryPolicyFile') {
                $entry = $null
                try { $entry = Get-StigPolicyEntry -Policy $policy -Key $row.Key -ValueName $row.ValueName } catch { $unread += "The current policy file entry could not be read: $($_.Exception.Message)" }
                $item.PolicyAction = if ($row.PolicyEntryExisted) { 'Set' } else { 'Delete' }
                if ($null -ne $entry) { $item.CurrentPolicyType = $entry.ValueType; $item.CurrentPolicyValue = $entry.ValueData }
                if ($null -ne $entry -and @($stigText, (Get-StigValueText -Exists $row.PolicyEntryExisted -Kind $row.PolicyEntryType -Data $row.PolicyEntryData)) -cnotcontains (Get-StigValueText -Exists $entry.Exists -Kind $entry.ValueType -Data $entry.ValueData)) { $drift += 'policy file entry' }
            }
            if ($drift.Count -gt 0) { Write-Warning -Message "$($row.SubRuleId): the $($drift -join ' and ') for $($row.Key)\$($row.ValueName) changed after the apply; it is neither the STIG value nor the recorded one. A restore replaces it with the recorded state." }
            if ($unread.Count -gt 0) {
                $item.Reason = $unread -join ' '
                Write-Warning -Message "$($row.SubRuleId): $($item.Reason) A restore still tries to put back the recorded state."
            }
            $plan += $item
        }
        $warningRows = @($backup.Values | ForEach-Object { [pscustomobject]@{ SubRuleId = $_.SubRuleId; Key = $_.Key; ValueName = $_.ValueName; ValueData = $(if ($_.Existed) { "$($_.ValueData)" } else { '(no value)' }) } })
        foreach ($warning in @(Get-StigCutOffWarning -Changes $warningRows -Restore)) { Write-Warning -Message $warning }
        $result = [pscustomobject][ordered]@{
            ComputerName = $backup.ComputerName; BackupPath = $resolvedBackup; Values = $plan
            Restored = @(); Failed = @(); PolicyRefresh = $(if ($policyRows.Count -gt 0) { 'NotRun' } else { 'NotNeeded' }); PolicyFileCopy = ''; DscDocumentsRemoved = $false
        }
        # As in Set-StigSetting: a prompt that cannot ask throws, and must not go on to the restore.
        $proceed = $false
        try {
            $proceed = $PSCmdlet.ShouldProcess($result.ComputerName, "$(if ($removeDocuments) { 'Remove the DSC configuration documents and restore' } else { 'Restore' }) $($plan.Count) $(if ($plan.Count -eq 1) { 'setting' } else { 'settings' }) from '$resolvedBackup'")
        } catch { throw "The restore did not start because the confirmation prompt failed: $($_.Exception.Message)" }
        if (-not $proceed) { return $result }
        # From here on nothing may end the run early: a warning that stops it would lose the result.
        if ($removeDocuments) {
            try {
                Remove-DscConfigurationDocument -Stage Current, Pending, Previous -Confirm:$false -WhatIf:$false -ErrorAction Stop -WarningAction Continue
                if (Test-StigDscDocumentPresent) { throw 'The documents are still present after removal.' }
            } catch { throw "Removing the DSC configuration documents failed, so no value was restored: $($_.Exception.Message)" }
            $result.DscDocumentsRemoved = $true
        }
        $policyFailure = ''
        if ($policyRows.Count -gt 0) {
            try { $result.PolicyFileCopy = [string](Restore-StigPolicyEntry -Path (Get-StigPolicyFilePath) -Rows $policyRows) } catch { $policyFailure = "Editing the policy file failed: $($_.Exception.Message)" }
            if ($policyFailure) {
                # A refresh now would apply a policy file in an unknown state, or a missing one.
                $result.PolicyRefresh = 'Skipped: editing the policy file failed.'
            } else {
                # Before the registry values: the refresh removes values whose policy entry is gone.
                try {
                    $refresh = Invoke-StigPolicyRefresh
                    $result.PolicyRefresh = if ($refresh.ExitCode -eq 0) { 'Succeeded' } else { "Failed: gpupdate exit code $($refresh.ExitCode). $($refresh.Output)" }
                } catch { $result.PolicyRefresh = "Failed: $($_.Exception.Message)" }
            }
        }
        $writeFailure = @{}
        foreach ($row in $backup.Values) {
            try { Restore-StigRegistryValue -Row $row } catch { $writeFailure[$row.SubRuleId] = "Writing the registry value failed: $($_.Exception.Message)" }
        }
        $policy = $null; $policyReadFailure = ''
        if ($policyRows.Count -gt 0) { try { $policy = Read-StigPolicyFile -Path (Get-StigPolicyFilePath) } catch { $policyReadFailure = $_.Exception.Message } }
        for ($i = 0; $i -lt $plan.Count; $i++) {
            $row = $backup.Values[$i]; $isPolicy = $row.ResourceName -eq 'RegistryPolicyFile'; $reasons = @()
            if ($writeFailure.ContainsKey($row.SubRuleId)) { $reasons += $writeFailure[$row.SubRuleId] }
            try {
                $current = Get-StigRegistryValue -Key $row.Key -ValueName $row.ValueName
                if ((Get-StigValueText -Exists $current.Exists -Kind $current.ValueType -Data $current.ValueData) -cne (Get-StigValueText -Exists $row.Existed -Kind $row.CurrentValueType -Data $row.ValueData)) {
                    $reasons += 'The registry value does not match the recorded state after the restore.'
                    if ($isPolicy) { $reasons += 'A domain Group Policy Object that sets it is a likely cause.' }
                }
            } catch { $reasons += "The registry value could not be read back: $($_.Exception.Message)" }
            if ($isPolicy) {
                if ($policyFailure) { $reasons += $policyFailure }
                # Windows has not processed the edited policy file yet, and can still change the value.
                if ($result.PolicyRefresh -like 'Failed*') { $reasons += "The machine policy refresh failed, so a later refresh can still change this value. $($result.PolicyRefresh)" }
                try {
                    if ($policyReadFailure) { throw $policyReadFailure }
                    $entry = Get-StigPolicyEntry -Policy $policy -Key $row.Key -ValueName $row.ValueName
                    if ((Get-StigValueText -Exists $entry.Exists -Kind $entry.ValueType -Data $entry.ValueData) -cne (Get-StigValueText -Exists $row.PolicyEntryExisted -Kind $row.PolicyEntryType -Data $row.PolicyEntryData)) { $reasons += 'The policy file entry does not match the recorded state after the restore.' }
                } catch { $reasons += "The policy file entry could not be read back: $($_.Exception.Message)" }
            }
            if ($isPolicy -and ($policyFailure -or $result.PolicyRefresh -like 'Failed*')) { $reasons += 'Fix the cause, then run the same -Restore again.' }
            $plan[$i].Outcome = if ($reasons.Count -gt 0) { 'Failed' } else { 'Restored' }
            $plan[$i].Reason = $reasons -join ' '
        }
        $result.Restored = @($plan | Where-Object { $_.Outcome -eq 'Restored' } | ForEach-Object { $_.SubRuleId })
        $result.Failed = @($plan | Where-Object { $_.Outcome -eq 'Failed' } | Select-Object -Property RuleId, SubRuleId, Reason)
        return $result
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
    if ($PSCmdlet.ParameterSetName -eq 'Restore') { return }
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
    if ($PSCmdlet.ParameterSetName -eq 'Restore') {
        # Piped objects do not bind in this set, and that error does not stop the end block, so a
        # caller who piped one rule ID would restore the whole backup.
        if ($PSCmdlet.MyInvocation.ExpectingInput) { $PSCmdlet.ThrowTerminatingError((& $applyError '-Restore takes no pipeline input: it restores every value in the backup. Nothing was restored.' 'RestoreTakesNoInput')) }
        if (-not $Restore) { $PSCmdlet.ThrowTerminatingError((& $applyError '-Restore is false; nothing was restored.' 'RestoreIsFalse')) }
        if ([string]::IsNullOrWhiteSpace($BackupPath)) { $PSCmdlet.ThrowTerminatingError((& $applyError '-Restore needs -BackupPath: the schema 2 backup that -Apply wrote.' 'RestoreNeedsBackupPath')) }
        Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/DisaStig/DisaStig.psd1') -ErrorAction Stop
        $restoreResult = $null
        try { $restoreResult = Restore-StigSetting -BackupPath $BackupPath -ReplaceExistingDscConfiguration:$ReplaceExistingDscConfiguration } catch { $PSCmdlet.ThrowTerminatingError((& $applyError $_.Exception.Message 'RestoreStopped')) }
        $restoreResult
        # Written last, so -ErrorAction Stop cannot leave the other rows undone.
        foreach ($row in $restoreResult.Failed) { $PSCmdlet.WriteError((New-Object -TypeName System.Management.Automation.ErrorRecord -ArgumentList (New-Object -TypeName System.InvalidOperationException -ArgumentList "Restoring $($row.SubRuleId) failed. $($row.Reason)"), 'RestoreValueFailed', ([System.Management.Automation.ErrorCategory]::WriteError), $row.SubRuleId)) }
        return
    }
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
        try { Set-StigSetting -AuditPath $AuditPath -RuleId $collectedRuleIds.ToArray() -Apply:$Apply -Enforce:$Enforce -ReplaceExistingDscConfiguration:$ReplaceExistingDscConfiguration -BackupPath $BackupPath } catch {
            # Under -ErrorAction SilentlyContinue the plain throw would end the run without a word.
            if ($_.FullyQualifiedErrorId -like 'PolicyFileNotRewritable*') { $PSCmdlet.ThrowTerminatingError($_) }
            throw
        }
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
