# Shard definitions for the PowerShell 7 Pester CI job (issue #279).
# The workflow reads this file to set Invoke-Pester Run.Path for each shard. The matrix shard
# names in .github/workflows/test.yml must match the names here, and Tests/Shards.Tests.ps1
# fails when they do not. That test also asserts that every other Tests/**/*.Tests.ps1 appears
# in exactly one list; it is not listed itself, because the workflow runs it in every shard.
# The split comes from the per-file suite times in the latest green main run at 1a2fe17
# (run 50983279888, PowerShell 7 leg, 2026-12-22 05:42-05:47 UTC / 2026-12-21 21:42-21:47 PST),
# rebalanced by splitting rest into rest and heavy (#370):
#   git-hooks  139.73 s  GitHooks.Tests.ps1 alone
#   standards  111.97 s  Standards.Tests.ps1 alone
#   rest       136.01 s  remaining files (136.76 s with Shards.Tests.ps1)
#   heavy      136.75 s  slowest eight files split from rest (137.51 s with Shards.Tests.ps1)
# PR #371 CI run 51031606989 (13263f7, 2026-12-22 02:15-02:19 PST) then measured heavy at
# 103.67 s and rest at 176.04 s of suite time, so five more slow rest files moved to heavy:
#   PatternPolicy 9.21 s, Remove-TableauDesktop 9.13 s, RemoteTargetFunctions 8.61 s,
#   PathRepair 7.97 s, Invoke-HardeningKittyAudit 7.82 s (42.75 s total).
@{
    Shards = @(
        @{
            Name = 'git-hooks'
            Paths = @(
                './Tests/GitHooks.Tests.ps1'
            )
        }
        @{
            Name = 'standards'
            Paths = @(
                './Tests/Standards.Tests.ps1'
            )
        }
        @{
            Name = 'rest'
            Paths = @(
                './Tests/Measure-HelpCoverage.Tests.ps1'
                './Tests/Encoding.Tests.ps1'
                './Tests/Install-TestDependencies.Tests.ps1'
                './Tests/LintTools.Tests.ps1'
                './Tests/TestHelpers.Tests.ps1'
                './Tests/TextCharacters.Tests.ps1'
                './Tests/AgentReplay.Tests.ps1'
                './Tests/Unit/AgentContract.Tests.ps1'
                './Tests/Unit/BaselineAudit.Tests.ps1'
                './Tests/Unit/ChromeProfile.Tests.ps1'
                './Tests/Unit/Disable-NetBiosOverTcpIp.Tests.ps1'
                './Tests/Unit/DSQuery Shortcut.Tests.ps1'
                './Tests/Unit/Enable-NtpClient.Tests.ps1'
                './Tests/Unit/Enable-TimeZoneUpdate.Tests.ps1'
                './Tests/Unit/Export-GPOAudit.Tests.ps1'
                './Tests/Unit/Find-WMIPigs.Tests.ps1'
                './Tests/Unit/Get-DeviceLocationReport.Tests.ps1'
                './Tests/Unit/Get-DuplicateIpComputer.Tests.ps1'
                './Tests/Unit/Get-LastComputerPolicyRefresh.Tests.ps1'
                './Tests/Unit/Get-TimeZoneConfiguration.Tests.ps1'
                './Tests/Unit/Get-AllWorkstationsOUs.Tests.ps1'
                './Tests/Unit/Get-COMObject.Tests.ps1'
                './Tests/Unit/Get-CrestronAPIData.Tests.ps1'
                './Tests/Unit/Get-GPProcessingTime.Tests.ps1'
                './Tests/Unit/Get-IndexedItem.Tests.ps1'
                './Tests/Unit/Get-LoadAvg.Tests.ps1'
                './Tests/Unit/Get-OSArchitecture.Tests.ps1'
                './Tests/Unit/Get-OutlookInbox.Tests.ps1'
                './Tests/Unit/Get-PowerShellType.Tests.ps1'
                './Tests/Unit/Get-ServiceNowUserList.Tests.ps1'
                './Tests/Unit/Get-WMIActivityTrace.Tests.ps1'
                './Tests/Unit/Get-Weather.Tests.ps1'
                './Tests/Unit/Get-WindowsErrorCodeInfo.Tests.ps1'
                './Tests/Unit/Get-WiredLANProfile.Tests.ps1'
                './Tests/Unit/Initialize-SupportPath.Tests.ps1'
                './Tests/Unit/Install-PSWindowsUpdateModule-Package.Tests.ps1'
                './Tests/Unit/Invoke-OfficeLanguagePackDialog.Tests.ps1'
                './Tests/Unit/MsiTools.Tests.ps1'
                './Tests/Unit/New-MtrWallpaper.Tests.ps1'
                './Tests/Unit/OfficeC2R.Tests.ps1'
                './Tests/Unit/Read-XmlFile.Tests.ps1'
                './Tests/Unit/RemoteTarget.Tests.ps1'
                './Tests/Unit/Remove-WsusSetting.Tests.ps1'
                './Tests/Unit/Reset-AclInheritance.Tests.ps1'
                './Tests/Unit/Reset-Display.Tests.ps1'
                './Tests/Unit/Restart-DLO.Tests.ps1'
                './Tests/Unit/Search-WindowsIndex.Tests.ps1'
                './Tests/Unit/SearchableLog.Tests.ps1'
                './Tests/Unit/SecurityPosture.Tests.ps1'
                './Tests/Unit/SettingsBackup.Tests.ps1'
                './Tests/Unit/ConvertTo-TextCase.Tests.ps1'
                './Tests/Unit/Shortcut.Tests.ps1'
                './Tests/Unit/StorageHealth.Tests.ps1'
                './Tests/Unit/SupportPath.Tests.ps1'
                './Tests/Unit/Test-Command.Tests.ps1'
                './Tests/Unit/Test-DomainSecureChannel.Tests.ps1'
                './Tests/Unit/Test-JsonFile.Tests.ps1'
                './Tests/Unit/Test-SoapData.Tests.ps1'
                './Tests/Unit/Test-Threatpulse.Tests.ps1'
                './Tests/Unit/Test-VPNConnection.Tests.ps1'
                './Tests/Unit/Test-XmlFile.Tests.ps1'
                './Tests/Unit/Update-PSModule.Tests.ps1'
            )
        }
        @{
            Name = 'heavy'
            Paths = @(
                './Tests/ConfirmCannotAsk.Tests.ps1'
                './Tests/Modules.Tests.ps1'
                './Tests/PatternPolicy.Tests.ps1'
                './Tests/ReferenceDocs.Tests.ps1'
                './Tests/RemoteTargetFunctions.Tests.ps1'
                './Tests/RemoteTargetScripts.Tests.ps1'
                './Tests/Repository.Tests.ps1'
                './Tests/Smoke.Tests.ps1'
                './Tests/Unit/Invoke-HardeningKittyAudit.Tests.ps1'
                './Tests/Unit/Invoke-PowerStigAudit.Tests.ps1'
                './Tests/Unit/PathRepair.Tests.ps1'
                './Tests/Unit/Remove-TableauDesktop.Tests.ps1'
                './Tests/Unit/Set-BaselineSettings.Tests.ps1'
                './Tests/Unit/Set-DisaStigSettings.Tests.ps1'
            )
        }
    )
}
