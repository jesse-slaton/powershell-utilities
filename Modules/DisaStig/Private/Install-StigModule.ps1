#Requires -Version 5.1

<#
.SYNOPSIS
    Defines the private DisaStig helpers that install the PowerSTIG prerequisites and log the install.
.DESCRIPTION
    DisaStig.psm1 dot-sources this file to define Get-StigMissingModule, Invoke-StigModuleInstall,
    Get-StigEnvironmentVariable, Test-StigSystemIdentity, Get-StigPrerequisiteLogFolder and
    Write-StigPrerequisiteLog. Each function body has its own help. Running the file on its own only
    defines the functions.
.EXAMPLE
    Import-Module ./Modules/DisaStig/DisaStig.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Private to the DisaStig module. Windows PowerShell 5.1 (Desktop edition): the manifest
    declares Desktop, and Test-StigAuditHost enforces Windows PowerShell 5.1 at run time. Running
    the file changes nothing.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Get-StigMissingModule {
    <#
    .SYNOPSIS
        Returns the PowerSTIG 4.30.0 and required modules that are missing from the machine module folder.

    .DESCRIPTION
        Returns one object with Name and Version for PowerSTIG 4.30.0 and each Get-StigRequiredModule
        entry that is not installed at its exact version under
        $env:ProgramFiles\WindowsPowerShell\Modules. The list is what Install-StigPrerequisite needs to
        install, so it names the machine-wide folder only: a copy elsewhere does not satisfy the
        prerequisite check. Returns an empty list when everything is present.

    .EXAMPLE
        Get-StigMissingModule | Format-Table Name, Version

        Shows the modules that would be installed.

    .NOTES
        Private to DisaStig. Reads Get-Module -ListAvailable; changes nothing.
    #>
    $moduleRoot = Join-Path -Path $env:ProgramFiles -ChildPath 'WindowsPowerShell\Modules'
    $definitions = @([pscustomobject]@{ Name = 'PowerSTIG'; Version = '4.30.0' })
    foreach ($required in Get-StigRequiredModule) { $definitions += $required }
    $missing = @()
    foreach ($definition in $definitions) {
        $installed = @(Get-Module -ListAvailable -Name $definition.Name)
        $exact = @($installed | Where-Object {
                $_.Version -eq [version]$definition.Version -and (Test-StigModuleBaseUnderRoot -ModuleBase $_.ModuleBase -Root $moduleRoot)
            })
        if ($exact.Count -eq 0) { $missing += $definition }
    }
    return $missing
}

