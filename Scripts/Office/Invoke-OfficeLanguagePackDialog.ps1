#Requires -Version 7.0

<#
.SYNOPSIS
    Shows a Windows Forms dialog that adds or removes an Office 365 language pack.

.DESCRIPTION
    Hides the PowerShell console window and opens a dialog ("Office 365 Language Pack
    Installer") with a drop-down list of 21 language packs and one button.

    The button text shows Add or Remove for the selected language, based on whether the
    uninstall registry key
    HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\O365ProPlusRetail - <language>
    exists. Clicking the button writes configure.xml to the current directory (overwriting
    any existing file) with an <Add> or <Remove> element for that LanguagePack, 64-bit
    edition, FORCEAPPSHUTDOWN=TRUE and a full UI with the EULA accepted, then runs
    .\setup.exe /configure ".\configure.xml" from the current directory and waits for it to
    finish. When setup exits, the button text is refreshed from the registry again.

    Running Office applications are closed by setup without saving work. The script
    writes no pipeline output of its own apart from the result of the call that hides
    the console window.

    Supports -WhatIf and -Confirm: writing configure.xml and running setup.exe is one
    confirmed operation. The console window then stays visible, because the prompt and the
    -WhatIf message appear there.

.EXAMPLE
    Set-Location 'C:\ODT'; .\Invoke-OfficeLanguagePackDialog.ps1

    Opens the dialog. C:\ODT must contain the Office Deployment Tool setup.exe; the
    generated configure.xml is written there too.

.NOTES
    Requires Windows, an interactive desktop session, administrator rights (setup.exe
    changes the Office installation), the Office Deployment Tool setup.exe in the current
    directory, and internet access: setup downloads the language pack (the dialog says
    about 500 MB). Assumes 64-bit Office 365 ProPlus (O365ProPlusRetail) Click-to-Run.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Office/Invoke-OfficeLanguagePackDialog/
#>

[CmdletBinding(SupportsShouldProcess)]
param()

Set-StrictMode -Version 3.0

function Get-OfficeLanguagePackAction {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Language
    )

    $uninstallKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall' + [System.IO.Path]::DirectorySeparatorChar + 'O365ProPlusRetail - ' + $Language
    if (Test-Path -LiteralPath $uninstallKey) { 'Remove' } else { 'Add' }
}
function ConvertTo-OfficeLanguagePackConfigurationXml {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Add', 'Remove')]
        [string]$Action,

        [Parameter(Mandatory)]
        [string]$Language
    )

    @"
<Configuration>
<$Action OfficeClientEdition="64">
<Product ID="LanguagePack">
<Language ID="$Language" />
</Product>
  <Property Name="FORCEAPPSHUTDOWN" Value="TRUE" />

</$Action>
     <Display Level="Full" AcceptEULA="True" />
