#Requires -Version 5.1

<#
.SYNOPSIS
    Defines the private DisaStig helpers that read host state for the prerequisite and domain checks.
.DESCRIPTION
    DisaStig.psm1 dot-sources this file to define Test-StigAuditElevated,
    Get-StigMachineExecutionPolicy, Get-StigRequiredModule, Test-StigModuleBaseUnderRoot and
    Get-StigAuditForestName. Each function body has its own help. Running the file on its own only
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

function Test-StigAuditElevated {
    <#
    .SYNOPSIS
        Returns $true when the current process runs as an administrator.

    .DESCRIPTION
        Tests the current Windows identity for the built-in Administrators role. Returns $false in a
        session that is not elevated, even when the user is an administrator.

    .EXAMPLE
        Test-StigAuditElevated

        Returns $true in an elevated session.

    .NOTES
        Private to DisaStig. Windows only. Reads only.
    #>
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList $identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Get-StigMachineExecutionPolicy {
    <#
    .SYNOPSIS
        Returns the machine-wide execution policy that the DSC Local Configuration Manager uses.

    .DESCRIPTION
        Reads Get-ExecutionPolicy -List and returns the first set value of MachinePolicy, then
        LocalMachine; Undefined and Default count as unset. When both are unset it returns the Windows
        default for the ProductType of Win32_OperatingSystem: Restricted on a client, RemoteSigned on a
        server. The result has Policy, Source and Detail. When the policy cannot be determined, Policy
        and Source are empty and Detail holds the error message.

    .EXAMPLE
        Get-StigMachineExecutionPolicy

        Returns, for example, Policy RemoteSigned with Source LocalMachine.

    .NOTES
        Private to DisaStig. Windows only. Reads only; the Process and CurrentUser scopes are ignored.
    #>
    try {
        $scopes = @(Get-ExecutionPolicy -List -ErrorAction Stop)
    } catch {
        return [pscustomobject]@{ Policy = ''; Source = ''; Detail = $_.Exception.Message }
    }
    $byScope = @{}
    foreach ($entry in $scopes) {
        if ($null -eq $entry) { continue }
        $scopeName = ''
        $policyName = ''
        if ($null -ne $entry.PSObject.Properties['Scope']) { $scopeName = [string]$entry.Scope }
        if ($null -ne $entry.PSObject.Properties['ExecutionPolicy']) { $policyName = [string]$entry.ExecutionPolicy }
        if ($scopeName -and $policyName) { $byScope[$scopeName] = $policyName }
    }
    foreach ($scope in @('MachinePolicy', 'LocalMachine')) {
        if ($byScope.ContainsKey($scope) -and $byScope[$scope] -notin @('Undefined', 'Default')) {
            return [pscustomobject]@{ Policy = $byScope[$scope]; Source = $scope; Detail = '' }
        }
    }
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        if ($null -eq $os -or $null -eq $os.PSObject.Properties['ProductType']) { throw 'Win32_OperatingSystem did not return ProductType.' }
        $productType = [int]$os.ProductType
        switch ($productType) {
            1 { $defaultPolicy = 'Restricted' }
            2 { $defaultPolicy = 'RemoteSigned' }
            3 { $defaultPolicy = 'RemoteSigned' }
            default { throw "Unsupported Windows ProductType $productType." }
        }
        return [pscustomobject]@{ Policy = $defaultPolicy; Source = 'Windows default'; Detail = '' }
    } catch {
        return [pscustomobject]@{ Policy = ''; Source = ''; Detail = $_.Exception.Message }
    }
}
function Get-StigRequiredModule {
    <#
    .SYNOPSIS
        Returns the 14 modules and exact versions that PowerSTIG 4.30.0 requires.

    .DESCRIPTION
        Returns one object with Name and Version for each RequiredModules entry of the PowerSTIG 4.30.0
        manifest. The list is built in, so the prerequisite check works before PowerSTIG is installed.

    .EXAMPLE
        Get-StigRequiredModule | Format-Table Name, Version

        Shows the required modules and versions.

    .NOTES
        Private to DisaStig. Reads nothing.
    #>
    # The 14 entries below are the PowerSTIG 4.30.0 manifest RequiredModules, at their exact versions
    # (assumed from the 4.30.0 manifest; the installed PowerSTIG.psd1 on the VM is authoritative).
    # Vmware.vSphereDsc, which the Gallery package's NuGet metadata also requires, is a package-level
    # dependency, not a manifest RequiredModule: the repository resolves it when PowerSTIG itself is
    # installed, so the runtime prerequisite check and Install-StigPrerequisite do not name it
    # (adding it would refuse a valid manual install).
    $defs = 'AuditPolicyDsc|1.4.0.0', 'AuditSystemDsc|1.1.0', 'AccessControlDsc|1.4.3', 'ComputerManagementDsc|8.4.0', 'FileContentDsc|1.3.0.151', 'GPRegistryPolicyDsc|1.3.1', 'PSDscResources|2.12.0.0', 'SecurityPolicyDsc|2.10.0.0', 'SqlServerDsc|15.1.1', 'WindowsDefenderDsc|2.2.0', 'xDnsServer|1.16.0.0', 'xWebAdministration|3.2.0', 'CertificateDsc|5.0.0', 'nx|1.0'
    return @($defs | ForEach-Object { $parts = $_.Split('|'); [pscustomobject]@{ Name = $parts[0]; Version = $parts[1] } })
}
function Test-StigModuleBaseUnderRoot {
    <#
    .SYNOPSIS
        Returns $true when a module folder is inside a root folder.

    .DESCRIPTION
        Resolves both paths with GetFullPath, so '..' segments cannot climb out of the root, and compares
        them ignoring case and slash direction. Returns $false for an empty or invalid path. 8.3 short
        names and \\?\ paths are not expanded and are refused.

    .PARAMETER ModuleBase
        Module folder to test, usually the ModuleBase of a Get-Module result.

    .PARAMETER Root
        Root folder that must contain the module folder.

    .EXAMPLE
        Test-StigModuleBaseUnderRoot -ModuleBase 'C:\Program Files\WindowsPowerShell\Modules\PowerSTIG\4.30.0' -Root 'C:\Program Files\WindowsPowerShell\Modules'

        Returns $true.

    .EXAMPLE
        Test-StigModuleBaseUnderRoot -ModuleBase 'C:\Users\me\Documents\WindowsPowerShell\Modules\PowerSTIG\4.30.0' -Root 'C:\Program Files\WindowsPowerShell\Modules'

        Returns $false.

    .NOTES
        Private to DisaStig. Reads nothing; compares paths as text.
    #>
    param([string]$ModuleBase, [string]$Root)
    if (-not $ModuleBase -or -not $Root) { return $false }
    # GetFullPath resolves '..' segments so a path cannot climb out of the root; 8.3 short names
    # and \\?\ paths are not expanded and are refused, which is the safe direction.
    try {
        $fullRoot = [System.IO.Path]::GetFullPath($Root)
        $fullBase = [System.IO.Path]::GetFullPath($ModuleBase)
    } catch {
        return $false
    }
    $normalizedRoot = $fullRoot.Replace('/', '\').TrimEnd('\') + '\'
    $normalizedBase = $fullBase.Replace('/', '\').TrimEnd('\')
    return $normalizedBase.StartsWith($normalizedRoot, [System.StringComparison]::OrdinalIgnoreCase)
}
function Get-StigAuditForestName {
    <#
    .SYNOPSIS
        Returns the Active Directory forest name of the computer's domain.

    .DESCRIPTION
        Reads the forest of the computer domain through System.DirectoryServices.ActiveDirectory.
        Throws when the computer is not domain joined or no domain controller can be reached.

    .EXAMPLE
        Get-StigAuditForestName

        Returns, for example, example.com.

    .NOTES
        Private to DisaStig. Windows only. Queries the domain; changes nothing.
    #>
    return [System.DirectoryServices.ActiveDirectory.Domain]::GetComputerDomain().Forest.Name
}
