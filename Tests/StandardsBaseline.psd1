# Violations that exist today, one entry per file and rule with the number of occurrences.
# Tests/Test-PowerShellStandards.ps1 fails on an occurrence beyond that number, and on an
# entry that records more than the tree has, so the baseline only shrinks.
#
# Rules: layout (2, 10, 12), output, aliases, errors, ShouldProcess and header (3, 6, 7, 8),
# legacy APIs, module management and branching (4, 5, 13), file names, strict mode and
# casing (1, 9, 11). HelpGrade is rule 8: one occurrence per file whose comment-based help
# is graded below Complete, so a second such item in the same file still fails (#156).
# The layout reformat in #152 took 1,437 violations to a handful; the entries from that
# part are the backtick pipelines in two legacy scripts and SecurityPosture.Tests.ps1,
# where reformatting mis-nests a pipeline.
@{
    'Analyze-HelpCoverage.ps1' = @{
        'FileName' = 1
        'LocalCasing' = 1
        'PositionalArgument' = 3
        'PSAvoidUsingWriteHost' = 8
        'ScriptShouldProcess' = 1
    }
    'Modules/ChromeProfile/ChromeProfile.psm1' = @{
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Modules/ChromeProfile/Private/ChromeBackupZip.ps1' = @{
        'FileName' = 1
        'HelpGrade' = 4
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PSUseShouldProcessForStateChangingFunctions' = 1
    }
    'Modules/ChromeProfile/Private/ChromePaths.ps1' = @{
        'FileName' = 1
        'HelpGrade' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 1
    }
    'Modules/ChromeProfile/Public/Backup-ChromeBookmark.ps1' = @{
        'LocalCasing' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
    }
    'Modules/ChromeProfile/Public/Backup-ChromeProfile.ps1' = @{
        'LocalCasing' = 4
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
        'SilentPreference' = 1
    }
    'Modules/ChromeProfile/Public/Get-ChromeExtension.ps1' = @{
        'LocalCasing' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Modules/ChromeProfile/Public/Restore-ChromeBookmark.ps1' = @{
        'LocalCasing' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
    }
    'Modules/ChromeProfile/Public/Restore-ChromeProfile.ps1' = @{
        'LocalCasing' = 5
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 1
    }
    'Modules/MsiTools/MsiTools.psm1' = @{
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Modules/MsiTools/Private/MsiComHelpers.ps1' = @{
        'FileName' = 1
        'HelpGrade' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/MsiTools/Public/Format-MsiLog.ps1' = @{
        'KeywordCase' = 3
        'LocalCasing' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PSAvoidUsingWriteHost' = 3
    }
    'Modules/MsiTools/Public/Get-MsiFileInfo.ps1' = @{
        'KeywordCase' = 3
        'LocalCasing' = 26
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/OfficeC2R/OfficeC2R.psm1' = @{
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Modules/OfficeC2R/Private/OfficeC2RRegistry.ps1' = @{
        'FileName' = 1
        'HelpGrade' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/OfficeC2R/Private/ProcessInfo.ps1' = @{
        'FileName' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/OfficeC2R/Public/Get-Bitness.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/OfficeC2R/Public/Get-OfficeC2RBitness.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/OfficeC2R/Public/Get-OfficeC2RChannel.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/OfficeC2R/Public/Get-OfficeC2RVersion.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/OfficeC2R/Public/Set-OfficeC2RChannel.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/PathRepair/PathRepair.psm1' = @{
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Modules/PathRepair/Private/PathHelpers.ps1' = @{
        'FileName' = 1
        'HelpGrade' = 1
        'LocalCasing' = 3
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/PathRepair/Private/PathRepairCore.ps1' = @{
        'FileName' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/PathRepair/Public/Get-MalformedPathEntry.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/PathRepair/Public/Repair-PathEntry.ps1' = @{
        'LocalCasing' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/PathRepair/Public/Restore-PathFromBackup.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/SearchableLog/Private/LogState.ps1' = @{
        'FileName' = 1
        'MissingParamBlock' = 1
        'MissingStrictMode' = 1
    }
    'Modules/SearchableLog/Public/Close-LogSession.ps1' = @{
        'MissingParamBlock' = 1
        'MissingStrictMode' = 1
    }
    'Modules/SearchableLog/Public/Format-LogText.ps1' = @{
        'MissingParamBlock' = 1
        'MissingStrictMode' = 1
    }
    'Modules/SearchableLog/Public/Format-StatusMark.ps1' = @{
        'MissingParamBlock' = 1
        'MissingStrictMode' = 1
    }
    'Modules/SearchableLog/Public/Initialize-LogSession.ps1' = @{
        'MissingParamBlock' = 1
        'MissingStrictMode' = 1
    }
    'Modules/SearchableLog/Public/Write-Log.ps1' = @{
        'MissingParamBlock' = 1
        'MissingStrictMode' = 1
    }
    'Modules/SecurityPosture/Private/BitLockerHelpers.ps1' = @{
        'FileName' = 1
        'HelpGrade' = 3
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/SecurityPosture/Private/DeviceGuardHelpers.ps1' = @{
        'FileName' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/SecurityPosture/Public/Get-BitLockerVolumeStatus.ps1' = @{
        'LocalCasing' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/SecurityPosture/Public/Get-DeviceGuardSecurityProperty.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/SecurityPosture/Public/Get-DeviceGuardStatus.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/SecurityPosture/SecurityPosture.psm1' = @{
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Modules/StorageHealth/Private/ShadowCim.ps1' = @{
        'FileName' = 1
        'HelpGrade' = 2
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'SilentPreference' = 1
    }
    'Modules/StorageHealth/Private/SsdNativeMethods.ps1' = @{
        'FileName' = 1
        'HelpGrade' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/StorageHealth/Private/StorageHealthHelpers.ps1' = @{
        'FileName' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/StorageHealth/Public/Enable-SystemDriveRestore.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/StorageHealth/Public/Get-DriveHealth.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'SilentPreference' = 2
    }
    'Modules/StorageHealth/Public/Get-LastShadowCopyDate.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/StorageHealth/Public/Get-ShadowStorageMaxSize.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/StorageHealth/Public/Get-SmartAttribute.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/StorageHealth/Public/Test-ShadowCopy.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/StorageHealth/Public/Test-SSD.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Modules/StorageHealth/StorageHealth.psm1' = @{
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
        'SilentPreference' = 2
    }
    'Scripts/ActiveDirectory/Get-AllWorkstationsOUs.ps1' = @{
        'KeywordCase' = 1
        'LocalCasing' = 4
        'MissingCmdletBinding' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 1
    }
    'Scripts/ActiveDirectory/Get-GPProcessingTime.ps1' = @{
        'KeywordCase' = 12
        'LocalCasing' = 9
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 1
        'PSAvoidUsingCmdletAliases' = 7
        'SilentPreference' = 12
    }
    'Scripts/ActiveDirectory/GetLastComputerPolicyRefresh.ps1' = @{
        'FileName' = 1
        'LocalCasing' = 8
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'SwitchCaseFallthrough' = 2
    }
    'Scripts/Application/RemoveTableauDesktop.ps1' = @{
        'FileName' = 1
        'LocalCasing' = 3
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PSAvoidUsingWriteHost' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 1
        'SwitchCaseFallthrough' = 1
    }
    'Scripts/Development/Test-Threatpulse.ps1' = @{
        'KeywordCase' = 2
        'LocalCasing' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/FileSystem/Get-WiredLANProfile.ps1' = @{
        'KeywordCase' = 12
        'LocalCasing' = 3
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/FileSystem/Read-XmlFile.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/FileSystem/Test-JsonFile.ps1' = @{
        'LocalCasing' = 2
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/FileSystem/Test-XmlFile.ps1' = @{
        'LocalCasing' = 2
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/General/Create-BulkSNIncidents.ps1' = @{
        'FileName' = 1
        'LocalCasing' = 5
        'MissingCmdletBinding' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 3
        'ScriptShouldProcess' = 1
    }
    'Scripts/General/CreateSupportPath.ps1' = @{
        'FileName' = 1
        'KeywordCase' = 4
        'LocalCasing' = 7
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/General/DSQuery Shortcut.ps1' = @{
        'FileName' = 1
        'KeywordCase' = 5
        'LocalCasing' = 11
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/General/Get-COMObject.ps1' = @{
        'LocalCasing' = 2
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'SilentPreference' = 1
    }
    'Scripts/General/get-indexedItem.ps1' = @{
        'FileName' = 1
        'KeywordCase' = 3
        'LocalCasing' = 26
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'ParameterCasing' = 4
        'ParameterShadow' = 1
        'SilentPreference' = 2
    }
    'Scripts/General/Get-Weather.ps1' = @{
        'KeywordCase' = 4
        'LocalCasing' = 5
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'ParameterCasing' = 1
    }
    'Scripts/General/Get-WindowsErrorCodeInfo.ps1' = @{
        'KeywordCase' = 11
        'LocalCasing' = 3
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PSAvoidUsingCmdletAliases' = 1
    }
    'Scripts/General/New-MtrWallpaper.ps1' = @{
        'KeywordCase' = 1
        'LocalCasing' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 1
    }
    'Scripts/General/Restart-DLO.ps1' = @{
        'KeywordCase' = 3
        'LocalCasing' = 6
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/General/Search-WindowsIndex.ps1' = @{
        'KeywordCase' = 2
        'LocalCasing' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'ParameterShadow' = 2
    }
    'Scripts/General/Set-ProperCase.ps1' = @{
        'KeywordCase' = 1
        'LocalCasing' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PSUseShouldProcessForStateChangingFunctions' = 1
    }
    'Scripts/General/Test-VPNConnection.ps1' = @{
        'KeywordCase' = 35
        'LocalCasing' = 13
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PSAvoidUsingWriteHost' = 4
    }
    'Scripts/Network/CheckDomainTrust.ps1' = @{
        'FileName' = 1
        'LocalCasing' = 7
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'SilentPreference' = 1
    }
    'Scripts/Network/DisableNetBIOS.ps1' = @{
        'FileName' = 1
        'KeywordCase' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/Network/EnableNTPClient.ps1' = @{
        'FileName' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/Network/EnableTimeZoneUpdate.ps1' = @{
        'FileName' = 1
        'KeywordCase' = 2
        'LocalCasing' = 2
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/Network/Find-WMIPigs.ps1' = @{
        'KeywordCase' = 19
        'LocalCasing' = 31
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PSAvoidUsingEmptyCatchBlock' = 1
        'PSAvoidUsingPositionalParameters' = 5
        'PSUseConsistentIndentation' = 2
        'ScriptShouldProcess' = 1
    }
    'Scripts/Network/Get-CrestronAPIData.ps1' = @{
        'KeywordCase' = 1
        'LocalCasing' = 7
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/Network/GetLocation.ps1' = @{
        'FileName' = 1
        'HelpGrade' = 1
        'LocalCasing' = 14
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/Network/GetTZConfiguration.ps1' = @{
        'FileName' = 1
        'LocalCasing' = 7
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/Network/multipleips.ps1' = @{
        'FileName' = 1
        'LocalCasing' = 7
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/Office/ChangeOLP.ps1' = @{
        'FileName' = 1
        'LocalCasing' = 5
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 8
        'ScriptShouldProcess' = 1
    }
    'Scripts/Office/Get-OutlookInbox.ps1' = @{
        'KeywordCase' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/Office/Get-PowerShellType.ps1' = @{
        'LocalCasing' = 5
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'SwitchNoDefault' = 1
    }
    'Scripts/Office/Test-Command.ps1' = @{
        'LocalCasing' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/Office/Test-SoapData.ps1' = @{
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/System/Get-LoadAvg.ps1' = @{
        'KeywordCase' = 2
        'LocalCasing' = 10
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 1
    }
    'Scripts/System/Get-MalformedPathEntries-Sensor.ps1' = @{
        'MissingExit' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 1
    }
    'Scripts/System/Get-OSArchitecture.ps1' = @{
        'KeywordCase' = 4
        'LocalCasing' = 2
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/System/Get-WMIActivityTrace.ps1' = @{
        'KeywordCase' = 21
        'LocalCasing' = 26
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PowerShellGetV2' = 1
        'PSAvoidUsingEmptyCatchBlock' = 5
        'PSUseConsistentIndentation' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/System/PSWindowsUpdateModule-Package.ps1' = @{
        'FileName' = 1
        'LocalCasing' = 1
        'MissingExit' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PowerShellGetV2' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 2
        'TlsAssignment' = 1
    }
    'Scripts/System/RemoveWSUSSettings.ps1' = @{
        'FileName' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'ScriptShouldProcess' = 1
        'SilentPreference' = 2
    }
    'Scripts/System/Reset-AclInheritance.ps1' = @{
        'KeywordCase' = 1
        'LocalCasing' = 2
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Scripts/System/ResetDisplay.ps1' = @{
        'FileName' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PSAvoidUsingWriteHost' = 1
        'ScriptShouldProcess' = 1
    }
    'Scripts/System/UpdatePSModules.ps1' = @{
        'FileName' = 1
        'KeywordCase' = 1
        'LocalCasing' = 14
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 1
        'PowerShellGetV2' = 2
        'PSAvoidUsingWriteHost' = 11
        'PSUseShouldProcessForStateChangingFunctions' = 1
        'SilentPreference' = 1
    }
    'Scripts/Utilities/GPOAudit.ps1' = @{
        'FileName' = 1
        'LocalCasing' = 1
        'MissingParamBlock' = 1
        'MissingRequires' = 1
        'MissingStrictMode' = 1
    }
    'Tests/Analyze-HelpCoverage.Tests.ps1' = @{
        'LocalCasing' = 5
        'MissingStrictMode' = 1
        'PositionalArgument' = 16
    }
    'Tests/Encoding.Tests.ps1' = @{
        'LocalCasing' = 2
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
    }
    'Tests/Install-TestDependencies.ps1' = @{
        'LocalCasing' = 2
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
        'PowerShellGetV2' = 1
        'PSAvoidUsingWriteHost' = 2
        'SilentPreference' = 2
    }
    'Tests/Install-TestDependencies.Tests.ps1' = @{
        'MissingStrictMode' = 1
        'PositionalArgument' = 1
        'SwitchNoDefault' = 2
    }
    'Tests/Modules.Tests.ps1' = @{
        'LocalCasing' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 11
        'SilentPreference' = 6
    }
    'Tests/Repository.Tests.ps1' = @{
        'LocalCasing' = 33
        'MissingStrictMode' = 1
        'PositionalArgument' = 12
        'SilentPreference' = 2
    }
    'Tests/Smoke.Tests.ps1' = @{
        'LocalCasing' = 2
        'MissingStrictMode' = 1
        'PositionalArgument' = 1
    }
    'Tests/Standards.Tests.ps1' = @{
        'PositionalArgument' = 30
    }
    'Tests/Test-PowerShellStandards.ps1' = @{
        'PositionalArgument' = 1
        'SilentPreference' = 1
    }
    'Tests/TestHelpers.psm1' = @{
        'LocalCasing' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 3
        'SilentPreference' = 3
    }
    'Tests/TestHelpers.Tests.ps1' = @{
        'LocalCasing' = 1
        'MissingStrictMode' = 1
        'PositionalArgument' = 10
        'SilentPreference' = 2
    }
    'Tests/Unit/CheckDomainTrust.Tests.ps1' = @{
        'LocalCasing' = 10
        'MissingStrictMode' = 1
        'SilentPreference' = 2
    }
    'Tests/Unit/ChromeProfile.Tests.ps1' = @{
        'LocalCasing' = 2
        'MissingStrictMode' = 1
        'PositionalArgument' = 145
        'SilentPreference' = 27
    }
    'Tests/Unit/Get-OSArchitecture.Tests.ps1' = @{
        'MissingStrictMode' = 1
        'SilentPreference' = 1
    }
    'Tests/Unit/GetLastComputerPolicyRefresh.Tests.ps1' = @{
        'LocalCasing' = 7
        'MissingStrictMode' = 1
    }
    'Tests/Unit/GetLocation.Tests.ps1' = @{
        'LocalCasing' = 19
        'MissingStrictMode' = 1
    }
    'Tests/Unit/MsiTools.Tests.ps1' = @{
        'LocalCasing' = 2
        'MissingStrictMode' = 1
        'PositionalArgument' = 20
        'PSAvoidUsingPositionalParameters' = 3
        'SilentPreference' = 9
    }
    'Tests/Unit/OfficeC2R.Tests.ps1' = @{
        'LocalCasing' = 2
        'MissingStrictMode' = 1
        'PositionalArgument' = 2
        'SilentPreference' = 14
    }
    'Tests/Unit/PathRepair.Tests.ps1' = @{
        'LocalCasing' = 23
        'MissingStrictMode' = 1
        'PositionalArgument' = 19
        'SilentPreference' = 23
    }
    'Tests/Unit/PSWindowsUpdateModule-Package.Tests.ps1' = @{
        'LocalCasing' = 9
        'MissingStrictMode' = 1
        'TlsAssignment' = 4
    }
    'Tests/Unit/SecurityPosture.Tests.ps1' = @{
        'LocalCasing' = 4
        'MissingStrictMode' = 1
        'PositionalArgument' = 4
        'PSUseConsistentIndentation' = 99
        'SilentPreference' = 11
    }
    'Tests/Unit/StorageHealth.Tests.ps1' = @{
        'LocalCasing' = 4
        'MissingStrictMode' = 1
        'PositionalArgument' = 10
        'SilentPreference' = 6
    }
}
