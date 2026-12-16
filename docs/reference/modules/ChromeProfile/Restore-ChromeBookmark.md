# Restore-ChromeBookmark

<!-- Generated from the comment-based help in Modules/ChromeProfile/Public/Restore-ChromeBookmark.ps1. Edit the help there, not this page. -->

Restores a Chrome profile's Bookmarks file from a backup folder.

Module: [ChromeProfile](index.md). Source: [`Modules/ChromeProfile/Public/Restore-ChromeBookmark.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/ChromeProfile/Public/Restore-ChromeBookmark.ps1)

Aliases: `Restore-ChromeBookmarks`.

## Description

Copies &lt;Path&gt;\\Chrome-Bookmarks (written by Backup-ChromeBookmark) over the Bookmarks file of a Chrome profile (by default the current user's Default profile, \$env:LOCALAPPDATA\\Google\\Chrome\\User Data\\Default), replacing it. Outputs the restored Bookmarks file (a FileInfo object).

A missing backup copy, a missing profile folder, or a failed copy writes a non-terminating error, changes nothing and outputs nothing.

Formerly Scripts/Backup/Restore-ChromeBookmarks.ps1 (removed; no deployment tool used that path); that name is kept as an alias. The script's -BackupPath, which defaulted to an organization-specific folder, is now the mandatory -Path (BackupPath is kept as a parameter alias).

## Syntax

```powershell
Restore-ChromeBookmark [-Path] <string> [[-ProfilePath] <string>] [<CommonParameters>]
```

## Parameters

### -Path

Folder that holds the Chrome-Bookmarks copy.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No
- Aliases: `BackupPath`

### -ProfilePath

The Chrome profile folder whose Bookmarks file is replaced. Defaults to the current user's Default profile. The folder must exist.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Restore-ChromeBookmark -Path 'D:\Backups'
```

Restores the Default profile's bookmarks from D:\\Backups\\Chrome-Bookmarks.

### Example 2

```powershell
Restore-ChromeBookmark -Path 'D:\Backups' -ProfilePath "$env:LOCALAPPDATA\Google\Chrome\User Data\Profile 1"
```

Restores the "Profile 1" bookmarks.

## Notes

Run as the user whose bookmarks are restored, with Chrome closed (Chrome rewrites the file on exit). No admin rights needed. Part of the ChromeProfile module.
