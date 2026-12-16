# Get-ChromeExtension

<!-- Generated from the comment-based help in Modules/ChromeProfile/Public/Get-ChromeExtension.ps1. Edit the help there, not this page. -->

Outputs the manifest of every Chrome extension in each user's Default Chrome profile.

Module: [ChromeProfile](index.md). Source: [`Modules/ChromeProfile/Public/Get-ChromeExtension.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/ChromeProfile/Public/Get-ChromeExtension.ps1)

## Description

For each user folder under the user profile root (by default \$env:SystemDrive\\Users), reads every &lt;User&gt;\\AppData\\Local\\Google\\Chrome\\User Data\\Default\\Extensions\\&lt;ExtensionId&gt;\\&lt;Version&gt;\\manifest.json and outputs it as an object from ConvertFrom-Json, with all of the manifest's properties (for example name, version and permissions) plus two added ones: User (the user folder name) and Path (the full path of manifest.json). Only the Default profile is searched. Read-only.

Folders the current account cannot read, and users without Chrome, are skipped silently. A manifest that cannot be read or is not valid JSON writes a non-terminating error and the next one is read. A missing user profile root writes a non-terminating error and outputs nothing.

Formerly Scripts/Application/Get-ChromeExtension.ps1 (removed; no deployment tool used that path). That script did not output User and Path.

## Syntax

```powershell
Get-ChromeExtension [[-UserProfileRoot] <string>] [<CommonParameters>]
```

## Parameters

### -UserProfileRoot

Folder that holds the user profile folders. Defaults to \$env:SystemDrive\\Users.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Get-ChromeExtension | Select-Object User, name, version, Path
```

Lists every installed extension version with the user it belongs to.

### Example 2

```powershell
Get-ChromeExtension -UserProfileRoot 'D:\Users' | Where-Object User -eq 'alice'
```

Outputs the extension manifests of one user whose profile is on drive D.

## Notes

Run as administrator (or Local System) to read other users' profile folders; without it, only folders the current account can read are returned. Part of the ChromeProfile module.
