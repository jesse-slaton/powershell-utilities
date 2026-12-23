#Requires -Version 7.0

<#
.SYNOPSIS
    Checks chosen CIS or Microsoft baseline settings against a saved audit result, and with -Apply
    backs up, applies and re-reads them on this computer with HardeningKitty 0.9.4. -Restore puts
    the values from that backup back.

.DESCRIPTION
    Reads the JSON result of Invoke-HardeningKittyAudit.ps1 and the IDs of the settings to change.
    Without -Apply it checks everything, returns the plan and changes nothing. It never applies a
    whole baseline: only the IDs you give.

    Before it asks, the script checks that the result has schema 1, came from HardeningKitty 0.9.4,
    from this computer, with the same Windows version and build, and from the finding list that fits
    this computer now. It then verifies HardeningKitty itself: the SHA-256 of its two module files,
    the signature of its list manifest, the certificate that signed it, and the SHA-256 of the list.
    Registry paths and values come only from the verified list, never from the audit result.

    Every ID must be in the result and once in the list. If one ID cannot be set, the whole run stops
    and names every such ID. The script sets only:
    - registry values under HKEY_LOCAL_MACHINE
    - audit policy subcategories

    It does not set user rights, password and account policy, Defender attack surface reduction (ASR)
    rules and exclusions, services that the list gives as a service row, local accounts, or user
    settings. So it cannot make a computer meet a full CIS or Microsoft baseline. Other Defender
    policy values in the registry are set like any other registry value.

    A setting for another server role is refused: on a domain controller those marked (Member) or
    (MS only), and on all other computers those marked (DC) or (DC only) or named Domain controller.
    These registry settings are refused too, because HardeningKitty 0.9.4 skips them or would write
    something else than the baseline asks for:
    - a setting that must not have, or not contain, the listed value, such as a logon message text
    - an empty value, which HardeningKitty writes as empty text and does not remove
    - a number that Windows stores as text, such as the number of cached logons
    - Defender ASR rules, the switch that turns them on, and Defender exclusions
    - a value that another row of the list sets to something else, such as one setting for domain
      controllers and another for member servers

    With -Apply the script asks once, writes a backup of the exact earlier values and reads it back,
    and stops before any change when that fails. Then it gives HardeningKitty a list with only the
    chosen rows, one time. Afterwards it reads every value directly and compares it with the expected
    one. What HardeningKitty reports is only added to the reason of a failure.

    No restore point is made: PowerShell 7 cannot make one, and Windows Server has none. Take a
    snapshot or a system backup first.

    With -Restore the script puts back every value in a backup that -Apply wrote. It needs neither the
    audit result nor HardeningKitty. It checks the whole backup, and that it is from this computer with
    the same Windows version and build, before it asks once. A value that existed gets its earlier type
    and data, and one that did not exist is deleted. Registry keys that the apply had to create are
    deleted too, but only while they are empty. Then every value is read again. One failed setting
    does not stop the others, and the same restore can be run again.

.PARAMETER AuditPath
    Path of the JSON result that Invoke-HardeningKittyAudit.ps1 wrote on this computer with
    -Scope Machine.

.PARAMETER SettingId
    IDs of the settings, such as 18.10.8.2 or 10217. Accepts pipeline input by value and by the
    property Id, so rows of the audit can be piped in. Piped IDs are collected first and a duplicate
    counts once. Without a pipeline, an ID given twice is refused. A blank ID, or a pipeline that
    gives no ID, stops the run.

.PARAMETER Apply
    Backs up and applies the settings. Needs -BackupPath. Without it nothing is changed.

.PARAMETER BackupPath
    Path of the JSON backup that -Apply writes. The folder must exist, and the file must not: an
    existing file is never replaced, because it may hold the only copy of the original values. Keep
    it where only administrators can write. With -Restore, the path of the backup to read; the script
    does not change it. Refused without -Apply or -Restore.

.PARAMETER HardeningKittyModulePath
    Path to the HardeningKitty 0.9.4 manifest (HardeningKitty.psd1) or its folder, for a copy that is
    not in a PSModulePath folder.

.PARAMETER Restore
    Restores every value in the backup at -BackupPath. It does not accept -AuditPath, -SettingId,
    -Apply, -HardeningKittyModulePath or pipeline input. Use -WhatIf first to see the plan.

.INPUTS
    System.String
    Setting IDs, or objects with an Id property such as the rows of an Invoke-HardeningKittyAudit.ps1
    result.

.OUTPUTS
    System.Management.Automation.PSCustomObject
    One object for the run. Settings has one row per ID with Before, Expected, After, Outcome
    (NotRun, Changed, AlreadySet or Failed), Reason and NeedsRestart. Changed, AlreadySet and Failed
    list the IDs, and NeedsRestart is Yes when one of the settings is known to need a restart.
    Applied is True only when HardeningKitty was called.

    With -Restore, Settings has one row per value in the backup, with Action (Set or Delete), Before,
    Recorded, After, Outcome (NotRun, Restored or Failed), Reason, NeedsRestart and CreatedKey, the
    highest registry key that the apply had to create. Two IDs that set the same value share a row.
    Restored and Failed list the IDs.

.EXAMPLE
    .\Set-BaselineSettings.ps1 -AuditPath C:\Audit\cis.json -SettingId 18.10.8.2, 17.1.1

    Checks two settings and returns the plan. Nothing is changed.

.EXAMPLE
    $result = .\Set-BaselineSettings.ps1 -AuditPath C:\Audit\cis.json -SettingId 17.1.1 -Apply -BackupPath C:\BaselineBackup\1.json
    $result.Settings | Format-List

    Asks once, writes the backup, applies the setting and shows the value before and after.
    C:\BaselineBackup must exist, and only administrators should be able to write to it.

.EXAMPLE
    Import-Module .\Modules\BaselineAudit\BaselineAudit.psd1
    (Read-BaselineAuditResult -Path C:\Audit\ms.json).Results |
        Where-Object { $_.Name -like 'Windows Firewall*' -and $_.Result -eq 'Failed' } |
        .\Scripts\System\Set-BaselineSettings.ps1 -AuditPath C:\Audit\ms.json -Apply -BackupPath C:\BaselineBackup\2.json -WhatIf

    Run from the repository folder. Pipes failed settings in and shows what an apply would do. -WhatIf writes nothing, not even the
    backup.

.EXAMPLE
    .\Set-BaselineSettings.ps1 -Restore -BackupPath C:\BaselineBackup\1.json -WhatIf | Select-Object -ExpandProperty Settings
    .\Set-BaselineSettings.ps1 -Restore -BackupPath C:\BaselineBackup\1.json

    Lists what a restore would change, then asks once, puts the recorded values back and reports what
    was restored and what failed.

.NOTES
    Windows, 64-bit PowerShell 7.0 or later, elevated. HardeningKitty 0.9.4 with its lists folder must
    be installed; Invoke-HardeningKittyAudit.ps1 -InstallPrerequisites installs it. -Restore does not
    need it. Runs on the local computer only.

    A setting can cut off remote access or sign-in. The script warns about the ones it knows; that
    list is not complete. Keep console access that does not need the network.

    HardeningKitty always writes the listed value. For a setting such as "4 or less" it can replace
    a stricter value with a weaker one. The script warns when the current value already meets the
    baseline.

    Group Policy, or another management tool, can set a value again later. The script warns when the
    local policy file has an entry for the value. It cannot see what a domain policy will do.

    Do not change the same settings with another tool during an apply. A change that lands between
    the backup and the write is replaced, and it is not in the backup.

    NeedsRestart is Yes for changed settings that are known to need a restart, and Unknown for all
    others. The list of known settings is not complete, so Unknown does not mean that no restart is
    needed.

    Keep the backup where only administrators can write, because a restore writes what it says. It
    holds only the chosen values and, for each, the first registry key of its path that did not
    exist, because the apply creates that key.

    A restore is not a full undo. It cannot undo:
    - a firmware (UEFI) lock: with the value 1, LSA protection, Credential Guard and memory integrity
      can stay on after the registry value is back. The script warns about these.
    - values that Group Policy or another tool sets again
    - what a setting did while it was active, such as a refused logon
    - registry keys that the apply created and something else now uses: they stay, and the row says so
    - changes made between the backup and the apply, which are not in the backup
    A value that changed after the apply is replaced too, with a warning. Do not use another tool on
    the same settings or keys during a restore. A value that Group Policy or another tool writes to a
    created key just before the key is deleted is lost with it.

    Not standalone: the script needs Invoke-HardeningKittyAudit.ps1 in the same folder, and the
    repository's BaselineAudit and SettingsBackup modules in ../../Modules.

