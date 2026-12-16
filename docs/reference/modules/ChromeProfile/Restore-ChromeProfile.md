# Restore-ChromeProfile

<!-- Generated from the comment-based help in Modules/ChromeProfile/Public/Restore-ChromeProfile.ps1. Edit the help there, not this page. -->

Restores a missing Google Chrome profile folder from ChromeProfileBackup.zip.

Module: [ChromeProfile](index.md). Source: [`Modules/ChromeProfile/Public/Restore-ChromeProfile.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/ChromeProfile/Public/Restore-ChromeProfile.ps1)

## Description

Extracts ChromeProfileBackup.zip (written by Backup-ChromeProfile) from the backup folder into the profile folder (by default the current user's Default profile, \$env:LOCALAPPDATA\\Google\\Chrome\\User Data\\Default), then deletes the zip. Restores only when the profile folder does not exist: an existing profile is never overwritten. Outputs the restored profile folder (a DirectoryInfo object).

When the profile folder already exists, or the backup zip is missing, it writes a warning, changes nothing and outputs nothing. A zip in the old backup script's layout (see below) writes a non-terminating error, keeps the zip and creates nothing. The zip is extracted into a temporary sibling folder that is renamed into place, so a profile that appears during the restore (Chrome creates one when it starts) is never written to or deleted. A failed extraction removes only that temporary folder, keeps the zip and writes a non-terminating error.

Formerly Scripts/FileSystem/ChromeProfileRestore.ps1 (removed; no deployment tool used that path). A zip made by the old ChromeProfileBackup.ps1 holds everything under a ChromeProfileBackup folder; it is refused with an error and kept. To migrate one, extract it and copy the contents of its ChromeProfileBackup folder (or of ChromeProfileBackup\\Default, when present) into the profile folder by hand.

## Syntax

```powershell
Restore-ChromeProfile [[-Path] <string>] [[-ProfilePath] <string>] [<CommonParameters>]
```

## Parameters

### -Path

Folder that holds ChromeProfileBackup.zip. Defaults to \$env:USERPROFILE\\ChromeBackup.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -ProfilePath

The Chrome profile folder to restore. Defaults to the current user's Default profile.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Restore-ChromeProfile
```

Restores the Default profile from \$env:USERPROFILE\\ChromeBackup\\ChromeProfileBackup.zip if the profile is missing.

### Example 2

```powershell
Restore-ChromeProfile -Path 'D:\Backups' -ProfilePath "$env:LOCALAPPDATA\Google\Chrome\User Data\Profile 1"
```

Restores the "Profile 1" profile from D:\\Backups\\ChromeProfileBackup.zip.

## Notes

Run as the user whose profile is restored, with Chrome closed. No admin rights needed. Hidden files and folders and empty folders in the backup are restored (hidden ones come back as ordinary, non-hidden items), and folder names with '\[' or '\]' are used literally. A -Path or -ProfilePath on a provider other than the file system (Variable:\\, HKCU:\\) is an error and writes nothing. Part of the ChromeProfile module.
