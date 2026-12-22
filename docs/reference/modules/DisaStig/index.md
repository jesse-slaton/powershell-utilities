# DisaStig

<!-- Generated from the comment-based help in Modules/DisaStig/DisaStig.psd1. Edit the help there, not this page. -->

Shared PowerSTIG helpers for the DISA STIG audit: host and prerequisite checks, STIG selection, STIG definition reading and MOF compilation.

Manifest: [`Modules/DisaStig/DisaStig.psd1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/DisaStig/DisaStig.psd1). Version 0.1.0, PowerShell 5.1 or later, editions: Desktop.

## Commands

| Command | Synopsis |
| --- | --- |
| [Get-StigAuditOperatingSystem](Get-StigAuditOperatingSystem.md) | Returns the operating system and domain facts that select the STIG. |
| [Get-StigDefinition](Get-StigDefinition.md) | Reads the PowerSTIG processed STIG data and XCCDF benchmark for one target. |
| [Get-StigMissingPrerequisite](Get-StigMissingPrerequisite.md) | Lists every missing prerequisite of the PowerSTIG audit. |
| [Get-StigPowerStigModuleBase](Get-StigPowerStigModuleBase.md) | Returns the folder of the PowerSTIG 4.30.0 copy under the machine module folder. |
| [Install-StigPrerequisite](Install-StigPrerequisite.md) | Installs PowerSTIG 4.30.0 and its required modules into the machine module folder. |
| [Invoke-StigMofCompile](Invoke-StigMofCompile.md) | Compiles the PowerSTIG baseline to a MOF file in a new temp folder. |
| [Resolve-StigAuditDomain](Resolve-StigAuditDomain.md) | Returns the domain and forest names to pass to PowerSTIG. |
| [Resolve-StigAuditTarget](Resolve-StigAuditTarget.md) | Maps operating system facts to the PowerSTIG technology, version and role. |
| [Select-StigRelease](Select-StigRelease.md) | Returns the newest PowerSTIG STIG version for a technology, version and role. |
| [Test-StigAuditHost](Test-StigAuditHost.md) | Throws unless the host is 64-bit Windows PowerShell 5.1 (Desktop edition). |
