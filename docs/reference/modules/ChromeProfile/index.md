# ChromeProfile

<!-- Generated from the comment-based help in Modules/ChromeProfile/ChromeProfile.psd1. Edit the help there, not this page. -->

Google Chrome profile helpers: back up and restore a profile or its bookmarks, and list the installed extensions.

Manifest: [`Modules/ChromeProfile/ChromeProfile.psd1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/ChromeProfile/ChromeProfile.psd1). Version 0.1.0, PowerShell 7.0 or later, editions: Core.

## Commands

| Command | Synopsis |
| --- | --- |
| [Backup-ChromeBookmark](Backup-ChromeBookmark.md) | Copies a Chrome profile's Bookmarks file to a backup folder. |
| [Backup-ChromeProfile](Backup-ChromeProfile.md) | Backs up a Google Chrome profile folder to ChromeProfileBackup.zip. |
| [Get-ChromeExtension](Get-ChromeExtension.md) | Outputs the manifest of every Chrome extension in each user's Default Chrome profile. |
| [Restore-ChromeBookmark](Restore-ChromeBookmark.md) | Restores a Chrome profile's Bookmarks file from a backup folder. |
| [Restore-ChromeProfile](Restore-ChromeProfile.md) | Restores a missing Google Chrome profile folder from ChromeProfileBackup.zip. |

## Aliases

| Alias | Command |
| --- | --- |
| `Backup-ChromeBookmarks` | [Backup-ChromeBookmark](Backup-ChromeBookmark.md) |
| `Restore-ChromeBookmarks` | [Restore-ChromeBookmark](Restore-ChromeBookmark.md) |