function Invoke-StigModuleInstall {
    <#
    .SYNOPSIS
        Installs one PowerSTIG prerequisite module at an exact version for all users.

    .DESCRIPTION
        Installs the module with Install-PSResource (PSResourceGet), which Windows PowerShell 5.1 does
        not ship, and falls back to Install-Module (PowerShellGet v2) where PSResourceGet is absent.
        -Source names the repository for both, and PSGallery is used when it is omitted. -Scope
        AllUsers puts the module under $env:ProgramFiles\WindowsPowerShell\Modules, which the DSC
        Local Configuration Manager running as SYSTEM searches. -TrustRepository and -Force suppress
        the untrusted-repository prompt, and -Confirm:$false keeps the install from asking again
        after the caller approved it once.

        The fallback is non-interactive: before Install-Module runs, the helper checks that NuGet
        provider 2.8.5.201 or later is installed and that the repository (PSGallery or -Source) is
        registered, and stops with setup guidance when either is missing. It never bootstraps the
        provider or registers a repository. An install failure stops with the installer's error; a
        host with neither installer stops and names both. Logs the successful install through
        Write-StigPrerequisiteLog.

    .PARAMETER Name
        Module to install, such as PowerSTIG or CertificateDsc.

    .PARAMETER Version
        Exact version to install, such as 4.30.0.

    .PARAMETER Source
        Name of a registered PSResourceGet or PowerShellGet repository to install from. Empty (the
        default) uses PSGallery.

    .EXAMPLE
        Invoke-StigModuleInstall -Name PowerSTIG -Version 4.30.0

        Installs PowerSTIG 4.30.0 for all users from the default repository.

    .EXAMPLE
        Invoke-StigModuleInstall -Name CertificateDsc -Version 5.0.0 -Source LocalPsRepo

        Installs CertificateDsc 5.0.0 from the registered LocalPsRepo repository.

    .NOTES
        Private to DisaStig; Install-StigPrerequisite is the only caller. Needs administrator rights
        for -Scope AllUsers. Reaches the repository over the network unless -Source is a local one.
    #>
    [CmdletBinding()]
    param(
        [string]$Name,
        [string]$Version,
        [string]$Source
    )
    $repositoryName = 'PSGallery'
    if (-not [string]::IsNullOrWhiteSpace($Source)) { $repositoryName = $Source }
    $installer = ''
    # PSResourceGet is the primary installer.
    if (Get-Command -Name 'Install-PSResource' -ErrorAction SilentlyContinue) {
        $null = Install-PSResource -Name $Name -Version $Version -Scope 'AllUsers' -Repository $repositoryName -TrustRepository -ErrorAction Stop -Confirm:$false
        $installer = 'Install-PSResource'
    }
    # PowerShellGet v2 is the fallback where PSResourceGet is absent.
    elseif (Get-Command -Name 'Install-Module' -ErrorAction SilentlyContinue) {
        $nuGet = @()
        try { $nuGet = @(Get-PackageProvider -ListAvailable -Name 'NuGet' -ErrorAction Stop) } catch { $nuGet = @() }
        $supportedNuGet = @($nuGet | Where-Object { $null -ne $_.PSObject.Properties['Version'] -and [version]$_.Version -ge [version]'2.8.5.201' })
        if ($supportedNuGet.Count -eq 0) {
            $found = @($nuGet | Where-Object { $null -ne $_.PSObject.Properties['Version'] } | ForEach-Object { $_.Version }) -join ', '
            if ($found) { $providerDetail = "version $found is older than 2.8.5.201, which PowerShellGet v2 requires" } else { $providerDetail = 'is not installed' }
            $message = "PowerSTIG prerequisites cannot be installed with Install-Module: the NuGet package provider $providerDetail. Install it first (the script does not bootstrap it), or install PSResourceGet and retry."
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'StigPrerequisiteProviderMissing', [System.Management.Automation.ErrorCategory]::NotInstalled, $null))
        }
        $repository = $null
        try { $repository = Get-PSRepository -Name $repositoryName -ErrorAction Stop } catch { $repository = $null }
        if ($null -eq $repository) {
            $message = "PowerSTIG prerequisites cannot be installed with Install-Module: repository '$repositoryName' is not registered. Register it first (the script does not register repositories), or install PSResourceGet and retry."
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'StigPrerequisiteRepositoryMissing', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null))
        }
        $null = Install-Module -Name $Name -RequiredVersion $Version -Scope 'AllUsers' -Repository $repositoryName -Force -ErrorAction Stop -Confirm:$false
        $installer = 'Install-Module'
    } else {
        $message = 'PowerSTIG prerequisites cannot be installed: Install-PSResource (PSResourceGet) and Install-Module (PowerShellGet) are both unavailable. Install PSResourceGet or PowerShellGet first.'
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'StigPrerequisiteInstallerMissing', [System.Management.Automation.ErrorCategory]::NotInstalled, $null))
    }
    Write-StigPrerequisiteLog -Message "Installed $Name $Version with $installer."
}

function Get-StigEnvironmentVariable {
    <#
    .SYNOPSIS
        Returns the value of an environment variable in one scope.

    .DESCRIPTION
        Calls [System.Environment]::GetEnvironmentVariable and returns the value, or $null when the
        variable is not set. Mirrors Read-EnvironmentVariable from Modules/SupportPath so the
        Windows PowerShell 5.1 DisaStig module can reuse the SupportPath folder contract without
        importing the PowerShell 7 module. Reads only; changes nothing.

    .PARAMETER Name
        The variable name, such as SUPPORT_LOGS_PATH or TEMP.

    .PARAMETER Target
        Process or Machine.

    .EXAMPLE
        Get-StigEnvironmentVariable -Name SUPPORT_LOGS_PATH -Target Machine

        Returns the machine support logs folder, or nothing when it is not set.

    .EXAMPLE
        Get-StigEnvironmentVariable -Name TEMP -Target Process

        Returns the current process temp folder.

    .NOTES
        Private to DisaStig. Uses only Windows PowerShell 5.1 syntax and APIs. The Machine scope is
        read from the registry, so it exists only on Windows.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Process', 'Machine')]
        [string]$Target
    )
    return [System.Environment]::GetEnvironmentVariable($Name, $Target)
}

