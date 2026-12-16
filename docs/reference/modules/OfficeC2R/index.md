# OfficeC2R

<!-- Generated from the comment-based help in Modules/OfficeC2R/OfficeC2R.psd1. Edit the help there, not this page. -->

Office Click-to-Run queries and channel switching: the update channel, the installed version and bitness, the bitness of the PowerShell process, and switching the update channel.

Manifest: [`Modules/OfficeC2R/OfficeC2R.psd1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/OfficeC2R/OfficeC2R.psd1). Version 0.1.0, PowerShell 7.0 or later, editions: Core.

## Commands

| Command | Synopsis |
| --- | --- |
| [Get-Bitness](Get-Bitness.md) | Reports whether the current PowerShell process is 32-bit or 64-bit. |
| [Get-OfficeC2RBitness](Get-OfficeC2RBitness.md) | Outputs whether the installed Office Click-to-Run is 32-bit or 64-bit. |
| [Get-OfficeC2RChannel](Get-OfficeC2RChannel.md) | Outputs the Microsoft 365 Apps (Office Click-to-Run) update channel name. |
| [Get-OfficeC2RVersion](Get-OfficeC2RVersion.md) | Looks up the installed Office Click-to-Run build in Microsoft's Office release feed. |
| [Set-OfficeC2RChannel](Set-OfficeC2RChannel.md) | Switches Office Click-to-Run to another update channel and forces an update. |

## Aliases

| Alias | Command |
| --- | --- |
| `Get-OfficeClickToRunBitness` | [Get-OfficeC2RBitness](Get-OfficeC2RBitness.md) |
| `Get-Office365Channel` | [Get-OfficeC2RChannel](Get-OfficeC2RChannel.md) |
