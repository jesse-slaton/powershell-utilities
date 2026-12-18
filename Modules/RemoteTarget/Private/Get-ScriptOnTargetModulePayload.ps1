#Requires -Version 5.1

<#
.SYNOPSIS
    Defines the private RemoteTarget helper that validates and reads the repo modules -Module sends.
.DESCRIPTION
    RemoteTarget.psm1 dot-sources this file to define Get-ScriptOnTargetModulePayload. Running the
    file on its own only defines the function.
.EXAMPLE
    Import-Module ./Modules/RemoteTarget/RemoteTarget.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Private to the RemoteTarget module. Invoke-ScriptOnTarget reaches the module payload only
    through this function so tests can call it directly.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Get-ScriptOnTargetModulePayload {
    <#
    .SYNOPSIS
        Validates -Module manifest paths and returns the module source Invoke-ScriptOnTarget sends.

    .DESCRIPTION
        Reads each -Module path on this computer and checks that it is a repo module in the
        standard layout (README.md, "Module layout standard"): a .psd1 manifest whose sibling
        <Name>.psm1 exists, with a Public folder that holds at least one .ps1 command file. It
        then reads the manifest (Import-PowerShellDataFile) and the text of Private/*.ps1 then
        Public/*.ps1 in file-name order, and returns one object per module with the module name,
        the manifest's PowerShellVersion, CompatiblePSEditions and RequiredModules, the file text
        and the manifest's FunctionsToExport and AliasesToExport. It reads files and changes
        nothing; a module path that does not fit throws an error that names the path and what is
        wrong.

    .PARAMETER Path
        The manifest path of each repo module to send, for example
        Modules/SupportPath/SupportPath.psd1.

    .EXAMPLE
        Get-ScriptOnTargetModulePayload -Path Modules/SupportPath/SupportPath.psd1

        Returns the SupportPath payload that Invoke-ScriptOnTarget -Module sends to a target.

    .EXAMPLE
        Get-ScriptOnTargetModulePayload -Path Modules/BaselineAudit/BaselineAudit.psd1, Modules/SupportPath/SupportPath.psd1

        Returns both payloads in the order given, so the second module may call the first.

    .NOTES
        Uses only syntax and APIs that Windows PowerShell 5.1 also has. Private to RemoteTarget.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param (
        [Parameter(Mandatory = $true)]
        [string[]]$Path
    )

    $payload = [System.Collections.Generic.List[object]]::new()
    foreach ($manifestPath in $Path) {
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
            throw "The -Module path '$manifestPath' does not exist or is not a file. -Module takes the path of a repo module manifest (.psd1)."
        }
        # Resolve a bare name or relative path against the current location, so the folder and name
        # below come from a full path even when the caller passes 'SupportPath.psd1'.
        $fullManifestPath = (Resolve-Path -LiteralPath $manifestPath -ErrorAction Stop).ProviderPath
        if ([System.IO.Path]::GetExtension($fullManifestPath) -ne '.psd1') {
            throw "The -Module path '$manifestPath' is not a module manifest (.psd1)."
        }
        $moduleFolder = [System.IO.Path]::GetDirectoryName($fullManifestPath)
        $name = [System.IO.Path]::GetFileNameWithoutExtension($fullManifestPath)
        $rootModule = Join-Path -Path $moduleFolder -ChildPath "$name.psm1"
        if (-not (Test-Path -LiteralPath $rootModule -PathType Leaf)) {
            throw "The -Module path '$manifestPath' has no sibling loader '$name.psm1'. A repo module in the standard layout has a <Name>.psd1 manifest and a <Name>.psm1 loader beside it."
        }
        # A missing folder reads as no files, so the count checks below report what is missing.
        $publicFiles = @(Get-ChildItem -LiteralPath (Join-Path -Path $moduleFolder -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue | Sort-Object -Property Name)
        if ($publicFiles.Count -eq 0) {
            throw "The -Module path '$manifestPath' is not in the standard layout: its Public folder has no .ps1 command files."
        }
        # A module without helpers is allowed, so a missing Private folder reads as no files.
        $privateFiles = @(Get-ChildItem -LiteralPath (Join-Path -Path $moduleFolder -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue | Sort-Object -Property Name)
        $manifest = Import-PowerShellDataFile -LiteralPath $fullManifestPath -ErrorAction Stop
        $functions = @($manifest['FunctionsToExport'] | Where-Object { $_ })
        if ($functions.Count -eq 0) {
            throw "The -Module path '$manifestPath' exports no functions: its manifest FunctionsToExport is empty."
        }
        $payload.Add([pscustomobject]@{
                Name                 = $name
                PowerShellVersion    = [string]$manifest['PowerShellVersion']
                CompatiblePSEditions = @($manifest['CompatiblePSEditions'] | Where-Object { $_ })
                RequiredModules      = @($manifest['RequiredModules'])
                PrivateFiles         = @($privateFiles | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) })
                PublicFiles          = @($publicFiles | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) })
                FunctionsToExport    = $functions
                AliasesToExport      = @($manifest['AliasesToExport'] | Where-Object { $_ })
            })
    }
    , $payload.ToArray()
}