function Test-StigSystemIdentity {
    <#
    .SYNOPSIS
        Returns $true when the current process runs as the LocalSystem account.

    .DESCRIPTION
        Reads [System.Security.Principal.WindowsIdentity]::GetCurrent().IsSystem. Returns $false on a
        host that is not Windows. Mirrors Test-SystemIdentity from Modules/SupportPath so the
        Windows PowerShell 5.1 DisaStig module can choose the right temp folder without importing
        the PowerShell 7 module. Reads only; changes nothing.

    .EXAMPLE
        Test-StigSystemIdentity

        Returns $true in a SYSTEM process.

    .NOTES
        Private to DisaStig. Uses only Windows PowerShell 5.1 syntax and APIs.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()
    if ([System.Environment]::OSVersion.Platform -ne [System.PlatformID]::Win32NT) { return $false }
    return [System.Security.Principal.WindowsIdentity]::GetCurrent().IsSystem
}

function Get-StigPrerequisiteLogFolder {
    <#
    .SYNOPSIS
        Returns the folder the prerequisite install log is written to.

    .DESCRIPTION
        Mirrors Resolve-SupportPath -Kind Logs for Windows PowerShell 5.1, which cannot import the
        PowerShell 7 SupportPath module: the machine SUPPORT_LOGS_PATH variable when it is set, else
        the machine TEMP folder when the process runs as SYSTEM, else the current user's TEMP. A
        blank value counts as not set. Reads only; returns the folder without creating it. Throws
        when the temp folder it needs is not defined.

    .EXAMPLE
        Get-StigPrerequisiteLogFolder

        Returns, for example, D:\SupportLogs.

    .NOTES
        Private to DisaStig. Reads the environment only.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $logs = Get-StigEnvironmentVariable -Name 'SUPPORT_LOGS_PATH' -Target Machine
    if (-not [string]::IsNullOrWhiteSpace($logs)) { return $logs }
    if (Test-StigSystemIdentity) {
        $systemTemp = Get-StigEnvironmentVariable -Name 'TEMP' -Target Machine
        if ([string]::IsNullOrWhiteSpace($systemTemp)) {
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new('Running as SYSTEM and the machine TEMP environment variable is not set, so there is no folder for the PowerSTIG prerequisite log.'), 'StigPrerequisiteLogFolderMissing', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null))
        }
        return $systemTemp
    }
    $userTemp = Get-StigEnvironmentVariable -Name 'TEMP' -Target Process
    if ([string]::IsNullOrWhiteSpace($userTemp)) {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new('No SUPPORT_LOGS_PATH machine variable is set and the TEMP environment variable is not defined, so there is no folder for the PowerSTIG prerequisite log.'), 'StigPrerequisiteLogFolderMissing', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null))
    }
    return $userTemp
}

function Write-StigPrerequisiteLog {
    <#
    .SYNOPSIS
        Appends one line to the prerequisite install log.

    .DESCRIPTION
        Writes one plain-ASCII entry, `timestamp [INFO] DisaStig <message>`, to
        Invoke-PowerStigAudit.log in the folder Get-StigPrerequisiteLogFolder returns, creating the
        folder when it is missing. A log failure only warns: it must never undo an install.

    .PARAMETER Message
        Text of the entry, after the source name.

    .EXAMPLE
        Write-StigPrerequisiteLog -Message 'Installed PowerSTIG 4.30.0 with Install-PSResource.'

        Appends the entry to the log file.

    .NOTES
        Private to DisaStig; Invoke-StigModuleInstall is the only caller. Best effort.
    #>
    [CmdletBinding()]
    param([string]$Message)
    try {
        $folder = Get-StigPrerequisiteLogFolder
        if ([string]::IsNullOrWhiteSpace($folder)) { throw 'No folder could be resolved for the PowerSTIG prerequisite log.' }
        if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
            $null = New-Item -ItemType Directory -Path $folder -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
        }
        $entry = '{0} [INFO] DisaStig {1}' -f (Get-Date -Format 'yyyy-MM-ddTHH:mm:sszzz'), $Message
        Add-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'Invoke-PowerStigAudit.log') -Value $entry -Encoding ASCII -ErrorAction Stop -Confirm:$false
    } catch {
        Write-Warning "Could not write the PowerSTIG prerequisite install log: $($_.Exception.Message)"
    }
}
