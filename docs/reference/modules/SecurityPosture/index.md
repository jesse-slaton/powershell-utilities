# SecurityPosture

<!-- Generated from the comment-based help in Modules/SecurityPosture/SecurityPosture.psd1. Edit the help there, not this page. -->

Security posture checks: BitLocker volume status with its Active Directory recovery backup, and Device Guard security properties and status.

Manifest: [`Modules/SecurityPosture/SecurityPosture.psd1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SecurityPosture/SecurityPosture.psd1). Version 0.1.0, PowerShell 7.0 or later, editions: Core.

## Commands

| Command | Synopsis |
| --- | --- |
| [Get-BitLockerVolumeStatus](Get-BitLockerVolumeStatus.md) | Reports BitLocker status per volume, joined with the recovery information backed up to Active Directory. |
| [Get-DeviceGuardSecurityProperty](Get-DeviceGuardSecurityProperty.md) | Reports which Device Guard security properties are available or required on this computer. |
| [Get-DeviceGuardStatus](Get-DeviceGuardStatus.md) | Returns the names of the Device Guard available and required security properties. |
