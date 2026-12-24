# Invoke-OfficeLanguagePackDialog

<!-- Generated from the comment-based help in Scripts/Office/Invoke-OfficeLanguagePackDialog.ps1. Edit the help there, not this page. -->

Shows a Windows Forms dialog that adds or removes an Office 365 language pack.

Script: [`Scripts/Office/Invoke-OfficeLanguagePackDialog.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Office/Invoke-OfficeLanguagePackDialog.ps1)

## Description

Hides the PowerShell console window and opens a dialog ("Office 365 Language Pack Installer") with a drop-down list of 21 language packs and one button.

The button text shows Add or Remove for the selected language, based on whether the uninstall registry key HKLM:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\O365ProPlusRetail - &lt;language&gt; exists. Clicking the button writes configure.xml to the current directory (overwriting any existing file) with an &lt;Add&gt; or &lt;Remove&gt; element for that LanguagePack, 64-bit edition, FORCEAPPSHUTDOWN\=TRUE and a full UI with the EULA accepted, then runs .\\setup.exe /configure ".\\configure.xml" from the current directory and waits for it to finish. When setup exits, the button text is refreshed from the registry again.

Running Office applications are closed by setup without saving work. The script writes no pipeline output of its own apart from the result of the call that hides the console window.

Supports -WhatIf and -Confirm: writing configure.xml and running setup.exe is one confirmed operation. The console window then stays visible, because the prompt and the -WhatIf message appear there.

## Syntax

```powershell
Invoke-OfficeLanguagePackDialog.ps1 [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Set-Location 'C:\ODT'; .\Invoke-OfficeLanguagePackDialog.ps1
```

Opens the dialog. C:\\ODT must contain the Office Deployment Tool setup.exe; the generated configure.xml is written there too.

## Notes

Requires Windows, an interactive desktop session, administrator rights (setup.exe changes the Office installation), the Office Deployment Tool setup.exe in the current directory, and internet access: setup downloads the language pack (the dialog says about 500 MB). Assumes 64-bit Office 365 ProPlus (O365ProPlusRetail) Click-to-Run.
