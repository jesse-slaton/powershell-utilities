<#
.SYNOPSIS
    Sets a random custom wallpaper on a Microsoft Teams Room (MTR) system by running
    New-MtrWallpaper once against the default LocalState folder, on this computer or on
    remote computers.

.DESCRIPTION
    Defines New-MtrWallpaper and then calls it with no arguments, so running (or
    dot-sourcing) the script acts straight away on the LocalState folder of the Skype
    account's Microsoft.SkypeRoomSystem package (the ThisRoot default). In that folder it
    deletes any existing wallpaper.jpg and SkypeSettings.xml, picks a random .jpg from the
    Wallpapers subfolder, copies it to wallpaper.jpg and writes a SkypeSettings.xml that
    selects the Custom theme with that image. If Wallpapers holds no .jpg, the two files
    are still deleted and nothing new is written. If the image cannot be copied, the run
    ends with that error and no SkypeSettings.xml is written. The script writes no output.

    With no target parameter it runs on this computer and the default folder is the one
    on this computer. With -ComputerName, -HostName or -Session it runs the same function
    on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget), against the
    default folder on that target. A target that cannot be reached writes an error and
    the others still run.
    An error that would stop a local run is written as an error for that target;
    -ErrorAction Stop makes it stop the run. Errors from targets do not set the exit code.
    -WhatIf and -Confirm apply to each target: the preview or question names the target.

.PARAMETER ComputerName
    The computers to change over WinRM, or over SSH with -SSHTransport.

.PARAMETER Credential
    The account for the WinRM connection. Defaults to the current user.

.PARAMETER Port
    The port for the WinRM or SSH connection. Defaults to the transport's default port.

.PARAMETER UseSSL
    Connects over WinRM with HTTPS.

.PARAMETER ConfigurationName
    The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7,
    the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7, because
    this script needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

.PARAMETER HostName
    The computers to change over SSH. Each may be written user@host.

.PARAMETER SSHTransport
    With -ComputerName, connects over SSH instead of WinRM.

.PARAMETER UserName
    The account for the SSH connection. Defaults to the current user.

.PARAMETER KeyFilePath
    The private key file for the SSH connection.

.PARAMETER Subsystem
    The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

.PARAMETER Session
    Sessions you opened with New-PSSession. They are used as they are and left open.

.PARAMETER ThrottleLimit
    The most targets to connect to and run on at once. Defaults to 32.

.EXAMPLE
    .\New-MtrWallpaper.ps1

    Replaces the wallpaper files in the default LocalState folder; the MTR app applies the
    new theme at its next restart.

.EXAMPLE
    .\New-MtrWallpaper.ps1 -ComputerName MTR01, MTR02 -Credential (Get-Credential)

    Replaces the wallpaper files in the default LocalState folder on MTR01 and MTR02 over
    WinRM.

.EXAMPLE
    .\New-MtrWallpaper.ps1 -HostName admin@MTR01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf

    Shows what would change on MTR01, over SSH, and changes nothing. Needs PowerShell 7
    here and on MTR01.

.NOTES
    Changes files on the MTR system: run it on the MTR itself as the Skype account or an
    administrator (write access to the LocalState folder is required), or give a remote
    target; the default LocalState folder is the one on the machine the function runs on.
    Images in Wallpapers must be exactly 3840x1080. To target another folder, paste the
    function into a session and call New-MtrWallpaper -ThisRoot <folder>; dot-sourcing the
    script first runs it against the default folder, turns on strict mode in the session and
    leaves the script's parameters there as variables.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/New-MtrWallpaper/
#>

