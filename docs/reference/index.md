# Reference

<!-- Generated from the comment-based help in the source. Edit the help there, not this page. -->

One page per script and per exported module function, generated from the comment-based help in the source. To change a page, edit the help and regenerate the pages.

## Scripts

| Script | Category | Synopsis |
| --- | --- | --- |
| [Get-AllWorkstationsOUs](scripts/ActiveDirectory/Get-AllWorkstationsOUs.md) | ActiveDirectory | Exports stale enabled Windows workstation computer accounts and their OUs to a CSV file. |
| [Get-GPProcessingTime](scripts/ActiveDirectory/Get-GPProcessingTime.md) | ActiveDirectory | Defines Get-GPProcessingTime. |
| [GetLastComputerPolicyRefresh](scripts/ActiveDirectory/GetLastComputerPolicyRefresh.md) | ActiveDirectory | Reports how long ago Group Policy last finished processing for this computer or remote computers. |
| [RemoveTableauDesktop](scripts/Application/RemoveTableauDesktop.md) | Application | Runs the Tableau Desktop uninstaller passed as the first argument, silently, on this computer or on remote computers. |
| [Test-Threatpulse](scripts/Development/Test-Threatpulse.md) | Development | Tests whether web traffic is going through the Symantec (Broadcom) WSS/ThreatPulse proxy. |
| [Get-WiredLANProfile](scripts/FileSystem/Get-WiredLANProfile.md) | FileSystem | Outputs the 802.1X settings of the first wired LAN profile and the dot3svc status. |
| [Read-XmlFile](scripts/FileSystem/Read-XmlFile.md) | FileSystem | Defines the Read-XmlFile function, which loads a file as an \[xml\] document. |
| [Test-JsonFile](scripts/FileSystem/Test-JsonFile.md) | FileSystem | Defines Test-JsonFile, a function that tests whether a file contains valid JSON content. |
| [Test-XmlFile](scripts/FileSystem/Test-XmlFile.md) | FileSystem | Tests whether a file contains valid XML content. |
| [ConvertTo-TextCase](scripts/General/ConvertTo-TextCase.md) | General | Defines ConvertTo-TextCase, which converts text to a chosen case, and Set-ProperCase. |
| [CreateSupportPath](scripts/General/CreateSupportPath.md) | General | Creates the support folder and its compressed logs folder and publishes both as machine environment variables. |
| [DSQuery Shortcut](scripts/General/DSQuery-Shortcut.md) | General | Creates "Manage Distribution Lists" shortcuts that open the Active Directory Find dialog. |
| [Get-COMObject](scripts/General/Get-COMObject.md) | General | Defines Get-ComObject and stores the list of registered COM ProgIDs in \$ComObjects. |
| [Get-IndexedItem](scripts/General/Get-IndexedItem.md) | General | Defines Get-IndexedItem. |
| [Get-ServiceNowUserList](scripts/General/Get-ServiceNowUserList.md) | General | Prompts for domain credentials, checks them against Active Directory, and reads every ServiceNow user record into \$Users. |
| [Get-Weather](scripts/General/Get-Weather.md) | General | Defines Get-Weather, which returns the current weather for a postal code from OpenWeatherMap. |
| [Get-WindowsErrorCodeInfo](scripts/General/Get-WindowsErrorCodeInfo.md) | General | Defines Get-WindowsErrorCodeInfo, which looks up Windows error codes in a downloaded JSON list. |
| [New-MtrWallpaper](scripts/General/New-MtrWallpaper.md) | General | Sets a random custom wallpaper on a Microsoft Teams Room (MTR) system by running New-MtrWallpaper once against the default LocalState folder, on this computer or on remote computers. |
| [Restart-DLO](scripts/General/Restart-DLO.md) | General | Restarts the DLO (Desktop and Laptop Option) backup client and clears the current user's DLO settings. |
| [Search-WindowsIndex](scripts/General/Search-WindowsIndex.md) | General | Defines the Search-WindowsIndex function, which finds files through the Windows Search index. |
| [Test-VPNConnection](scripts/General/Test-VPNConnection.md) | General | Defines Test-VPNConnection, a function that checks for an active VPN connection on this computer or on remote targets. |
| [CheckDomainTrust](scripts/Network/CheckDomainTrust.md) | Network | Tests the computer's secure channel to its domain when domain controller SRV records resolve. |
| [DisableNetBIOS](scripts/Network/DisableNetBIOS.md) | Network | Disables NetBIOS over TCP/IP on every IP-enabled network adapter of this computer or of remote computers. |
| [EnableNTPClient](scripts/Network/EnableNTPClient.md) | Network | Points the Windows Time service at time.windows.com, sets a 15-minute poll interval, and sets the service to start automatically. |
| [EnableTimeZoneUpdate](scripts/Network/EnableTimeZoneUpdate.md) | Network | If the tzautoupdate service is not already set to Automatic, sets it to Automatic, allows location access if it is denied, and starts the service. |
| [Find-WMIPigs](scripts/Network/Find-WMIPigs.md) | Network | Records WMI activity for a configurable number of seconds, matches it to the processes that made each call, and writes the result to a CSV file, a JSON file and the pipeline. |
| [Get-CrestronAPIData](scripts/Network/Get-CrestronAPIData.md) | Network | Reads account, device, group and device status data from the Crestron XiO Cloud API into variables. |
| [GetLocation](scripts/Network/GetLocation.md) | Network | Reports the computer's approximate street address, coordinates and public IP address as one pipe-delimited line. |
| [GetTZConfiguration](scripts/Network/GetTZConfiguration.md) | Network | Reports the automatic time zone and NTP settings of this or remote computers as one pipe-delimited line. |
| [multipleips](scripts/Network/multipleips.md) | Network | Lists Active Directory computers whose DNS name resolves to the same IPv4 address as another computer. |
| [ChangeOLP](scripts/Office/ChangeOLP.md) | Office | Shows a Windows Forms dialog that adds or removes an Office 365 language pack. |
| [Get-OutlookInbox](scripts/Office/Get-OutlookInbox.md) | Office | Defines Search-Office2016, which searches indexed Outlook items through Windows Search. |
| [Get-PowerShellType](scripts/Office/Get-PowerShellType.md) | Office | Defines Get-PowerShellType, which reports the PowerShell edition and platform in use. |
| [Test-Command](scripts/Office/Test-Command.md) | Office | Defines Test-Command, which reports whether a command is available in the session. |
| [Test-SoapData](scripts/Office/Test-SoapData.md) | Office | Defines Test-SoapData, which checks that a web response contains a SOAP envelope body. |
| [Get-LoadAvg](scripts/System/Get-LoadAvg.md) | System | Samples CPU load on a set of Active Directory computers and outputs an average per computer. |
| [Get-OSArchitecture](scripts/System/Get-OSArchitecture.md) | System | Reports whether the operating system of this computer, or of remote computers, is 64-bit or 32-bit. |
| [Get-WMIActivityTrace](scripts/System/Get-WMIActivityTrace.md) | System | Captures WMI activity for 3 minutes and reports which processes ran which WMI operations. |
| [Invoke-HardeningKittyAudit](scripts/System/Invoke-HardeningKittyAudit.md) | System | Audits this Windows computer, or remote computers, against a CIS or Microsoft security baseline with HardeningKitty and writes the shared result JSON plus an HTML report. |
| [Invoke-PowerStigAudit](scripts/System/Invoke-PowerStigAudit.md) | System | Audits the local computer, or remote computers over WinRM, against a DISA STIG with PowerSTIG and writes the shared audit JSON report. |
| [PSWindowsUpdateModule-Package](scripts/System/PSWindowsUpdateModule-Package.md) | System | Installs the PSWindowsUpdate module from the PowerShell Gallery if it is not already installed. |
| [RemoveWSUSSettings](scripts/System/RemoveWSUSSettings.md) | System | Removes the Windows Update (WSUS) policy settings and restarts the Windows Update service. |
| [Reset-AclInheritance](scripts/System/Reset-AclInheritance.md) | System | Defines Reset-AclInheritance, a function that removes explicit ACEs and re-enables inheritance on this computer or on remote targets. |
| [ResetDisplay](scripts/System/ResetDisplay.md) | System | Disables and re-enables every monitor device to reset the displays. |
| [Set-DisaStigSettings](scripts/System/Set-DisaStigSettings.md) | System | Checks chosen DISA STIG registry rules against an audit report and compiles a reduced PowerSTIG configuration for them, on the local computer or on remote computers over WinRM. This release changes no settings. |
| [UpdatePSModules](scripts/System/UpdatePSModules.md) | System | Defines Update-Modules, a function that updates installed PowerShell Gallery modules and removes older versions, on this computer or on remote targets. |
| [GPOAudit](scripts/Utilities/GPOAudit.md) | Utilities | Exports an HTML report for every Group Policy Object in the domain. |