</Configuration>
"@
}
function Invoke-OfficeLanguagePackSetup {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Language
    )

    $action = Get-OfficeLanguagePackAction -Language $Language
    $configurationXml = ConvertTo-OfficeLanguagePackConfigurationXml -Action $action -Language $Language
    $directory = (Get-Location).ProviderPath
    $configPath = Join-Path -Path $directory -ChildPath 'configure.xml'
    $setupPath = Join-Path -Path $directory -ChildPath 'setup.exe'

    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($configPath, "write configure.xml and run $setupPath /configure")
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
    if (-not $approved) { return }

    # pattern-ok: nested-confirm the write and setup run are gated by the ShouldProcess above
    $configurationXml | Out-File -LiteralPath $configPath -Encoding utf8 -Confirm:$false
    Start-Process -Wait -NoNewWindow -FilePath $setupPath -ArgumentList "/configure `"$configPath`"" -Confirm:$false
}
function Test-ConsoleNeeded {
    <#
    .SYNOPSIS
        Returns $true when -WhatIf or -Confirm will use the console, so it must stay visible.
    #>
    [CmdletBinding()]
    param()

    # Setup has the default Medium impact, so it prompts at Low and Medium.
    [bool]$WhatIfPreference -or $ConfirmPreference -in 'Low', 'Medium'
}
function Invoke-OfficeLanguagePackDialog {
    [CmdletBinding()]
    param()

    # Hide PowerShell Console window, unless a prompt or message will be shown there.
    if (-not (Test-ConsoleNeeded)) {
        Add-Type -Name Window -Namespace Console -MemberDefinition '
[DllImport("Kernel32.dll")]
public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")]
public static extern bool ShowWindow(IntPtr hWnd, Int32 nCmdShow);
'
        $consolePtr = [Console.Window]::GetConsoleWindow()
        [Console.Window]::ShowWindow($consolePtr, 0)
    }

    # Create main form.
    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $form = New-Object -TypeName system.Windows.Forms.Form
    $form.ClientSize = '600,400'
    $form.text = "Office 365 Language Pack Installer"
    $form.TopLevel = $true
    $form.startposition = 'centerscreen'
    $form.FormBorderStyle = 'Fixed3D'
    $form.Icon = [System.Drawing.SystemIcons]::WinLogo

    # Add combobox. Use array for datasource.
    $selectLanguage = New-Object -TypeName system.Windows.Forms.ComboBox
    $selectLanguage.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
    $selectLanguage.text = "Select Language"
    $selectLanguage.width = 280
    $selectLanguage.height = 20
    $items = [collections.arraylist]@(
        [pscustomobject]@{Name = 'Chinese Language Pack'; Value = 'zh-cn' }
        [pscustomobject]@{Name = 'Czech Language Pack'; Value = 'cs-cz' }
        [pscustomobject]@{Name = 'Danish Language Pack'; Value = 'da-dk' }
        [pscustomobject]@{Name = 'Estonian Language Pack'; Value = 'et-ee' }
        [pscustomobject]@{Name = 'Finish Language Pack'; Value = 'fi-fi' }
        [pscustomobject]@{Name = 'French Language Pack'; Value = 'fr-fr' }
        [pscustomobject]@{Name = 'German Language Pack'; Value = 'de-de' }
        [pscustomobject]@{Name = 'Greek Language Pack'; Value = 'el-gr' }
        [pscustomobject]@{Name = 'Hungarian Language Pack'; Value = 'hu-hu' }
        [pscustomobject]@{Name = 'Italian Language Pack'; Value = 'it-it' }
        [pscustomobject]@{Name = 'Korean Language Pack'; Value = 'ko-kr' }
        [pscustomobject]@{Name = 'Latvian Language Pack'; Value = 'lv-lv' }
        [pscustomobject]@{Name = 'Lithuanian Language Pack'; Value = 'lt-lt' }
        [pscustomobject]@{Name = 'Nederlands Language Pack'; Value = 'nl-nl' }
        [pscustomobject]@{Name = 'Norwegian Language Pack'; Value = 'nb-no' }
        [pscustomobject]@{Name = 'Polish Language Pack'; Value = 'pl-pl' }
        [pscustomobject]@{Name = 'Russian Language Pack'; Value = 'ru-ru' }
        [pscustomobject]@{Name = 'Slovak Language Pack'; Value = 'sk-sk' }
        [pscustomobject]@{Name = 'Spanish Language Pack'; Value = 'es-es' }
        [pscustomobject]@{Name = 'Swedish Language Pack'; Value = 'sv-se' }
        [pscustomobject]@{Name = 'Turkish Language Pack'; Value = 'tr-tr' }
    )
    $selectLanguage.DataSource = $items
    $selectLanguage.DisplayMember = 'Name'
    $selectLanguage.location = [System.Drawing.Point]::new(150, 40)
    $selectLanguage.Font = 'Microsoft Sans Serif,10'

    # Add button with click event. Export xml and overwrite if it already exists.
    # Start-Process with -Wait so that the forms window will not be selectable while installation is running.
    # use $this.Text to update the button once installation finishes.
    $close = New-Object -TypeName system.Windows.Forms.Button
    $close.text = "Install / Uninstall"
    $close.width = 120
    $close.height = 30
    $close.location = [System.Drawing.Point]::new(230, 80)
    $close.Font = 'Microsoft Sans Serif,10'
    $close.Add_Click({
            $option = $selectLanguage.SelectedItem.value
            try {
                Invoke-OfficeLanguagePackSetup -Language $option
            } catch {
                # An event handler cannot end the run, so keep the error and close the dialog.
                $dialogState.Error = $_
                $form.Close()
                return
            }
            $this.Text = Get-OfficeLanguagePackAction -Language $option
        }
    )

    # Update button text when a value in combobox is selected, based on installation status.
    $selectLanguageSelectedIndexChanged =
    { $option = $selectLanguage.SelectedItem.value
        $close.text = Get-OfficeLanguagePackAction -Language $option
    }
    $selectLanguage.add_SelectedIndexChanged($selectLanguageSelectedIndexChanged)

    # Add informational text for the user & hope they read it :)
    $textBox1 = New-Object -TypeName system.Windows.Forms.TextBox
    $textBox1.multiline = $true
    $textBox1.text = "Please close all running Office applications including Skype for Business!`
When the installer closes running applications, it will not save your work, so do it manually.`
This is an ONLINE installation, about 500MB will be downloaded from internet.`
If you require to install more than one language, please do it one by one.`
Editing and Display language defaults can be set at:`
Start -> Microsoft Office Tools -> Office Language preferences."
    $textBox1.width = 570
    $textBox1.height = 200
    $textBox1.location = [System.Drawing.Point]::new(15, 150)
    $textBox1.Font = 'Arial,11'
    $textBox1.TextAlign = 'Center'

    $label1 = New-Object -TypeName system.Windows.Forms.Label
    $label1.text = "Select language pack to Install."
    $label1.AutoSize = $true
    $label1.width = 25
    $label1.height = 10
    $label1.location = [System.Drawing.Point]::new(195, 12)
    $label1.Font = 'Microsoft Sans Serif,10'

    $form.controls.AddRange(@($selectLanguage, $close, $textBox1, $label1))

    # This is the same button update text user when selecting a value in combobox. But this one runs when the form loads so that the fisrst entry in the list is resolved.
    $form.Add_Load({
            $option = $selectLanguage.SelectedItem.value
            $close.text = Get-OfficeLanguagePackAction -Language $option
        })
    $dialogState = @{ Error = $null }
    [void]$form.ShowDialog()
    if ($dialogState.Error) {
        throw $dialogState.Error
    }
}

# In a try, so that a refusal in the function ends the run: outside a try, a throw does not
# stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
try { Invoke-OfficeLanguagePackDialog } catch { $PSCmdlet.ThrowTerminatingError($_) }
