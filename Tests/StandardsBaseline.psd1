# Violations that exist today, one entry per file and rule with the number of occurrences.
# Tests/Test-PowerShellStandards.ps1 fails on an occurrence beyond that number, and on an
# entry that records more than the tree has, so the baseline only shrinks.
#
# Rules: layout (2, 10) and output, aliases, errors, ShouldProcess (3, 6, 7, 8).
# The layout reformat in #152 took 1,437 violations to a handful; the entries from that
# part are the backtick pipelines in two legacy scripts and SecurityPosture.Tests.ps1,
# where reformatting mis-nests a pipeline.
@{
    'Analyze-HelpCoverage.ps1' = @{
        'MissingRequires' = 1
        'PositionalArgument' = 3
        'PSAvoidUsingWriteHost' = 8
        'ScriptShouldProcess' = 1
    }
    'Modules/ChromeProfile/ChromeProfile.psm1' = @{
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Modules/ChromeProfile/Private/ChromeBackupZip.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PSUseShouldProcessForStateChangingFunctions' = 1
    }
    'Modules/ChromeProfile/Private/ChromePaths.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 1
    }
    'Modules/ChromeProfile/Public/Backup-ChromeBookmark.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 2
    }
    'Modules/ChromeProfile/Public/Backup-ChromeProfile.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 2
        'SilentPreference' = 1
    }
    'Modules/ChromeProfile/Public/Get-ChromeExtension.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Modules/ChromeProfile/Public/Restore-ChromeBookmark.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 2
    }
    'Modules/ChromeProfile/Public/Restore-ChromeProfile.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 1
    }
    'Modules/MsiTools/MsiTools.psm1' = @{
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Modules/MsiTools/Private/MsiComHelpers.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/MsiTools/Public/Format-MsiLog.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PSAvoidUsingWriteHost' = 3
    }
    'Modules/MsiTools/Public/Get-MsiFileInfo.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/OfficeC2R/OfficeC2R.psm1' = @{
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Modules/OfficeC2R/Private/OfficeC2RRegistry.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/OfficeC2R/Private/ProcessInfo.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/OfficeC2R/Public/Get-Bitness.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/OfficeC2R/Public/Get-OfficeC2RBitness.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/OfficeC2R/Public/Get-OfficeC2RChannel.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/OfficeC2R/Public/Get-OfficeC2RVersion.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/OfficeC2R/Public/Set-OfficeC2RChannel.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/PathRepair/PathRepair.psm1' = @{
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Modules/PathRepair/Private/PathHelpers.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/PathRepair/Private/PathRepairCore.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/PathRepair/Public/Get-MalformedPathEntry.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/PathRepair/Public/Repair-PathEntry.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/PathRepair/Public/Restore-PathFromBackup.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/SecurityPosture/Private/BitLockerHelpers.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/SecurityPosture/Private/DeviceGuardHelpers.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/SecurityPosture/Public/Get-BitLockerVolumeStatus.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/SecurityPosture/Public/Get-DeviceGuardSecurityProperty.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/SecurityPosture/Public/Get-DeviceGuardStatus.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/SecurityPosture/SecurityPosture.psm1' = @{
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Modules/StorageHealth/Private/ShadowCim.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'SilentPreference' = 1
    }
    'Modules/StorageHealth/Private/SsdNativeMethods.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/StorageHealth/Private/StorageHealthHelpers.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/StorageHealth/Public/Enable-SystemDriveRestore.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/StorageHealth/Public/Get-DriveHealth.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'SilentPreference' = 2
    }
    'Modules/StorageHealth/Public/Get-LastShadowCopyDate.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/StorageHealth/Public/Get-ShadowStorageMaxSize.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/StorageHealth/Public/Get-SmartAttribute.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/StorageHealth/Public/Test-ShadowCopy.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/StorageHealth/Public/Test-SSD.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Modules/StorageHealth/StorageHealth.psm1' = @{
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Scripts/ActiveDirectory/Get-AllWorkstationsOUs.ps1' = @{
        'MissingCmdletBinding' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 1
    }
    'Scripts/ActiveDirectory/Get-GPProcessingTime.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 1
        'PSAvoidUsingCmdletAliases' = 7
        'SilentPreference' = 12
    }
    'Scripts/ActiveDirectory/GetLastComputerPolicyRefresh.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/Application/RemoveTableauDesktop.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PSAvoidUsingWriteHost' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 1
    }
    'Scripts/Development/Test-Threatpulse.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/FileSystem/Get-WiredLANProfile.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/FileSystem/Read-XmlFile.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/FileSystem/Test-JsonFile.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/FileSystem/Test-XmlFile.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/General/Create-BulkSNIncidents.ps1' = @{
        'MissingCmdletBinding' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 3
        'ScriptShouldProcess' = 1
    }
    'Scripts/General/CreateSupportPath.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/General/DSQuery Shortcut.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/General/Get-COMObject.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'SilentPreference' = 1
    }
    'Scripts/General/get-indexedItem.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'SilentPreference' = 2
    }
    'Scripts/General/Get-Weather.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/General/Get-WindowsErrorCodeInfo.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PSAvoidUsingCmdletAliases' = 1
    }
    'Scripts/General/New-MtrWallpaper.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 1
    }
    'Scripts/General/Restart-DLO.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/General/Search-WindowsIndex.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/General/Set-ProperCase.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PSUseShouldProcessForStateChangingFunctions' = 1
    }
    'Scripts/General/Test-VPNConnection.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PSAvoidUsingWriteHost' = 4
    }
    'Scripts/Network/CheckDomainTrust.ps1' = @{
        'MissingRequires' = 1
        'SilentPreference' = 1
    }
    'Scripts/Network/DisableNetBIOS.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/Network/EnableNTPClient.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/Network/EnableTimeZoneUpdate.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/Network/Find-WMIPigs.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PSAvoidUsingEmptyCatchBlock' = 1
        'PSAvoidUsingPositionalParameters' = 5
        'PSUseConsistentIndentation' = 2
        'ScriptShouldProcess' = 1
    }
    'Scripts/Network/Get-CrestronAPIData.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/Network/GetLocation.ps1' = @{
        'MissingRequires' = 1
    }
    'Scripts/Network/GetTZConfiguration.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/Network/multipleips.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/Office/ChangeOLP.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 8
        'ScriptShouldProcess' = 1
    }
    'Scripts/Office/Get-OutlookInbox.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/Office/Get-PowerShellType.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/Office/Test-Command.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/Office/Test-SoapData.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/System/Get-LoadAvg.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 1
    }
    'Scripts/System/Get-MalformedPathEntries-Sensor.ps1' = @{
        'MissingExit' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 1
    }
    'Scripts/System/Get-OSArchitecture.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/System/Get-WMIActivityTrace.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PSAvoidUsingEmptyCatchBlock' = 5
        'PSUseConsistentIndentation' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/System/PSWindowsUpdateModule-Package.ps1' = @{
        'MissingExit' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 2
    }
    'Scripts/System/RemoveWSUSSettings.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 2
    }
    'Scripts/System/Reset-AclInheritance.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Scripts/System/ResetDisplay.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PSAvoidUsingWriteHost' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/System/UpdatePSModules.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 1
        'PSAvoidUsingWriteHost' = 11
        'PSUseShouldProcessForStateChangingFunctions' = 1
        'SilentPreference' = 1
    }
    'Scripts/Utilities/GPOAudit.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
    }
    'Tests/Analyze-HelpCoverage.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 16
        'ScriptShouldProcess' = 1
    }
    'Tests/Encoding.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 2
    }
    'Tests/Install-TestDependencies.ps1' = @{
        'MissingRequires' = 1
        'PositionalArgument' = 2
        'PSAvoidUsingWriteHost' = 2
        'ScriptShouldProcess' = 1
        'SilentPreference' = 2
    }
    'Tests/Install-TestDependencies.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PositionalArgument' = 1
        'ScriptShouldProcess' = 1
    }
    'Tests/Modules.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 11
        'ScriptShouldProcess' = 1
        'SilentPreference' = 6
    }
    'Tests/Repository.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 12
        'ScriptShouldProcess' = 1
        'SilentPreference' = 2
    }
    'Tests/Smoke.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 1
    }
    'Tests/Standards.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 21
        'PSUseShouldProcessForStateChangingFunctions' = 1
        'ScriptShouldProcess' = 1
    }
    'Tests/Test-PowerShellStandards.ps1' = @{
        'PositionalArgument' = 5
        'ScriptShouldProcess' = 1
        'SilentPreference' = 1
    }
    'Tests/TestHelpers.psm1' = @{
        'PositionalArgument' = 3
        'PSUseShouldProcessForStateChangingFunctions' = 1
        'SilentPreference' = 3
    }
    'Tests/TestHelpers.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 10
        'ScriptShouldProcess' = 1
        'SilentPreference' = 2
    }
    'Tests/Unit/CheckDomainTrust.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 2
    }
    'Tests/Unit/ChromeProfile.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 145
        'PSUseShouldProcessForStateChangingFunctions' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 27
    }
    'Tests/Unit/Get-OSArchitecture.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 1
    }
    'Tests/Unit/GetLastComputerPolicyRefresh.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'PSUseShouldProcessForStateChangingFunctions' = 1
        'ScriptShouldProcess' = 1
    }
    'Tests/Unit/GetLocation.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
    }
    'Tests/Unit/MsiTools.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 20
        'PSAvoidUsingPositionalParameters' = 3
        'PSUseShouldProcessForStateChangingFunctions' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 9
    }
    'Tests/Unit/OfficeC2R.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 2
        'ScriptShouldProcess' = 1
        'SilentPreference' = 14
    }
    'Tests/Unit/PathRepair.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 19
        'PSUseShouldProcessForStateChangingFunctions' = 3
        'ScriptShouldProcess' = 1
        'SilentPreference' = 23
    }
    'Tests/Unit/PSWindowsUpdateModule-Package.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'ScriptShouldProcess' = 1
    }
    'Tests/Unit/SecurityPosture.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 4
        'PSUseConsistentIndentation' = 99
        'ScriptShouldProcess' = 1
        'SilentPreference' = 11
    }
    'Tests/Unit/StorageHealth.Tests.ps1' = @{
        'MissingParamBlock' = 1
        'PositionalArgument' = 10
        'PSUseShouldProcessForStateChangingFunctions' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 6
    }
}
