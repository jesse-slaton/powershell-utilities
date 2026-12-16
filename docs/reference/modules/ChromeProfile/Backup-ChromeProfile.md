# Backup-ChromeProfile

<!-- Generated from the comment-based help in Modules/ChromeProfile/Public/Backup-ChromeProfile.ps1. Edit the help there, not this page. -->

Backs up a Google Chrome profile folder to ChromeProfileBackup.zip.

Module: [ChromeProfile](index.md). Source: [`Modules/ChromeProfile/Public/Backup-ChromeProfile.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/ChromeProfile/Public/Backup-ChromeProfile.ps1)

## Description

Compresses the contents of a Chrome profile folder (by default the current user's Default profile, \$env:LOCALAPPDATA\\Google\\Chrome\\User Data\\Default) into ChromeProfileBackup.zip in the destination folder, which is created if missing. An existing ChromeProfileBackup.zip there is replaced only when the new backup succeeds; a failed backup leaves it as it was. The zip holds the profile's contents at its root, so Restore-ChromeProfile can extract it straight into a profile folder. Outputs the zip file (a FileInfo object).

A missing profile folder, or a failure to create the folder or the zip, writes a non-terminating error and outputs nothing. So does a folder whose only top-level item is a folder named ChromeProfileBackup: Restore-ChromeProfile would read that zip as the old backup script's layout and refuse it (a real Chrome profile always has files at its root). A profile folder with no files in it (at any depth) is refused the same way, so an emptied profile never replaces the last good backup. A -Destination or -ProfilePath on a provider other than the file system (Variable:\\, HKCU:\\) is an error and writes nothing. A folder named ChromeProfileBackup.zip in the destination is an error too.

Formerly Scripts/FileSystem/ChromeProfileBackup.ps1 (removed; no deployment tool used that path). That script copied the profile to a staging folder first and zipped the folder itself, so its zip could not be restored into the profile; the staging copy is gone.

## Syntax

```powershell
Backup-ChromeProfile [[-Destination] <string>] [[-ProfilePath] <string>] [<CommonParameters>]
```

## Parameters

### -Destination

Folder that receives ChromeProfileBackup.zip. Created if it does not exist. Defaults to \$env:USERPROFILE\\ChromeBackup.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -ProfilePath

The Chrome profile folder to back up. Defaults to the current user's Default profile.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Backup-ChromeProfile
```

Writes \$env:USERPROFILE\\ChromeBackup\\ChromeProfileBackup.zip from the Default profile.

### Example 2

```powershell
Backup-ChromeProfile -Destination 'D:\Backups' -ProfilePath "$env:LOCALAPPDATA\Google\Chrome\User Data\Profile 1"
```

Backs up the "Profile 1" profile to D:\\Backups\\ChromeProfileBackup.zip.

## Notes

Run as the user whose profile is backed up, with Chrome closed (Chrome locks some profile files while it runs, and those make the backup fail). No admin rights needed. A backup that is killed mid-write can leave a ChromeProfileBackup.partial-&lt;id&gt;.zip in the destination; it is never restored and is safe to delete once no backup is running. Hidden files and folders and empty folders at any depth are included (hidden ones are restored as ordinary, non-hidden items), and folder names with '\[' or '\]' are used literally. Part of the ChromeProfile module.
