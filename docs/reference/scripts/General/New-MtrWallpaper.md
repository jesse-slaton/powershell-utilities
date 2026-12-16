# New-MtrWallpaper

<!-- Generated from the comment-based help in Scripts/General/New-MtrWallpaper.ps1. Edit the help there, not this page. -->

Sets a random custom wallpaper on a Microsoft Teams Room (MTR) system by running New-MtrWallpaper once against the default LocalState folder.

Script: [`Scripts/General/New-MtrWallpaper.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/New-MtrWallpaper.ps1)

## Description

Defines New-MtrWallpaper and then calls it with no arguments, so running (or dot-sourcing) the script acts straight away on the LocalState folder of the Skype account's Microsoft.SkypeRoomSystem package (the ThisRoot default). In that folder it deletes any existing wallpaper.jpg and SkypeSettings.xml, picks a random .jpg from the Wallpapers subfolder, copies it to wallpaper.jpg and writes a SkypeSettings.xml that selects the Custom theme with that image. If Wallpapers holds no .jpg, the two files are still deleted and nothing new is written. The script writes no output.

## Syntax

```powershell
New-MtrWallpaper.ps1 [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Examples

### Example 1

```powershell
.\New-MtrWallpaper.ps1
```

Replaces the wallpaper files in the default LocalState folder; the MTR app applies the new theme at its next restart.

## Notes

Changes files on the MTR system: run it on the MTR itself as the Skype account or an administrator (write access to the LocalState folder is required). Images in Wallpapers must be exactly 3840x1080. To target another folder, paste the function into a session and call New-MtrWallpaper -ThisRoot &lt;folder&gt;; dot-sourcing the script first runs it against the default folder.
