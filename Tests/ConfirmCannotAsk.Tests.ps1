#Requires -Version 7.0
Set-StrictMode -Version 3.0
# When -Confirm cannot ask its question, ShouldProcess throws and the code must change nothing
# (issue #337). With -ErrorAction SilentlyContinue or Ignore, a throw inside a catch does not end a
# function or script: the run goes on after the try statement. Each row, script or module function,
# runs in a non-interactive child with all four -ErrorAction values. The stand-ins record any change.
# Reset-Display, DSQuery Shortcut, New-MtrWallpaper and Remove-TableauDesktop test this in Tests/Unit.

BeforeDiscovery {
    $actions = @(
        @{ Action = 'Continue'; Reported = $true }
        @{ Action = 'Stop'; Reported = $true }
        @{ Action = 'SilentlyContinue'; Reported = $false }
        @{ Action = 'Ignore'; Reported = $false }
    )
    # Changes: commands that must not run. Setup: what the code needs to reach the question.
    $sites = @(
        @{ Script = 'Modules/OfficeC2R/Public/Set-OfficeC2RChannel.ps1'; Site = 'Set-OfficeC2RChannel'; Call = 'Set-OfficeC2RChannel'
            Changes = @('Write-OfficeC2RConfigurationValue', 'Start-Process'); Setup = 'function Test-Path { $true }'
        }
        # Two disks, so a run that goes on after the first question is seen. An answer counts as a change.
        @{ Script = 'Modules/StorageHealth/Public/Test-SSD.ps1'; Site = 'Test-SSD'; Call = '& { 0, 1 | Test-SSD @args | ForEach-Object { Save-Change "answer $_" } }'
            Changes = @('Invoke-SsdNativeCheck'); Setup = ''
        }
        @{ Script = 'Modules/StorageHealth/Public/Enable-SystemDriveRestore.ps1'; Site = 'Enable-SystemDriveRestore'; Call = 'Enable-SystemDriveRestore'
            Changes = @('Invoke-CimMethod', 'Invoke-VssAdmin'); Setup = "`$env:SystemDrive = 'C:'; function Test-Wow64Process { `$false }"
        }
        @{ Script = 'Modules/PathRepair/Public/Restore-PathFromBackup.ps1'; Site = 'Restore-PathFromBackup'; Call = 'Restore-PathFromBackup -WarningAction SilentlyContinue'
            Changes = @('Write-UserEnvironmentValue', 'Send-EnvironmentChange'); Setup = "function Read-UserEnvironmentValue { [pscustomobject]@{ Value = 'C:\Tools'; Kind = 'String' } }"
        }
        @{ Script = 'Scripts/FileSystem/Get-WiredLANProfile.ps1'; Site = 'Get-WiredLANProfile'; Call = 'Get-WiredLANProfile'
            Changes = @('Set-Service', 'netsh'); Setup = "function Get-Service { [pscustomobject]@{ Status = 'Stopped' } }"
        }
        @{ Script = 'Scripts/General/Initialize-SupportPath.ps1'; Site = 'Initialize-SupportPath'; Call = "Initialize-SupportPath -Path 'C:\Support' -LogsPath 'C:\Support\Logs'"
            Changes = @('Initialize-SupportFolder', 'Enable-FolderCompression', 'Write-MachineVariable')
            Setup = 'function Test-ElevatedSession { $true }; function Get-MachineVariable { }; function ConvertTo-FullPath { param($Value, $ParameterName) $Value }'
        }
        @{ Script = 'Scripts/General/Restart-DLO.ps1'; Site = 'Invoke-DloRestart'; Call = 'Invoke-DloRestart'
            Changes = @('Stop-Service', 'Start-Service', 'Remove-Item', 'Start-Process', 'Invoke-CimMethod')
            Setup = "function Get-Service { [pscustomobject]@{ Status = 'Running' } }; function Get-Item { }; function Get-CimInstance { }"
        }
        @{ Script = 'Scripts/Network/Enable-NtpClient.ps1'; Site = 'Enable-NtpClient'; Call = 'Enable-NtpClient'
            Changes = @('Set-ItemProperty', 'Set-Service'); Setup = ''
        }
        @{ Script = 'Scripts/Network/Enable-TimeZoneUpdate.ps1'; Site = 'Enable-TimeZoneUpdate'; Call = 'Enable-TimeZoneUpdate'
            Changes = @('Set-ItemProperty', 'Set-Service', 'Start-Service')
            Setup = "function Get-Service { [pscustomobject]@{ StartType = 'Manual' } }; function Get-ItemProperty { [pscustomobject]@{ Value = 'Deny' } }"
        }
        @{ Script = 'Scripts/Network/Find-WMIPigs.ps1'; Site = 'Start-WmiTrace'; Call = "Start-WmiTrace -LogName 'Trace'"
            Changes = @('wevtutil', 'auditpol.exe', 'Get-Item', 'New-ItemProperty'); Setup = ''
        }
        @{ Script = 'Scripts/Network/Find-WMIPigs.ps1'; Site = 'Stop-WmiTrace'; Call = "Stop-WmiTrace -LogName 'Trace'"
            Changes = @('wevtutil', 'auditpol.exe'); Setup = ''
        }
        @{ Script = 'Scripts/Network/Find-WMIPigs.ps1'; Site = 'the script'; Call = '& $Script -OutputPath ([System.IO.Path]::GetDirectoryName($Marker))'
            Changes = @('wevtutil', 'auditpol.exe', 'Get-Item', 'New-ItemProperty', 'New-Item', 'Start-Sleep', 'Get-WinEvent', 'Export-Csv', 'Out-File'); Setup = ''
        }
        @{ Script = 'Scripts/Office/Invoke-OfficeLanguagePackDialog.ps1'; Site = 'Invoke-OfficeLanguagePackSetup'; Call = "Invoke-OfficeLanguagePackSetup -Language 'de-de'"
            Changes = @('Out-File', 'Start-Process'); Setup = "function Get-OfficeLanguagePackAction { 'Add' }"
        }
        @{ Script = 'Scripts/System/Get-WMIActivityTrace.ps1'; Site = 'Invoke-WmiActivityTrace'; Call = 'Invoke-WmiActivityTrace'
            Changes = @('Enable-WmiActivityTrace', 'Disable-WmiActivityTrace'); Setup = 'function Get-Process { }; function Start-Sleep { }; function Get-WinEvent { }'
        }
        @{ Script = 'Scripts/System/Invoke-HardeningKittyAudit.ps1'; Site = 'Invoke-BaselineAuditCommand'; Call = "Invoke-BaselineAuditCommand -Benchmark CIS -OutputPath 'C:\Audit\cis.json'"
            Changes = @('Invoke-HardeningKittyAuditRun'); Setup = 'function Assert-BaselineAuditOutputPath { }'
        }
        @{ Script = 'Scripts/System/Invoke-PowerStigAudit.ps1'; Site = 'Invoke-StigAudit'; Call = 'Invoke-StigAudit -OutputPath "$Marker.json"'
            Changes = @('Import-Module', 'Invoke-StigMofCompile'); Setup = 'function Test-StigAuditHost { }; function Get-StigMissingPrerequisite { @() }; function Get-StigAuditOperatingSystem { [pscustomobject]@{ Caption = ''Microsoft Windows 11 Enterprise''; Version = ''10.0.26100''; BuildNumber = 26100; ProductType = 1; OperatingSystemSKU = 4; CSName = ''HOST01''; DomainRole = 1; PartOfDomain = $false; Domain = ''WORKGROUP'' } }; function Resolve-StigAuditTarget { [pscustomobject]@{ Technology = ''WindowsClient''; OsVersion = ''11''; OsRole = '''' } }'
        }
        @{ Script = 'Scripts/System/Invoke-PowerStigAudit.ps1'; Site = 'Update-StigChecklistStatus'; Call = 'Update-StigChecklistStatus -Path $checklist -Results @()'
            # The save is a .NET call, so the stand-in is the first command after the question.
            Changes = @('New-Object')
            Setup = @'
$checklist = "$Marker.ckl"
[System.IO.File]::WriteAllText($checklist, '<CHECKLIST/>')
function New-Object { param($TypeName) if ($TypeName -eq 'System.Xml.XmlDocument') { [System.Xml.XmlDocument]::new() } else { Save-Change 'New-Object' } }
'@
        }
        @{ Script = 'Scripts/System/Install-PSWindowsUpdateModule-Package.ps1'; Site = 'Install-PSWindowsUpdateModule'; Call = 'Install-PSWindowsUpdateModule'
            Changes = @('Install-PSResource'); Setup = "function Get-Module { }; function Get-ModuleInstaller { 'Install-PSResource' }"
        }
        @{ Script = 'Scripts/System/Reset-AclInheritance.ps1'; Site = 'Reset-AclInheritance'; Call = "Reset-AclInheritance -Path 'C:\Data'"
            Changes = @('Write-SecurityDescriptor')
            Setup = @'
function Test-Path { param($LiteralPath, $PathType) -not $PathType }
function Get-ChildItem { }
function Get-Acl {
    $descriptor = [pscustomobject]@{ AreAccessRulesProtected = $true }
    $descriptor | Add-Member -MemberType ScriptMethod -Name SetAccessRuleProtection -Value { }
    $descriptor | Add-Member -MemberType ScriptMethod -Name GetAccessRules -Value { , @() }
    $descriptor
}
'@
        }
        @{ Script = 'Scripts/System/Remove-WsusSetting.ps1'; Site = 'Remove-WsusSetting'; Call = 'Remove-WsusSetting'
            Changes = @('Stop-Service', 'Remove-ItemProperty', 'Remove-Item', 'Set-Service', 'Start-Service'); Setup = ''
        }
        @{ Script = 'Scripts/System/Set-BaselineSettings.ps1'; Site = 'Set-BaselineSetting'; Call = "Set-BaselineSetting -AuditPath 'a.json' -SettingId '1' -Apply -BackupPath 'b.json'"
            Changes = @('Import-BaselineModule', 'Write-BaselineBackup', 'Invoke-BaselineHardeningKitty')
            Setup = @'
foreach ($name in 'Read-BaselineAuditResult', 'Assert-BaselineResultHost', 'Assert-BaselineResultRow', 'Read-BaselineModuleCode', 'Resolve-BaselineBackupPath', 'Get-BaselineValueWarning', 'Get-BaselineAccessWarning', 'Get-BaselinePolicyWarning', 'Write-Warning') { Set-Item -Path "function:$name" -Value { } }
foreach ($name in 'Test-BaselineAuditWindowsHost', 'Test-BaselineProcess64Bit', 'Test-BaselineAuditElevated') { Set-Item -Path "function:$name" -Value { $true } }
$state = [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null }
function Get-BaselineAuditTarget { [pscustomobject]@{ ComputerName = 'HOST01'; Version = '10.0'; BuildNumber = 1; Role = 'Member' } }
function Resolve-BaselineResultList { [pscustomobject]@{ Benchmark = 'B'; BenchmarkVersion = '1'; ListFile = 'l.csv' } }
function Resolve-HardeningKittyModule { [pscustomobject]@{ ManifestPath = 'folder/HardeningKitty.psd1'; Version = '0.9.4' } }
function Read-BaselineVerifiedList { [pscustomobject]@{ Name = 'l.csv'; Sha256 = 'x' } }
function Resolve-BaselineSelection { [pscustomobject]@{ SettingId = '1'; Name = 'N'; Method = 'Registry'; Key = 'K'; ValueName = 'V'; Expected = $state } }
function Get-BaselineState { $state }
'@
        }
        @{ Script = 'Scripts/System/Set-BaselineSettings.ps1'; Site = 'Restore-BaselineSetting'; Call = "Restore-BaselineSetting -BackupPath 'b.json'"
            Changes = @('Restore-SettingRegistryValue', 'Write-BaselineAuditPolicyFlag', 'Clear-BaselineCreatedKey')
            Setup = @'
foreach ($name in 'Assert-BaselineProcess', 'Get-BaselineAccessWarning', 'Get-BaselinePolicyWarning', 'Write-Warning') { Set-Item -Path "function:$name" -Value { } }
Import-Module -Name (Join-Path -Path (Split-Path -Parent $Script) -ChildPath '../../Modules/SettingsBackup/SettingsBackup.psd1') -Function Get-SettingValueText
$state = [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null }
function Get-BaselineAuditTarget { [pscustomobject]@{ ComputerName = 'HOST01'; Version = '10.0'; BuildNumber = 1 } }
function Read-BaselineBackup { [pscustomobject]@{ ComputerName = 'HOST01'; OSVersion = '10.0'; OSBuild = 1; CreatedUtc = 'x'; Values = @([pscustomobject]@{ SettingIds = @('1'); Method = 'Registry'; Key = 'K'; ValueName = 'V'; FirstMissingKey = ''; Subcategory = ''; Target = 'k|v'; Previous = $state; Applied = $state }) } }
function Get-BaselineState { $state }
'@
        }
        @{ Script = 'Scripts/System/Set-DisaStigSettings.ps1'; Site = 'Set-StigSetting'; Call = "Set-StigSetting -AuditPath 'stig.json' -RuleId 'V-100'"
            Changes = @('Resolve-StigAuditDomain', 'Invoke-StigMofCompile')
            Setup = @'
foreach ($name in 'Test-StigAuditHost', 'Import-Module', 'Get-StigPowerStigModuleBase', 'Get-StigAuditOperatingSystem', 'Resolve-StigAuditTarget', 'Select-StigRelease', 'Get-StigDefinition', 'Assert-StigReportHost', 'Get-StigCutOffWarning') { Set-Item -Path "function:$name" -Value { } }
function Read-StigAuditReport { [pscustomobject]@{ ComputerName = 'HOST01' } }
function Get-StigMissingPrerequisite { @() }
function Resolve-StigRuleSelection { [pscustomobject]@{ RuleId = 'V-100'; SubRuleId = 'V-100' } }
'@
        }
        @{ Script = 'Scripts/System/Set-DisaStigSettings.ps1'; Site = 'Restore-StigSetting'; Call = "Restore-StigSetting -BackupPath 'stig.json'"
            Changes = @('Remove-DscConfigurationDocument', 'Restore-StigPolicyEntry', 'Invoke-StigPolicyRefresh', 'Restore-SettingRegistryValue')
            Setup = @'
foreach ($name in 'Test-StigAuditHost', 'Get-StigAuditOperatingSystem', 'Assert-StigRestoreHost', 'Test-StigExistingDscDocument', 'Get-StigPolicyFilePath', 'Read-StigPolicyFile') { Set-Item -Path "function:$name" -Value { } }
Import-Module -Name (Join-Path -Path (Split-Path -Parent $Script) -ChildPath '../../Modules/SettingsBackup/SettingsBackup.psd1') -Function Get-SettingValueText
function Test-StigRestoreElevated { $true }
function Get-SettingRegistryValue { [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null } }
function Get-StigPolicyEntry { [pscustomobject]@{ Exists = $false; ValueType = ''; ValueData = $null } }
function Read-StigSettingsBackup { [pscustomobject]@{ ComputerName = 'HOST01'; Values = @([pscustomobject]@{ RuleId = 'V-200'; SubRuleId = 'V-200'; ResourceName = 'RegistryPolicyFile'; Key = 'K'; ValueName = 'N'; ValueType = 'DWord'; StigValueData = '1'; Existed = $false; CurrentValueType = ''; ValueData = $null; PolicyEntryExisted = $false; PolicyEntryType = ''; PolicyEntryData = $null }) } }
'@
        }
        @{ Script = 'Scripts/Utilities/Export-GPOAudit.ps1'; Site = 'Export-GPOAudit'; Call = "Export-GPOAudit -OutputPath 'C:\GPOExport'"
            Changes = @('Get-GPOReport'); Setup = "function Get-GPO { [pscustomobject]@{ DisplayName = 'Policy'; Id = [guid]::NewGuid() } }"
        }
    )
    $cases = foreach ($site in $sites) { foreach ($action in $actions) { $site + $action } }
}

BeforeAll {
    $script:SourceRoot = Split-Path -Parent $PSScriptRoot
}

Describe 'A -Confirm that cannot ask' {
    It 'changes nothing in <Script>, <Site>, with -ErrorAction <Action>' -ForEach $cases {
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        # A folder of its own, so a change that one case makes cannot fail the next one.
        $marker = Join-Path -Path (New-Item -ItemType Directory -Path $TestDrive -Name ([guid]::NewGuid())).FullName -ChildPath 'changes.txt'
        $standIns = foreach ($name in $Changes) { "function $name { Save-Change '$name' }" }
        # The stand-ins come after the script's functions, so they can replace those too.
        Set-Content -LiteralPath $child -Value @"
param(`$Helpers, `$Script, `$Marker, `$Action)
Import-Module `$Helpers
. (Get-ScriptFunctionDefinition -Path `$Script)
function Save-Change { param(`$Name) [System.IO.File]::AppendAllText(`$Marker, "`$Name ") }
$($standIns -join "`n")
$Setup
$Call -Confirm -ErrorAction `$Action
"@
        $shell = (Get-Process -Id $PID).Path
        $path = Join-Path -Path $script:SourceRoot -ChildPath $Script
        $output = (& $shell -NoProfile -NonInteractive -File $child "$PSScriptRoot/TestHelpers.psm1" $path $marker $Action *>&1) -join "`n"
        $changed = if (Test-Path -LiteralPath $marker) { Get-Content -LiteralPath $marker -Raw } else { '' }
        $changed | Should -BeExactly ''
        $LASTEXITCODE -ne 0 | Should -Be $Reported -Because $output
        $output -match 'NonInteractive' | Should -Be $Reported -Because $output
    }
}
