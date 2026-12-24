# Reference

<!-- Generated from the comment-based help in the source. Edit the help there, not this page. -->

One page per script and per exported module function, generated from the comment-based help in the source. To change a page, edit the help and regenerate the pages.

## Scripts

| Script | Category {: data-filter-column="Category" } | Synopsis |
| --- | --- | --- |
| [Get-AllWorkstationsOUs](scripts/ActiveDirectory/Get-AllWorkstationsOUs.md) | ActiveDirectory | Exports stale enabled Windows workstation computer accounts and their OUs to a CSV file. |
| [Get-GPProcessingTime](scripts/ActiveDirectory/Get-GPProcessingTime.md) | ActiveDirectory | Defines Get-GPProcessingTime. |
| [Get-LastComputerPolicyRefresh](scripts/ActiveDirectory/Get-LastComputerPolicyRefresh.md) | ActiveDirectory | Reports how long ago Group Policy last finished processing for this computer or remote computers. |
| [Remove-TableauDesktop](scripts/Application/Remove-TableauDesktop.md) | Application | Runs the Tableau Desktop uninstaller passed as the first argument, silently, on this computer or on remote computers. |
| [Test-Threatpulse](scripts/Development/Test-Threatpulse.md) | Development | Tests whether web traffic is going through the Symantec (Broadcom) WSS/ThreatPulse proxy. |
| [Get-WiredLANProfile](scripts/FileSystem/Get-WiredLANProfile.md) | FileSystem | Outputs the 802.1X settings of the first wired LAN profile and the dot3svc status. |
| [Read-XmlFile](scripts/FileSystem/Read-XmlFile.md) | FileSystem | Defines the Read-XmlFile function, which loads a file as an \[xml\] document. |
| [Test-JsonFile](scripts/FileSystem/Test-JsonFile.md) | FileSystem | Defines Test-JsonFile, a function that tests whether a file contains valid JSON content. |
| [Test-XmlFile](scripts/FileSystem/Test-XmlFile.md) | FileSystem | Tests whether a file contains valid XML content. |
| [ConvertTo-TextCase](scripts/General/ConvertTo-TextCase.md) | General | Defines ConvertTo-TextCase, which converts text to a chosen case, and Set-ProperCase. |
| [DSQuery Shortcut](scripts/General/DSQuery-Shortcut.md) | General | Creates "Manage Distribution Lists" shortcuts that open the Active Directory Find dialog. |
| [Get-COMObject](scripts/General/Get-COMObject.md) | General | Lists the COM ProgIDs registered on the computer. |
| [Get-IndexedItem](scripts/General/Get-IndexedItem.md) | General | Defines Get-IndexedItem. |
| [Get-ServiceNowUserList](scripts/General/Get-ServiceNowUserList.md) | General | Prompts for domain credentials, checks them against Active Directory, and returns every ServiceNow user record. |
| [Get-Weather](scripts/General/Get-Weather.md) | General | Defines Get-Weather, which returns the current weather for a postal code from OpenWeatherMap. |
| [Get-WindowsErrorCodeInfo](scripts/General/Get-WindowsErrorCodeInfo.md) | General | Defines Get-WindowsErrorCodeInfo, which looks up Windows error codes in a downloaded JSON list. |
| [Initialize-SupportPath](scripts/General/Initialize-SupportPath.md) | General | Creates the support folder and its compressed logs folder and publishes both as machine environment variables. |
| [New-MtrWallpaper](scripts/General/New-MtrWallpaper.md) | General | Sets a random custom wallpaper on a Microsoft Teams Room (MTR) system by running New-MtrWallpaper once against the default LocalState folder, on this computer or on remote computers. |
| [Restart-DLO](scripts/General/Restart-DLO.md) | General | Restarts the DLO (Desktop and Laptop Option) backup client and clears the current user's DLO settings. |
| [Search-WindowsIndex](scripts/General/Search-WindowsIndex.md) | General | Defines the Search-WindowsIndex function, which finds files through the Windows Search index. |
| [Test-VPNConnection](scripts/General/Test-VPNConnection.md) | General | Defines Test-VPNConnection, a function that checks for an active VPN connection on this computer or on remote targets. |
| [Disable-NetBiosOverTcpIp](scripts/Network/Disable-NetBiosOverTcpIp.md) | Network | Disables NetBIOS over TCP/IP on every IP-enabled network adapter of this computer or of remote computers. |
| [Enable-NtpClient](scripts/Network/Enable-NtpClient.md) | Network | Points the Windows Time service at time.windows.com, sets a 15-minute poll interval, and sets the service to start automatically. |
| [Enable-TimeZoneUpdate](scripts/Network/Enable-TimeZoneUpdate.md) | Network | If the tzautoupdate service is not already set to Automatic, sets it to Automatic, allows location access if it is denied, and starts the service. |
| [Find-WMIPigs](scripts/Network/Find-WMIPigs.md) | Network | Records WMI activity for a configurable number of seconds, matches it to the processes that made each call, and writes the result to a CSV file, a JSON file and the pipeline. |
| [Get-CrestronAPIData](scripts/Network/Get-CrestronAPIData.md) | Network | Reads account, device, group and device status data from the Crestron XiO Cloud API. |
| [Get-DeviceLocationReport](scripts/Network/Get-DeviceLocationReport.md) | Network | Reports the computer's approximate street address, coordinates and public IP address as one pipe-delimited line. |
| [Get-DuplicateIpComputer](scripts/Network/Get-DuplicateIpComputer.md) | Network | Lists Active Directory computers whose DNS name resolves to the same IPv4 address as another computer. |
| [Get-TimeZoneConfiguration](scripts/Network/Get-TimeZoneConfiguration.md) | Network | Reports the automatic time zone and NTP settings of this or remote computers as one pipe-delimited line. |
| [Test-DomainSecureChannel](scripts/Network/Test-DomainSecureChannel.md) | Network | Tests the computer's secure channel to its domain when domain controller SRV records resolve. |
| [Get-OutlookInbox](scripts/Office/Get-OutlookInbox.md) | Office | Defines Search-Office2016, which searches indexed Outlook items through Windows Search. |
| [Get-PowerShellType](scripts/Office/Get-PowerShellType.md) | Office | Defines Get-PowerShellType, which reports the PowerShell edition and platform in use. |
| [Invoke-OfficeLanguagePackDialog](scripts/Office/Invoke-OfficeLanguagePackDialog.md) | Office | Shows a Windows Forms dialog that adds or removes an Office 365 language pack. |
| [Test-Command](scripts/Office/Test-Command.md) | Office | Defines Test-Command, which reports whether a command is available in the session. |
| [Test-SoapData](scripts/Office/Test-SoapData.md) | Office | Defines Test-SoapData, which checks that a web response contains a SOAP envelope body. |
| [Get-LoadAvg](scripts/System/Get-LoadAvg.md) | System | Samples CPU load on a set of Active Directory computers and outputs an average per computer. |
| [Get-OSArchitecture](scripts/System/Get-OSArchitecture.md) | System | Reports whether the operating system of this computer, or of remote computers, is 64-bit or 32-bit. |
| [Get-WMIActivityTrace](scripts/System/Get-WMIActivityTrace.md) | System | Captures WMI activity for 3 minutes and reports which processes ran which WMI operations. |
| [Install-PSWindowsUpdateModule-Package](scripts/System/Install-PSWindowsUpdateModule-Package.md) | System | Installs the PSWindowsUpdate module from the PowerShell Gallery if it is not already installed. |
| [Invoke-HardeningKittyAudit](scripts/System/Invoke-HardeningKittyAudit.md) | System | Audits this Windows computer, or remote computers, against a CIS or Microsoft security baseline with HardeningKitty and writes the shared result JSON plus an HTML report. |
| [Invoke-PowerStigAudit](scripts/System/Invoke-PowerStigAudit.md) | System | Audits the local computer, or remote computers over WinRM, against a DISA STIG with PowerSTIG and writes the shared audit JSON report. |
| [Remove-WsusSetting](scripts/System/Remove-WsusSetting.md) | System | Removes the Windows Update (WSUS) policy settings and restarts the Windows Update service. |
| [Reset-AclInheritance](scripts/System/Reset-AclInheritance.md) | System | Defines Reset-AclInheritance, a function that removes explicit ACEs and re-enables inheritance on this computer or on remote targets. |
| [Reset-Display](scripts/System/Reset-Display.md) | System | Disables and re-enables every monitor device to reset the displays. |
| [Set-BaselineSettings](scripts/System/Set-BaselineSettings.md) | System | Checks chosen CIS or Microsoft baseline settings against a saved audit result, and with -Apply backs up, applies and re-reads them on this computer with HardeningKitty 0.9.4. -Restore puts the values from that backup back. |
| [Set-DisaStigSettings](scripts/System/Set-DisaStigSettings.md) | System | Checks chosen DISA STIG registry rules against an audit report and compiles a reduced PowerSTIG configuration for them, on the local computer or over WinRM; with -Apply it applies and audits them again on the local computer only, and with -Restore it puts back the values recorded in a backup. |
| [Update-PSModule](scripts/System/Update-PSModule.md) | System | Defines Update-PSModule, a function that updates installed PowerShell Gallery modules and removes older versions, on this computer or on remote targets. |
| [Export-GPOAudit](scripts/Utilities/Export-GPOAudit.md) | Utilities | Exports an HTML report for every Group Policy Object in the domain. |

