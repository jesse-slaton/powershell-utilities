#Requires -Version 7.0
<#
.SYNOPSIS
    Installs the repository pre-commit hook as a small shim in the hooks directory of
    this clone. Opt-in; nothing runs until you run this.

.DESCRIPTION
    Writes a POSIX sh shim named pre-commit into <git-common-dir>/hooks. The shim runs the
    versioned logic in Tools/Hooks/ with pwsh, so updating the hook needs no reinstall.

    The installer never writes git configuration and never sets core.hooksPath. The target is
    resolved from git rev-parse --git-common-dir (not --git-path hooks, which honours
    core.hooksPath), so it also works from a linked worktree. When a hooksPath is in effect
    (for example a global hooks directory), the installer prints a notice and leaves git
    configuration unchanged, but still writes the shim to <git-common-dir>/hooks/<name>; git
    runs it only if the configured hooks path chains to that directory.

    An existing hook that this script did not write is never overwritten unless -Force, which
    first backs it up to <name>.bak-<timestamp>. Re-running on a managed shim is idempotent.

.PARAMETER Force
    Replace an unmanaged existing hook after backing it up.

.PARAMETER Uninstall
    Remove only the shims this script wrote.

.EXAMPLE
    ./Tools/Install-GitHooks.ps1

.EXAMPLE
    ./Tools/Install-GitHooks.ps1 -Uninstall
