#Requires -Version 5.1

<#
.SYNOPSIS
    Maps operating system facts to the PowerSTIG technology, version and role.
.DESCRIPTION
    DisaStig.psm1 dot-sources this file to define one exported function; the function body has the
    parameter help. Running the file on its own only defines the function.
.EXAMPLE
    Import-Module ./Modules/DisaStig/DisaStig.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Part of the DisaStig module. Windows PowerShell 5.1 (Desktop edition): the manifest
    declares Desktop, and Test-StigAuditHost enforces Windows PowerShell 5.1 at run time. Running
    the file changes nothing.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Resolve-StigAuditTarget {
    <#
    .SYNOPSIS
        Maps operating system facts to the PowerSTIG technology, version and role.

    .DESCRIPTION
        Returns Technology, OsVersion, OsRole and Benchmark. A client (ProductType 1) maps to Windows 10
        (builds 10240 to 19045) or Windows 11 (build 22000 or later). A server maps by build to Windows
        Server 2016, 2019, 2022 or 2025, with role DC on a domain controller and MS otherwise. Throws for
        any other build and for Windows multi-session.

    .PARAMETER Caption
        Operating system caption. Used in error messages and to detect Windows multi-session.

    .PARAMETER Version
        Operating system version. Used in error messages.

    .PARAMETER BuildNumber
        Operating system build number.

    .PARAMETER ProductType
        Win32_OperatingSystem ProductType: 1 client, 2 domain controller, 3 server.

    .PARAMETER DomainRole
        Win32_ComputerSystem DomainRole; 4 and 5 are domain controllers.

    .PARAMETER OperatingSystemSKU
        Win32_OperatingSystem OperatingSystemSKU; 175 is Windows multi-session. Defaults to 0.

    .EXAMPLE
        Resolve-StigAuditTarget -Caption 'Microsoft Windows 11 Enterprise' -Version '10.0.22631' -BuildNumber 22631 -ProductType 1 -DomainRole 1

        Returns Technology WindowsClient and OsVersion 11.

    .EXAMPLE
        $os = Get-StigAuditOperatingSystem
        Resolve-StigAuditTarget -Caption $os.Caption -Version $os.Version -BuildNumber $os.BuildNumber -ProductType $os.ProductType -DomainRole $os.DomainRole -OperatingSystemSKU $os.OperatingSystemSKU

        Resolves the target of the local computer.

    .NOTES
        Part of the DisaStig module. Reads nothing; maps the values it is given.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/DisaStig/Resolve-StigAuditTarget/
    #>
    param([string]$Caption, [string]$Version, [int]$BuildNumber, [int]$ProductType, [int]$DomainRole, [int]$OperatingSystemSKU = 0)
    $unsupported = "PowerSTIG 4.30.0 has no STIG for $Caption (version $Version, build $BuildNumber). Supported: Windows 10, Windows 11, Windows Server 2016, Windows Server 2019, Windows Server 2022, Windows Server 2025."
    if ($ProductType -eq 1) {
        if ($BuildNumber -ge 22000) { return [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '11'; OsRole = ''; Benchmark = 'Windows 11 STIG' } }
        if ($BuildNumber -ge 10240 -and $BuildNumber -le 19045) { return [pscustomobject]@{ Technology = 'WindowsClient'; OsVersion = '10'; OsRole = ''; Benchmark = 'Windows 10 STIG' } }
        throw $unsupported
    }
    if ($ProductType -in @(2, 3)) {
        if ($OperatingSystemSKU -eq 175 -or $Caption -match 'Windows (10|11)') {
            throw "PowerSTIG 4.30.0 has no STIG mapping for Windows multi-session: $Caption (version $Version, build $BuildNumber, SKU $OperatingSystemSKU)."
        }
        switch ($BuildNumber) {
            14393 { $osVersion = '2016' }
            17763 { $osVersion = '2019' }
            20348 { $osVersion = '2022' }
            26100 { $osVersion = '2025' }
            default { throw $unsupported }
        }
        $osRole = 'MS'
        if ($DomainRole -eq 4 -or $DomainRole -eq 5) { $osRole = 'DC' }
        return [pscustomobject]@{ Technology = 'WindowsServer'; OsVersion = $osVersion; OsRole = $osRole; Benchmark = "Windows Server $osVersion $osRole STIG" }
    }
    throw $unsupported
}