## Modules

| Command | Module {: data-filter-column="Module" } | Synopsis |
| --- | --- | --- |
| [Exit-AgentContract](modules/AgentContract/Exit-AgentContract.md) | [AgentContract](modules/AgentContract/index.md) | Stops an agent-callable script with one of the contract's failure kinds. |
| [Invoke-AgentContract](modules/AgentContract/Invoke-AgentContract.md) | [AgentContract](modules/AgentContract/index.md) | Runs an agent-callable script: checks its input, plans, and applies a plan only with its token. |
| [Export-BaselineAuditHtml](modules/BaselineAudit/Export-BaselineAuditHtml.md) | [BaselineAudit](modules/BaselineAudit/index.md) | Writes a self-contained HTML report for one shared baseline audit result file. |
| [Get-BaselineAuditSummary](modules/BaselineAudit/Get-BaselineAuditSummary.md) | [BaselineAudit](modules/BaselineAudit/index.md) | Summarises one shared baseline audit result file: counts by result and severity, the failed settings and the settings that were not read. |
| [Read-BaselineAuditResult](modules/BaselineAudit/Read-BaselineAuditResult.md) | [BaselineAudit](modules/BaselineAudit/index.md) | Reads one shared baseline audit result JSON file and validates it against schema version 1. |
| [Backup-ChromeBookmark](modules/ChromeProfile/Backup-ChromeBookmark.md) | [ChromeProfile](modules/ChromeProfile/index.md) | Copies a Chrome profile's Bookmarks file to a backup folder. |
| [Backup-ChromeProfile](modules/ChromeProfile/Backup-ChromeProfile.md) | [ChromeProfile](modules/ChromeProfile/index.md) | Backs up a Google Chrome profile folder to ChromeProfileBackup.zip. |
| [Get-ChromeExtension](modules/ChromeProfile/Get-ChromeExtension.md) | [ChromeProfile](modules/ChromeProfile/index.md) | Outputs the manifest of every Chrome extension in each user's Default Chrome profile. |
| [Restore-ChromeBookmark](modules/ChromeProfile/Restore-ChromeBookmark.md) | [ChromeProfile](modules/ChromeProfile/index.md) | Restores a Chrome profile's Bookmarks file from a backup folder. |
| [Restore-ChromeProfile](modules/ChromeProfile/Restore-ChromeProfile.md) | [ChromeProfile](modules/ChromeProfile/index.md) | Restores a missing Google Chrome profile folder from ChromeProfileBackup.zip. |
| [Get-StigAuditOperatingSystem](modules/DisaStig/Get-StigAuditOperatingSystem.md) | [DisaStig](modules/DisaStig/index.md) | Returns the operating system and domain facts that select the STIG. |
| [Get-StigDefinition](modules/DisaStig/Get-StigDefinition.md) | [DisaStig](modules/DisaStig/index.md) | Reads the PowerSTIG processed STIG data and XCCDF benchmark for one target. |
| [Get-StigMissingPrerequisite](modules/DisaStig/Get-StigMissingPrerequisite.md) | [DisaStig](modules/DisaStig/index.md) | Lists every missing prerequisite of the PowerSTIG audit. |
| [Get-StigPowerStigModuleBase](modules/DisaStig/Get-StigPowerStigModuleBase.md) | [DisaStig](modules/DisaStig/index.md) | Returns the folder of the PowerSTIG 4.30.0 copy under the machine module folder. |
| [Install-StigPrerequisite](modules/DisaStig/Install-StigPrerequisite.md) | [DisaStig](modules/DisaStig/index.md) | Installs PowerSTIG 4.30.0 and its required modules into the machine module folder. |
| [Invoke-StigMofCompile](modules/DisaStig/Invoke-StigMofCompile.md) | [DisaStig](modules/DisaStig/index.md) | Compiles the PowerSTIG baseline to a MOF file in a new temp folder. |
| [Resolve-StigAuditDomain](modules/DisaStig/Resolve-StigAuditDomain.md) | [DisaStig](modules/DisaStig/index.md) | Returns the domain and forest names to pass to PowerSTIG. |
| [Resolve-StigAuditTarget](modules/DisaStig/Resolve-StigAuditTarget.md) | [DisaStig](modules/DisaStig/index.md) | Maps operating system facts to the PowerSTIG technology, version and role. |
| [Select-StigRelease](modules/DisaStig/Select-StigRelease.md) | [DisaStig](modules/DisaStig/index.md) | Returns the newest PowerSTIG STIG version for a technology, version and role. |
| [Test-StigAuditHost](modules/DisaStig/Test-StigAuditHost.md) | [DisaStig](modules/DisaStig/index.md) | Throws unless the host is 64-bit Windows PowerShell 5.1 (Desktop edition). |
| [Format-MsiLog](modules/MsiTools/Format-MsiLog.md) | [MsiTools](modules/MsiTools/index.md) | Writes text to the console, coloring each line by its leading level word. |
| [Get-MsiFileInfo](modules/MsiTools/Get-MsiFileInfo.md) | [MsiTools](modules/MsiTools/index.md) | Extracts properties and metadata from MSI (Microsoft Installer) files. |
| [Get-Bitness](modules/OfficeC2R/Get-Bitness.md) | [OfficeC2R](modules/OfficeC2R/index.md) | Reports whether the current PowerShell process is 32-bit or 64-bit. |
| [Get-OfficeC2RBitness](modules/OfficeC2R/Get-OfficeC2RBitness.md) | [OfficeC2R](modules/OfficeC2R/index.md) | Outputs whether the installed Office Click-to-Run is 32-bit or 64-bit. |
| [Get-OfficeC2RChannel](modules/OfficeC2R/Get-OfficeC2RChannel.md) | [OfficeC2R](modules/OfficeC2R/index.md) | Outputs the Microsoft 365 Apps (Office Click-to-Run) update channel name. |
| [Get-OfficeC2RVersion](modules/OfficeC2R/Get-OfficeC2RVersion.md) | [OfficeC2R](modules/OfficeC2R/index.md) | Looks up the installed Office Click-to-Run build in Microsoft's Office release feed. |
| [Set-OfficeC2RChannel](modules/OfficeC2R/Set-OfficeC2RChannel.md) | [OfficeC2R](modules/OfficeC2R/index.md) | Switches Office Click-to-Run to another update channel and forces an update. |
| [Get-MalformedPathEntry](modules/PathRepair/Get-MalformedPathEntry.md) | [PathRepair](modules/PathRepair/index.md) | Reports malformed entries in the PATH environment variable of the current process. |
| [Repair-PathEntry](modules/PathRepair/Repair-PathEntry.md) | [PathRepair](modules/PathRepair/index.md) | Repairs malformed entries in the User PATH, locally or on a remote computer. |
| [Restore-PathFromBackup](modules/PathRepair/Restore-PathFromBackup.md) | [PathRepair](modules/PathRepair/index.md) | Restores the User PATH from the BADPATH backup variable. |
| [Invoke-ScriptOnTarget](modules/RemoteTarget/Invoke-ScriptOnTarget.md) | [RemoteTarget](modules/RemoteTarget/index.md) | Runs a script block on the local computer, or on remote computers over WinRM or SSH. |
| [Close-LogSession](modules/SearchableLog/Close-LogSession.md) | [SearchableLog](modules/SearchableLog/index.md) | Ends the current log session. |
| [Format-LogText](modules/SearchableLog/Format-LogText.md) | [SearchableLog](modules/SearchableLog/index.md) | Turns a message into one plain-ASCII line that grep, findstr and Ctrl\+F can find. |
| [Format-StatusMark](modules/SearchableLog/Format-StatusMark.md) | [SearchableLog](modules/SearchableLog/index.md) | Returns a status mark for a person at a console, or an ASCII word for a log or a pipe. |
| [Initialize-LogSession](modules/SearchableLog/Initialize-LogSession.md) | [SearchableLog](modules/SearchableLog/index.md) | Starts a synchronous log session: one file, one minimum level, one source name. |
| [Write-Log](modules/SearchableLog/Write-Log.md) | [SearchableLog](modules/SearchableLog/index.md) | Writes one sanitized entry per message line to the session log and its stream. |
| [Get-BitLockerVolumeStatus](modules/SecurityPosture/Get-BitLockerVolumeStatus.md) | [SecurityPosture](modules/SecurityPosture/index.md) | Reports BitLocker status per volume, joined with the recovery information backed up to Active Directory. |
| [Get-DeviceGuardSecurityProperty](modules/SecurityPosture/Get-DeviceGuardSecurityProperty.md) | [SecurityPosture](modules/SecurityPosture/index.md) | Reports which Device Guard security properties are available or required on this computer. |
| [Get-DeviceGuardStatus](modules/SecurityPosture/Get-DeviceGuardStatus.md) | [SecurityPosture](modules/SecurityPosture/index.md) | Returns the names of the Device Guard available and required security properties. |
| [Get-SettingBackupState](modules/SettingsBackup/Get-SettingBackupState.md) | [SettingsBackup](modules/SettingsBackup/index.md) | Reads one recorded registry state from a row of a JSON backup and checks it. |
| [Get-SettingRegistryValue](modules/SettingsBackup/Get-SettingRegistryValue.md) | [SettingsBackup](modules/SettingsBackup/index.md) | Reads one registry value under HKEY\_LOCAL\_MACHINE with its exact kind and data. |
| [Get-SettingValueText](modules/SettingsBackup/Get-SettingValueText.md) | [SettingsBackup](modules/SettingsBackup/index.md) | Returns one text for the kind and data of a registry value, to compare two values. |
| [Restore-SettingRegistryValue](modules/SettingsBackup/Restore-SettingRegistryValue.md) | [SettingsBackup](modules/SettingsBackup/index.md) | Puts one recorded registry value back, or deletes a value that did not exist. |
| [Get-Shortcut](modules/Shortcut/Get-Shortcut.md) | [Shortcut](modules/Shortcut/index.md) | Reads Windows shortcut (.lnk) and Internet shortcut (.url) files. |
| [New-Shortcut](modules/Shortcut/New-Shortcut.md) | [Shortcut](modules/Shortcut/index.md) | Creates a Windows shortcut (.lnk) or an Internet shortcut (.url) file. |
| [Remove-Shortcut](modules/Shortcut/Remove-Shortcut.md) | [Shortcut](modules/Shortcut/index.md) | Deletes Windows shortcut (.lnk) and Internet shortcut (.url) files. |
| [Set-Shortcut](modules/Shortcut/Set-Shortcut.md) | [Shortcut](modules/Shortcut/index.md) | Changes Windows shortcut (.lnk) and Internet shortcut (.url) files. |
| [Enable-SystemDriveRestore](modules/StorageHealth/Enable-SystemDriveRestore.md) | [StorageHealth](modules/StorageHealth/index.md) | Turns on System Restore for the system drive and caps its shadow storage at 10 percent. |
| [Get-DriveHealth](modules/StorageHealth/Get-DriveHealth.md) | [StorageHealth](modules/StorageHealth/index.md) | Returns selected SMART health attributes for each disk, read from WMI or from smartctl. |
| [Get-LastShadowCopyDate](modules/StorageHealth/Get-LastShadowCopyDate.md) | [StorageHealth](modules/StorageHealth/index.md) | Returns the creation date of the newest Volume Shadow Copy on the local computer. |
| [Get-ShadowStorageMaxSize](modules/StorageHealth/Get-ShadowStorageMaxSize.md) | [StorageHealth](modules/StorageHealth/index.md) | Returns the shadow storage maximum size of the system drive as a percentage and in GB. |
| [Get-SmartAttribute](modules/StorageHealth/Get-SmartAttribute.md) | [StorageHealth](modules/StorageHealth/index.md) | Returns the raw SMART attribute records of each disk that reports SMART data. |
| [Test-ShadowCopy](modules/StorageHealth/Test-ShadowCopy.md) | [StorageHealth](modules/StorageHealth/index.md) | Reports whether the local computer has at least one Volume Shadow Copy. |
| [Test-SSD](modules/StorageHealth/Test-SSD.md) | [StorageHealth](modules/StorageHealth/index.md) | Returns \$true when a physical disk is a solid state disk (SSD) and \$false when it is not; outputs nothing for a disk that it did not check or could not read. |
| [Resolve-SupportPath](modules/SupportPath/Resolve-SupportPath.md) | [SupportPath](modules/SupportPath/index.md) | Returns the folder a script should write its output to. |
