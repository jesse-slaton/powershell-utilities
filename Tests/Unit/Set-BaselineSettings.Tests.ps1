#Requires -Version 7.0
# Behavior tests for Scripts/System/Set-BaselineSettings.ps1. The functions are loaded from the AST.
# The registry, the audit policy and HardeningKitty are replaced by a hashtable and a stand-in, so no
# test can change the computer, also on Windows. The lists are signed with a certificate made here.
Set-StrictMode -Version 3.0

BeforeAll {
    Import-Module -Name "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:Modules = (Resolve-Path -LiteralPath "$PSScriptRoot/../../Modules").ProviderPath
    foreach ($name in 'BaselineAudit', 'SettingsBackup') { Import-Module -Name "$script:Modules/$name/$name.psd1" -Force }
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    $script:AuditScript = Join-Path -Path (Split-Path -Parent $script:ScriptPath) -ChildPath 'Invoke-HardeningKittyAudit.ps1'
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
    . (Get-BaselineAuditFunction -Path $script:AuditScript)

    $script:ListFile = 'finding_list_cis_microsoft_windows_server_2025_24h2_1.0.0_machine.csv'
    $script:Guid = '{0CCE9242-69AE-11D9-BED3-505054503030}'
    function New-TestCertificate {
        $key = [System.Security.Cryptography.RSA]::Create(2048)
        $request = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new('CN=test', $key, [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
        $request.CreateSelfSigned([DateTimeOffset]::UtcNow.AddDays(-1), [DateTimeOffset]::UtcNow.AddDays(1))
    }
    $script:Certificate = New-TestCertificate
    function New-TestRow {
        param([string]$Id, [string]$Value = '1', [string]$Path = 'HKLM:\SOFTWARE\Test', [string]$Item = "V$Id", [string]$Operator = '=', [string]$Method = 'Registry', [string]$Argument = '')
        [pscustomobject][ordered]@{ ID = $Id; Category = 'C'; Name = "Setting $Id"; Method = $Method; MethodArgument = $Argument; RegistryPath = $Path; RegistryItem = $Item; DefaultValue = ''; RecommendedValue = $Value; Operator = $Operator; Severity = 'Medium' }
    }
    function Save-TestManifest {
        # Signs the manifest text as the HardeningKitty maintainer does: detached, over the bytes.
        param([string]$Text, $Certificate = $script:Certificate)
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
        $signed = [System.Security.Cryptography.Pkcs.SignedCms]::new([System.Security.Cryptography.Pkcs.ContentInfo]::new($bytes), $true)
        $signed.ComputeSignature([System.Security.Cryptography.Pkcs.CmsSigner]::new($Certificate))
        [System.IO.File]::WriteAllBytes("$script:Lists/hardeningkitty_lists_manifest.psd1", $bytes)
        [System.IO.File]::WriteAllBytes("$script:Lists/hardeningkitty_lists_manifest.psd1.p7s", $signed.Encode())
    }
    function Save-TestList {
        param([object[]]$Rows)
        [System.IO.File]::WriteAllText("$script:Lists/$script:ListFile", (($Rows | ConvertTo-Csv) -join "`r`n"), [System.Text.UTF8Encoding]::new($true))
        $script:Hash = (Get-FileHash -LiteralPath "$script:Lists/$script:ListFile" -Algorithm SHA256).Hash
        Save-TestManifest -Text "@{ Lists = @{ '$script:ListFile' = '$script:Hash' } }"
        $script:Document = [ordered]@{
            SchemaVersion = 1; Tool = 'HardeningKitty'; ToolVersion = '0.9.4'; Benchmark = 'CIS Microsoft Windows Server 2025'; BenchmarkVersion = '1.0.0'
            ComputerName = 'HOST01'; OSCaption = 'Windows'; OSVersion = '10.0.26100'; OSBuild = 26100; StartedUtc = '2026-12-14T21:00:00Z'; FinishedUtc = '2026-12-14T21:01:00Z'
            Results = @($Rows | ForEach-Object { [ordered]@{ Id = $_.ID; Name = $_.Name; CurrentValue = 'from the audit'; RecommendedValue = 'from the audit'; Result = 'Failed'; Severity = 'Medium'; Tool = 'HardeningKitty'; Benchmark = 'x'; BenchmarkVersion = 'x' } })
        }
        Save-TestResult
    }
    function Save-TestResult { [System.IO.File]::WriteAllText($script:AuditPath, ($script:Document | ConvertTo-Json -Depth 5)) }
    function Set-TestValue { param([string]$Key, [string]$Name, [string]$Kind, $Data) $script:Machine["$Key|$Name"] = [pscustomobject]@{ Exists = $true; ValueType = $Kind; ValueData = $Data } }
    function Get-TestValue {
        param([string]$Key, [string]$Name)
        if ($script:Machine.ContainsKey("$Key|$Name")) { return $script:Machine["$Key|$Name"] }
        [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null }
    }
    function Invoke-HardeningKitty {
        # Stands in for the module and is never mocked: a Break in a Pester mock would end the test.
        [CmdletBinding()]
        param([string]$Mode, [string]$FileFindingList, [switch]$AllowCustomList, [switch]$SkipRestorePoint, [switch]$SkipMachineInformation, [switch]$SkipUserInformation, [switch]$Report, [string]$ReportFile)
        $script:Calls += [pscustomobject]@{ Bound = $PSBoundParameters; Text = [System.IO.File]::ReadAllText($FileFindingList); Rows = @(Import-Csv -LiteralPath $FileFindingList); WhatIf = $global:WhatIfPreference; Confirm = $global:ConfirmPreference; BackupExists = Test-Path -LiteralPath $script:BackupPath; Folder = Split-Path -Parent $FileFindingList; Locked = $false }
        # Tries to swap the list. Linux has no share modes and allows the rename, so there only an
        # exclusive open shows that the file is still held.
        try { [System.IO.File]::Open($FileFindingList, 'Open', 'ReadWrite', $(if ($IsWindows) { 'ReadWrite, Delete' } else { 'None' })).Dispose() } catch { $script:Calls[-1].Locked = $true }
        if ($IsWindows) { try { [System.IO.Directory]::Move($script:Calls[-1].Folder, "$($script:Calls[-1].Folder)-moved"); $script:Calls[-1].Locked = $false; [System.IO.Directory]::Move("$($script:Calls[-1].Folder)-moved", $script:Calls[-1].Folder) } catch { Write-Verbose -Message 'The folder cannot be renamed.' } }
        $lines = @(); $count = 0
        foreach ($row in $script:Calls[-1].Rows) {
            if ($count -eq $script:StopAfter) {
                switch ($script:StopWith) { 'break' { $script:Stopped = 1 } 'continue' { $script:Stopped = 2 } default { throw 'HardeningKitty threw' } }
                break
            }
            $count++
            $key = ($row.RegistryPath -replace '^HKLM:', 'HKEY_LOCAL_MACHINE').TrimEnd('\')
            if ($script:Skip -contains $row.ID) { Write-Error 'Access is denied.'; $lines += [pscustomobject]@{ ID = $row.ID; Result = 'Failed to create registry value' }; continue }
            $value = if ($script:Wrong.ContainsKey($row.ID)) { $script:Wrong[$row.ID] } else { $row.RecommendedValue }
            if ($row.Method -eq 'auditpol') { $script:Audit[$row.MethodArgument] = [int]($value -like '*success*') + 2 * [int]($value -like '*failure*') }
            elseif ($value -eq '-NODATA-') { $script:Machine.Remove("$key|$($row.RegistryItem)") }
            elseif ($row.RegistryItem -in 'Machine', 'NullSessionPipes') { Set-TestValue -Key $key -Name $row.RegistryItem -Kind MultiString -Data ($value -split ';') }
            elseif ($value -match '^\d+$' -and $row.RegistryItem -ne 'Retention') { Set-TestValue -Key $key -Name $row.RegistryItem -Kind DWord -Data ([int]$value) }
            else { Set-TestValue -Key $key -Name $row.RegistryItem -Kind String -Data $value }
            $lines += [pscustomobject]@{ ID = $row.ID; Result = 'Registry value created/modified' }
        }
        if ($script:Stopped -eq 1) { break }
        if ($script:Stopped -eq 2) { continue }
        if ($lines.Count -gt 0) { $lines | Export-Csv -LiteralPath $ReportFile }
    }
    function Get-TestFunctionBody {
        # The real function as a script block. This file mocks many functions, and a mock is an alias,
        # which wins over a function that is defined again.
        param([string]$Name)
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $ast.Find({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq $Name }, $true).Body.GetScriptBlock()
    }
    function Invoke-TestApply { param([string[]]$Id, [hashtable]$Extra = @{}) Set-BaselineSetting -AuditPath $script:AuditPath -SettingId $Id -Apply -BackupPath $script:BackupPath -HardeningKittyModulePath $script:ModuleFolder -Confirm:$false @Extra }
    function Invoke-TestPlan { param([string[]]$Id) Set-BaselineSetting -AuditPath $script:AuditPath -SettingId $Id -HardeningKittyModulePath $script:ModuleFolder }
    function Assert-NothingChanged {
        $script:Calls.Count | Should -Be 0
        Test-Path -LiteralPath $script:BackupPath | Should -BeFalse
        @(Get-ChildItem -LiteralPath $script:TempRoot -Force).Count | Should -Be 0
    }
    function Invoke-TestChild {
        param([string]$Text, [object[]]$Argument, [string[]]$Answer)
        $child = Join-Path -Path $script:Folder -ChildPath 'child.ps1'
        [System.IO.File]::WriteAllText($child, $Text)
        $ErrorActionPreference = 'Continue'
        $shell = (Get-Process -Id $PID).Path
        [string[]]$mode = if ($Answer) { @() } else { @('-NonInteractive') }
        @($Answer | & $shell -NoProfile @mode -File $child @Argument 2>&1) -join "`n"
    }
    function Initialize-TestCase {
        $script:Folder = (New-Item -ItemType Directory -Path (Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid()))).FullName
        $script:ModuleFolder = "$script:Folder/HardeningKitty"; $script:Lists = "$script:ModuleFolder/lists"; $script:TempRoot = "$script:Folder/temp"; $script:PolicyFolder = "$script:Folder/policy"
        foreach ($item in $script:Lists, $script:TempRoot, $script:PolicyFolder) { $null = New-Item -ItemType Directory -Path $item }
        [System.IO.File]::WriteAllText("$script:ModuleFolder/HardeningKitty.psd1", "@{ ModuleVersion = '0.9.4' }")
        [System.IO.File]::WriteAllText("$script:ModuleFolder/HardeningKitty.psm1", '# test')
        $script:AuditPath = "$script:Folder/audit.json"; $script:BackupPath = Join-Path -Path $script:Folder -ChildPath 'backup.json'
        $script:ModuleHash = (Get-FileHash -LiteralPath "$script:ModuleFolder/HardeningKitty.psm1" -Algorithm SHA256).Hash
        $script:Role = 'Member'; $script:MissingKeys = @()
        $script:Machine = @{}; $script:Audit = @{}; $script:Calls = @(); $script:StopAfter = -1; $script:StopWith = ''; $script:Stopped = 0; $script:Skip = @(); $script:Wrong = @{}; $script:Warnings = [System.Collections.Generic.List[string]]::new()
        Mock Test-BaselineAuditWindowsHost { $true }
        Mock Test-BaselineAuditElevated { $true }
        Mock Test-BaselineProcess64Bit { $true }
        Mock Get-BaselineAuditTarget { [pscustomobject]@{ Product = 'Server2025'; EditionID = 'ServerStandard'; DisplayVersion = '24H2'; Role = $script:Role; Caption = 'Windows'; Version = '10.0.26100'; BuildNumber = 26100; ComputerName = 'HOST01' } }
        Mock Get-BaselineSignerThumbprint { $script:Certificate.Thumbprint }
        Mock Get-BaselineModuleHash { $script:ModuleHash }
        Mock Get-SettingRegistryValue { Get-TestValue -Key $Key -Name $ValueName }
        Mock Test-BaselineRegistryKey { $script:MissingKeys -notcontains $Key }
        Mock Get-BaselineAuditPolicyFlag { if ($script:Audit.ContainsKey("{$Subcategory}")) { $script:Audit["{$Subcategory}"] } else { 0 } }
        # Every write of a restore ends here. Keys has the keys that a restore may find and delete.
        $script:Keys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase); $script:Deleted = [System.Collections.Generic.List[string]]::new(); $script:Written = @{}; $script:Denied = @()
        Mock Open-SettingRegistryKey -ModuleName SettingsBackup {
            $fake = [pscustomobject]@{ Key = $Key; Machine = $script:Machine; Written = $script:Written; Denied = $script:Denied }
            $fake | Add-Member -MemberType ScriptMethod -Name SetValue -Value { param($Name, $Data, $Kind) $this.Written[$Name] = $Data; if ($this.Denied -contains $Name) { throw 'access denied' }; $this.Machine["$($this.Key)|$Name"] = [pscustomobject]@{ Exists = $true; ValueType = "$Kind"; ValueData = $Data } }
            $fake | Add-Member -MemberType ScriptMethod -Name DeleteValue -Value { param($Name, $Throw) $this.Written[$Name] = $null; if ($this.Denied -contains $Name) { throw 'access denied' }; $this.Machine.Remove("$($this.Key)|$Name") }
            $fake | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
            $fake
        }
        Mock Write-BaselineAuditPolicyFlag { $script:Audit[$Subcategory] = $Flags }
        Mock Get-BaselineKeyItemCount {
            if (-not $script:Keys.Contains($Key)) { return -1 }
            @(@($script:Machine.Keys) + @($script:Keys) | Where-Object { $_ -like "$Key|*" -or $_ -like "$Key\*" }).Count
        }
        Mock Invoke-BaselineKeyDelete { $script:Deleted.Add($Key); $null = $script:Keys.Remove($Key) }
        Mock Import-BaselineModule { }
        Mock Initialize-BaselineTemporaryFolder { (New-Item -ItemType Directory -Path "$script:TempRoot/$([guid]::NewGuid())").FullName }
        Mock Get-BaselinePolicyFolder { $script:PolicyFolder }
        Mock Write-Warning { $script:Warnings.Add($Message) }
        $script:Rows = @(
            New-TestRow -Id '1' -Path 'HKLM:\SOFTWARE\Policies\Test\' -Item 'Enabled'
            New-TestRow -Id '2' -Value '%SystemRoot%\a, "b".log' -Item 'LogFilePath'
            New-TestRow -Id '3' -Value 'a;b' -Item 'NullSessionPipes'
            New-TestRow -Id '4' -Value 'Success' -Operator 'contains' -Method 'auditpol' -Path '' -Item '' -Argument $script:Guid.ToLowerInvariant()
            New-TestRow -Id '5' -Value '-NODATA-' -Item 'Gone'
            New-TestRow -Id '6' -Method 'accountpolicy' -Path '' -Item ''
            New-TestRow -Id '7' -Method 'accesschk' -Path '' -Item '' -Argument 'SeDebugPrivilege'
            New-TestRow -Id '8' -Item 'Twice'; New-TestRow -Id '8' -Item 'Twice2'
            New-TestRow -Id '9.1' -Value '14' -Item 'Limit' -Operator '<='; New-TestRow -Id '9.2' -Value '5' -Path 'HKLM:\Software\TEST\' -Item 'limit' -Operator '>='
            New-TestRow -Id '10.1' -Item 'Same'; New-TestRow -Id '10.2' -Path 'HKLM:\software\test' -Item 'same'
            New-TestRow -Id '11' -Value '4' -Operator '=|0' -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\WinRM' -Item 'Start'
            New-TestRow -Id '12' -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -Item 'EnableLUA'
        )
        Save-TestList -Rows $script:Rows
    }
}
AfterAll {
    # The modules may already be gone; cleanup must not fail the run.
    Remove-Module -Name BaselineAudit, SettingsBackup -Force -ErrorAction SilentlyContinue
}

Describe 'The plan and the refusals before the prompt' {
    BeforeEach { Initialize-TestCase }
    It 'returns the plan and changes nothing without -Apply' {
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test' -Name 'Enabled' -Kind DWord -Data 0
        $plan = Invoke-TestPlan -Id '4', '1', '3', '5'
        $plan.Settings.SettingId | Should -Be @('1', '3', '4', '5')
        $plan.Settings.Before | Should -Be @('DWord: 0', '(no value)', 'No Auditing', '(no value)')
        $plan.Settings.Expected | Should -Be @('DWord: 1', 'MultiString: a; b', 'Success', '(no value)')
        $plan.Settings.Outcome | Select-Object -Unique | Should -Be 'NotRun'
        $plan.Applied | Should -BeFalse
        $plan.ListSha256 | Should -Be $script:Hash
        Should -Invoke Import-BaselineModule -Times 0 -Exactly
        Assert-NothingChanged
    }
    It 'writes nothing with -WhatIf, not even a temporary file' {
        $plan = Invoke-TestApply -Id '1', '4' -Extra @{ WhatIf = $true }
        $plan.Settings.Outcome | Select-Object -Unique | Should -Be 'NotRun'
        $plan.Applied | Should -BeFalse
        Should -Invoke Import-BaselineModule -Times 0 -Exactly
        Assert-NothingChanged
    }
    It 'refuses <Name>' -ForEach @(
        @{ Name = 'another operating system'; Command = 'Test-BaselineAuditWindowsHost'; Expected = '*on Windows only*' }
        @{ Name = 'a 32-bit process'; Command = 'Test-BaselineProcess64Bit'; Expected = '*64-bit*' }
        @{ Name = 'a session without elevation'; Command = 'Test-BaselineAuditElevated'; Expected = '*elevation*' }
    ) {
        Mock $Command { $false }
        { Invoke-TestApply -Id '1' } | Should -Throw $Expected
        Assert-NothingChanged
    }
    It 'refuses a result with <Name> <Value>' -ForEach @(
        @{ Name = 'SchemaVersion'; Value = 2 }, @{ Name = 'Tool'; Value = 'PowerSTIG' }, @{ Name = 'ToolVersion'; Value = '0.9.3' }, @{ Name = 'ComputerName'; Value = 'OTHER' }
        @{ Name = 'OSVersion'; Value = '10.0.20348' }, @{ Name = 'OSBuild'; Value = 20348 }, @{ Name = 'Benchmark'; Value = 'CIS Microsoft Windows Server 2022' }
        @{ Name = 'Benchmark'; Value = 'Windows 11 STIG' }, @{ Name = 'BenchmarkVersion'; Value = '2.0.0' }
    ) {
        $script:Document[$Name] = $Value; Save-TestResult
        { Invoke-TestApply -Id '1' } | Should -Throw "*$(if ($Name -eq 'ComputerName') { 'from the computer' } elseif ($Name -eq 'Benchmark') { 'benchmark' } else { $Name })*"
        Assert-NothingChanged
    }
    It 'refuses a result whose rows are not those of the list: <Case>' -ForEach @(
        @{ Case = 'another name'; Edit = { $script:Document.Results[1].Name = 'Other' } }
        @{ Case = 'a missing row'; Edit = { $script:Document.Results = @($script:Document.Results | Select-Object -Skip 1) } }
    ) {
        . $Edit; Save-TestResult
        { Invoke-TestApply -Id '2' } | Should -Throw '*are not those of the finding list*'
        Assert-NothingChanged
    }
    It 'takes targets and values from the list, never from the result' {
        $script:Document.Results[0].RecommendedValue = '999'; $script:Document.Results[0]['RegistryPath'] = 'HKLM:\Evil'; Save-TestResult
        $row = (Invoke-TestPlan -Id '1').Settings[0]
        $row.Expected | Should -Be 'DWord: 1'
        $row.Target | Should -Be 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test\Enabled'
    }
    It 'refuses <Case>' -ForEach @(
        @{ Case = 'a changed list'; Expected = '*does not match its SHA-256*'; Edit = { [System.IO.File]::AppendAllText("$script:Lists/$script:ListFile", "`r`n") } }
        @{ Case = 'a changed manifest'; Expected = '*signature*not valid*'; Edit = { [System.IO.File]::AppendAllText("$script:Lists/hardeningkitty_lists_manifest.psd1", ' ') } }
        @{ Case = 'a broken signature file'; Expected = '*signature*not valid*'; Edit = { [System.IO.File]::WriteAllText("$script:Lists/hardeningkitty_lists_manifest.psd1.p7s", 'x') } }
        @{ Case = 'another signer'; Expected = '*not signed by the expected certificate*'; Edit = { Save-TestManifest -Text "@{ Lists = @{ '$script:ListFile' = '$script:Hash' } }" -Certificate (New-TestCertificate) } }
        @{ Case = 'a list that the manifest does not name'; Expected = '*is not in the signed*'; Edit = { Save-TestManifest -Text "@{ Lists = @{ 'other.csv' = '$script:Hash' } }" } }
        @{ Case = 'a manifest with code'; Expected = '*'; Edit = { Save-TestManifest -Text "@{ Lists = @{ '$script:ListFile' = (Get-Date) } }" } }
        @{ Case = 'a missing signature file'; Expected = '*could not be verified*'; Edit = { Remove-Item -LiteralPath "$script:Lists/hardeningkitty_lists_manifest.psd1.p7s" } }
    ) {
        . $Edit
        { Invoke-TestApply -Id '1' } | Should -Throw $Expected
        Assert-NothingChanged
    }
    It 'refuses the whole run and names every ID that cannot be set' {
        $message = ''
        try { $null = Invoke-TestApply -Id '1', '6', '7', '8', '9.1', '99' } catch { $message = $_.Exception.Message }
        foreach ($text in "6: it uses the method 'accountpolicy'", "7: it uses the method 'accesschk'", '8 is 2 times in the finding list', "9.1: the list also sets the same value with 9.2 ('5')", '99 is not in the audit result') { $message | Should -BeLike "*$text*" }
        Assert-NothingChanged
    }
    It 'refuses a row with <Case>' -ForEach @(
        @{ Case = 'a user key'; Row = @{ Path = 'HKCU:\Software\Test' }; Expected = '*not under HKLM*' }
        @{ Case = 'a wildcard in its key'; Row = @{ Path = 'HKLM:\SOFTWARE\Te[s]t' }; Expected = '*safely*' }
        @{ Case = 'an empty key step'; Row = @{ Path = 'HKLM:\\SOFTWARE\Test' }; Expected = '*safely*' }
        @{ Case = 'a parent key step'; Row = @{ Path = 'HKLM:\SOFTWARE\..\SYSTEM' }; Expected = '*safely*' }
        @{ Case = 'no value name'; Row = @{ Path = 'HKLM:\SOFTWARE\Test'; Item = '' }; Expected = '*no value name*' }
        @{ Case = 'the default value'; Row = @{ Item = '(Default)' }; Expected = '*no value name*' }
        @{ Case = 'a name that HardeningKitty skips'; Row = @{ Item = 'ExcludedPaths' }; Expected = '*skips*' }
        @{ Case = 'the switch of the ASR rules'; Row = @{ Path = 'HKLM:\Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR'; Item = 'ExploitGuard_ASR_Rules' }; Expected = '*(ASR) rules*' }
        @{ Case = 'an ASR rule'; Row = @{ Path = 'HKLM:\Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\rules'; Item = 'd4f940ab-401b-4efc-aadc-ad5f3c50688a' }; Expected = '*(ASR) rules*' }
        @{ Case = 'an Internet Explorer feature number'; Row = @{ Path = 'HKLM:\SOFTWARE\Microsoft\Internet Explorer\Main\FeatureControl\FEATURE_MIME_SNIFFING'; Item = 'explorer.exe' }; Expected = '*as text*' }
        @{ Case = 'a service method'; Row = @{ Method = 'service' }; Expected = "*'service'*" }
        @{ Case = 'the RegistryList method'; Row = @{ Method = 'RegistryList' }; Expected = "*'RegistryList'*" }
        @{ Case = 'the operator !='; Row = @{ Value = 'x'; Operator = '!=' }; Expected = "*'!='*" }
        @{ Case = 'the operator notcontains'; Row = @{ Value = 'TLS_RSA_'; Operator = 'notcontains' }; Expected = "*'notcontains'*" }
        @{ Case = 'an unknown operator'; Row = @{ Operator = '~' }; Expected = "*unknown operator*" }
        @{ Case = 'an empty text value'; Row = @{ Value = '' }; Expected = '*empty value*' }
        @{ Case = 'a number above Int32'; Row = @{ Value = '2147483648' }; Expected = '*as a DWord*' }
        @{ Case = 'digits outside ASCII'; Row = @{ Value = [string][char]0x0661 }; Expected = '*as a DWord*' }
        @{ Case = 'a number that Windows keeps as text'; Row = @{ Value = '4'; Item = 'CachedLogonsCount' }; Expected = '*as text*' }
        @{ Case = 'a removal by a wildcard name'; Row = @{ Value = '-NODATA-'; Item = 'a*' }; Expected = '*other values*' }
        @{ Case = 'a list with an empty part'; Row = @{ Value = 'a;;b'; Item = 'Machine' }; Expected = '*empty part*' }
        @{ Case = 'an audit subcategory that is not one GUID'; Row = @{ Method = 'auditpol'; Value = 'Success'; Argument = '*' }; Expected = '*not one GUID*' }
        @{ Case = 'an unknown audit value'; Row = @{ Method = 'auditpol'; Value = 'Successful'; Argument = '{0CCE9242-69AE-11D9-BED3-505054503030}' }; Expected = '*not known*' }
    ) {
        Save-TestList -Rows @((New-TestRow -Id '50' @Row), (New-TestRow -Id '51'))
        { Invoke-TestApply -Id '50', '51' } | Should -Throw $Expected
        Assert-NothingChanged
    }
    It 'accepts another Defender policy value' {
        Save-TestList -Rows (New-TestRow -Id '50' -Path 'HKLM:\Software\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\Network Protection' -Item 'EnableNetworkProtection')
        (Invoke-TestPlan -Id '50').Settings[0].Expected | Should -Be 'DWord: 1'
    }
    It 'on a computer with the role <Role>, sets "<Name>": <Allowed>' -ForEach @(
        @{ Role = 'DC'; Name = 'NTP Server (Member)'; Allowed = $false }, @{ Role = 'DC'; Name = 'Spooler (MS only)'; Allowed = $false }, @{ Role = 'DC'; Name = 'Spooler (DC only) '; Allowed = $true }
        @{ Role = 'DC'; Name = 'Tasks (DC)'; Allowed = $true }, @{ Role = 'DC'; Name = 'Domain controller: LDAP server signing'; Allowed = $true }
        @{ Role = 'Member'; Name = 'Spooler (DC only) '; Allowed = $false }, @{ Role = 'Member'; Name = 'Tasks (DC)'; Allowed = $false }, @{ Role = 'Member'; Name = 'Domain controller: LDAP server signing'; Allowed = $false }
        @{ Role = 'Member'; Name = 'NTP Server (Member)'; Allowed = $true }, @{ Role = 'Member'; Name = 'Spooler (MS only)'; Allowed = $true }, @{ Role = 'Member'; Name = 'Logons to cache (in case domain controller is not available)'; Allowed = $true }
        @{ Role = 'Standalone'; Name = 'Tasks (DC)'; Allowed = $false }, @{ Role = 'Standalone'; Name = 'NTP Server (Member)'; Allowed = $true }
    ) {
        $script:Role = $Role
        $row = New-TestRow -Id '50'; $row.Name = $Name
        Save-TestList -Rows $row
        if ($Allowed) { (Invoke-TestPlan -Id '50').Settings.Count | Should -Be 1 } else {
            { Invoke-TestApply -Id '50' } | Should -Throw "*50: '$($Name.Trim())' is for another server role*($Role)*"
            Assert-NothingChanged
        }
    }
    It 'refuses changed module code before the prompt, and says how to install it again' {
        [System.IO.File]::AppendAllText("$script:ModuleFolder/HardeningKitty.psm1", "`n# changed")
        { Invoke-TestPlan -Id '1' } | Should -Throw "*HardeningKitty.psm1' is not the file of the HardeningKitty 0.9.4 release. Nothing was changed. Delete the folder*-InstallPrerequisites*"
        { Invoke-TestApply -Id '1' -Extra @{ WhatIf = $true } } | Should -Throw '*is not the file*'
        Assert-NothingChanged
    }
    It 'refuses a module without its code file' {
        Remove-Item -LiteralPath "$script:ModuleFolder/HardeningKitty.psm1"
        { Invoke-TestPlan -Id '1' } | Should -Throw '*could not be checked*'
    }
    It 'checks the module code again just before the import' {
        # The backup path is resolved after the first check and before the prompt.
        Mock Resolve-BaselineBackupPath { [System.IO.File]::AppendAllText("$script:ModuleFolder/HardeningKitty.psm1", '# changed'); $script:BackupPath }
        { Invoke-TestApply -Id '1' } | Should -Throw '*is not the file*'
        Should -Invoke Resolve-BaselineBackupPath -Times 1 -Exactly
        Should -Invoke Import-BaselineModule -Times 0 -Exactly
        Assert-NothingChanged
    }
    It 'runs the code that was checked, also when the file changes before the import' {
        $path = "$script:ModuleFolder/HardeningKitty.psm1"
        [System.IO.File]::WriteAllText($path, 'function Invoke-HardeningKitty { "checked $PSScriptRoot" }; function Get-Other { }')
        $script:ModuleHash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        $code = & (Get-TestFunctionBody -Name 'Read-BaselineModuleCode') -ManifestPath "$script:ModuleFolder/HardeningKitty.psd1"
        [System.IO.File]::WriteAllText($path, 'function Invoke-HardeningKitty { "changed" }')
        try {
            & (Get-TestFunctionBody -Name 'Import-BaselineModule') -Code $code
            $module = Get-Module -Name HardeningKitty
            @($module.ExportedCommands.Keys) | Should -Be 'Invoke-HardeningKitty'
            & $module { Invoke-HardeningKitty } | Should -Be "checked $(Split-Path -Path $code.Path)"
        } finally { Remove-Module -Name HardeningKitty -Force -ErrorAction SilentlyContinue } # not loaded when the import failed
    }
    It 'works out <Kind> for <Item> = <Value>' -ForEach @(
        @{ Item = 'Any'; Value = '007'; Kind = 'DWord'; Data = 7 }, @{ Item = 'Any'; Value = '2147483647'; Kind = 'DWord'; Data = 2147483647 }, @{ Item = 'Retention'; Value = '0'; Kind = 'String'; Data = '0' }
        @{ Item = 'autoadminlogon'; Value = '0'; Kind = 'String'; Data = '0' }, @{ Item = 'NullSessionShares'; Value = ''; Kind = 'MultiString'; Data = @('') }, @{ Item = 'EccCurves'; Value = '1;2'; Kind = 'MultiString'; Data = @('1', '2') }
    ) {
        $state = Get-BaselineRegistryValue -Row (New-TestRow -Id '1' -Item $Item -Value $Value)
        $state.ValueType | Should -BeExactly $Kind
        Get-BaselineStateText -State $state | Should -BeExactly (Get-SettingValueText -Exists $true -Kind $Kind -Data $Data)
    }
    It 'refuses a -BackupPath that exists, has no folder or is not a file' {
        $run = { param($Path) Set-BaselineSetting -AuditPath $script:AuditPath -SettingId '1' -Apply -BackupPath $Path -HardeningKittyModulePath $script:ModuleFolder -Confirm:$false }
        { & $run "$script:Folder/none/b.json" } | Should -Throw '*does not exist*'
        { & $run 'Env:\BASELINE_TEST' } | Should -Throw '*not a file path*'
        Assert-NothingChanged
        [System.IO.File]::WriteAllText($script:BackupPath, 'original')
        { & $run $script:BackupPath } | Should -Throw '*already exists*never replaced*'
        # Before the prompt: the write itself also refuses, but only after it.
        Should -Invoke Import-BaselineModule -Times 0 -Exactly
        [System.IO.File]::ReadAllText($script:BackupPath) | Should -BeExactly 'original'
        $script:Calls.Count | Should -Be 0
    }
    It 'stops when a current value cannot be read' {
        Mock Get-SettingRegistryValue { throw 'denied' }
        { Invoke-TestApply -Id '1' } | Should -Throw '*1 could not be read; nothing was changed*denied*'
        Assert-NothingChanged
    }
}

Describe 'The warnings' {
    BeforeEach { Initialize-TestCase }
    It 'warns about <Path>\<Item>' -ForEach @(
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WinRM\Service'; Item = 'AllowBasic' }, @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\WinRM'; Item = 'Start' }
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services'; Item = 'fDenyTSConnections' }, @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa'; Item = 'LmCompatibilityLevel' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa\MSV1_0'; Item = 'NTLMMinServerSec' }, @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsFirewall\DomainProfile'; Item = 'EnableFirewall' }
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'; Item = 'LocalAccountTokenFilterPolicy' }, @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Rpc'; Item = 'RestrictRemoteClients' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters'; Item = 'RequireSecuritySignature' }, @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Netlogon\Parameters'; Item = 'RequireSignOrSeal' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\sshd'; Item = 'Start' }, @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\RemoteRegistry'; Item = 'Start' }, @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\RpcLocator'; Item = 'Start' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\RemoteAccess'; Item = 'Start' }, @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\sacsvr'; Item = 'Start' }, @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\WMSvc'; Item = 'Start' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\MSiSCSI'; Item = 'Start' }, @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\NetworkProvider\HardenedPaths'; Item = '\\*\SYSVOL' }
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'; Item = 'ScRemoveOption' }, @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\LAPS'; Item = 'BackupDirectory' }
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\MicrosoftAccount'; Item = 'DisableUserAuth' }, @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'; Item = 'InactivityTimeoutSecs' }
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Item = 'AllowDomainPINLogon' }, @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\SAM'; Item = 'SamrChangeUserPasswordApiPolicy' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\Protocols\TLS 1.2\Server'; Item = 'Enabled' }, @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Cryptography\Configuration\SSL\00010002'; Item = 'Functions' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters'; Item = 'DisabledComponents' }
    ) {
        @(Get-BaselineAccessWarning -Settings (Get-BaselineRowSetting -Row (New-TestRow -Id '1' -Path $Path -Item $Item))).Count | Should -Be 1
    }
    It 'says that <Path>\<Item> needs a restart: <Expected>' -ForEach @(
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'; Item = 'EnableLUA'; Expected = 'Yes' }, @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa'; Item = 'RunAsPPL'; Expected = 'Yes' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa'; Item = 'LsaCfgFlags'; Expected = 'Yes' }, @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeviceGuard'; Item = 'EnableVirtualizationBasedSecurity'; Expected = 'Yes' }
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeviceGuard'; Item = 'HypervisorEnforcedCodeIntegrity'; Expected = 'Yes' }, @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeviceGuard'; Item = 'LsaCfgFlags'; Expected = 'Yes' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\mrxsmb10'; Item = 'Start'; Expected = 'Yes' }, @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters'; Item = 'SMB1'; Expected = 'Yes' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters'; Item = 'DisabledComponents'; Expected = 'Yes' }, @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel'; Item = 'DisableExceptionChainValidation'; Expected = 'Yes' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa'; Item = 'LmCompatibilityLevel'; Expected = 'Unknown' }
    ) {
        Get-BaselineRestartNeed -Setting (Get-BaselineRowSetting -Row (New-TestRow -Id '1' -Path $Path -Item $Item)) | Should -Be $Expected
    }
    It 'warns about a local audit policy file only for an audit policy setting' {
        $folder = New-Item -ItemType Directory -Path "$script:PolicyFolder/Microsoft/Windows NT/Audit" -Force
        $null = Invoke-TestPlan -Id '4'
        $script:Warnings -join "`n" | Should -Not -Match 'audit\.csv'
        [System.IO.File]::WriteAllText("$($folder.FullName)/audit.csv", 'x')
        $null = Invoke-TestPlan -Id '2'
        $script:Warnings -join "`n" | Should -Not -Match 'audit\.csv'
        $null = Invoke-TestPlan -Id '4'
        $script:Warnings -join "`n" | Should -Match 'audit\.csv'
    }
    It 'does not warn about access for another setting' { Get-BaselineAccessWarning -Settings (Get-BaselineRowSetting -Row (New-TestRow -Id '1')) | Should -BeNullOrEmpty }
    It 'warns when an apply can weaken a value, changes its type or creates it' {
        $script:Audit[$script:Guid] = 3
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test' -Name 'Enabled' -Kind String -Data '1'
        $null = Invoke-TestPlan -Id '1', '4', '11'
        $text = $script:Warnings -join "`n"
        $text | Should -Match "4: the current value already meets the baseline\. An apply changes it from 'Success and Failure' to 'Success'"
        $text | Should -Match "1: an apply changes the type of the value, from 'String: 1' to 'DWord: 1'"
        $text | Should -Match '11: the value does not exist, which already meets the baseline'
    }
    It 'warns that <Item> = <Value> can be locked in the firmware: <Expected>' -ForEach @(@{ Item = 'RunAsPPL'; Value = '1'; Expected = 1 }, @{ Item = 'RunAsPPL'; Value = '2'; Expected = 0 }, @{ Item = 'NoLMHash'; Value = '1'; Expected = 0 }) {
        $setting = Get-BaselineRowSetting -Row (New-TestRow -Id '1' -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Item $Item -Value $Value)
        @(Get-BaselineValueWarning -Setting $setting -State (Get-TestValue -Key 'none' -Name 'none') | Where-Object { $_ -like '*UEFI lock*' }).Count | Should -Be $Expected
    }
    It 'warns about an entry in the local policy file at <Case>' -ForEach @(@{ Case = 'an even byte'; Pad = 8; Name = 'enabled' }, @{ Case = 'an odd byte'; Pad = 9; Name = 'Enabled' }, @{ Case = 'a removal'; Pad = 8; Name = '**del.Enabled' }) {
        [System.IO.File]::WriteAllBytes("$script:PolicyFolder/Registry.pol", ([byte[]]::new($Pad) + [System.Text.Encoding]::Unicode.GetBytes("[Software\Policies\Test$([char]0);$Name$([char]0);")))
        $null = Invoke-TestPlan -Id '1', '2'
        @($script:Warnings | Where-Object { $_ -match 'Registry\.pol' }).Count | Should -Be 1
    }
    It 'warns when the local policy file cannot be read, and not when there is none' {
        $null = Invoke-TestPlan -Id '2'
        $script:Warnings.Count | Should -Be 0
        $null = New-Item -ItemType Directory -Path "$script:PolicyFolder/Registry.pol"
        $null = Invoke-TestPlan -Id '2'
        $script:Warnings -join "`n" | Should -Match 'could not be read'
    }
}