## Modules

| Module | Description |
| --- | --- |
| [BaselineAudit](modules/BaselineAudit/index.md) | Reads, summarises and renders the shared baseline audit result that the HardeningKitty and PowerSTIG audit scripts write. |
| [ChromeProfile](modules/ChromeProfile/index.md) | Google Chrome profile helpers: back up and restore a profile or its bookmarks, and list the installed extensions. |
| [DisaStig](modules/DisaStig/index.md) | Shared PowerSTIG helpers for the DISA STIG audit: host and prerequisite checks, STIG selection, STIG definition reading and MOF compilation. |
| [MsiTools](modules/MsiTools/index.md) | Windows Installer helpers: color an MSI log on the console and read the properties of an MSI file. |
| [OfficeC2R](modules/OfficeC2R/index.md) | Office Click-to-Run queries and channel switching: the update channel, the installed version and bitness, the bitness of the PowerShell process, and switching the update channel. |
| [PathRepair](modules/PathRepair/index.md) | PATH environment variable helpers: report and repair malformed PATH entries, and restore the User PATH from its BADPATH backup. |
| [RemoteTarget](modules/RemoteTarget/index.md) | Runs a script block on the local computer, or on remote computers over WinRM or SSH, with the target parameters of Invoke-Command, so every script offers the same -ComputerName, -HostName and -Session parameters. |
| [SearchableLog](modules/SearchableLog/index.md) | Synchronous single-file logger that writes plain-ASCII, one-line-per-entry logs, with a console status-mark helper. |
| [SecurityPosture](modules/SecurityPosture/index.md) | Security posture checks: BitLocker volume status with its Active Directory recovery backup, and Device Guard security properties and status. |
| [StorageHealth](modules/StorageHealth/index.md) | Disk, SMART, SSD and Volume Shadow Copy checks for the local computer. |
| [SupportPath](modules/SupportPath/index.md) | Picks the folder a script writes its output to: the script parameter, else the machine SUPPORT\_PATH or SUPPORT\_LOGS\_PATH variable that CreateSupportPath.ps1 sets, else the right temp folder. |