#Requires -Version 7.0
# The script entry point accepts -WhatIf/-Confirm too; the function inherits the preference.
[CmdletBinding(DefaultParameterSetName = 'Local', SupportsShouldProcess)]
param (
    [Parameter(Mandatory, ParameterSetName = 'ComputerName')]
    [Parameter(Mandatory, ParameterSetName = 'SSHComputerName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$ComputerName,

    [Parameter(ParameterSetName = 'ComputerName')]
    [pscredential]$Credential,

    [Parameter(ParameterSetName = 'ComputerName')]
    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateRange(1, 65535)]
    [int]$Port,

    [Parameter(ParameterSetName = 'ComputerName')]
    [switch]$UseSSL,

    [Parameter(ParameterSetName = 'ComputerName')]
    [ValidateNotNullOrEmpty()]
    [string]$ConfigurationName,

    [Parameter(Mandatory, ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$HostName,

    [Parameter(Mandatory, ParameterSetName = 'SSHComputerName')]
    [switch]$SSHTransport,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$UserName,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$KeyFilePath,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$Subsystem,

    [Parameter(Mandatory, ParameterSetName = 'Session')]
    [ValidateNotNullOrEmpty()]
    [System.Management.Automation.Runspaces.PSSession[]]$Session,

    [Parameter(ParameterSetName = 'ComputerName')]
    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [Parameter(ParameterSetName = 'Session')]
    [ValidateRange(1, 2147483647)]
    [int]$ThrottleLimit
)

Set-StrictMode -Version 3.0

# The comment-based help above describes this script, not the function below.
function New-MtrWallpaper {
    <#
        .SYNOPSIS
        Configure a new wallpaper for Microsoft Teams Room (MTR) System
        .DESCRIPTION
        Configure a new wallpaper for Microsoft Teams Room (MTR) System. This is done by randomly choosing a .jpg file from a folder of images. Wallpaper is then copied to the proper folder, and a corresponding XML file is also written. When the system reboots as part of its normal scheduled nightly maintenance, the new wallpaper is set for the 'Custom' theme in MTR.
        Any wallpaper.jpg and SkypeSettings.xml left in the folder are deleted first. If the Wallpapers subfolder holds no .jpg file, nothing new is written. The function returns no output. Running the script calls New-MtrWallpaper once with the default folder.
        .PARAMETER ThisRoot
        The MTR app LocalState folder on the machine the function runs on. It must contain a Wallpapers subfolder of .jpg images; wallpaper.jpg and SkypeSettings.xml are written here. Defaults to the LocalState folder of the Skype account's Microsoft.SkypeRoomSystem package.
        .EXAMPLE
        New-MtrWallpaper

        Picks image, copies to folder, and writes XML file
        .EXAMPLE
        New-MtrWallpaper -ThisRoot 'D:\MtrStaging\LocalState' -Verbose

        Uses a different LocalState folder and reports the chosen image on the verbose stream. Paste the function into the session first: dot-sourcing the script also runs New-MtrWallpaper against the default folder.
        .NOTES
        Requires Windows on a Microsoft Teams Room system, and write access to ThisRoot (run as the Skype account or an administrator). Images in Wallpapers must be exactly 3840x1080. The new theme applies at the next reboot (normally the nightly maintenance restart).
        .LINK
        https://www.ucunleashed.com/4323
        .INPUTS
        None. This function does not support pipeline input.
        .OUTPUTS
        None.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [string]$ThisRoot = 'C:\Users\Skype\AppData\Local\Packages\Microsoft.SkypeRoomSystem_8wekyb3d8bbwe\LocalState'
    )

    # With several remote targets, the preview and the question have to say which one they mean.
    $changeTarget = $ThisRoot
    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget = "$ThisRoot on $([Environment]::MachineName)" }
    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($changeTarget, 'replace wallpaper.jpg and SkypeSettings.xml')
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end the function.
    if (-not $approved) { return }

    # Let's clean up any remaining files (which shouldn't exist if last reboot successfully ingested the files)
    # pattern-ok: nested-confirm the whole write is gated by the ShouldProcess at the top of New-MtrWallpaper
    if (Get-Item -LiteralPath "$ThisRoot\wallpaper.jpg" -ErrorAction SilentlyContinue) { Remove-Item -LiteralPath "$ThisRoot\wallpaper.jpg" -Force -Confirm:$false }
    # pattern-ok: nested-confirm the whole write is gated by the ShouldProcess at the top of New-MtrWallpaper
    if (Get-Item -LiteralPath "$ThisRoot\SkypeSettings.xml" -ErrorAction SilentlyContinue) { Remove-Item -LiteralPath "$ThisRoot\SkypeSettings.xml" -Force -Confirm:$false }
    # Get a list of all of the wallpapers to choose from. Wallpaper images MUST be exactly 3840x1080, regardless if the MTR is a single or dual screen system.
    $allWallpapers = @(Get-ChildItem -LiteralPath "$ThisRoot\Wallpapers" -Filter *.jpg | Select-Object -Property Name)
    # Pick a random wallpaper - keep in mind that the fewer images to choose from, the higher the potential to choose the same image that was used last time.
    $newWallpaper = ''
    if ($allWallpapers.Count -gt 0) {
        $newWallpaper = [string](Get-Random -InputObject $allWallpapers).Name
    }
    Write-Verbose -Message "Chosen wallpaper is $ThisRoot\Wallpapers\$newWallpaper"
    if ($newWallpaper) {
        # Copy the chosen wallpaper to the right folder. We rename it to a generic name as a safeguard against improper characters or file names that are too long.
        # A failed copy ends the run here, so that no settings file selects an image that is not there.
        # pattern-ok: nested-confirm the whole write is gated by the ShouldProcess at the top of New-MtrWallpaper
        Copy-Item -LiteralPath "$ThisRoot\Wallpapers\$newWallpaper" -Destination "$ThisRoot\wallpaper.jpg" -Confirm:$false -ErrorAction Stop
        # Create the new SkypeSettings.xml using only the fields we need to populate to configure the new wallpaper
        # pattern-ok: nested-confirm the whole write is gated by the ShouldProcess at the top of New-MtrWallpaper
        $xmlWriter = New-Object -TypeName System.Xml.XmlTextWriter -ArgumentList ("$ThisRoot\SkypeSettings.xml", $null) -ErrorAction Stop
        try {
            $xmlWriter.Formatting = 'Indented'
            $xmlWriter.Indentation = 1
            $xmlWriter.IndentChar = "`t"
            $xmlWriter.WriteStartDocument()
            $xmlWriter.WriteStartElement('SkypeSettings')
            $xmlWriter.WriteStartElement('Theming')
            $xmlWriter.WriteElementString('ThemeName', 'Custom')
            $xmlWriter.WriteElementString('CustomThemeImageUrl', 'wallpaper.jpg')
            $xmlWriter.WriteStartElement('CustomThemeColor')
            $xmlWriter.WriteElementString('RedComponent', '100')
            $xmlWriter.WriteElementString('GreenComponent', '100')
            $xmlWriter.WriteElementString('BlueComponent', '100')
            $xmlWriter.WriteEndElement() # CustomThemeColor
            $xmlWriter.WriteEndElement() # Theming
            $xmlWriter.WriteEndElement() # SkypeSettings
            $xmlWriter.WriteEndDocument()
            $xmlWriter.Flush()
        } finally {
            # A failed write must not leave the settings file locked on the target; the error still reaches the caller.
            $xmlWriter.Close()
        }
    }
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # In a try, so that a refusal in the function ends the run: outside a try, a throw does not
    # stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
    try { New-MtrWallpaper } catch { $PSCmdlet.ThrowTerminatingError($_) }
} else {
    if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
        # This script requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
        # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
        $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
    }
    # The target receives the function as text, so it needs nothing that exists only here.
    $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments)
Set-StrictMode -Version 3.0
function New-MtrWallpaper {${function:New-MtrWallpaper}}
New-MtrWallpaper @Arguments
"@)
    # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
    # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
    $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium' }
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