.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Set-BaselineSettings/
#>
[CmdletBinding(DefaultParameterSetName = 'Baseline', SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory, Position = 0, ParameterSetName = 'Baseline')]
    [ValidateNotNullOrEmpty()]
    [string]$AuditPath,

    # The Allow attributes let a blank or null piped ID reach the process block, which stops the run.
    # Otherwise the binder drops that record with a non-terminating error and the others go on.
    [Parameter(Mandatory, Position = 1, ValueFromPipeline, ValueFromPipelineByPropertyName, ParameterSetName = 'Baseline')]
    [Alias('Id')]
    [AllowNull()]
    [AllowEmptyString()]
    [AllowEmptyCollection()]
    [string[]]$SettingId,

    [Parameter(ParameterSetName = 'Baseline')]
    [switch]$Apply,

    [Parameter(ParameterSetName = 'Baseline')]
    [Parameter(Mandatory, ParameterSetName = 'Restore')]
    [string]$BackupPath,

    [Parameter(ParameterSetName = 'Baseline')]
    [string]$HardeningKittyModulePath,

    [Parameter(Mandatory, ParameterSetName = 'Restore')]
    [switch]$Restore
)
begin {
    Set-StrictMode -Version 3.0

    function Get-BaselineAuditFunction {
        # The checks of this computer and the finding list table belong to the audit script, which
        # sends them to remote targets as text. Taking the same definitions from that file keeps one
        # copy, so an apply cannot choose another list than the audit did.
        param([string]$Path)
        $names = 'Test-BaselineAuditWindowsHost', 'Test-BaselineAuditElevated', 'Get-BaselineAuditTarget', 'Resolve-BaselineAuditFindingList', 'Resolve-HardeningKittyModule'
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$null, [ref]$parseErrors)
        if ($parseErrors.Count -gt 0) { throw "The audit script '$Path' could not be read: $($parseErrors[0].Message)" }
        $definitions = @($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $names -contains $_.Name })
        $missing = @($names | Where-Object { @($definitions.Name) -notcontains $_ })
        if ($missing.Count -gt 0) { throw "The audit script '$Path' does not define $($missing -join ', ')." }
        return [scriptblock]::Create(($definitions | ForEach-Object { $_.Extent.Text }) -join "`n")
    }
    function Test-BaselineProcess64Bit {
        # A 32-bit process on 64-bit Windows would read and write HKLM:\SOFTWARE\WOW6432Node instead.
        return [Environment]::Is64BitProcess -or -not [Environment]::Is64BitOperatingSystem
    }
    function Assert-BaselineProcess {
        if (-not (Test-BaselineAuditWindowsHost)) { throw 'This script runs on Windows only.' }
        if (-not (Test-BaselineProcess64Bit)) { throw 'This script needs the 64-bit PowerShell 7: a 32-bit one reads and writes other registry keys.' }
        if (-not (Test-BaselineAuditElevated)) { throw 'This script needs administrator elevation. Start PowerShell 7 as administrator and run the command again.' }
    }
    function Assert-BaselineResultHost {
        param($Document, $Target)
        $checks = [ordered]@{ Tool = 'HardeningKitty'; ToolVersion = '0.9.4'; OSVersion = [string]$Target.Version; OSBuild = [string]$Target.BuildNumber }
        if ([string]$Document.ComputerName -ne [string]$Target.ComputerName) { throw "The audit result is from the computer '$($Document.ComputerName)', not this one ($($Target.ComputerName)). Run the audit on this computer." }
        foreach ($name in $checks.Keys) {
            if ([string]$Document.$name -cne $checks[$name]) { throw "The audit result has $name '$($Document.$name)', but '$($checks[$name])' is needed. Run Invoke-HardeningKittyAudit.ps1 on this computer again." }
        }
    }
    function Resolve-BaselineResultList {
        # Finds the list for this computer as the audit does, and checks that the result names it.
        param($Document, $Target)
        $benchmark = switch -Wildcard -CaseSensitive ([string]$Document.Benchmark) {
            'CIS Microsoft *' { 'CIS'; break }
            'Microsoft Security Baseline *' { 'Microsoft'; break }
            default { throw "The audit result has the benchmark '$_', which is not a CIS or Microsoft Windows baseline." }
        }
        $list = Resolve-BaselineAuditFindingList -Target $Target -Benchmark $benchmark -Scope 'Machine'
        foreach ($name in 'Benchmark', 'BenchmarkVersion') {
            if ([string]$Document.$name -cne [string]$list.$name) { throw "The audit result has $name '$($Document.$name)', but the list for this computer has '$($list.$name)'. Run the audit again." }
        }
        return $list
    }
    function Get-BaselineSignerThumbprint {
        # The certificate that signs the list manifest: $HardeningKittyListSigningThumbprint in
        # HardeningKitty.psm1 0.9.4. It is repeated here because it is needed before the module is
        # imported. It protects the lists only; Read-BaselineModuleCode checks the module code.
        return 'E962C15FED3A489616A6A048B492983679D6F643'
    }
    function Get-BaselineModuleHash {
        # SHA-256 of HardeningKitty.psm1 in the 0.9.4 archive that the audit script pins and installs.
        return '01EBA5F0F4F11FA21616946BD9EA7ECCD56079ABB9CAFDC7B8E7C60C75F63AEE'
    }
    function Read-BaselineModuleCode {
        # Reads the module code once and checks exactly those bytes. The module runs elevated and can
        # come from a folder that the user can change. The values that this script expects also depend
        # on exactly this code.
        param([string]$ManifestPath)
        $folder = Split-Path -Path $ManifestPath -Parent
        $path = Join-Path -Path $folder -ChildPath 'HardeningKitty.psm1'
        try {
            $bytes = [System.IO.File]::ReadAllBytes($path)
            # SHA256.HashData and Convert.ToHexString are not in PowerShell 7.0.
            $sha256 = [System.Security.Cryptography.SHA256]::Create()
            try { $hash = [System.BitConverter]::ToString($sha256.ComputeHash($bytes)).Replace('-', '') } finally { $sha256.Dispose() }
            $problem = if ($hash -ne (Get-BaselineModuleHash)) { 'is not the file of the HardeningKitty 0.9.4 release' }
        } catch { $problem = "could not be checked: $($_.Exception.Message)" }
        if ($problem) { throw "'$path' $problem. Nothing was changed. Delete the folder '$folder', and then install the release again with Invoke-HardeningKittyAudit.ps1 -InstallPrerequisites, which installs only when no copy is found." }
        return [pscustomobject]@{ Path = $path; Text = [System.IO.StreamReader]::new([System.IO.MemoryStream]::new($bytes)).ReadToEnd() }
    }
    function Import-BaselineModule {
        # Loads the checked code itself. Import by path would open the file again, and the path could
        # lead to another file by then. The path is given only for $PSScriptRoot in the module, which
        # finds the lists folder.
        param($Code)
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($Code.Text, $Code.Path, [ref]$null, [ref]$parseErrors)
        if ($parseErrors.Count -gt 0) { throw "'$($Code.Path)' could not be loaded: $($parseErrors[0].Message)" }
        # relative-import-ok: the module is made from the checked code, so no path is loaded
        New-Module -Name HardeningKitty -ScriptBlock $ast.GetScriptBlock() -Function Invoke-HardeningKitty | Import-Module -Force -ErrorAction Stop
    }
    function Read-BaselineVerifiedList {
        # The checks of Confirm-FindingListIntegrity in HardeningKitty, which callers cannot reach.
        # Each file is read once and only those bytes are used, so a file that is replaced after the
        # check has no effect.
        param([string]$ListsFolder, [string]$ListFile)
        $manifestName = 'hardeningkitty_lists_manifest.psd1'
        $refusal = 'Install the unchanged HardeningKitty 0.9.4 release again; nothing was changed.'
        try {
            $manifestBytes = [System.IO.File]::ReadAllBytes((Join-Path -Path $ListsFolder -ChildPath $manifestName))
            $signatureBytes = [System.IO.File]::ReadAllBytes((Join-Path -Path $ListsFolder -ChildPath "$manifestName.p7s"))
            $listBytes = [System.IO.File]::ReadAllBytes((Join-Path -Path $ListsFolder -ChildPath $ListFile))
        } catch { throw "The finding list '$ListFile' could not be verified: $($_.Exception.Message) $refusal" }
        try {
            Add-Type -AssemblyName 'System.Security.Cryptography.Pkcs' -ErrorAction Stop
            $signed = [System.Security.Cryptography.Pkcs.SignedCms]::new([System.Security.Cryptography.Pkcs.ContentInfo]::new($manifestBytes), $true)
            $signed.Decode($signatureBytes)
            # True: only the signature is checked. The pinned certificate is the trust, not its chain.
            $signed.CheckSignature($true)
        } catch { throw "The signature of the HardeningKitty list manifest is not valid: $($_.Exception.Message) $refusal" }
        if ($signed.SignerInfos.Count -ne 1 -or $null -eq $signed.SignerInfos[0].Certificate -or $signed.SignerInfos[0].Certificate.Thumbprint -ne (Get-BaselineSignerThumbprint)) { throw "The HardeningKitty list manifest is not signed by the expected certificate. $refusal" }
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput([System.Text.Encoding]::UTF8.GetString($manifestBytes), [ref]$null, [ref]$parseErrors)
        $table = $ast.Find({ $args[0] -is [System.Management.Automation.Language.HashtableAst] }, $false)
        if ($parseErrors.Count -gt 0 -or $null -eq $table) { throw "The HardeningKitty list manifest could not be read. $refusal" }
        $expectedHash = [string]$table.SafeGetValue()['Lists'][$ListFile]
        $sha256 = [System.Security.Cryptography.SHA256]::Create()
        try { $hash = [System.BitConverter]::ToString($sha256.ComputeHash($listBytes)).Replace('-', '') } finally { $sha256.Dispose() }
        if (-not $expectedHash) { throw "The finding list '$ListFile' is not in the signed HardeningKitty list manifest. $refusal" }
        if ($hash -ne $expectedHash) { throw "The finding list '$ListFile' does not match its SHA-256 in the signed HardeningKitty list manifest. $refusal" }
        return [pscustomobject]@{ Name = $ListFile; Sha256 = $hash; Rows = @(ConvertFrom-Csv -InputObject ([System.Text.Encoding]::UTF8.GetString($listBytes).TrimStart([char]0xFEFF))) }
    }
    function Assert-BaselineResultRow {
        # The audit writes one row for each list row, in list order. A user-scope result, or one from
        # another server role, can have the same benchmark name and version, but not the same rows.
        param($Document, $List)
        $resultRows = @($Document.Results | ForEach-Object { "$($_.Id)|$($_.Name)" })
        $listRows = @($List.Rows | ForEach-Object { "$($_.ID)|$($_.Name)" })
        if (($resultRows -join "`n") -cne ($listRows -join "`n")) { throw "The settings in the audit result are not those of the finding list '$($List.Name)', which is the list for this computer. Run Invoke-HardeningKittyAudit.ps1 with -Scope Machine again." }
    }
    function Test-BaselineRecommendation {
        # The comparison of HardeningKitty's audit mode. Text that is not a number never meets a limit.
        param([string]$Value, [string]$Recommended, [string]$Operator)
        $number = 0; $limit = 0
        $numeric = [int]::TryParse($Value, [ref]$number) -and [int]::TryParse($Recommended, [ref]$limit)
        switch -CaseSensitive ($Operator) {
            '=' { return $Value -eq $Recommended }
            '=|0' { return $Value -eq $Recommended -or $Value -eq '' }
            '!=' { return $Value -ne $Recommended }
            '<=' { return $numeric -and $number -le $limit }
            '<=!0' { return $numeric -and $number -le $limit -and $number -ne 0 }
            '>=' { return $numeric -and $number -ge $limit }
            'contains' { return $Value.Contains($Recommended) }
            'notcontains' { return -not $Value.Contains($Recommended) }
            default { throw "it has the unknown operator '$Operator'" }
        }
    }
    function Get-BaselineRegistryValue {
        # Returns the exact kind and data that HardeningKitty 0.9.4 writes for a Registry row
        # (HardeningKitty.psm1, line 2231 on). Throws the reason when it would write a wrong value.
        param($Row)
        $name = [string]$Row.RegistryItem; $value = [string]$Row.RecommendedValue
        $isList = @('Machine', 'EccCurves', 'NullSessionPipes', 'NullSessionShares') -contains $name
        $parts = [string[]]@($value -split ';')
        if ($value -eq '-NODATA-') {
            # Remove-ItemProperty takes wildcards, so such a name could delete other values.
            if ($name -match '[*?\[\]`]') { throw 'HardeningKitty would remove other values too, because the name has a wildcard character' }
            return [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null }
        }
        if ($isList) {
            if ($parts.Count -gt 1 -and ($parts -contains '' -or $parts -contains '-NODATA-')) { throw 'HardeningKitty cannot write a list with an empty part' }
            $kind = 'MultiString'; $data = $parts
        } elseif (@('MitigationOptions_FontBocking', 'Retention', 'AllocateDASD', 'ScRemoveOption', 'AutoAdminLogon') -notcontains $name -and $value -match '^\d+$') {
            # HardeningKitty accepts any digits, but Set-ItemProperty converts the text to an Int32.
            if ($value -notmatch '\A[0-9]{1,10}\z' -or [long]$value -gt [int]::MaxValue) { throw "HardeningKitty cannot write the number '$value' as a DWord" }
            if (@('CachedLogonsCount', 'ScreenSaverGracePeriod') -contains $name -or $Row.RegistryPath -match '\\Internet Explorer\\Main\\FeatureControl\\') { throw 'HardeningKitty would write a DWord, but Windows keeps this setting as text (String)' }
            $kind = 'DWord'; $data = [int]$value
        } else {
            if ($value -eq '') { throw 'the list has an empty value for it, which HardeningKitty would write as empty text' }
            $kind = 'String'; $data = $value
        }
        if (-not (Test-BaselineRecommendation -Value $value -Recommended $value -Operator $Row.Operator)) { throw "the baseline asks for a value that is '$($Row.Operator)' the listed one, but HardeningKitty would write the listed value itself" }
        return [pscustomobject]@{ Exists = $true; ValueType = $kind; ValueData = $data }
    }
    function Get-BaselineRowSetting {
        # Turns one verified list row into a setting. Throws the reason when it cannot be set.
        param($Row)
        $setting = [ordered]@{ SettingId = [string]$Row.ID; Name = [string]$Row.Name; Method = 'Registry'; Key = ''; ValueName = ''; Subcategory = ''; Target = ''; Expected = $null; Row = $Row }
        switch ([string]$Row.Method) {
            'Registry' {
                $path = [string]$Row.RegistryPath
                if ($path -notmatch '\AHKLM:\\.') { throw "its registry path '$path' is not under HKLM:\" }
                # HardeningKitty uses the path without -LiteralPath, and makes a key it cannot find
                # with New-Item -Force, which empties a key that exists.
                if ($path -match '[*?\[\]`/\x00-\x1f]|\\\\|\\\.{1,2}(\\|\z)') { throw "HardeningKitty cannot use its registry path '$path' safely" }
                if (@('', '(default)') -contains [string]$Row.RegistryItem) { throw 'it has no value name' }
                if ("$path\" -match '\\Windows Defender Exploit Guard\\ASR\\') { throw 'it belongs to the Defender attack surface reduction (ASR) rules, which this script does not set' }
                if (@('ASRRules', 'ASROnlyExclusions', 'ExcludedExtensions', 'ExcludedPaths', 'ExcludedProcesses') -contains [string]$Row.RegistryItem) { throw 'HardeningKitty skips this Defender setting' }
                $setting.Key = 'HKEY_LOCAL_MACHINE\' + $path.Substring(6).TrimEnd('\'); $setting.ValueName = [string]$Row.RegistryItem
                $setting.Target = "$($setting.Key)|$($setting.ValueName)".ToLowerInvariant()
                $setting.Expected = Get-BaselineRegistryValue -Row $Row
            }
            'auditpol' {
                $setting.Method = 'auditpol'; $setting.Subcategory = ([string]$Row.MethodArgument).ToUpperInvariant()
                if ($setting.Subcategory -notmatch '\A\{[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}\}\z') { throw "its audit policy subcategory '$($Row.MethodArgument)' is not one GUID" }
                $flags = switch ([string]$Row.RecommendedValue) {
                    'Success' { 1 }
                    'Failure' { 2 }
                    'Success and Failure' { 3 }
                    'No Auditing' { 0 }
                    default { throw "its audit policy value '$_' is not known" }
                }
                $setting.Target = "auditpol|$($setting.Subcategory)"
                $setting.Expected = [pscustomobject]@{ Exists = $true; ValueType = 'AuditPolicy'; ValueData = $flags }
            }
            default { throw "it uses the method '$_', which this script does not set" }
        }
        return [pscustomobject]$setting
    }
    function Test-BaselineRowRole {
        # The CIS server lists have one file for all roles and give the role in the name of a row.
        # Some names end with a space.
        param([string]$Name, [string]$Role)
        $other = if ($Role -eq 'DC') { '\((Member|MS only)\)\z' } else { '\((DC|DC only)\)\z|\ADomain controller:' }
        return $Name.Trim() -notmatch $other
    }
    function Resolve-BaselineSelection {
        # Returns the chosen settings in list order. Every ID that cannot be set is named in one error.
        param([string[]]$SettingId, $Document, $List, [string]$Role)
        $problems = [System.Collections.Generic.List[string]]::new()
        $targets = @{}
        foreach ($row in $List.Rows) {
            $target = switch ([string]$row.Method) {
                'Registry' { (([string]$row.RegistryPath) -replace '\AHKLM:', 'HKEY_LOCAL_MACHINE').TrimEnd('\') + '|' + $row.RegistryItem }
                'auditpol' { "auditpol|$($row.MethodArgument)" }
                default { '' }
            }
            if (-not $target) { continue }
            if (-not $targets.ContainsKey($target)) { $targets[$target] = [System.Collections.Generic.List[object]]::new() }
            $targets[$target].Add($row)
        }
        $resultIds = @($Document.Results | ForEach-Object { [string]$_.Id })
        $settings = @()
        foreach ($id in $SettingId) {
            $rows = @($List.Rows | Where-Object { [string]$_.ID -eq $id })
            if ($resultIds -notcontains $id -or $rows.Count -eq 0) { $problems.Add("$id is not in the audit result"); continue }
            if ($rows.Count -gt 1) { $problems.Add("$id is $($rows.Count) times in the finding list (method $(@($rows.Method | Select-Object -Unique) -join ', ')), so it does not name one setting"); continue }
            if (-not (Test-BaselineRowRole -Name $rows[0].Name -Role $Role)) { $problems.Add("${id}: '$(([string]$rows[0].Name).Trim())' is for another server role than this computer has ($Role)"); continue }
            try { $setting = Get-BaselineRowSetting -Row $rows[0] } catch { $problems.Add("${id}: $($_.Exception.Message)"); continue }
            $others = @($targets[$setting.Target] | Where-Object { [string]$_.RecommendedValue -cne [string]$rows[0].RecommendedValue })
            if ($others.Count -gt 0) { $problems.Add("${id}: the list also sets the same value with $(@($others | ForEach-Object { "$($_.ID) ('$($_.RecommendedValue)')" }) -join ', ')"); continue }
            $settings += $setting
        }
        if ($problems.Count -gt 0) { throw "No setting was changed, because these IDs cannot be set: $($problems -join '; ')." }
        $order = @{}
        for ($i = 0; $i -lt $List.Rows.Count; $i++) { $order[[string]$List.Rows[$i].ID] = $i }
        return @($settings | Sort-Object -Property { $order[$_.SettingId] })
    }
    function Get-BaselineAuditPolicyFlag {
        # Returns 0 to 3 for a subcategory: 1 for success plus 2 for failure. Windows gives the
        # numbers, so the display language has no effect. The text of auditpol.exe /get is
        # translated, and auditpol.exe /backup writes a file, which -WhatIf must not do.
        param([guid]$Subcategory)
        if (-not ('BaselineSettings.AuditPolicy' -as [type])) {
            Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
namespace BaselineSettings
{
    public static class AuditPolicy
    {
        [DllImport("advapi32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.U1)]
        private static extern bool AuditQuerySystemPolicy([In] Guid[] subcategories, uint count, out IntPtr policy);
        [DllImport("advapi32.dll")]
        private static extern void AuditFree(IntPtr buffer);
        public static int Query(Guid subcategory)
        {
            IntPtr policy;
            if (!AuditQuerySystemPolicy(new Guid[] { subcategory }, 1, out policy)) { throw new Win32Exception(Marshal.GetLastWin32Error()); }
            // AUDIT_POLICY_INFORMATION: subcategory GUID (16 bytes), flags (4 bytes), category GUID.
            try { return Marshal.ReadInt32(policy, 16); } finally { AuditFree(policy); }
        }
    }
}
'@
        }
        $flags = [BaselineSettings.AuditPolicy]::Query($Subcategory)
        # 4 is POLICY_AUDIT_EVENT_NONE.
        if (($flags -band -bnot 7) -ne 0) { throw "Windows returned the unknown audit policy flags $flags." }
        return $flags -band 3
    }
    function Get-BaselineAuditPolPath { return Join-Path -Path ([Environment]::SystemDirectory) -ChildPath 'auditpol.exe' }
    function Write-BaselineAuditPolicyFlag {
        # Sets both flags of a subcategory, 0 to 3 as Get-BaselineAuditPolicyFlag returns them. The
        # command names each flag, so disable clears it, and a GUID and these words are the same in
        # every display language. HardeningKitty writes audit policy with the same command.
        param([string]$Subcategory, [int]$Flags)
        $success = if ($Flags -band 1) { 'enable' } else { 'disable' }
        $failure = if ($Flags -band 2) { 'enable' } else { 'disable' }
        # relative-import-ok: a full path in the Windows system folder
        $output = @(& (Get-BaselineAuditPolPath) /set "/subcategory:$Subcategory" "/success:$success" "/failure:$failure" 2>&1)
        if ($LASTEXITCODE -ne 0) { throw "auditpol.exe ended with exit code $LASTEXITCODE. $(@($output | Where-Object { "$_".Trim() }) -join ' ')".Trim() }
    }
    function Get-BaselineState {
        param($Setting)
        if ($Setting.Method -eq 'auditpol') { return [pscustomobject]@{ Exists = $true; ValueType = 'AuditPolicy'; ValueData = Get-BaselineAuditPolicyFlag -Subcategory $Setting.Subcategory } }
        return Get-SettingRegistryValue -Key $Setting.Key -ValueName $Setting.ValueName
    }
    function Test-BaselineRegistryKey {
        param([string]$Key)
        $registryKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($Key.Substring('HKEY_LOCAL_MACHINE\'.Length))
        if ($null -eq $registryKey) { return $false }
        $registryKey.Dispose()
        return $true
    }
    function Get-BaselineFirstMissingKey {
        # HardeningKitty creates every missing key of a path. This returns the highest one, or empty
        # text when the key exists, so a restore can remove what the apply created.
        param([string]$Key)
        $missing = ''; $current = $Key
        while ($current -ne 'HKEY_LOCAL_MACHINE' -and -not (Test-BaselineRegistryKey -Key $current)) {
            $missing = $current
            $current = $current.Substring(0, $current.LastIndexOf('\'))
        }
        return $missing
    }
    function Get-BaselineCreatedKey {
        # The keys that the apply had to create for a backup row, from the bottom up to FirstMissingKey.
        param($Row)
        if (-not $Row.FirstMissingKey) { return }
        $current = $Row.Key.TrimEnd('\')
        while ($current.Length -ge $Row.FirstMissingKey.Length) {
            $current
            $current = $current.Substring(0, $current.LastIndexOf('\'))
        }
    }
    function Get-BaselineKeyItemCount {
        # The number of values and subkeys of a key, or -1 when there is no such key.
        param([string]$Key)
        $registryKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($Key.Substring('HKEY_LOCAL_MACHINE\'.Length))
        if ($null -eq $registryKey) { return -1 }
        try { return $registryKey.ValueCount + $registryKey.SubKeyCount } finally { $registryKey.Dispose() }
    }
    function Invoke-BaselineKeyDelete {
        # DeleteSubKey refuses a key with subkeys, also one that got a subkey after it was checked.
        param([string]$Key)
        [Microsoft.Win32.Registry]::LocalMachine.DeleteSubKey($Key.Substring('HKEY_LOCAL_MACHINE\'.Length), $false)
    }
    function Clear-BaselineCreatedKey {
        # Deletes the keys that the apply created, while they are empty. All rows are done together,
        # the longest path first, so a key that rows share is checked after everything below it.
        # Returns the keys that stay, each with the reason. Never throws.
        param([object[]]$Rows)
        $kept = @{}
        foreach ($key in @($Rows | ForEach-Object { Get-BaselineCreatedKey -Row $_ } | Select-Object -Unique | Sort-Object -Property Length -Descending)) {
            try {
                $count = Get-BaselineKeyItemCount -Key $key
                if ($count -gt 0) { $kept[$key] = 'it still has values or subkeys' } elseif ($count -eq 0) { Invoke-BaselineKeyDelete -Key $key }
            } catch { $kept[$key] = "it could not be deleted: $($_.Exception.Message)" }
        }
        return $kept
    }
    function Get-BaselineStateText {
        # The text to compare two states with -ceq.
        param($State)
        return Get-SettingValueText -Exists $State.Exists -Kind $State.ValueType -Data $State.ValueData
    }
    function Format-BaselineState {
        # The text of a state for people.
        param($State)
        if (-not $State.Exists) { return '(no value)' }
        switch ($State.ValueType) {
            'AuditPolicy' { return @('No Auditing', 'Success', 'Failure', 'Success and Failure')[$State.ValueData] }
            'MultiString' { return "MultiString: $(@($State.ValueData) -join '; ')" }
            'Binary' { return "Binary: $([System.BitConverter]::ToString([byte[]]@($State.ValueData)))" }
            default { return "$($State.ValueType): $($State.ValueData)" }
        }
    }
    function Get-BaselineRestartNeed {
        # Only settings that Microsoft documents as needing a restart. All others are Unknown.
        param($Setting)
        $known = '\\Policies\\System\\EnableLUA$|\\Control\\Lsa\\(RunAsPPL|LsaCfgFlags)$|\\DeviceGuard\\(EnableVirtualizationBasedSecurity|HypervisorEnforcedCodeIntegrity|LsaCfgFlags)$|\\Services\\mrxsmb10\\Start$|\\LanmanServer\\Parameters\\SMB1$|\\Tcpip6\\Parameters\\DisabledComponents$|\\Session Manager\\kernel\\DisableExceptionChainValidation$'
        if ("$($Setting.Key)\$($Setting.ValueName)" -match $known) { return 'Yes' }
        return 'Unknown'
    }
    function Get-BaselineAccessWarning {
        param([object[]]$Settings, [switch]$Restore)
        $verb = if ($Restore) { 'restores' } else { 'sets' }
        $areas = [ordered]@{
            '\\(WinRM|WinRS)(\\|$)' = 'WinRM remote management'
            '\\Terminal Serv(ices|er)(\\|$)|\\Services\\(TermService|SessionEnv|UmRdpService)\\' = 'Remote Desktop'
            '\\Services\\(sshd|RemoteRegistry|RpcLocator|WMSvc|sacsvr|RemoteAccess)\\' = 'remote management, emergency console, VPN or routing services'
            '\\Services\\MSiSCSI\\' = 'iSCSI disks'
            '\\Lanman(Server|Workstation)(\\|$)|\\Services\\MrxSmb10\\' = 'file sharing (SMB signing, encryption or versions)'
            '\\Control\\Lsa(\\|$)' = 'network logon (NTLM level and LSA)'
            '\\Services\\(Netlogon|NTDS|LDAP|Kdc)\\|\\Kerberos\\|\\CredentialsDelegation\\|\\CredSSP\\' = 'domain logon (Netlogon, LDAP, Kerberos or CredSSP)'
            '\\Windows NT\\CurrentVersion\\Winlogon\\|\\MicrosoftAccount\\|\\Policies\\System\\(ScForceOption|NoConnectedUser|InactivityTimeoutSecs|MaxDevicePasswordFailedAttempts)$|\\Policies\\Microsoft\\Windows\\System\\(AllowDomainPINLogon|BlockDomainPicturePassword)$|\\LAPS\\|\\Policies\\System\\SAM\\' = 'sign-in or the local administrator password'
            '\\WindowsFirewall(\\|$)|\\Services\\(MpsSvc|SharedAccess)\\' = 'Windows Firewall'
            '\\Policies\\System\\(LocalAccountTokenFilterPolicy|FilterAdministratorToken|EnableLUA|ConsentPrompt\w*)$' = 'UAC and remote token filtering'
            '\\Windows NT\\Rpc(\\|$)' = 'remote RPC management'
            '\\NetworkProvider\\HardenedPaths(\\|$)' = 'domain logon and Group Policy (SYSVOL and NETLOGON)'
            '\\SCHANNEL\\|\\Cryptography\\Configuration\\SSL\\|\\Tcpip6\\Parameters\\DisabledComponents$' = 'network connections (TLS or IPv6)'
        }
        foreach ($setting in $Settings) {
            foreach ($pattern in $areas.Keys) {
                if ("$($setting.Key)\$($setting.ValueName)" -match $pattern) { "$($setting.SettingId) $verb $($setting.Key)\$($setting.ValueName) to $(Format-BaselineState -State $setting.Expected), which affects $($areas[$pattern]) and can cut off remote access or sign-in." }
            }
        }
    }
    function Test-BaselineFirmwareLock {
        # True for a state that Windows can lock in the firmware: 1 is "enabled with UEFI lock".
        param($Setting, $State)
        return "$($Setting.Key)\$($Setting.ValueName)" -match '\\Control\\Lsa\\(RunAsPPL|LsaCfgFlags)$|\\DeviceGuard\\(LsaCfgFlags|HypervisorEnforcedCodeIntegrity)$' -and (Get-BaselineStateText -State $State) -ceq 'dword|1'
    }
    function Get-BaselineValueWarning {
        # A listed value can be weaker than the current one, or of another kind.
        param($Setting, $State)
        if ((Get-BaselineStateText -State $State) -ceq (Get-BaselineStateText -State $Setting.Expected)) { return }
        if (Test-BaselineFirmwareLock -Setting $Setting -State $Setting.Expected) { "$($Setting.SettingId): Windows can lock this setting in the firmware (UEFI lock). Putting the registry value back does not undo that." }
        # Such as the start type of a service that is not installed: an apply makes its key.
        if (-not $State.Exists) { if ($Setting.Row.Operator -eq '=|0') { "$($Setting.SettingId): the value does not exist, which already meets the baseline. An apply creates it." }; return }
        $change = "from '$(Format-BaselineState -State $State)' to '$(Format-BaselineState -State $Setting.Expected)'"
        $current = if ($Setting.Method -eq 'auditpol') { Format-BaselineState -State $State } else { [string]$State.ValueData }
        if (Test-BaselineRecommendation -Value $current -Recommended $Setting.Row.RecommendedValue -Operator $Setting.Row.Operator) { "$($Setting.SettingId): the current value already meets the baseline. An apply changes it $change, which can be less strict." }
        if ($Setting.Expected.Exists -and $State.ValueType -ne $Setting.Expected.ValueType) { "$($Setting.SettingId): an apply changes the type of the value, $change." }
    }
    function Get-BaselinePolicyFolder { return Join-Path -Path $env:SystemRoot -ChildPath 'System32\GroupPolicy\Machine' }
    function Get-BaselinePolicyWarning {
        # A simple text search, not a parser: it can only say that the local policy file has an entry.
        param([object[]]$Settings)
        $folder = Get-BaselinePolicyFolder
        $registrySettings = @($Settings | Where-Object { $_.Method -eq 'Registry' })
        $bytes = [byte[]]@()
        $policyFile = Join-Path -Path $folder -ChildPath 'Registry.pol'
        try { if ($registrySettings.Count -gt 0) { $bytes = [System.IO.File]::ReadAllBytes($policyFile) } } catch [System.IO.FileNotFoundException], [System.IO.DirectoryNotFoundException] { Write-Verbose -Message 'There is no local policy file.' } catch { "The local policy file '$policyFile' could not be read, so the script cannot tell whether it sets these values again: $($_.Exception.Message)" }
        # Data of an odd length moves the text after it by one byte, so both positions are searched.
        $texts = @(foreach ($start in 0, 1) { if ($bytes.Length -gt $start) { [System.Text.Encoding]::Unicode.GetString($bytes, $start, $bytes.Length - $start) } })
        foreach ($setting in $registrySettings) {
            $key = $setting.Key.Substring('HKEY_LOCAL_MACHINE\'.Length)
            foreach ($valueName in $setting.ValueName, "**del.$($setting.ValueName)") {
                $entry = "[$key$([char]0);$valueName$([char]0);"
                if (@($texts | Where-Object { $_.IndexOf($entry, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 }).Count -gt 0) { "$($setting.SettingId): the local policy file (Registry.pol) has an entry for $($setting.Key)\$($setting.ValueName), so a policy refresh can set it again." }
            }
        }
        if ($registrySettings.Count -lt $Settings.Count -and (Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'Microsoft\Windows NT\Audit\audit.csv') -PathType Leaf)) { 'The local Group Policy has an advanced audit policy file (audit.csv), so a policy refresh can set audit policy again.' }
    }
    function Resolve-BaselineBackupPath {
        # The full path of a new backup or, with -Restore, of the one to read.
        param([string]$Path, [switch]$Restore)
        $provider = $null; $drive = $null
        $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path, [ref]$provider, [ref]$drive)
        if ($provider.Name -ne 'FileSystem') { throw "The -BackupPath '$Path' is not a file path." }
        if ($Restore) { return $fullPath }
        if (Test-Path -LiteralPath $fullPath) { throw "The -BackupPath '$fullPath' already exists. It may hold the only copy of the original values, so it is never replaced. Give another path; nothing was changed." }
        if (-not (Test-Path -LiteralPath (Split-Path -Path $fullPath -Parent) -PathType Container)) { throw "The folder of the -BackupPath '$fullPath' does not exist. Create it, with write access for administrators only; nothing was changed." }
        return $fullPath
    }
    function Read-BaselineBackup {
        # Reads and checks a whole backup. The apply uses it to prove the file, and a restore uses it
        # before it changes anything. Each row has Previous and Applied as Exists, ValueType and
        # ValueData, in the types that the registry needs. FirstMissingKey is the highest key that the
        # apply had to create, or empty text.
        param([string]$Path)
        try {
            $json = [System.Text.Json.JsonDocument]::Parse([System.IO.File]::ReadAllText($Path))
            # The reader of the module keeps text that looks like a date as it is. ConvertFrom-Json does not.
            # relative-import-ok: this calls a function of the imported module and loads no file
            try { $backup = & (Get-Module -Name BaselineAudit | Select-Object -First 1) { ConvertFrom-BaselineJsonElement -Element $args[0] } $json.RootElement } finally { $json.Dispose() }
        } catch { throw "The backup '$Path' could not be read: $($_.Exception.Message)" }
        $read = { param($Object, [string]$Name) $property = if ($null -ne $Object) { $Object.PSObject.Properties[$Name] }; if ($null -eq $property) { throw "The backup has no $Name." }; return $property.Value }
        $result = [ordered]@{}
        foreach ($name in 'Tool', 'SchemaVersion', 'ComputerName', 'OSVersion', 'OSBuild', 'Benchmark', 'BenchmarkVersion', 'ToolVersion', 'ListName', 'ListSha256', 'CreatedUtc') {
            $result[$name] = & $read $backup $name
            if ([string]::IsNullOrWhiteSpace([string]$result[$name])) { throw "The backup has no $name." }
        }
        if ($result.Tool -cne 'Set-BaselineSettings') { throw "The backup is from '$($result.Tool)', not from Set-BaselineSettings.ps1." }
        if ($result.SchemaVersion -isnot [int] -or $result.SchemaVersion -ne 1) { throw "The backup has SchemaVersion '$($result.SchemaVersion)'; only 1 is known." }
        if ($result.ListSha256 -notmatch '\A[0-9A-Fa-f]{64}\z') { throw 'The backup has a ListSha256 that is not a SHA-256.' }
        $seen = @{}; $rows = @()
        $entries = @(& $read $backup 'Values')
        if ($entries.Count -eq 0) { throw 'The backup has no Values.' }
        foreach ($entry in $entries) {
            $row = [ordered]@{ SettingIds = [string[]]@(& $read $entry 'SettingIds'); Method = [string](& $read $entry 'Method'); Key = ''; ValueName = ''; FirstMissingKey = ''; Subcategory = ''; Target = ''; Previous = $null; Applied = $null }
            $label = "The backup row of $($row.SettingIds -join ', ')"
            if ($row.SettingIds.Count -eq 0 -or $row.SettingIds -contains '') { throw 'The backup has a row without SettingIds.' }
            switch -CaseSensitive ($row.Method) {
                'Registry' {
                    $row.Key = [string](& $read $entry 'Key'); $row.ValueName = [string](& $read $entry 'ValueName')
                    if ($row.Key -notmatch '\AHKEY_LOCAL_MACHINE\\[^\\\x00-\x1f][^\x00-\x1f]*\z' -or $row.ValueName -eq '' -or $row.ValueName.Contains([string][char]0)) { throw "$label has no usable value under HKEY_LOCAL_MACHINE." }
                    $row.Target = "$($row.Key.TrimEnd('\'))|$($row.ValueName)".ToLowerInvariant()
                    foreach ($part in 'Previous', 'Applied') {
                        $state = Get-SettingBackupState -Entry $entry -ExistedName "${part}Exists" -TypeName "${part}Type" -DataName "${part}Data" -Label "$label ($part)"
                        $row[$part] = [pscustomobject]@{ Exists = $state.Existed; ValueType = $state.ValueType; ValueData = $state.ValueData }
                    }
                    # A restore may delete this key, so it must be the key of the row or a parent of it.
                    $missing = & $read $entry 'FirstMissingKey'
                    if ($missing -isnot [string]) { throw "$label has a FirstMissingKey that is not text." }
                    if ($missing -ne '') {
                        if ($missing -notmatch '\AHKEY_LOCAL_MACHINE\\[^\\]' -or -not "$($row.Key.TrimEnd('\'))\".StartsWith("$missing\", [System.StringComparison]::OrdinalIgnoreCase)) { throw "$label has a FirstMissingKey that is not its key or a parent of it." }
                        if ($row.Previous.Exists) { throw "$label has an earlier value in a key that did not exist." }
                    }
                    $row.FirstMissingKey = $missing
                }
                'auditpol' {
                    $row.Subcategory = [string](& $read $entry 'Subcategory')
                    if ($row.Subcategory -cnotmatch '\A\{[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}\}\z') { throw "$label has no audit policy subcategory GUID." }
                    $row.Target = "auditpol|$($row.Subcategory)"
                    foreach ($part in 'Previous', 'Applied') {
                        $flags = 0
                        foreach ($flag in 'Success', 'Failure') {
                            $value = & $read $entry "$part$flag"
                            if ($value -isnot [int] -or @(0, 1) -notcontains $value) { throw "$label has a $part$flag that is not 0 or 1." }
                            $flags += $value * $(if ($flag -eq 'Success') { 1 } else { 2 })
                        }
                        $row[$part] = [pscustomobject]@{ Exists = $true; ValueType = 'AuditPolicy'; ValueData = $flags }
                    }
                }
                default { throw "$label has the unknown method '$_'." }
            }
            foreach ($item in @($row.Target) + @($row.SettingIds | ForEach-Object { "id|$_" })) {
                if ($seen.ContainsKey($item)) { throw "The backup has '$item' more than once." }
                $seen[$item] = $true
            }
            $rows += [pscustomobject]$row
        }
        $result.Values = $rows
        return [pscustomobject]$result
    }
    function Write-BaselineBackup {
        # Reads the current values, writes them to a new file, reads the file back and compares it.
        # Returns the checked backup. Throws, before anything is changed, when any part fails.
        param([object[]]$Settings, [string]$Path, [System.Collections.IDictionary]$Source)
        $values = @(); $states = @{}
        # One row for each target: two IDs of a list can set the same value to the same data.
        foreach ($target in @($Settings.Target | Select-Object -Unique)) {
            $owners = @($Settings | Where-Object { $_.Target -ceq $target })
            $setting = $owners[0]
            $missing = ''
            try {
                $previous = Get-BaselineState -Setting $setting
                if ($setting.Method -eq 'Registry') { $missing = Get-BaselineFirstMissingKey -Key $setting.Key }
            } catch { throw "The current value of $($setting.SettingId) could not be read for the backup; nothing was changed. $($_.Exception.Message)" }
            $states[$setting.Target] = @{ Previous = Get-BaselineStateText -State $previous; Applied = Get-BaselineStateText -State $setting.Expected; Ids = @($owners.SettingId) -join '|'; Missing = $missing }
            $value = [ordered]@{ SettingIds = @($owners.SettingId); Method = $setting.Method }
            if ($setting.Method -eq 'auditpol') {
                $value.Subcategory = $setting.Subcategory
                $value.PreviousSuccess = $previous.ValueData -band 1; $value.PreviousFailure = ($previous.ValueData -band 2) -shr 1
                $value.AppliedSuccess = $setting.Expected.ValueData -band 1; $value.AppliedFailure = ($setting.Expected.ValueData -band 2) -shr 1
            } else {
                $value.Key = $setting.Key; $value.ValueName = $setting.ValueName; $value.FirstMissingKey = $missing
                $value.PreviousExists = $previous.Exists; $value.PreviousType = $previous.ValueType; $value.PreviousData = $previous.ValueData
                $value.AppliedExists = $setting.Expected.Exists; $value.AppliedType = $setting.Expected.ValueType; $value.AppliedData = $setting.Expected.ValueData
            }
            $values += [pscustomobject]$value
        }
        $document = [ordered]@{ Tool = 'Set-BaselineSettings'; SchemaVersion = 1 }
        foreach ($name in $Source.Keys) { $document[$name] = $Source[$name] }
        $document.CreatedUtc = [datetime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
        $document.Values = $values
        $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes((ConvertTo-Json -InputObject $document -Depth 6))
        # CreateNew fails when the file exists, also when it appeared while the prompt was open.
        try { $stream = [System.IO.FileStream]::new($Path, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None) } catch { throw "The backup '$Path' could not be created; nothing was changed. $($_.Exception.Message)" }
        try {
            try { $stream.Write($bytes, 0, $bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
            $backup = Read-BaselineBackup -Path $Path
            foreach ($name in $Source.Keys) { if ([string]$backup.$name -cne [string]$Source[$name]) { throw "$name is not what was written." } }
            if (@($backup.Values).Count -ne $states.Count) { throw 'It does not have every value.' }
            foreach ($row in $backup.Values) {
                $state = $states[$row.Target]
                if ($null -eq $state -or ($row.SettingIds -join '|') -cne $state.Ids -or $row.FirstMissingKey -cne $state.Missing -or (Get-BaselineStateText -State $row.Previous) -cne $state.Previous -or (Get-BaselineStateText -State $row.Applied) -cne $state.Applied) { throw "The row of $($row.SettingIds -join ', ') is not what was written." }
            }
        } catch {
            $failure = $_.Exception.Message
            # This run made the file and nothing has changed, so it is no one's only copy.
            try { [System.IO.File]::Delete($Path) } catch { $failure += " The unusable file could not be deleted: $($_.Exception.Message)" }
            throw "The backup '$Path' could not be written and read back; nothing was changed. $failure"
        }
        return $backup
    }
    function Initialize-BaselineTemporaryFolder {
        # Only administrators and SYSTEM can open the folder from the moment it exists. It is in the
        # temporary folder of Windows, where other users cannot rename it or redirect the path. They
        # can do both in their own temporary folder.
        $parent = if ($IsWindows) { Join-Path -Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::Windows)) -ChildPath 'Temp' } else { [System.IO.Path]::GetTempPath() }
        $path = Join-Path -Path $parent -ChildPath "BaselineSettings-$([guid]::NewGuid().ToString('N'))"
        if (-not $IsWindows) { return [System.IO.Directory]::CreateDirectory($path).FullName }
        $security = [System.Security.AccessControl.DirectorySecurity]::new()
        $security.SetSecurityDescriptorSddlForm('O:BAD:PAI(A;OICI;FA;;;BA)(A;OICI;FA;;;SY)')
        $folder = [System.IO.DirectoryInfo]::new($path)
        [System.IO.FileSystemAclExtensions]::Create($folder, $security)
        return $folder.FullName
    }
    function Open-BaselineListFile {
        # Opens the list and checks its content through the open handle. While the caller keeps the
        # handle, Windows refuses to write, delete or rename the file and to rename its folder.
        param([string]$Path, [byte[]]$Expected)
        $stream = [System.IO.FileStream]::new($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
        try {
            $content = [System.IO.MemoryStream]::new()
            $stream.CopyTo($content)
            if ([Convert]::ToBase64String($content.ToArray()) -cne [Convert]::ToBase64String($Expected)) { throw 'The temporary list was changed by another process.' }
        } catch { $stream.Dispose(); throw }
        return $stream
    }
    function Invoke-BaselineHardeningKitty {
        # Runs HardeningKitty once with only the given rows. It never throws, because the caller must
        # read the values afterwards however this ends. Called is true once HardeningKitty was called,
        # Failure says why the run stopped, and Report has the texts of its report by ID.
        param([object[]]$Rows)
        $run = [pscustomobject]@{ Called = $false; Failure = ''; Report = @{} }
        $folder = ''; $listFile = $null; $completed = $false; $messages = [System.Collections.Generic.List[string]]::new()
        $whatIf = $global:WhatIfPreference; $confirm = $global:ConfirmPreference
        try {
            $folder = Initialize-BaselineTemporaryFolder
            $listPath = Join-Path -Path $folder -ChildPath 'selected.csv'; $reportPath = Join-Path -Path $folder -ChildPath 'report.csv'
            $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes((@($Rows | ConvertTo-Csv) -join "`r`n") + "`r`n")
            [System.IO.File]::WriteAllBytes($listPath, $bytes)
            $listFile = Open-BaselineListFile -Path $listPath -Expected $bytes
            # The module reads the global preferences: they could ask for each value, or write none.
            $global:WhatIfPreference = $false; $global:ConfirmPreference = 'None'
            # HardeningKitty refuses with Break or Continue, which act on the nearest loop of the
            # caller. This loop is there to take them.
            foreach ($pass in 1) {
                $run.Called = $true
                Invoke-HardeningKitty -Mode HailMary -FileFindingList $listPath -AllowCustomList -SkipRestorePoint -SkipMachineInformation -SkipUserInformation -Report -ReportFile $reportPath -ErrorAction Continue *>&1 |
                    ForEach-Object { if ($_ -is [System.Management.Automation.ErrorRecord]) { $messages.Add($_.Exception.Message) } }
                $completed = $true
            }
            if (-not $completed) { $run.Failure = 'HardeningKitty stopped before it was done.' }
            if ($messages.Count -gt 0) { $run.Failure = "$($run.Failure) Errors during the HardeningKitty run: $(@($messages | Select-Object -Unique -First 5) -join ' ')".Trim() }
            if (Test-Path -LiteralPath $reportPath -PathType Leaf) {
                foreach ($line in @(Import-Csv -LiteralPath $reportPath -ErrorAction Stop)) {
                    if (-not $run.Report.ContainsKey([string]$line.ID)) { $run.Report[[string]$line.ID] = @() }
                    $run.Report[[string]$line.ID] += [string]$line.Result
                }
            }
        } catch { $run.Failure = "The HardeningKitty run failed: $($_.Exception.Message)" } finally {
            $global:WhatIfPreference = $whatIf; $global:ConfirmPreference = $confirm
            if ($null -ne $listFile) { $listFile.Dispose() }
            if ($folder) { try { [System.IO.Directory]::Delete($folder, $true) } catch { Write-Warning -Message "The temporary folder '$folder' could not be deleted: $($_.Exception.Message)" -WarningAction Continue } }
        }
        return $run
    }
    function Set-BaselineSetting {
        [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
        param([string]$AuditPath, [string[]]$SettingId, [switch]$Apply, [string]$BackupPath, [string]$HardeningKittyModulePath)
        Assert-BaselineProcess
        $document = Read-BaselineAuditResult -Path $AuditPath
        $target = Get-BaselineAuditTarget
        Assert-BaselineResultHost -Document $document -Target $target
        $listInfo = Resolve-BaselineResultList -Document $document -Target $target
        $module = Resolve-HardeningKittyModule -ModulePath $HardeningKittyModulePath
        $null = Read-BaselineModuleCode -ManifestPath $module.ManifestPath
        $list = Read-BaselineVerifiedList -ListsFolder (Join-Path -Path (Split-Path -Path $module.ManifestPath -Parent) -ChildPath 'lists') -ListFile $listInfo.ListFile
        Assert-BaselineResultRow -Document $document -List $list
        $settings = @(Resolve-BaselineSelection -SettingId $SettingId -Document $document -List $list -Role $target.Role)
        $backupFile = if ($Apply) { Resolve-BaselineBackupPath -Path $BackupPath } else { '' }
        $plan = @(); $warnings = @()
        foreach ($setting in $settings) {
            try { $state = Get-BaselineState -Setting $setting } catch { throw "The current value of $($setting.SettingId) could not be read; nothing was changed. $($_.Exception.Message)" }
            $warnings += @(Get-BaselineValueWarning -Setting $setting -State $state)
            $plan += [pscustomobject][ordered]@{
                SettingId = $setting.SettingId; Name = $setting.Name; Method = $setting.Method
                Target = $(if ($setting.Method -eq 'auditpol') { $setting.Subcategory } else { "$($setting.Key)\$($setting.ValueName)" })
                Before = Format-BaselineState -State $state; Expected = Format-BaselineState -State $setting.Expected; After = ''
                Outcome = 'NotRun'; Reason = ''; NeedsRestart = Get-BaselineRestartNeed -Setting $setting
            }
        }
        $warnings += @(Get-BaselineAccessWarning -Settings $settings) + @(Get-BaselinePolicyWarning -Settings $settings)
        if ($Apply) { $warnings += 'No restore point is made. Take a snapshot or a system backup before you apply, and keep console access that does not need the network.' }
        foreach ($warning in $warnings) { Write-Warning -Message $warning }
        $result = [pscustomobject][ordered]@{
            ComputerName = [string]$target.ComputerName; Benchmark = $listInfo.Benchmark; BenchmarkVersion = $listInfo.BenchmarkVersion; ListName = $list.Name; ListSha256 = $list.Sha256
            Applied = $false; BackupPath = ''; Settings = $plan; Changed = @(); AlreadySet = @(); Failed = @(); NeedsRestart = 'Unknown'
        }
        if (-not $Apply) { return $result }
        $proceed = $false
        try {
            $proceed = $PSCmdlet.ShouldProcess($result.ComputerName, "Apply $($settings.Count) baseline $(if ($settings.Count -eq 1) { 'setting' } else { 'settings' }) ($($settings.SettingId -join ', ')) after a backup to '$backupFile'")
        } catch { throw "Nothing was changed, because the confirmation prompt failed: $($_.Exception.Message)" }
        if (-not $proceed) { return $result }
        # Again, because the file could change while the prompt was open.
        Import-BaselineModule -Code (Read-BaselineModuleCode -ManifestPath $module.ManifestPath)
        $backup = Write-BaselineBackup -Settings $settings -Path $backupFile -Source ([ordered]@{
                ComputerName = $result.ComputerName; OSVersion = [string]$target.Version; OSBuild = [int]$target.BuildNumber; Benchmark = $listInfo.Benchmark; BenchmarkVersion = $listInfo.BenchmarkVersion
                ToolVersion = $module.Version; ListName = $list.Name; ListSha256 = $list.Sha256
            })
        $result.BackupPath = $backupFile
        # From here on nothing may end the run early, or the result would be lost.
        $run = Invoke-BaselineHardeningKitty -Rows @($settings.Row)
        $result.Applied = $run.Called
        for ($i = 0; $i -lt $settings.Count; $i++) {
            $setting = $settings[$i]; $row = $plan[$i]; $reasons = @()
            $before = @($backup.Values | Where-Object { $_.Target -ceq $setting.Target })[0].Previous
            $row.Before = Format-BaselineState -State $before
            $expectedText = Get-BaselineStateText -State $setting.Expected
            $after = $null
            try {
                $after = Get-BaselineState -Setting $setting
                $row.After = Format-BaselineState -State $after
                if ((Get-BaselineStateText -State $after) -cne $expectedText) { $reasons += "The value is '$($row.After)' after the apply, not '$($row.Expected)'." }
            } catch { $after = $null; $row.After = '(not read)'; $reasons += "The value could not be read after the apply: $($_.Exception.Message)" }
            if ($reasons.Count -gt 0) {
                if ($run.Failure) { $reasons += $run.Failure }
                if ($run.Report.ContainsKey($setting.SettingId)) { $reasons += "HardeningKitty reported: $($run.Report[$setting.SettingId] -join ', ')." }
                $row.Outcome = 'Failed'
            } elseif ((Get-BaselineStateText -State $before) -ceq $expectedText) { $row.Outcome = 'AlreadySet' } else { $row.Outcome = 'Changed' }
            # Only a change that was seen can need a restart, also when it is not the wanted value.
            if ($null -eq $after -or (Get-BaselineStateText -State $after) -ceq (Get-BaselineStateText -State $before)) { $row.NeedsRestart = 'Unknown' }
            $row.Reason = $reasons -join ' '
        }
        foreach ($outcome in 'Changed', 'AlreadySet', 'Failed') { $result.$outcome = @($plan | Where-Object { $_.Outcome -eq $outcome } | ForEach-Object { $_.SettingId }) }
        # A failed setting has this text in its reason.
        if ($run.Failure -and $result.Failed.Count -eq 0) { Write-Warning -Message "Every value is as expected, but HardeningKitty had a problem: $($run.Failure)" -WarningAction Continue }
        if (@($plan | Where-Object { $_.NeedsRestart -eq 'Yes' }).Count -gt 0) { $result.NeedsRestart = 'Yes' }
        return $result
    }
    function Restore-BaselineSetting {
        [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
        param([string]$BackupPath)
        Assert-BaselineProcess
        $backupFile = Resolve-BaselineBackupPath -Path $BackupPath -Restore
        try { $backup = Read-BaselineBackup -Path $backupFile } catch { throw "$($_.Exception.Message) Nothing was restored." }
        $target = Get-BaselineAuditTarget
        if ([string]$backup.ComputerName -ne [string]$target.ComputerName) { throw "The backup is from the computer '$($backup.ComputerName)', not this one ($($target.ComputerName)). Nothing was restored." }
        $current = @{ OSVersion = [string]$target.Version; OSBuild = [string]$target.BuildNumber }
        foreach ($name in 'OSVersion', 'OSBuild') {
            if ([string]$backup.$name -cne $current[$name]) { throw "The backup has $name '$($backup.$name)', but this computer has '$($current[$name])'. Windows changed after the backup, so its values may no longer fit. Nothing was restored." }
        }
        $plan = @(); $warnings = @(); $states = @{}
        # The shape that the warning functions of the apply take. Expected is the recorded state.
        $settings = @($backup.Values | ForEach-Object { [pscustomobject]@{ SettingId = $_.SettingIds -join ', '; Method = $_.Method; Key = $_.Key.TrimEnd('\'); ValueName = $_.ValueName; Expected = $_.Previous } })
        for ($i = 0; $i -lt $settings.Count; $i++) {
            $row = $backup.Values[$i]; $setting = $settings[$i]
            $item = [pscustomobject][ordered]@{
                SettingId = $setting.SettingId; Method = $row.Method; Target = $(if ($row.Method -eq 'auditpol') { $row.Subcategory } else { "$($setting.Key)\$($row.ValueName)" })
                Action = $(if ($row.Previous.Exists) { 'Set' } else { 'Delete' }); Before = '(not read)'; Recorded = Format-BaselineState -State $row.Previous; After = ''
                Outcome = 'NotRun'; Reason = ''; NeedsRestart = Get-BaselineRestartNeed -Setting $setting; CreatedKey = $row.FirstMissingKey
            }
            $plan += $item
            $state = $null
            # A value that cannot be read now is still restored: the reading afterwards decides.
            try {
                $state = Get-BaselineState -Setting $row
                $item.Before = Format-BaselineState -State $state
                if (@($row.Applied, $row.Previous | ForEach-Object { Get-BaselineStateText -State $_ }) -cnotcontains (Get-BaselineStateText -State $state)) { $warnings += "$($item.SettingId): the value changed after the apply. It is '$($item.Before)', neither the applied nor the earlier one. A restore replaces it with '$($item.Recorded)'." }
                $states[$row.Target] = $state
            } catch {
                $state = $null
                $item.Reason = "The current value could not be read: $($_.Exception.Message)"
                $warnings += "$($item.SettingId): $($item.Reason) A restore still tries to put the earlier value back."
            }
            $on = @($row.Applied, $state | Where-Object { $null -ne $_ -and (Test-BaselineFirmwareLock -Setting $setting -State $_) })
            if ($on.Count -gt 0 -and -not (Test-BaselineFirmwareLock -Setting $setting -State $row.Previous)) { $warnings += "$($item.SettingId): when Windows locked this setting in the firmware (UEFI lock), it stays on after a restore of the registry value, also after a restart." }
        }
        $access = @(Get-BaselineAccessWarning -Settings $settings -Restore)
        $warnings += $access + @(Get-BaselinePolicyWarning -Settings $settings)
        if ($access.Count -gt 0) { $warnings += 'Keep console access that does not need the network before you restore these settings.' }
        foreach ($warning in $warnings) { Write-Warning -Message $warning }
        $result = [pscustomobject][ordered]@{ ComputerName = [string]$target.ComputerName; BackupPath = $backupFile; BackupCreatedUtc = $backup.CreatedUtc; Settings = $plan; Restored = @(); Failed = @(); NeedsRestart = 'Unknown' }
        $proceed = $false
        try {
            $proceed = $PSCmdlet.ShouldProcess($result.ComputerName, "Restore $($plan.Count) baseline $(if ($plan.Count -eq 1) { 'value' } else { 'values' }) ($($plan.SettingId -join ', ')) from '$backupFile'")
        } catch { throw "Nothing was restored, because the confirmation prompt failed: $($_.Exception.Message)" }
        if (-not $proceed) { return $result }
        # From here on nothing may end the run early, or the result would be lost.
        $writeFailure = @{}
        foreach ($row in $backup.Values) {
            try {
                if ($row.Method -eq 'auditpol') { Write-BaselineAuditPolicyFlag -Subcategory $row.Subcategory -Flags $row.Previous.ValueData } else {
                    Restore-SettingRegistryValue -Row ([pscustomobject]@{ Key = $row.Key; ValueName = $row.ValueName; Existed = $row.Previous.Exists; CurrentValueType = $row.Previous.ValueType; ValueData = $row.Previous.ValueData })
                }
            } catch { $writeFailure[$row.Target] = "The value could not be written: $($_.Exception.Message)" }
        }
        $keptKeys = Clear-BaselineCreatedKey -Rows $backup.Values
        for ($i = 0; $i -lt $plan.Count; $i++) {
            $row = $backup.Values[$i]; $item = $plan[$i]; $reasons = @(); $after = $null
            if ($writeFailure.ContainsKey($row.Target)) { $reasons += $writeFailure[$row.Target] }
            try {
                $after = Get-BaselineState -Setting $row
                $item.After = Format-BaselineState -State $after
                if ((Get-BaselineStateText -State $after) -cne (Get-BaselineStateText -State $row.Previous)) { $reasons += "The value is '$($item.After)' after the restore, not '$($item.Recorded)'." }
            } catch { $after = $null; $item.After = '(not read)'; $reasons += "The value could not be read after the restore: $($_.Exception.Message)" }
            $item.Outcome = if ($reasons.Count -gt 0) { 'Failed' } else { 'Restored' }
            # Only a change that was seen can need a restart, also when it is not the wanted value.
            if ($null -eq $after -or -not $states.ContainsKey($row.Target) -or (Get-BaselineStateText -State $after) -ceq (Get-BaselineStateText -State $states[$row.Target])) { $item.NeedsRestart = 'Unknown' }
            # Not a failure: the value is back. The lowest key explains the ones above it.
            $keptKey = Get-BaselineCreatedKey -Row $row | Where-Object { $keptKeys.ContainsKey($_) } | Select-Object -First 1
            if ($keptKey) { $reasons += "The registry key '$keptKey' did not exist before the apply, but stays: $($keptKeys[$keptKey])." }
            # The plan can already hold the reason why the earlier read failed.
            $item.Reason = (@($item.Reason) + $reasons | Where-Object { $_ }) -join ' '
        }
        foreach ($outcome in 'Restored', 'Failed') { $result.$outcome = @(for ($i = 0; $i -lt $plan.Count; $i++) { if ($plan[$i].Outcome -eq $outcome) { $backup.Values[$i].SettingIds } }) }
        if (@($plan | Where-Object { $_.NeedsRestart -eq 'Yes' }).Count -gt 0) { $result.NeedsRestart = 'Yes' }
        return $result
    }
    # Refusals use ThrowTerminatingError: under -ErrorAction SilentlyContinue a plain throw goes on
    # with the next statement, or with the next piped ID.
    $refuse = { param([string]$Message, [string]$ErrorId) [System.Management.Automation.ErrorRecord]::new([System.ArgumentException]::new($Message), $ErrorId, [System.Management.Automation.ErrorCategory]::InvalidArgument, $null) }
    $collectedIds = [System.Collections.Generic.List[string]]::new()
    $seenIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
}
process {
    if ($PSCmdlet.ParameterSetName -eq 'Restore') { return }
    if ($null -eq $SettingId) { $PSCmdlet.ThrowTerminatingError((& $refuse 'SettingId has a blank or null value. Nothing was selected.' 'SettingIdBlank')) }
    foreach ($id in $SettingId) {
        if ([string]::IsNullOrWhiteSpace($id)) { $PSCmdlet.ThrowTerminatingError((& $refuse 'SettingId has a blank or null value. Nothing was selected.' 'SettingIdBlank')) }
        if ($seenIds.Add($id.Trim())) { $collectedIds.Add($id.Trim()) } elseif (-not $PSCmdlet.MyInvocation.ExpectingInput) { $PSCmdlet.ThrowTerminatingError((& $refuse "SettingId '$id' is given more than once. Nothing was selected." 'SettingIdDuplicate')) }
    }
}
end {
    # Repeated from begin: Tests/Test-PowerShellStandards.ps1 looks for it in the end block.
    Set-StrictMode -Version 3.0
    $restoring = $PSCmdlet.ParameterSetName -eq 'Restore'
    if ($restoring) {
        # Piped input does not bind here, and that error does not stop the end block, so a caller who
        # piped one ID would restore the whole backup.
        if ($PSCmdlet.MyInvocation.ExpectingInput) { $PSCmdlet.ThrowTerminatingError((& $refuse '-Restore takes no pipeline input: it restores every value in the backup. Nothing was restored.' 'RestoreTakesNoInput')) }
        if (-not $Restore) { $PSCmdlet.ThrowTerminatingError((& $refuse '-Restore is false. Nothing was restored.' 'RestoreIsFalse')) }
        if ([string]::IsNullOrWhiteSpace($BackupPath)) { $PSCmdlet.ThrowTerminatingError((& $refuse '-Restore needs -BackupPath: the backup that -Apply wrote. Nothing was restored.' 'RestoreNeedsBackupPath')) }
    } else {
        if ($collectedIds.Count -eq 0) { $PSCmdlet.ThrowTerminatingError((& $refuse 'No setting IDs were given, so nothing was selected. Give IDs, or pipe IDs or objects with an Id property.' 'SettingIdNone')) }
        if ($Apply -and [string]::IsNullOrWhiteSpace($BackupPath)) { $PSCmdlet.ThrowTerminatingError((& $refuse '-Apply needs -BackupPath, for the backup of the current values. Nothing was changed.' 'ApplyNeedsBackupPath')) }
        if (-not $Apply -and $PSBoundParameters.ContainsKey('BackupPath')) { $PSCmdlet.ThrowTerminatingError((& $refuse '-BackupPath needs -Apply: without it nothing is changed or backed up.' 'BackupPathNeedsApply')) }
    }
    $outcome = $null
    try {
        foreach ($name in 'BaselineAudit', 'SettingsBackup') { Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath "../../Modules/$name/$name.psd1") -ErrorAction Stop }
        # relative-import-ok: the function returns a script block, read from a path under $PSScriptRoot
        . (Get-BaselineAuditFunction -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Invoke-HardeningKittyAudit.ps1'))
        if ($restoring) { $outcome = Restore-BaselineSetting -BackupPath $BackupPath } else {
            $outcome = Set-BaselineSetting -AuditPath $AuditPath -SettingId $collectedIds.ToArray() -Apply:$Apply -BackupPath $BackupPath -HardeningKittyModulePath $HardeningKittyModulePath
        }
    } catch { $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new($_.Exception, 'BaselineSettingsStopped', [System.Management.Automation.ErrorCategory]::InvalidOperation, $null)) }
    $outcome
    $failedRows = @($outcome.Settings | Where-Object { $_.Outcome -eq 'Failed' })
    if ($failedRows.Count -gt 0) {
        # Written last, so -ErrorAction Stop cannot lose the result.
        $details = @($failedRows | ForEach-Object { "$($_.SettingId): $($_.Reason)" }) -join ' '
        $advice = if ($restoring) { 'Fix the cause, then run the same -Restore again.' } else { "The earlier values are in the backup '$($outcome.BackupPath)'." }
        $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new("$($failedRows.Count) of $(@($outcome.Settings).Count) settings failed. $details $advice"), $(if ($restoring) { 'BaselineRestoreFailed' } else { 'BaselineSettingFailed' }), [System.Management.Automation.ErrorCategory]::WriteError, @($failedRows.SettingId)))
    }
}
