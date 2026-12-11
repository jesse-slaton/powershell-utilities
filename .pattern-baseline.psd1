# Findings that predate the pattern gate (#218), one count per file and rule. The gate
# fails on an error-level occurrence beyond that count (a new warning is reported but does
# not fail), on an entry that records more than the tree has, and on an entry added or
# increased over the base branch or an error-level finding replacing a baselined one at the
# same count (a warning replacement is reported but does not fail), so the baseline only
# shrinks. The comparison is skipped when no base ref resolves, for example in a shallow checkout
# without the base branch; pass -BaselineBase in that case. The rules and their defaults live in
# Tools/Test-ScriptPatterns.ps1.
@{
    'Analyze-HelpCoverage.ps1' = @{
        'literal-path' = 2
    }
    'Modules/ChromeProfile/ChromeProfile.psm1' = @{
        'silentlycontinue-comment' = 2
    }
    'Modules/ChromeProfile/Public/Backup-ChromeProfile.ps1' = @{
        'silentlycontinue-comment' = 1
    }
    'Modules/ChromeProfile/Public/Get-ChromeExtension.ps1' = @{
        'silentlycontinue-comment' = 2
    }
    'Modules/MsiTools/MsiTools.psm1' = @{
        'silentlycontinue-comment' = 2
    }
    'Modules/OfficeC2R/OfficeC2R.psm1' = @{
        'silentlycontinue-comment' = 2
    }
    'Modules/OfficeC2R/Public/Get-OfficeC2RVersion.ps1' = @{
        'web-timeout' = 1
    }
    'Modules/OfficeC2R/Public/Set-OfficeC2RChannel.ps1' = @{
        'shouldprocess-try' = 1
    }
    'Modules/PathRepair/PathRepair.psm1' = @{
        'silentlycontinue-comment' = 2
    }
    'Modules/PathRepair/Public/Restore-PathFromBackup.ps1' = @{
        'shouldprocess-try' = 1
    }
    'Modules/SecurityPosture/SecurityPosture.psm1' = @{
        'silentlycontinue-comment' = 2
    }
    'Modules/StorageHealth/Private/ShadowCim.ps1' = @{
        'silentlycontinue-comment' = 1
    }
    'Modules/StorageHealth/Public/Enable-SystemDriveRestore.ps1' = @{
        'shouldprocess-try' = 1
    }
    'Modules/StorageHealth/Public/Get-DriveHealth.ps1' = @{
        'silentlycontinue-comment' = 2
    }
    'Modules/StorageHealth/Public/Test-SSD.ps1' = @{
        'shouldprocess-try' = 2
    }
    'Modules/StorageHealth/StorageHealth.psm1' = @{
        'silentlycontinue-comment' = 2
    }
    'Scripts/ActiveDirectory/Get-GPProcessingTime.ps1' = @{
        'silentlycontinue-comment' = 10
    }
    'Scripts/Application/RemoveTableauDesktop.ps1' = @{
        'silentlycontinue-comment' = 1
    }
    'Scripts/Development/Test-Threatpulse.ps1' = @{
        'web-timeout' = 1
    }
    'Scripts/FileSystem/Read-XmlFile.ps1' = @{
        'literal-path' = 2
    }
    'Scripts/FileSystem/Test-JsonFile.ps1' = @{
        'literal-path' = 2
    }
    'Scripts/FileSystem/Test-XmlFile.ps1' = @{
        'literal-path' = 1
    }
    'Scripts/General/CreateSupportPath.ps1' = @{
        'literal-path' = 2
    }
    'Scripts/General/DSQuery Shortcut.ps1' = @{
        'literal-path' = 1
    }
    'Scripts/General/Get-COMObject.ps1' = @{
        'literal-path' = 1
        'silentlycontinue-comment' = 1
    }
    'Scripts/General/get-indexedItem.ps1' = @{
        'silentlycontinue-comment' = 2
    }
    'Scripts/General/Get-Weather.ps1' = @{
        'web-timeout' = 1
    }
    'Scripts/General/Get-WindowsErrorCodeInfo.ps1' = @{
        'web-timeout' = 1
    }
    'Scripts/General/New-MtrWallpaper.ps1' = @{
        'literal-path' = 3
        'nested-confirm' = 3
        'silentlycontinue-comment' = 1
    }
    'Scripts/Network/CheckDomainTrust.ps1' = @{
        'silentlycontinue-comment' = 1
    }
    'Scripts/Network/Get-CrestronAPIData.ps1' = @{
        'web-timeout' = 4
    }
    'Scripts/Network/GetLocation.ps1' = @{
        'web-timeout' = 2
    }
    'Scripts/System/PSWindowsUpdateModule-Package.ps1' = @{
        'silentlycontinue-comment' = 2
    }
    'Scripts/System/RemoveWSUSSettings.ps1' = @{
        'silentlycontinue-comment' = 2
    }
    'Scripts/System/Reset-AclInheritance.ps1' = @{
        'shouldprocess-try' = 1
    }
    'Scripts/System/UpdatePSModules.ps1' = @{
        'silentlycontinue-comment' = 1
    }
    'Tests/Analyze-HelpCoverage.Tests.ps1' = @{
        'literal-path' = 1
    }
    'Tests/Install-TestDependencies.ps1' = @{
        'silentlycontinue-comment' = 1
    }
    'Tests/Modules.Tests.ps1' = @{
        'silentlycontinue-comment' = 6
    }
    'Tests/Repository.Tests.ps1' = @{
        'silentlycontinue-comment' = 2
    }
    'Tests/Standards.Tests.ps1' = @{
        'literal-path' = 1
    }
    'Tests/Test-PowerShellStandards.ps1' = @{
        'silentlycontinue-comment' = 1
    }
    'Tests/TestHelpers.psm1' = @{
        'silentlycontinue-comment' = 3
    }
    'Tests/TestHelpers.Tests.ps1' = @{
        'silentlycontinue-comment' = 2
    }
    'Tests/Unit/CheckDomainTrust.Tests.ps1' = @{
        'silentlycontinue-comment' = 2
    }
    'Tests/Unit/ChromeProfile.Tests.ps1' = @{
        'silentlycontinue-comment' = 25
    }
    'Tests/Unit/Get-OSArchitecture.Tests.ps1' = @{
        'silentlycontinue-comment' = 1
    }
    'Tests/Unit/MsiTools.Tests.ps1' = @{
        'literal-path' = 8
        'silentlycontinue-comment' = 9
    }
    'Tests/Unit/OfficeC2R.Tests.ps1' = @{
        'silentlycontinue-comment' = 13
    }
    'Tests/Unit/PathRepair.Tests.ps1' = @{
        'literal-path' = 1
        'silentlycontinue-comment' = 9
    }
    'Tests/Unit/SecurityPosture.Tests.ps1' = @{
        'silentlycontinue-comment' = 9
    }
    'Tests/Unit/StorageHealth.Tests.ps1' = @{
        'silentlycontinue-comment' = 6
        'test-child-stderr' = 2
    }
}
