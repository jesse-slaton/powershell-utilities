#Requires -Version 7.0

<#
.SYNOPSIS
    Defines Get-WindowsErrorCodeInfo, which looks up Windows error codes in a downloaded JSON list.

.DESCRIPTION
    Defines the Get-WindowsErrorCodeInfo function and does nothing else: running the
    script without dot-sourcing it produces no output and leaves nothing defined. The
    function downloads a JSON list of Windows error codes from a GitHub gist (or reads
    .\ErrorCodes.json) and outputs the entries that match an exit code, or all entries.
    See Get-Help Get-WindowsErrorCodeInfo -Full for its parameters. Read-only.

.EXAMPLE
    . .\Get-WindowsErrorCodeInfo.ps1
    Get-WindowsErrorCodeInfo -ExitCode 5

    Dot-sources the script, then looks up exit code 5 in the downloaded list.

.EXAMPLE
    . .\Get-WindowsErrorCodeInfo.ps1
    1603, 1618 | Get-WindowsErrorCodeInfo

    Looks up two exit codes from the pipeline.

.NOTES
    Requires PowerShell 7.0. Needs network access to gist.githubusercontent.com unless
    -Path is used. The old names -LocalJSONFilePath and -GithubJSONUrl still work as
    aliases. No admin rights needed.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Get-WindowsErrorCodeInfo/
#>

# The comment-based help above describes this script, not the function below.
function Get-WindowsErrorCodeInfo {
    <#
.SYNOPSIS
    Looks up Windows error (exit) codes in a JSON list downloaded from a GitHub gist.

.DESCRIPTION
    In its begin block, loads the error-code list: from the JSON file at Path when Path
    is set, otherwise by downloading Uri with
    Invoke-WebRequest and converting it from JSON. With ExitCode, outputs the entries
    whose exitCode property equals ExitCode. Without it, outputs every entry. If loading
    the list throws, outputs the string "Something went wrong! please try running the
    script again." Read-only.

.PARAMETER ExitCode
    Exit code to look up, for example 5. Accepts pipeline input. When omitted or
    empty, every entry is returned.

.PARAMETER Path
    Path to a local JSON error-code list to read instead of downloading Uri. For
    compatibility with the old -LocalJSONFilePath switch-like use, a value that is not
    an existing file reads .\ErrorCodes.json from the current folder and writes a
    warning.

.PARAMETER Uri
    URL of the JSON list to download. Defaults to a public gist
    (WindowsErrorCode.JSON on gist.githubusercontent.com).

.EXAMPLE
    Get-WindowsErrorCodeInfo -ExitCode 5

    Downloads the list and returns any entries whose exitCode is 5.

.EXAMPLE
    Get-WindowsErrorCodeInfo -ExitCode 1603 -Path .\ErrorCodes.json

    Reads the local list instead of downloading it and returns any entries whose
    exitCode is 1603.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Get-WindowsErrorCodeInfo/
#>
    [cmdletbinding()]
    param(
        [Parameter(ValueFromPipeline = $true)][String]$ExitCode,
        [Alias('LocalJSONFilePath')][String]$Path,
        [Alias('GithubJSONUrl')][String]$Uri = "https://gist.githubusercontent.com/PrateekKumarSingh/72e5deda930831f0bb41a3518d2464e1/raw/ce98cc4120066b53ae738abf7d38668980cbaafd/WindowsErrorCode.JSON"
    )

    begin {
        Set-StrictMode -Version 3.0
        $json = $null
        try {

            if ($Path) {
                $jsonFile = $Path
                if (-not (Test-Path -LiteralPath $jsonFile -PathType Leaf)) {
                    Write-Warning "'$Path' is not a file; reading .\ErrorCodes.json instead. Pass the file path to -Path."
                    $jsonFile = '.\ErrorCodes.json'
                }
                $json = Get-Content -LiteralPath $jsonFile -Raw | ConvertFrom-Json
            } elseif ($Uri) {
                $json = (Invoke-WebRequest -Uri $Uri -TimeoutSec 60).content | ConvertFrom-Json
            }
        } catch {
            "Something went wrong! please try running the script again."
        }
    }

    process {
        if ($null -ne $json) {
            foreach ($item in $ExitCode) {
                if ($item) {
                    $json.PSObject.BaseObject | Where-Object { $_.exitCode -eq $item }
                } else {
                    $json.PSObject.BaseObject
                    break;
                }
            }
        }
    }

    end
    {}
}
