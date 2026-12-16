# Backup-ChromeBookmark

<!-- Generated from the comment-based help in Modules/ChromeProfile/Public/Backup-ChromeBookmark.ps1. Edit the help there, not this page. -->

Copies a Chrome profile's Bookmarks file to a backup folder.

Module: [ChromeProfile](index.md). Source: [`Modules/ChromeProfile/Public/Backup-ChromeBookmark.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/ChromeProfile/Public/Backup-ChromeBookmark.ps1)

Aliases: `Backup-ChromeBookmarks`.

## Description

Copies the Bookmarks file of a Chrome profile (by default the current user's Default profile, \$env:LOCALAPPDATA\\Google\\Chrome\\User Data\\Default) to &lt;Destination&gt;\\Chrome-Bookmarks. The destination folder is created if missing and an existing Chrome-Bookmarks there is replaced. Outputs the copy (a FileInfo object).

A missing Bookmarks file, or a failed copy, writes a non-terminating error and outputs nothing.

Formerly Scripts/Backup/Backup-ChromeBookmarks.ps1 (removed; no deployment tool used that path); that name is kept as an alias. The script's -BackupPath, which defaulted to an organization-specific folder, is now the mandatory -Destination (BackupPath is kept as a parameter alias).

## Syntax

```powershell
Backup-ChromeBookmark [-Destination] <string> [[-ProfilePath] <string>] [<CommonParameters>]
```

## Parameters

### -Destination

Folder that receives the Chrome-Bookmarks copy. Created if it does not exist.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No
- Aliases: `BackupPath`

### -ProfilePath

The Chrome profile folder that holds the Bookmarks file. Defaults to the current user's Default profile.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Backup-ChromeBookmark -Destination 'D:\Backups'
```

Copies the Default profile's bookmarks to D:\\Backups\\Chrome-Bookmarks.

### Example 2

```powershell
Backup-ChromeBookmark -Destination '\\server\share\bookmarks' -ProfilePath "$env:LOCALAPPDATA\Google\Chrome\User Data\Profile 1"
```

Copies the "Profile 1" bookmarks to a network share.

## Notes

Run as the user whose bookmarks are backed up. No admin rights needed unless the destination requires them. Restore-ChromeBookmark copies the file back. Part of the ChromeProfile module.