#>
[CmdletBinding(SupportsShouldProcess)]
param (
    [switch]$Force,
    [switch]$Uninstall
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'

$marker = '# powershell-utilities hook shim (managed by Tools/Install-GitHooks.ps1)'
$repoRoot = Split-Path -Path $PSScriptRoot -Parent

function Get-Shim {
    param ([string]$Name)
    $verb = $Name -replace '^pre-', ''
    $scriptName = switch ($Name) {
        'pre-commit' { 'Invoke-PreCommit.ps1' }
        default { throw "Unknown hook '$Name'." }
    }
    $template = @'
#!/bin/sh
{MARKER}
root=$(git rev-parse --show-toplevel) || exit 1
script="$root/Tools/Hooks/{SCRIPT}"
if [ ! -f "$script" ]; then
    echo "{NAME}: this checkout predates the hook ({SCRIPT} not found); skipping" >&2
    exit 0
fi
command -v pwsh >/dev/null 2>&1 || { echo "{NAME}: pwsh not found on PATH; install PowerShell 7 or bypass with git {VERB} --no-verify (your call)" >&2; exit 1; }
exec pwsh -NoProfile -NonInteractive -File "$script" "$@"
'@
    # Here-string newlines follow the file; force LF so a CRLF checkout cannot break the shim.
    ($template -replace "`r", '').Replace('{MARKER}', $marker).Replace('{SCRIPT}', $scriptName).Replace('{NAME}', $Name).Replace('{VERB}', $verb) + "`n"
}

$gitOut = & git -C $repoRoot rev-parse --path-format=absolute --git-common-dir 2>&1
if ($LASTEXITCODE -ne 0) { throw "Not a git repository ($repoRoot): $gitOut" }
$hooksDir = Join-Path -Path ([string]$gitOut -replace '\r?\n\z', '') -ChildPath 'hooks'

# Read-only look at an effective hooksPath, to warn that git may not reach the shims.
# git config --get exits 1 when the key is unset, which is normal, not an error, even when
# $PSNativeCommandUseErrorActionPreference is $true. Any other non-zero exit is a real failure.
# The lookup lives in a plain function so changing the preference variable does not itself
# become a ShouldProcess confirmation under -Confirm.
function Get-EffectiveHooksPath {
    $PSNativeCommandUseErrorActionPreference = $false
    $value = & git -C $repoRoot config --get core.hooksPath 2>$null
    $code = $LASTEXITCODE
    [pscustomobject]@{ Value = $(if ($code -eq 0) { [string]$value } else { $null }); Code = $code }
}
$hooksPathResult = Get-EffectiveHooksPath
if ($hooksPathResult.Code -eq 1) { $hooksPathResult.Value = $null }
elseif ($hooksPathResult.Code -ne 0) { throw "git config --get core.hooksPath failed (exit $($hooksPathResult.Code))." }
$effective = $hooksPathResult.Value
if ($effective) {
    Write-Warning "core.hooksPath is set ($effective); git configuration is unchanged. The shim is still written to $hooksDir, and git will only run it if the configured hooks path chains to that directory."
}

$utf8NoBom = New-Object System.Text.UTF8Encoding -ArgumentList $false
try {
    foreach ($name in 'pre-commit') {
        $target = Join-Path -Path $hooksDir -ChildPath $name
        # Existence is tested separately from content: an empty existing hook is still an existing
        # hook, and PowerShell treats an empty string as false.
        $exists = Test-Path -LiteralPath $target
        $existing = if ($exists) { [System.IO.File]::ReadAllText($target) }
        $managed = $existing -and $existing.Contains($marker)

        if ($Uninstall) {
            if ($managed) {
                if ($PSCmdlet.ShouldProcess($target, 'Remove hook shim')) {
                    # A .NET call: Remove-Item would ask again under -Confirm.
                    [System.IO.File]::Delete($target)
                    Write-Output "Removed $target"
                }
            } elseif ($exists) { Write-Output "Left $target alone (not written by this script)" }
            continue
        }

        $backup = $null
        if ($exists -and -not $managed) {
            if (-not $Force) {
                throw "$target already exists and was not written by this script. Merge by hand (call 'pwsh -NoProfile -File Tools/Hooks/Invoke-PreCommit.ps1' from it), or re-run with -Force to back it up and replace it."
            }
            $backup = "$target.bak-$(Get-Date -Format 'yyyyMMddHHmmss')"
        }

        $action = if ($backup) { "Back up the existing hook to $backup and replace it with the hook shim" } else { 'Write hook shim' }
        if (-not $PSCmdlet.ShouldProcess($target, $action)) {
            Write-Output "Left $target alone (operation declined)"
            continue
        }

        # The replacement must be executable before it becomes the active hook, and the old hook
        # must stay active until the atomic replace succeeds. The backup is a copy, not a move.
        # The single ShouldProcess above covers every step below, so they use .NET calls: a cmdlet
        # here would ask again under -Confirm, and declining only the backup would replace the
        # hook without one.
        [void][System.IO.Directory]::CreateDirectory($hooksDir)
        $temp = Join-Path -Path $hooksDir -ChildPath ("$name.new-" + [guid]::NewGuid().ToString('N'))
        try {
            [System.IO.File]::WriteAllText($temp, (Get-Shim -Name $name), $utf8NoBom)
            if ($env:OS -ne 'Windows_NT' -and $PSVersionTable.PSEdition -eq 'Core') {
                # File.SetUnixFileMode arrived in .NET 7; PowerShell 7.2 runs on .NET 6 and must use
                # chmod instead, or the run would stop before installing the second hook. Make the
                # prepared replacement executable before it becomes the active hook.
                $unixModeType = 'System.IO.UnixFileMode' -as [type]
                if ($unixModeType) {
                    $mode = [System.Enum]::Parse($unixModeType, 'UserRead, UserWrite, UserExecute, GroupRead, GroupExecute, OtherRead, OtherExecute')
                    [System.IO.File]::SetUnixFileMode($temp, $mode)
                } else {
                    & chmod '755' $temp
                    if ($LASTEXITCODE -ne 0) { throw "chmod 755 failed on $temp" }
                }
            }
            if ($backup) { [System.IO.File]::Copy($target, $backup, $false) }
            [System.IO.File]::Move($temp, $target, $true)
            $temp = $null
        } finally {
            if ($temp -and [System.IO.File]::Exists($temp)) { [System.IO.File]::Delete($temp) }
        }
        Write-Output "Installed $target"
    }
} catch {
    throw
}
