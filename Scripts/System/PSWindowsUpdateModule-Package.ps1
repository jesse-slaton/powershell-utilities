<#
.SYNOPSIS
    Installs the PSWindowsUpdate module from the PowerShell Gallery if it is not already installed.

.DESCRIPTION
    If Get-Module -ListAvailable finds PSWindowsUpdate, writes
    "PSWindowsUpdate Module is Already Installed." and does nothing else.

    Otherwise it installs PSWindowsUpdate for all users from the PSGallery repository
    with Install-PSResource (PSResourceGet, built into PowerShell 7.4 and later),
    trusting PSGallery for this install only, and writes which command it used. A
    host without PSResourceGet stops with an error that names the module.

    It changes no registry values, repository registrations or TLS settings.

.EXAMPLE
    .\PSWindowsUpdateModule-Package.ps1

    Installs PSWindowsUpdate, or reports that it is already installed.

.NOTES
    Requires administrator rights (an all-users module install) and internet access
    to www.powershellgallery.com. PowerShell 7.x; PowerShell 7.0 to 7.3 need the
    Microsoft.PowerShell.PSResourceGet module installed first.

    Install location (-Scope AllUsers) is $env:ProgramFiles\PowerShell\Modules under
    PowerShell 7. Run the package under the host whose scripts will use PSWindowsUpdate.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/PSWindowsUpdateModule-Package/
#>

# The comment-based help above describes this script, not the function below.
function Get-ModuleInstaller {
    <#
    .SYNOPSIS
        Returns 'Install-PSResource' when PSResourceGet is available, and throws otherwise.

    .PARAMETER Edition
        PowerShell edition to decide for. Defaults to the running one.
    #>
    param(
        [string]$Edition = $PSVersionTable.PSEdition
    )

    if (Get-Command -Name Install-PSResource -ErrorAction SilentlyContinue) {
        'Install-PSResource'
    } else {
        throw "Install-PSResource is not available in this $Edition edition PowerShell host. Install the Microsoft.PowerShell.PSResourceGet module or upgrade to PowerShell 7.4 or later."
    }
}

function Install-PSWindowsUpdateModule {
    <#
    .SYNOPSIS
        Installs PSWindowsUpdate for all users from PSGallery unless it is already installed.
    #>
    if (Get-Module -ListAvailable -Name PSWindowsUpdate) {
        Write-Output 'PSWindowsUpdate Module is Already Installed.'
        return
    }

    $Installer = Get-ModuleInstaller
    Write-Output "Installing PSWindowsUpdate with $Installer"
    Install-PSResource -Name PSWindowsUpdate -Repository PSGallery -Scope AllUsers -TrustRepository -AcceptLicense -Quiet -ErrorAction Stop
}

Install-PSWindowsUpdateModule