Describe 'The backup' {
    BeforeEach { Initialize-TestCase }
    It 'records the exact earlier state and the value that is applied' {
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test' -Name 'Enabled' -Kind Binary -Data ([byte[]](1, 255))
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Test' -Name 'LogFilePath' -Kind ExpandString -Data '2026-12-22T10:00:00Z'
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Test' -Name 'NullSessionPipes' -Kind MultiString -Data ([string[]]@())
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Test' -Name 'Gone' -Kind DWord -Data ([int]-1)
        $script:Audit[$script:Guid] = 2
        $null = Invoke-TestApply -Id '1', '2', '3', '4', '5', '10.1', '10.2'
        $backup = Read-BaselineBackup -Path $script:BackupPath
        $backup.Values.Count | Should -Be 6
        @($backup.Values | ForEach-Object { Get-BaselineStateText -State $_.Previous }) | Should -Be @('binary|01-FF', 'expandstring|2026-12-22T10:00:00Z', 'multistring|0:', 'auditpolicy|2', 'dword|4294967295', 'absent')
        @($backup.Values | ForEach-Object { Get-BaselineStateText -State $_.Applied }) | Should -Be @('dword|1', 'string|%SystemRoot%\a, "b".log', "multistring|2:a$([char]0)b", 'auditpolicy|1', 'absent', 'dword|1')
        $backup.Values[5].SettingIds | Should -Be @('10.1', '10.2')
        $raw = [System.IO.File]::ReadAllText($script:BackupPath) | ConvertFrom-Json
        $raw.Tool, $raw.SchemaVersion, $raw.ComputerName, $raw.OSVersion, $raw.OSBuild, $raw.BenchmarkVersion, $raw.ListName, $raw.ListSha256 | Should -Be @('Set-BaselineSettings', 1, 'HOST01', '10.0.26100', 26100, '1.0.0', $script:ListFile, $script:Hash)
        $raw.Values[3].PreviousSuccess, $raw.Values[3].PreviousFailure, $raw.Values[3].AppliedSuccess, $raw.Values[3].AppliedFailure | Should -Be @(0, 1, 1, 0)
    }
    It 'records the highest missing key: <Case>' -ForEach @(
        @{ Case = 'none'; Missing = @(); Expected = '' }
        @{ Case = 'only the key itself'; Missing = @('HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test'); Expected = 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test' }
        @{ Case = 'a parent'; Missing = @('HKEY_LOCAL_MACHINE\SOFTWARE\Policies', 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test'); Expected = 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies' }
        @{ Case = 'all of them'; Missing = @('HKEY_LOCAL_MACHINE\SOFTWARE', 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies', 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test'); Expected = 'HKEY_LOCAL_MACHINE\SOFTWARE' }
    ) {
        $script:MissingKeys = $Missing
        $null = Invoke-TestApply -Id '1', '4'
        $values = (Read-BaselineBackup -Path $script:BackupPath).Values
        $values[0].FirstMissingKey | Should -BeExactly $Expected
        $values[1].FirstMissingKey | Should -BeExactly ''
    }
    It 'stops before a change when a key cannot be checked' {
        Mock Test-BaselineRegistryKey { throw 'denied' }
        { Invoke-TestApply -Id '1' } | Should -Throw '*could not be read for the backup; nothing was changed*denied*'
        Assert-NothingChanged
    }
    It 'stops and removes its own file when the read-back <Case>' -ForEach @(
        @{ Case = 'fails'; Body = { throw 'unreadable' } }
        @{ Case = 'has another earlier value'; Body = { $script:Good.Values[0].Previous.ValueData = 7; $script:Good } }
        @{ Case = 'has another applied value'; Body = { $script:Good.Values[0].Applied.ValueData = 7; $script:Good } }
        @{ Case = 'has another missing key'; Body = { $script:Good.Values[0].FirstMissingKey = 'HKEY_LOCAL_MACHINE\SOFTWARE'; $script:Good } }
        @{ Case = 'has other IDs'; Body = { $script:Good.Values[0].SettingIds = @('2'); $script:Good } }
        @{ Case = 'has no rows'; Body = { $script:Good.Values = @(); $script:Good } }
        @{ Case = 'has another computer'; Body = { $script:Good.ComputerName = 'OTHER'; $script:Good } }
    ) {
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test' -Name 'Enabled' -Kind DWord -Data 0
        $null = Invoke-TestApply -Id '1'
        $script:Good = Read-BaselineBackup -Path $script:BackupPath
        Remove-Item -LiteralPath $script:BackupPath
        $script:Calls = @(); Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test' -Name 'Enabled' -Kind DWord -Data 0
        Mock Read-BaselineBackup $Body
        { Invoke-TestApply -Id '1' } | Should -Throw '*could not be written and read back; nothing was changed*'
        Assert-NothingChanged
    }
    It 'stops before a change when the earlier value has a kind that a restore cannot write' {
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test' -Name 'Enabled' -Kind 'None' -Data ([byte[]](1))
        { Invoke-TestApply -Id '1' } | Should -Throw '*nothing was changed*unknown registry kind*'
        Assert-NothingChanged
    }
    It 'never replaces a file that appears while the prompt is open' {
        Mock Import-BaselineModule { [System.IO.File]::WriteAllText($script:BackupPath, 'original') }
        { Invoke-TestApply -Id '1' } | Should -Throw '*could not be created; nothing was changed*'
        [System.IO.File]::ReadAllText($script:BackupPath) | Should -BeExactly 'original'
        $script:Calls.Count | Should -Be 0
    }
    It 'refuses to read a backup with <Case>' -ForEach @(
        @{ Case = 'another tool'; Edit = { param($b) $b.Tool = 'Other' } }, @{ Case = 'another schema'; Edit = { param($b) $b.SchemaVersion = 2 } }, @{ Case = 'no list hash'; Edit = { param($b) $b.ListSha256 = 'x' } }
        @{ Case = 'no computer'; Edit = { param($b) $b.PSObject.Properties.Remove('ComputerName') } }, @{ Case = 'no values'; Edit = { param($b) $b.Values = @() } }
        @{ Case = 'another hive'; Edit = { param($b) $b.Values[0].Key = 'HKEY_USERS\x' } }, @{ Case = 'no value name'; Edit = { param($b) $b.Values[0].ValueName = '' } }, @{ Case = 'another method'; Edit = { param($b) $b.Values[0].Method = 'secedit' } }
        @{ Case = 'data that does not fit'; Edit = { param($b) $b.Values[0].PreviousExists = $true; $b.Values[0].PreviousType = 'DWord'; $b.Values[0].PreviousData = 'x' } }
        @{ Case = 'no missing key entry'; Edit = { param($b) $b.Values[0].PSObject.Properties.Remove('FirstMissingKey') } }, @{ Case = 'a missing key that is null'; Edit = { param($b) $b.Values[0].FirstMissingKey = $null }; Expected = '*not text*' }
        @{ Case = 'a line break in a key'; Edit = { param($b) $b.Values[0].Key += "`n" }; Expected = '*no usable value*' }
        @{ Case = 'a missing key elsewhere'; Edit = { param($b) $b.Values[0].FirstMissingKey = 'HKEY_LOCAL_MACHINE\SYSTEM' }; Expected = '*or a parent of it*' }, @{ Case = 'part of a key name as the missing key'; Edit = { param($b) $b.Values[0].FirstMissingKey = 'HKEY_LOCAL_MACHINE\SOFTWARE\Pol' }; Expected = '*or a parent of it*' }
        @{ Case = 'the hive as the missing key'; Edit = { param($b) $b.Values[0].FirstMissingKey = 'HKEY_LOCAL_MACHINE' }; Expected = '*or a parent of it*' }, @{ Case = 'a key below as the missing key'; Edit = { param($b) $b.Values[0].FirstMissingKey = "$($b.Values[0].Key)\Below" }; Expected = '*or a parent of it*' }
        @{ Case = 'an earlier value in a missing key'; Edit = { param($b) $b.Values[0].FirstMissingKey = 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies'; $b.Values[0].PreviousExists = $true; $b.Values[0].PreviousType = 'DWord'; $b.Values[0].PreviousData = 1 }; Expected = '*in a key that did not exist*' }
        @{ Case = 'a wrong audit flag'; Edit = { param($b) $b.Values[1].PreviousSuccess = 2 } }, @{ Case = 'a wrong subcategory'; Edit = { param($b) $b.Values[1].Subcategory = 'x' } }
        @{ Case = 'one target twice'; Edit = { param($b) $b.Values += $b.Values[0] } }, @{ Case = 'a row without IDs'; Edit = { param($b) $b.Values[0].SettingIds = @() } }
    ) {
        $null = Invoke-TestApply -Id '1', '4'
        $backup = [System.IO.File]::ReadAllText($script:BackupPath) | ConvertFrom-Json
        { Read-BaselineBackup -Path $script:BackupPath } | Should -Not -Throw
        & $Edit $backup
        [System.IO.File]::WriteAllText($script:BackupPath, ($backup | ConvertTo-Json -Depth 6))
        { Read-BaselineBackup -Path $script:BackupPath } | Should -Throw $(if ($_.ContainsKey('Expected')) { $_.Expected } else { '*backup*' })
    }
}

Describe 'The apply' {
    BeforeEach { Initialize-TestCase }
    It 'gives HardeningKitty exactly the chosen rows, once, after the backup' {
        $result = Invoke-TestApply -Id '4', '2', '1'
        $script:Calls.Count | Should -Be 1
        $call = $script:Calls[0]
        $call.Text | Should -BeExactly ((@($script:Rows[0, 1, 3] | ConvertTo-Csv) -join "`r`n") + "`r`n")
        $call.BackupExists | Should -BeTrue
        $call.Locked | Should -BeTrue
        $call.Bound.Mode | Should -BeExactly 'HailMary'
        foreach ($name in 'AllowCustomList', 'SkipRestorePoint', 'Report') { [bool]$call.Bound[$name] | Should -BeTrue }
        $call.Bound.Keys | Should -Not -Contain 'Filter'
        $result.Changed | Should -Be @('1', '2', '4')
        $result.Applied | Should -BeTrue
        $result.BackupPath | Should -Be $script:BackupPath
        @(Get-ChildItem -LiteralPath $script:TempRoot).Count | Should -Be 0
    }
    It 'does not call HardeningKitty when the list on disk is not the one it wrote' {
        Mock Open-BaselineListFile { & (Get-TestFunctionBody -Name 'Open-BaselineListFile') -Path $Path -Expected ([byte[]](1, 2)) }
        $result = Invoke-TestApply -Id '1'
        $script:Calls.Count | Should -Be 0
        $result.Applied | Should -BeFalse
        $result.Failed | Should -Be '1'
        $result.Settings[0].Reason | Should -BeLike '*list was changed by another process*'
        @(Get-ChildItem -LiteralPath $script:TempRoot).Count | Should -Be 0
    }
    It 'warns about a HardeningKitty problem when every value is as expected' {
        $script:Skip = @('1')
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test' -Name 'Enabled' -Kind DWord -Data 1
        (Invoke-TestApply -Id '1').AlreadySet | Should -Be '1'
        @($script:Warnings | Where-Object { $_ -like 'Every value is as expected*Access is denied*' }).Count | Should -Be 1
    }
    It 'does not repeat a HardeningKitty problem that is in the reason of a failed setting' {
        $script:Skip = @('1')
        (Invoke-TestApply -Id '1').Settings[0].Reason | Should -BeLike '*Access is denied*'
        @($script:Warnings | Where-Object { $_ -like '*HardeningKitty had a problem*' }).Count | Should -Be 0
    }
    It 'turns the global WhatIf and Confirm preferences off for the call, and puts them back' {
        $whatIf = $global:WhatIfPreference; $confirm = $global:ConfirmPreference
        try {
            $global:WhatIfPreference = $true; $global:ConfirmPreference = 'Low'
            $null = Invoke-TestApply -Id '1' -Extra @{ WhatIf = $false }
            $global:WhatIfPreference | Should -BeTrue
            $global:ConfirmPreference | Should -Be 'Low'
        } finally { $global:WhatIfPreference = $whatIf; $global:ConfirmPreference = $confirm }
        $script:Calls[0].WhatIf | Should -BeFalse
        $script:Calls[0].Confirm | Should -Be 'None'
    }
    It 'reports AlreadySet, Changed and a known restart' {
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test' -Name 'Enabled' -Kind DWord -Data 1
        $result = Invoke-TestApply -Id '1', '2', '12'
        $result.AlreadySet | Should -Be '1'
        $result.Changed | Should -Be @('2', '12')
        $result.Settings.NeedsRestart | Should -Be @('Unknown', 'Unknown', 'Yes')
        $result.NeedsRestart | Should -Be 'Yes'
        $result.Settings[1].Before, $result.Settings[1].After | Should -Be @('(no value)', 'String: %SystemRoot%\a, "b".log')
    }
    It 'gives NeedsRestart <Expected> for a failed setting that <Case>' -ForEach @(
        @{ Case = 'did not change'; Expected = 'Unknown'; Prepare = { $script:Skip = @('12') } }
        @{ Case = 'changed to another value'; Expected = 'Yes'; Prepare = { $script:Wrong = @{ '12' = '7' } } }
        # .NET returns a DWord value with more than 8 bytes as a byte array.
        @{ Case = 'has unusable data'; Expected = 'Unknown'; Prepare = { Mock Get-SettingRegistryValue { if ($script:Calls.Count -gt 0) { return [pscustomobject]@{ Exists = $true; ValueType = 'DWord'; ValueData = [byte[]](1..9) } }; Get-TestValue -Key $Key -Name $ValueName } } }
        @{ Case = 'could not be read'; Expected = 'Unknown'; Prepare = { Mock Get-SettingRegistryValue { if ($script:Calls.Count -gt 0) { throw 'no access' }; Get-TestValue -Key $Key -Name $ValueName } } }
    ) {
        . $Prepare
        $result = Invoke-TestApply -Id '12'
        $result.Failed | Should -Be '12'
        $result.Settings[0].NeedsRestart, $result.NeedsRestart | Should -Be @($Expected, $Expected)
    }
    It 'uses the value at the backup, not at the plan, as Before' {
        Mock Import-BaselineModule { Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test' -Name 'Enabled' -Kind DWord -Data 5 }
        (Invoke-TestApply -Id '1').Settings[0].Before | Should -Be 'DWord: 5'
    }
    It 'reads every value and removes the folder when HardeningKitty ends with <Stop>' -ForEach @(@{ Stop = 'break'; Reason = '*stopped before it was done*' }, @{ Stop = 'continue'; Reason = '*stopped before it was done*' }, @{ Stop = 'throw'; Reason = '*HardeningKitty threw*' }) {
        $script:StopAfter = 1; $script:StopWith = $Stop
        $result = 'not returned'; $rounds = 0
        foreach ($round in 1, 2) { $rounds++; if ($round -eq 1) { $result = Invoke-TestApply -Id '1', '2' } }
        $rounds | Should -Be 2
        $result.Applied | Should -BeTrue
        $result.Changed | Should -Be '1'
        $result.Failed | Should -Be '2'
        $result.Settings[1].Reason | Should -BeLike $Reason
        @(Get-ChildItem -LiteralPath $script:TempRoot).Count | Should -Be 0
    }
    It 'reports Failed when a value was not written, or is wrong, whatever the report says' {
        $script:Skip = @('1'); $script:Wrong = @{ '2' = 'other'; '4' = 'Failure' }
        $result = Invoke-TestApply -Id '1', '2', '3', '4'
        $result.Failed | Should -Be @('1', '2', '4')
        $result.Changed | Should -Be '3'
        $result.Settings[0].Reason | Should -BeLike "*'(no value)' after the apply, not 'DWord: 1'*Access is denied*reported: Failed to create registry value*"
        $result.Settings[1].Reason | Should -BeLike "*'String: other'*"
        $result.Settings[3].After | Should -Be 'Failure'
    }
    It 'reports Failed for a value of another kind' {
        $script:Skip = @('1')
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test' -Name 'Enabled' -Kind String -Data '1'
        (Invoke-TestApply -Id '1').Failed | Should -Be '1'
    }
    It 'reports Failed, and still reads the others, when a value cannot be read back' {
        Mock Get-SettingRegistryValue { if ($script:Calls.Count -gt 0 -and $ValueName -eq 'Enabled') { throw 'denied' }; Get-TestValue -Key $Key -Name $ValueName }
        $result = Invoke-TestApply -Id '1', '2'
        $result.Failed | Should -Be '1'
        $result.Changed | Should -Be '2'
        $result.Settings[0].Reason | Should -BeLike '*could not be read after the apply*denied*'
    }
    It 'returns the result, not applied, when the temporary folder cannot be made' {
        Mock Initialize-BaselineTemporaryFolder { throw 'no space' }
        $result = Invoke-TestApply -Id '1'
        $result.Failed | Should -Be '1'
        $result.Applied | Should -BeFalse
        $result.Settings[0].Reason | Should -BeLike '*no space*'
        $script:Calls.Count | Should -Be 0
    }
    It 'stops before the backup when the module cannot be imported' {
        Mock Import-BaselineModule { throw 'no module' }
        { Invoke-TestApply -Id '1' } | Should -Throw '*no module*'
        Assert-NothingChanged
    }
    It 'asks once for all settings, and <Answer> gives: <Expected>' -ForEach @(@{ Answer = 'N'; Expected = '' }, @{ Answer = 'Y'; Expected = 'import,backup,apply' }) {
        $output = Invoke-TestChild -Argument "$PSScriptRoot/../TestHelpers.psm1", $script:ScriptPath, $script:AuditScript, $script:Modules, $script:Folder, $script:Certificate.Thumbprint -Answer $Answer, 'N', 'N' -Text @'
param($Helpers, $Script, $AuditScript, $Modules, $Folder, $Thumbprint)
Import-Module $Helpers, "$Modules/BaselineAudit/BaselineAudit.psd1", "$Modules/SettingsBackup/SettingsBackup.psd1"
. (Get-ScriptFunctionDefinition -Path $Script)
. (Get-BaselineAuditFunction -Path $AuditScript)
function Test-BaselineAuditWindowsHost { $true }
function Test-BaselineAuditElevated { $true }
function Test-BaselineProcess64Bit { $true }
function Get-BaselineSignerThumbprint { $Thumbprint }
function Read-BaselineModuleCode { }
function Get-BaselinePolicyFolder { "$Folder/policy" }
function Get-BaselineAuditTarget { [pscustomobject]@{ Product = 'Server2025'; EditionID = 'x'; DisplayVersion = '24H2'; Role = 'Member'; Caption = 'W'; Version = '10.0.26100'; BuildNumber = 26100; ComputerName = 'HOST01' } }
function Get-SettingRegistryValue { [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null } }
function Write-Warning { }
function Import-BaselineModule { [Console]::Out.WriteLine('CALL:import') }
function Invoke-BaselineHardeningKitty { [Console]::Out.WriteLine('CALL:apply'); [pscustomobject]@{ Called = $true; Failure = ''; Report = @{} } }
function Write-BaselineBackup { param($Settings) [Console]::Out.WriteLine('CALL:backup'); [pscustomobject]@{ Values = @($Settings | ForEach-Object { [pscustomobject]@{ Target = $_.Target; Previous = Get-SettingRegistryValue } }) } }
$null = Set-BaselineSetting -AuditPath "$Folder/audit.json" -SettingId 1, 2, 3 -Apply -BackupPath "$Folder/backup.json" -HardeningKittyModulePath "$Folder/HardeningKitty"
$unread = 0
while ($unread -lt 5 -and $Host.UI.ReadLine()) { $unread++ }
"UNREAD:$unread"
'@
        ([regex]::Matches($output, 'CALL:(\w+)') | ForEach-Object { $_.Groups[1].Value }) -join ',' | Should -Be $Expected -Because $output
        $output | Should -Match 'UNREAD:2\b'
    }
}

Describe 'The restore' {
    BeforeAll {
        $script:TestKey = 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test'
        function Invoke-TestRestore { param([hashtable]$Extra = @{}) Restore-BaselineSetting -BackupPath $script:BackupPath -Confirm:$false @Extra }
        function Get-TestMachineText {
            # Everything that a restore could change, as one text.
            $lines = @($script:Machine.Keys | ForEach-Object { "$_=$(Get-BaselineStateText -State $script:Machine[$_])" }) + @($script:Audit.Keys | ForEach-Object { "$_=$($script:Audit[$_])" }) + @($script:Keys)
            ($lines | Sort-Object) -join "`n"
        }
        function Edit-TestBackup {
            param([scriptblock]$Edit)
            $backup = [System.IO.File]::ReadAllText($script:BackupPath) | ConvertFrom-Json
            & $Edit $backup
            [System.IO.File]::WriteAllText($script:BackupPath, ($backup | ConvertTo-Json -Depth 6))
        }
    }
    BeforeEach { Initialize-TestCase }
    It 'puts back every kind of value and deletes one that did not exist' {
        Set-TestValue -Key $script:TestKey -Name 'Enabled' -Kind Binary -Data ([byte[]](0, 255))
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Test' -Name 'LogFilePath' -Kind ExpandString -Data '%TEMP%\2026-12-22T10:00:00Z'
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Test' -Name 'NullSessionPipes' -Kind MultiString -Data ([string[]]@())
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Test' -Name 'Gone' -Kind DWord -Data ([int]-1)
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\WinRM' -Name 'Start' -Kind QWord -Data ([long]::MaxValue)
        Set-TestValue -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -Name 'EnableLUA' -Kind String -Data ''
        $script:Audit[$script:Guid] = 2
        $before = Get-TestMachineText
        $null = Invoke-TestApply -Id '1', '2', '3', '4', '5', '10.1', '10.2', '11', '12'
        Get-TestMachineText | Should -Not -BeExactly $before
        $result = Invoke-TestRestore
        Get-TestMachineText | Should -BeExactly $before
        $result.Restored | Should -Be @('1', '2', '3', '4', '5', '10.1', '10.2', '11', '12')
        $result.Failed.Count | Should -Be 0
        $result.Settings.Action | Should -Be @('Set', 'Set', 'Set', 'Set', 'Set', 'Delete', 'Set', 'Set')
        $result.Settings[0].Before, $result.Settings[0].Recorded, $result.Settings[0].After | Should -Be @('DWord: 1', 'Binary: 00-FF', 'Binary: 00-FF')
        $result.Settings[5].SettingId | Should -Be '10.1, 10.2'
        # The type that reaches the registry matters too, not only its text.
        $script:Written['Enabled'] -is [byte[]] | Should -BeTrue
        $script:Written['NullSessionPipes'] -is [string[]] | Should -BeTrue
        $script:Written['Start'] | Should -BeOfType [long]
        $script:Calls.Count | Should -Be 1
    }
    It 'gives the same result when it runs again' {
        $script:MissingKeys = @($script:TestKey); $script:Audit[$script:Guid] = 1
        $null = Invoke-TestApply -Id '1', '2', '4'
        $script:Keys.Add($script:TestKey)
        $first = Invoke-TestRestore
        $state = Get-TestMachineText
        $second = Invoke-TestRestore
        Get-TestMachineText | Should -BeExactly $state
        $second.Restored | Should -Be $first.Restored
        $second.Restored | Should -Be @('1', '2', '4')
        $second.Settings.Reason | Select-Object -Unique | Should -Be ''
    }
    It 'sets the audit policy back from <Applied> to <Earlier>' -ForEach @(foreach ($flags in 0..3) { @{ Earlier = $flags; Applied = 1 }; @{ Earlier = $flags; Applied = 3 } }) {
        $script:Audit[$script:Guid] = $Earlier
        $null = Invoke-TestApply -Id '4'
        $script:Audit[$script:Guid] = $Applied
        $result = Invoke-TestRestore
        $script:Audit[$script:Guid] | Should -Be $Earlier
        $result.Restored | Should -Be '4'
    }
    It 'gives auditpol.exe the GUID and both flags for <Flags>' -ForEach @(
        @{ Flags = 0; Expected = '/success:disable|/failure:disable' }, @{ Flags = 1; Expected = '/success:enable|/failure:disable' }
        @{ Flags = 2; Expected = '/success:disable|/failure:enable' }, @{ Flags = 3; Expected = '/success:enable|/failure:enable' }
    ) {
        $tool = "$script:Folder/auditpol.ps1"
        [System.IO.File]::WriteAllText($tool, "[System.IO.File]::WriteAllText('$script:Folder/arguments.txt', (`$args -join '|')); exit 0")
        Mock Get-BaselineAuditPolPath { $tool }
        & (Get-TestFunctionBody -Name 'Write-BaselineAuditPolicyFlag') -Subcategory $script:Guid -Flags $Flags
        [System.IO.File]::ReadAllText("$script:Folder/arguments.txt") | Should -BeExactly "/set|/subcategory:$script:Guid|$Expected"
    }
    It 'reports the exit code and the text when auditpol.exe fails' {
        $tool = "$script:Folder/auditpol.ps1"
        [System.IO.File]::WriteAllText($tool, "'no privilege'; exit 87")
        Mock Get-BaselineAuditPolPath { $tool }
        { & (Get-TestFunctionBody -Name 'Write-BaselineAuditPolicyFlag') -Subcategory $script:Guid -Flags 0 } | Should -Throw '*exit code 87. no privilege*'
    }
    It 'handles the keys that the apply created: <Case>' -ForEach @(
        @{ Case = 'two levels'; Extra = @(); Deleted = @('A\B', 'A'); Kept = '' }
        @{ Case = 'another value in the lower key'; Extra = @('A\B|Other'); Deleted = @(); Kept = 'A\B' }
        @{ Case = 'another value in the upper key'; Extra = @('A|Other'); Deleted = @('A\B'); Kept = 'A' }
        @{ Case = 'another key in the upper key'; Extra = @('A\C'); Deleted = @('A\B'); Kept = 'A' }
        @{ Case = 'an empty key below'; Extra = @('A\B\C'); Deleted = @(); Kept = 'A\B' }
        @{ Case = 'already gone'; Extra = $null; Deleted = @(); Kept = '' }
    ) {
        $root = 'HKEY_LOCAL_MACHINE\SOFTWARE'
        Save-TestList -Rows (New-TestRow -Id '50' -Path 'HKLM:\SOFTWARE\A\B')
        $script:MissingKeys = @("$root\A", "$root\A\B")
        $null = Invoke-TestApply -Id '50'
        if ($null -eq $Extra) { $script:Machine.Clear() } else {
            foreach ($key in $root, "$root\A", "$root\A\B") { $script:Keys.Add($key) }
            foreach ($item in $Extra) { if ($item.Contains('|')) { Set-TestValue -Key "$root\$(($item -split '\|')[0])" -Name 'Other' -Kind DWord -Data 1 } else { $script:Keys.Add("$root\$item") } }
        }
        $result = Invoke-TestRestore
        $script:Deleted | Should -Be @($Deleted | ForEach-Object { "$root\$_" })
        $result.Restored | Should -Be '50'
        $result.Settings[0].CreatedKey | Should -Be "$root\A"
        if ($Kept) { $result.Settings[0].Reason | Should -BeLike "The registry key '$root\$Kept' did not exist before the apply, but stays: it still has values or subkeys." } else { $result.Settings[0].Reason | Should -BeExactly '' }
    }
    It 'removes a created key that rows share, after every value is back' {
        $root = 'HKEY_LOCAL_MACHINE\SOFTWARE'
        # The deep key comes first, so the shared one still has another subkey at that moment.
        Save-TestList -Rows @((New-TestRow -Id '50' -Path 'HKLM:\SOFTWARE\A\B\C'), (New-TestRow -Id '51' -Path 'HKLM:\Software\a\D'), (New-TestRow -Id '52' -Path 'HKLM:\SOFTWARE\A'))
        $script:MissingKeys = @("$root\A", "$root\A\B", "$root\A\B\C", "$root\A\D")
        $null = Invoke-TestApply -Id '50', '51', '52'
        foreach ($key in $script:MissingKeys) { $script:Keys.Add($key) }
        $result = Invoke-TestRestore
        $script:Keys.Count | Should -Be 0
        $script:Deleted.Count | Should -Be 4
        $script:Deleted[-1] | Should -Be "$root\A"
        $result.Restored | Should -Be @('50', '51', '52')
        $result.Settings.Reason | Select-Object -Unique | Should -Be ''
    }
    It 'still restores the value when a created key cannot be deleted, and says so' {
        $script:MissingKeys = @($script:TestKey)
        $null = Invoke-TestApply -Id '1', '2'
        $script:Keys.Add($script:TestKey)
        Mock Invoke-BaselineKeyDelete { throw 'denied' }
        $result = Invoke-TestRestore
        $result.Restored | Should -Be @('1', '2')
        $result.Settings[0].Reason | Should -BeLike '*stays: it could not be deleted: denied.'
        $result.Settings[1].Reason | Should -BeExactly ''
    }
    It 'refuses <Case>, and changes nothing' -ForEach @(
        @{ Case = 'another computer'; Edit = { param($b) $b.ComputerName = 'OTHER' }; Expected = "*from the computer 'OTHER', not this one (HOST01)*" }
        @{ Case = 'another Windows version'; Edit = { param($b) $b.OSVersion = '10.0.20348' }; Expected = "*OSVersion '10.0.20348'*" }
        @{ Case = 'another Windows build'; Edit = { param($b) $b.OSBuild = 20348 }; Expected = "*OSBuild '20348'*" }
        @{ Case = 'another tool'; Edit = { param($b) $b.Tool = 'Other' }; Expected = "*is from 'Other'*" }
        @{ Case = 'another schema'; Edit = { param($b) $b.SchemaVersion = 2 }; Expected = '*SchemaVersion*' }
        @{ Case = 'a bad last row'; Edit = { param($b) $b.Values[-1].PreviousSuccess = 2 }; Expected = '*not 0 or 1*' }
        @{ Case = 'data that does not fit its kind'; Edit = { param($b) $b.Values[0].PreviousData = 'x' }; Expected = '*does not fit DWord*' }
        @{ Case = 'a missing key elsewhere'; Edit = { param($b) $b.Values[0].FirstMissingKey = 'HKEY_LOCAL_MACHINE\SYSTEM' }; Expected = '*or a parent of it*' }
    ) {
        Set-TestValue -Key $script:TestKey -Name 'Enabled' -Kind DWord -Data 0
        $null = Invoke-TestApply -Id '1', '4'
        Edit-TestBackup -Edit $Edit
        $before = Get-TestMachineText
        { Invoke-TestRestore } | Should -Throw $Expected
        { Invoke-TestRestore } | Should -Throw '*Nothing was restored.'
        Get-TestMachineText | Should -BeExactly $before
        $script:Written.Count | Should -Be 0
        Should -Invoke Write-BaselineAuditPolicyFlag -Times 0 -Exactly
    }
    It 'refuses a file that is <Case>' -ForEach @(@{ Case = 'not there'; Text = $null }, @{ Case = 'not JSON'; Text = '{ "Tool": ' }) {
        if ($null -ne $Text) { [System.IO.File]::WriteAllText($script:BackupPath, $Text) }
        { Invoke-TestRestore } | Should -Throw '*could not be read*Nothing was restored.'
    }
    It 'refuses <Name>' -ForEach @(
        @{ Name = 'another operating system'; Command = 'Test-BaselineAuditWindowsHost'; Expected = '*on Windows only*' }
        @{ Name = 'a 32-bit process'; Command = 'Test-BaselineProcess64Bit'; Expected = '*64-bit*' }
        @{ Name = 'a session without elevation'; Command = 'Test-BaselineAuditElevated'; Expected = '*elevation*' }
    ) {
        $null = Invoke-TestApply -Id '1'
        Mock $Command { $false }
        { Invoke-TestRestore } | Should -Throw $Expected
        $script:Written.Count | Should -Be 0
    }
    It 'returns the plan with -WhatIf, also for a value that cannot be read, and changes nothing' {
        $script:MissingKeys = @($script:TestKey); $script:Audit[$script:Guid] = 2
        $null = Invoke-TestApply -Id '1', '2', '4'
        $script:Keys.Add($script:TestKey)
        Mock Get-SettingRegistryValue { if ($ValueName -eq 'LogFilePath') { throw 'denied' }; Get-TestValue -Key $Key -Name $ValueName }
        $before = Get-TestMachineText; $file = [System.IO.File]::ReadAllText($script:BackupPath)
        $plan = Invoke-TestRestore -Extra @{ WhatIf = $true }
        Get-TestMachineText | Should -BeExactly $before
        [System.IO.File]::ReadAllText($script:BackupPath) | Should -BeExactly $file
        $script:Deleted.Count | Should -Be 0
        $plan.Settings.Action | Should -Be @('Delete', 'Delete', 'Set')
        $plan.Settings.Before | Should -Be @('DWord: 1', '(not read)', 'Success')
        $plan.Settings.Recorded | Should -Be @('(no value)', '(no value)', 'Failure')
        $plan.Settings.Outcome | Select-Object -Unique | Should -Be 'NotRun'
        $plan.Settings[1].Reason | Should -BeLike '*could not be read: denied'
        $plan.Restored.Count + $plan.Failed.Count | Should -Be 0
        $plan.NeedsRestart | Should -Be 'Unknown'
    }
    It 'reads the backup once and needs no HardeningKitty' {
        $null = Invoke-TestApply -Id '1'
        Remove-Item -LiteralPath $script:ModuleFolder -Recurse
        Mock Read-BaselineBackup { & (Get-TestFunctionBody -Name 'Read-BaselineBackup') -Path $Path }
        (Invoke-TestRestore).Restored | Should -Be '1'
        Should -Invoke Read-BaselineBackup -Times 1 -Exactly
        $script:Calls.Count | Should -Be 1
    }
    It 'warns only about a value that is neither the applied nor the earlier one' {
        $null = Invoke-TestApply -Id '1', '2', '4'
        $script:Warnings.Clear()
        Set-TestValue -Key $script:TestKey -Name 'Enabled' -Kind String -Data '1'
        $script:Machine.Remove('HKEY_LOCAL_MACHINE\SOFTWARE\Test|LogFilePath')
        (Invoke-TestRestore).Restored | Should -Be @('1', '2', '4')
        $script:Warnings.Count | Should -Be 1
        $script:Warnings[0] | Should -BeLike "1: the value changed after the apply. It is 'String: 1'*replaces it with '(no value)'."
    }
    It 'warns about access, local Group Policy and console access in the words of a restore' {
        $null = Invoke-TestApply -Id '1', '11'
        $script:Warnings.Clear()
        [System.IO.File]::WriteAllBytes("$script:PolicyFolder/Registry.pol", [System.Text.Encoding]::Unicode.GetBytes("[Software\Policies\Test$([char]0);Enabled$([char]0);"))
        $null = Invoke-TestRestore -Extra @{ WhatIf = $true }
        $script:Warnings.Count | Should -Be 3
        $script:Warnings[0] | Should -BeLike '11 restores *\WinRM\Start to (no value), which affects WinRM*'
        $script:Warnings[1] | Should -BeLike '1: the local policy file (Registry.pol) has an entry*'
        $script:Warnings[2] | Should -BeLike 'Keep console access*restore*'
    }
    It 'warns about a firmware lock for <Item>, <Earlier> to <Applied>, now <Now>: <Expected>' -ForEach @(
        @{ Item = 'RunAsPPL'; Earlier = 0; Applied = 1; Now = 1; Expected = 1 }, @{ Item = 'LsaCfgFlags'; Earlier = 0; Applied = 1; Now = 0; Expected = 1 }, @{ Item = 'RunAsPPL'; Earlier = 0; Applied = 2; Now = 1; Expected = 1 }
        @{ Item = 'RunAsPPL'; Earlier = 0; Applied = 2; Now = 2; Expected = 0 }, @{ Item = 'RunAsPPL'; Earlier = 1; Applied = 2; Now = 1; Expected = 0 }, @{ Item = 'NoLMHash'; Earlier = 0; Applied = 1; Now = 1; Expected = 0 }
    ) {
        $key = 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Lsa'
        Save-TestList -Rows (New-TestRow -Id '50' -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Item $Item -Value "$Applied")
        Set-TestValue -Key $key -Name $Item -Kind DWord -Data $Earlier
        $null = Invoke-TestApply -Id '50'
        Set-TestValue -Key $key -Name $Item -Kind DWord -Data $Now
        $script:Warnings.Clear()
        $null = Invoke-TestRestore -Extra @{ WhatIf = $true }
        @($script:Warnings | Where-Object { $_ -like '*UEFI lock*stays on after a restore*' }).Count | Should -Be $Expected
    }
    It 'goes on after a failed write, and lists only the failed setting in Failed' {
        $script:Audit[$script:Guid] = 2
        $null = Invoke-TestApply -Id '1', '2', '4', '10.1', '10.2'
        $script:Denied = @('LogFilePath')
        Mock Write-BaselineAuditPolicyFlag { throw 'no privilege' }
        $result = Invoke-TestRestore
        $result.Failed | Should -Be @('2', '4')
        $result.Restored | Should -Be @('1', '10.1', '10.2')
        $result.Settings[1].Reason | Should -BeLike "*could not be written*access denied*The value is 'String: *' after the restore, not '(no value)'.*"
        $result.Settings[2].Reason | Should -BeLike '*could not be written: no privilege*'
        # The cause is gone, so the same restore now finishes.
        $script:Denied = @()
        Mock Write-BaselineAuditPolicyFlag { $script:Audit[$Subcategory] = $Flags }
        (Invoke-TestRestore).Failed.Count | Should -Be 0
    }
    It 'reports Failed when the value read afterwards <Case>' -ForEach @(
        @{ Case = 'has other data'; Kind = 'DWord'; Data = 5; Expected = "*'DWord: 5' after the restore, not 'DWord: 0'*" }
        @{ Case = 'has another kind'; Kind = 'String'; Data = '0'; Expected = "*'String: 0' after the restore, not 'DWord: 0'*" }
        @{ Case = 'cannot be read'; Kind = ''; Data = $null; Expected = '*could not be read after the restore*denied*' }
        # .NET returns a DWord value with more than 8 bytes as a byte array.
        @{ Case = 'has unusable data'; Kind = 'DWord'; Data = [byte[]](1..9); Expected = '*could not be read after the restore*' }
    ) {
        Set-TestValue -Key $script:TestKey -Name 'Enabled' -Kind DWord -Data 0
        $null = Invoke-TestApply -Id '1', '2'
        # Stands in for a policy that sets the value again at once.
        $script:After = if ($Kind) { [pscustomobject]@{ Exists = $true; ValueType = $Kind; ValueData = $Data } }
        Mock Get-SettingRegistryValue { if ($ValueName -eq 'Enabled' -and $script:Written.Count -gt 0) { if ($null -eq $script:After) { throw 'denied' }; return $script:After }; Get-TestValue -Key $Key -Name $ValueName }
        $result = Invoke-TestRestore
        $result.Failed | Should -Be '1'
        $result.Restored | Should -Be '2'
        $result.Settings[0].Reason | Should -BeLike $Expected
    }
    It 'gives NeedsRestart <Expected> for a known setting when <Case>' -ForEach @(
        @{ Case = 'it changed'; Expected = 'Yes'; Prepare = { } }
        @{ Case = 'it already had the earlier value'; Expected = 'Unknown'; Prepare = { $script:Machine.Clear() } }
        @{ Case = 'the write failed'; Expected = 'Unknown'; Prepare = { $script:Denied = @('EnableLUA') } }
        @{ Case = 'the value before had unusable data'; Expected = 'Unknown'; Prepare = { $script:Machine[@($script:Machine.Keys)[0]].ValueData = [byte[]](1..9) } }
        @{ Case = 'the value before could not be read'; Expected = 'Unknown'; Prepare = { $script:Reads = 0; Mock Get-SettingRegistryValue { $script:Reads++; if ($script:Reads -eq 1) { throw 'denied' }; Get-TestValue -Key $Key -Name $ValueName } } }
    ) {
        $null = Invoke-TestApply -Id '12'
        . $Prepare
        $result = Invoke-TestRestore
        $result.Settings[0].NeedsRestart, $result.NeedsRestart | Should -Be @($Expected, $Expected)
    }
    It 'keeps the reason of a failed read before the restore, also when the restore <Case>' -ForEach @(
        @{ Case = 'works'; Denied = @(); Outcome = 'Restored'; Expected = 'The current value could not be read: denied' }
        @{ Case = 'fails'; Denied = @('EnableLUA'); Outcome = 'Failed'; Expected = 'The current value could not be read: denied The value could not be written*' }
    ) {
        $null = Invoke-TestApply -Id '12'
        $script:Denied = $Denied; $script:Reads = 0
        Mock Get-SettingRegistryValue { $script:Reads++; if ($script:Reads -eq 1) { throw 'denied' }; Get-TestValue -Key $Key -Name $ValueName }
        $result = Invoke-TestRestore
        $result.Settings[0].Outcome | Should -Be $Outcome
        $result.Settings[0].Reason | Should -BeLike $Expected
    }
    It 'does not end after a change when warnings and errors stop the caller' {
        $script:MissingKeys = @($script:TestKey)
        $null = Invoke-TestApply -Id '1', '2'
        $script:Keys.Add($script:TestKey); $script:Denied = @('Enabled')
        $result = Invoke-TestRestore -Extra @{ ErrorAction = 'Stop'; WarningAction = 'Stop' }
        $result.Failed | Should -Be '1'
        $result.Restored | Should -Be '2'
        $script:Deleted.Count | Should -Be 0
    }
    It 'asks once for the whole backup, and <Answer> gives: <Expected>' -ForEach @(@{ Answer = 'N'; Expected = '' }, @{ Answer = 'Y'; Expected = 'write,write,audit,keys' }) {
        $null = Invoke-TestApply -Id '1', '2', '4'
        $output = Invoke-TestChild -Argument "$PSScriptRoot/../TestHelpers.psm1", $script:ScriptPath, $script:Modules, $script:Folder -Answer $Answer, 'N', 'N' -Text @'
param($Helpers, $Script, $Modules, $Folder)
Import-Module $Helpers, "$Modules/BaselineAudit/BaselineAudit.psd1", "$Modules/SettingsBackup/SettingsBackup.psd1"
. (Get-ScriptFunctionDefinition -Path $Script)
function Assert-BaselineProcess { }
function Get-BaselinePolicyFolder { "$Folder/policy" }
function Get-BaselineAuditTarget { [pscustomobject]@{ Version = '10.0.26100'; BuildNumber = 26100; ComputerName = 'HOST01' } }
function Get-BaselineState { [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null } }
function Write-Warning { }
function Restore-SettingRegistryValue { [Console]::Out.WriteLine('CALL:write') }
function Write-BaselineAuditPolicyFlag { [Console]::Out.WriteLine('CALL:audit') }
function Clear-BaselineCreatedKey { [Console]::Out.WriteLine('CALL:keys'); @{} }
$null = Restore-BaselineSetting -BackupPath "$Folder/backup.json"
$unread = 0
while ($unread -lt 5 -and $Host.UI.ReadLine()) { $unread++ }
"UNREAD:$unread"
'@
        ([regex]::Matches($output, 'CALL:(\w+)') | ForEach-Object { $_.Groups[1].Value }) -join ',' | Should -Be $Expected -Because $output
        $output | Should -Match 'UNREAD:2\b'
    }
    It 'keeps the registry calls that no test may run' {
        "$(Get-TestFunctionBody -Name 'Invoke-BaselineKeyDelete')" | Should -Match ([regex]::Escape("LocalMachine.DeleteSubKey(`$Key.Substring('HKEY_LOCAL_MACHINE\'.Length), `$false)"))
        "$(Get-TestFunctionBody -Name 'Invoke-BaselineKeyDelete')" | Should -Not -Match 'DeleteSubKeyTree'
        # DeleteSubKey refuses a key with subkeys, but not one with values.
        "$(Get-TestFunctionBody -Name 'Get-BaselineKeyItemCount')" | Should -Match '\.ValueCount \+ \$\w+\.SubKeyCount'
    }
    It 'counts the values and subkeys of a key on this computer' -Skip:(-not $IsWindows) {
        # Reads only.
        $body = Get-TestFunctionBody -Name 'Get-BaselineKeyItemCount'
        & $body -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft' | Should -BeGreaterThan 1
        # This key has values and no subkeys.
        & $body -Key 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName' | Should -BeGreaterThan 0
        & $body -Key "HKEY_LOCAL_MACHINE\SOFTWARE\$([guid]::NewGuid())\Below" | Should -Be -1
    }
}

Describe 'The script' {
    BeforeAll {
        # A copy whose work is done by a stand-in, because a script's own functions cannot be mocked.
        $script:Harness = Join-Path -Path $TestDrive -ChildPath 'harness.ps1'
        $text = [System.IO.File]::ReadAllText($script:ScriptPath)
        foreach ($name in 'Set', 'Restore') { $text.Contains("`$outcome = $name-BaselineSetting -") | Should -BeTrue }
        [System.IO.File]::WriteAllText($script:Harness, $text.Replace('$outcome = Set-BaselineSetting -', '$outcome = Invoke-TestWork -').Replace('$outcome = Restore-BaselineSetting -', '$outcome = Invoke-TestRestoreWork -').Replace('$PSScriptRoot', "'$((Split-Path -Parent $script:ScriptPath) -replace "'", "''")'"))
        function Invoke-TestWork { [CmdletBinding()] param($AuditPath, $SettingId, [switch]$Apply, $BackupPath, $HardeningKittyModulePath) $work.Received = $SettingId; $work.Bound = $PSBoundParameters; $work.Result }
        function Invoke-TestRestoreWork { [CmdletBinding()] param($BackupPath) $work.Restored = $BackupPath; $work.Result }
    }
    # Read by name from the calling scopes: inside the harness, the script scope is that of the harness.
    BeforeEach { Initialize-TestCase; $work = @{ Received = $null; Bound = $null; Restored = $null; Result = $null }; $work.Result = [pscustomobject]@{ Settings = @([pscustomobject]@{ SettingId = '1'; Outcome = 'Changed'; Reason = '' }); BackupPath = 'C:\b.json' } }
    It 'collects <Case> into one call' -ForEach @(
        @{ Case = 'piped IDs, a duplicate once'; InputValue = @('2.1', '1', '2.1'); Expected = @('2.1', '1') }
        @{ Case = 'piped objects with Id'; InputValue = @([pscustomobject]@{ Id = '1'; Name = 'a' }, [pscustomobject]@{ Id = '17.10'; Name = 'b' }); Expected = @('1', '17.10') }
    ) {
        $null = $InputValue | & $script:Harness -AuditPath 'a.json'
        $work.Received | Should -Be $Expected
    }
    It 'refuses <Case>' -ForEach @(
        @{ Case = 'an ID given twice'; Run = { & $script:Harness -AuditPath 'a' -SettingId '1', '1' }; Expected = '*more than once*' }, @{ Case = 'a blank ID'; Run = { & $script:Harness -AuditPath 'a' -SettingId '1', ' ' }; Expected = '*blank*' }
        @{ Case = 'no ID'; Run = { & $script:Harness -AuditPath 'a' -SettingId @() }; Expected = '*No setting IDs*' }, @{ Case = 'an empty pipeline'; Run = { @() | & $script:Harness -AuditPath 'a' }; Expected = '*No setting IDs*' }
        @{ Case = 'a piped null'; Run = { '1', $null | & $script:Harness -AuditPath 'a' }; Expected = '*blank*' }
        @{ Case = 'piped input with -Restore'; Run = { '1' | & $script:Harness -Restore -BackupPath 'b' }; Expected = '*pipeline input*' }, @{ Case = 'an empty pipeline with -Restore'; Run = { @() | & $script:Harness -Restore -BackupPath 'b' }; Expected = '*no pipeline input*' }
        @{ Case = '-Restore:$false'; Run = { & $script:Harness -Restore:$false -BackupPath 'b' }; Expected = '*-Restore is false*' }
        @{ Case = '-Restore with a blank -BackupPath'; Run = { & $script:Harness -Restore -BackupPath ' ' }; Expected = '*needs -BackupPath*' }, @{ Case = '-Restore with an empty -BackupPath'; Run = { & $script:Harness -Restore -BackupPath '' }; Expected = '*BackupPath*' }
        @{ Case = '-Restore with -AuditPath'; Run = { & $script:Harness -Restore -BackupPath 'b' -AuditPath 'a' }; Expected = '*parameter set*' }, @{ Case = '-Restore with -SettingId'; Run = { & $script:Harness -Restore -BackupPath 'b' -SettingId '1' }; Expected = '*parameter set*' }
        @{ Case = '-Restore with -Apply'; Run = { & $script:Harness -Restore -BackupPath 'b' -Apply }; Expected = '*parameter set*' }, @{ Case = '-Restore with -HardeningKittyModulePath'; Run = { & $script:Harness -Restore -BackupPath 'b' -HardeningKittyModulePath 'c' }; Expected = '*parameter set*' }
        @{ Case = '-Apply without -BackupPath'; Run = { & $script:Harness -AuditPath 'a' -SettingId '1' -Apply }; Expected = '*needs -BackupPath*' }, @{ Case = '-BackupPath without -Apply'; Run = { & $script:Harness -AuditPath 'a' -SettingId '1' -BackupPath 'b' }; Expected = '*needs -Apply*' }
    ) {
        $Run | Should -Throw $Expected
        $work.Received | Should -BeNullOrEmpty
        $work.Restored | Should -BeNullOrEmpty
    }
    It 'has these parameters in the set <Name>' -ForEach @(
        @{ Name = 'Baseline'; Expected = 'Apply', 'AuditPath', 'BackupPath', 'HardeningKittyModulePath', 'SettingId'; Mandatory = 'AuditPath', 'SettingId' }
        @{ Name = 'Restore'; Expected = 'BackupPath', 'Restore'; Mandatory = 'BackupPath', 'Restore' }
    ) {
        $command = Get-Command -Name $script:ScriptPath
        ($command.ParameterSets | Where-Object { $_.IsDefault }).Name | Should -Be 'Baseline'
        $command.ParameterSets.Count | Should -Be 2
        $common = [System.Management.Automation.PSCmdlet]::CommonParameters + [System.Management.Automation.PSCmdlet]::OptionalCommonParameters
        $parameters = @(($command.ParameterSets | Where-Object { $_.Name -eq $Name }).Parameters | Where-Object { $common -notcontains $_.Name })
        @($parameters.Name | Sort-Object) | Should -Be $Expected
        @($parameters | Where-Object { $_.IsMandatory } | ForEach-Object { $_.Name } | Sort-Object) | Should -Be $Mandatory
    }
    It 'still takes an old call: <Case>' -ForEach @(
        @{ Case = 'by position'; Run = { & $script:Harness 'a.json' '1', '2' }; Apply = $false }
        @{ Case = 'a piped ID with the path by position'; Run = { '1', '2' | & $script:Harness 'a.json' }; Apply = $false }
        @{ Case = 'an apply with every parameter'; Run = { & $script:Harness 'a.json' '1', '2' -Apply -BackupPath 'b.json' -HardeningKittyModulePath 'c' }; Apply = $true }
    ) {
        $null = & $Run
        $work.Bound.AuditPath | Should -Be 'a.json'
        $work.Received | Should -Be @('1', '2')
        [bool]$work.Bound.Apply | Should -Be $Apply
        $work.Bound.BackupPath | Should -Be $(if ($Apply) { 'b.json' } else { '' })
        $work.Restored | Should -BeNullOrEmpty
    }
    It 'gives -Restore only the backup' {
        $null = & $script:Harness -Restore -BackupPath 'b.json'
        $work.Restored | Should -Be 'b.json'
        $work.Received | Should -BeNullOrEmpty
    }
    It 'writes one error after the result, with the backup, when a setting failed' {
        $work.Result.Settings += [pscustomobject]@{ SettingId = '2'; Outcome = 'Failed'; Reason = 'why' }
        $ErrorActionPreference = 'Continue'
        $output = @(& $script:Harness -AuditPath 'a' -SettingId '1', '2' -ErrorAction Continue 2>&1)
        $output.Count | Should -Be 2
        $output[0].Settings.Count | Should -Be 2
        "$($output[1])" | Should -BeLike "1 of 2 settings failed. 2: why *'C:\b.json'*"
        $output[1].FullyQualifiedErrorId | Should -BeLike 'BaselineSettingFailed*'
    }
    It 'writes one error after the result when a value was not restored' {
        $work.Result.Settings += [pscustomobject]@{ SettingId = '2, 3'; Outcome = 'Failed'; Reason = 'why.' }
        $ErrorActionPreference = 'Continue'
        $output = @(& $script:Harness -Restore -BackupPath 'b' -ErrorAction Continue 2>&1)
        $output.Count | Should -Be 2
        $output[0].Settings.Count | Should -Be 2
        "$($output[1])" | Should -BeLike '1 of 2 settings failed. 2, 3: why. *run the same -Restore again.'
        $output[1].FullyQualifiedErrorId | Should -BeLike 'BaselineRestoreFailed*'
    }
    It 'stops <Case> at the top level under -ErrorAction SilentlyContinue' -ForEach @(
        @{ Case = 'a refusal in the work'; Mode = 'Work'; Expected = 'refused work' }, @{ Case = 'a blank piped ID'; Mode = 'Blank'; Expected = 'blank' }
        @{ Case = 'piped input with -Restore'; Mode = 'RestorePiped'; Expected = 'no pipeline input' }, @{ Case = '-Restore:$false'; Mode = 'RestoreFalse'; Expected = 'is false' }, @{ Case = 'a blank -BackupPath with -Restore'; Mode = 'RestoreBlank'; Expected = 'needs -BackupPath' }
        @{ Case = 'a refusal in the restore'; Mode = 'RestoreWork'; Expected = 'refused restore' }, @{ Case = 'the real restore'; Mode = 'RestoreReal'; Expected = 'on Windows only|elevation|could not be read' }
        @{ Case = '-Apply without -BackupPath'; Mode = 'NoBackup'; Expected = 'needs -BackupPath' }, @{ Case = 'the real script'; Mode = 'Real'; Expected = 'on Windows only|elevation|none\.json' }
    ) {
        # Pester runs tests inside a try, where any throw stops, so this needs a child process.
        $output = Invoke-TestChild -Argument $script:Harness, $script:ScriptPath, $Mode -Text @'
param($Harness, $Script, $Mode)
function global:Invoke-TestWork { [CmdletBinding()] param($AuditPath, $SettingId, [switch]$Apply, $BackupPath, $HardeningKittyModulePath) if ($Mode -ne 'Work') { [Console]::Out.WriteLine('PAST') }; throw 'refused work'; [Console]::Out.WriteLine('PAST') }
function global:Invoke-TestRestoreWork { [CmdletBinding()] param($BackupPath) if ($Mode -ne 'RestoreWork') { [Console]::Out.WriteLine('PAST') }; throw 'refused restore'; [Console]::Out.WriteLine('PAST') }
$splat = @{ AuditPath = '/none.json'; ErrorAction = 'SilentlyContinue' }
$restore = @{ Restore = $true; BackupPath = '/none.json'; ErrorAction = 'SilentlyContinue'; Confirm = $false }
switch ($Mode) {
    'Blank' { '1', '', '2' | & $Harness @splat }
    'NoBackup' { & $Harness @splat -SettingId 1 -Apply -Confirm:$false }
    'RestorePiped' { '1', '2' | & $Harness @restore }
    'RestoreFalse' { $restore.Restore = $false; & $Harness @restore }
    'RestoreBlank' { $restore.BackupPath = ' '; & $Harness @restore }
    'RestoreWork' { & $Harness @restore }
    'RestoreReal' { & $Script @restore }
    'Real' { & $Script @splat -SettingId 1 }
    default { & $Harness @splat -SettingId 1 }
}
"ERRORS:$(@($Error | ForEach-Object { $_.Exception.Message }) -join '|')"
'@
        $output | Should -Match "ERRORS:.*($Expected)"
        # The second text is the error of the lines after the work, which must not run either.
        $output | Should -Not -Match "PAST|property 'Settings'"
    }
    It 'takes the shared functions from the audit script, and stops when one is missing' {
        $copy = "$script:Folder/audit.ps1"
        [System.IO.File]::WriteAllText($copy, 'function Test-BaselineAuditElevated { }')
        { Get-BaselineAuditFunction -Path $copy } | Should -Throw '*does not define*Resolve-BaselineAuditFindingList*'
    }
    It 'pins the certificate and the module code of HardeningKitty 0.9.4' {
        & (Get-TestFunctionBody -Name 'Get-BaselineSignerThumbprint') | Should -BeExactly 'E962C15FED3A489616A6A048B492983679D6F643'
        & (Get-TestFunctionBody -Name 'Get-BaselineModuleHash') | Should -BeExactly '01EBA5F0F4F11FA21616946BD9EA7ECCD56079ABB9CAFDC7B8E7C60C75F63AEE'
    }
    It 'makes a new temporary folder that only administrators and SYSTEM can open' -Skip:($IsWindows -and -not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        $path = & (Get-TestFunctionBody -Name 'Initialize-BaselineTemporaryFolder')
        Split-Path -Leaf $path | Should -BeLike 'BaselineSettings-*'
        try {
            Test-Path -LiteralPath $path -PathType Container | Should -BeTrue
            if ($IsWindows) {
                Split-Path -Path $path | Should -Be (Join-Path -Path $env:SystemRoot -ChildPath 'Temp')
                $rules = @((Get-Acl -LiteralPath $path).GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))
                @($rules.IdentityReference.Value | Sort-Object -Unique) | Should -Be @('S-1-5-18', 'S-1-5-32-544')
            }
        } finally { [System.IO.Directory]::Delete($path) }
    }
    It 'reads the audit policy of this computer' -Skip:(-not ($IsWindows -and ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator))) {
        # Reads only.
        & (Get-TestFunctionBody -Name 'Get-BaselineAuditPolicyFlag') -Subcategory $script:Guid | Should -BeIn @(0, 1, 2, 3)
        Should -Invoke Get-BaselineAuditPolicyFlag -Times 0 -Exactly
    }
    It 'finds which registry keys exist on this computer' -Skip:(-not $IsWindows) {
        # Reads only.
        $body = Get-TestFunctionBody -Name 'Test-BaselineRegistryKey'
        & $body -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft' | Should -BeTrue
        & $body -Key "HKEY_LOCAL_MACHINE\SOFTWARE\$([guid]::NewGuid())\Below" | Should -BeFalse
    }
}
