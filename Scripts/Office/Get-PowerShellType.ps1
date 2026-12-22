#Requires -Version 7.0

<#
.SYNOPSIS
    Defines Get-PowerShellType, which reports the PowerShell edition and platform in use.

.DESCRIPTION
    Running the script only defines the Get-PowerShellType function; it writes no output.
    Dot-source the script, then call the function. The script requires PowerShell 7.0.

    Get-PowerShellType reads $PSVersionTable and outputs one string:
    - CoreLinux, CoreMacOS or CoreWindows when PSEdition is Core, based on $IsLinux,
      $IsMacOS and $IsWindows
    - DesktopWindows when PSEdition is Desktop
    With -Verbose it also writes the edition, version and OS. When no case matches
    (for example an unknown or absent PSEdition), it outputs nothing. Read-only.

.EXAMPLE
    . .\Get-PowerShellType.ps1
    Get-PowerShellType

    CoreWindows

.EXAMPLE
    . .\Get-PowerShellType.ps1
    Get-PowerShellType -Verbose

    Also writes the edition, version and OS as a verbose message.

.NOTES
    Requires PowerShell 7.0.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Office/Get-PowerShellType/
#>

# The comment-based help above describes this script, not the function below.
function Get-PowerShellType {
    <#
    .SYNOPSIS
        Reports the PowerShell edition and platform in use.

    .DESCRIPTION
        Reads $PSVersionTable and outputs DesktopWindows when PSEdition is Desktop, or
        CoreLinux, CoreMacOS or CoreWindows when PSEdition is Core (based on $IsLinux,
        $IsMacOS and $IsWindows). Outputs nothing when no case matches, for example an
        unknown or absent PSEdition. With -Verbose it also writes the edition, version
        and OS. Requires PowerShell 7.0.

    .EXAMPLE
        Get-PowerShellType

        CoreWindows

    .EXAMPLE
        Get-PowerShellType -Verbose

        Also writes the edition, version and OS as a verbose message.

    .NOTES
        Requires PowerShell 7.0.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Office/Get-PowerShellType/
    #>
    [cmdletbinding()]
    param ()

    Set-StrictMode -Version 3.0
    $powerShellType = $null
    $edition = if ($PSVersionTable.ContainsKey('PSEdition')) { $PSVersionTable.PSEdition } else { $null }
    switch ($edition) {
        'Desktop' {
            # Windows PowerShell desktop edition.
            Write-Verbose "$edition $($PSVersionTable.PSVersion.tostring()) Windows"
            $powerShellType = 'DesktopWindows'
        }
        'core' {
            if ($IsLinux) {
                # PowerShell Core for Linux
                Write-Verbose "$edition $($PSVersionTable.PSVersion.tostring()) $($PSVersionTable.OS)"
                $powerShellType = 'CoreLinux'
            }
            if ($IsMacOS) {
                # PowerShell Core for macOS
                Write-Verbose "$edition $($PSVersionTable.PSVersion.tostring()) $($PSVersionTable.OS)"
                $powerShellType = 'CoreMacOS'
            }
            if ($IsWindows) {
                # PowerShell Core for Windows
                Write-Verbose "$edition $($PSVersionTable.PSVersion.tostring()) $($PSVersionTable.OS)"
                $powerShellType = 'CoreWindows'
            }
        }
        default {
            # Unknown or absent edition: no matching case, so output nothing.
            $powerShellType = $null
        }
    }
    Write-Output $powerShellType
}
