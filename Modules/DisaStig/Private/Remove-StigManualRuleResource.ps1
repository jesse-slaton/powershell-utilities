#Requires -Version 5.1

<#
.SYNOPSIS
    Defines the private DisaStig helper that removes compiled resources for manual rules.
.DESCRIPTION
    DisaStig.psm1 dot-sources this file to define Remove-StigManualRuleResource. The helper removes
    MOF instances whose rule ID the definition marks as manual while keeping the MOF encoding.
.EXAMPLE
    Import-Module ./Modules/DisaStig/DisaStig.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Private to DisaStig. Running the file on its own only defines the function. Changes only the MOF
    path passed to Remove-StigManualRuleResource when ShouldProcess approves.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Remove-StigManualRuleResource {
    <#
    .SYNOPSIS
        Removes compiled DSC resource instances that belong to manual rules.

    .DESCRIPTION
        PowerSTIG 4.30.0 can emit a resource for a rule with dscresource None when that rule sits in
        an automated rule container (Windows Server 2025 STIG V-278193.c inside RootCertificateRule).
        Removes each instance whose ResourceID names a rule base marked IsManual by the definition,
        preserving the MOF encoding and byte order mark. Reads and edits the given file only.

    .PARAMETER MofPath
        Path of the compiled MOF file.

    .PARAMETER Definition
        Definition from Get-StigDefinition with rule IsManual flags.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([string]$MofPath, $Definition)
    if ($null -eq $Definition -or -not (Test-Path -LiteralPath $MofPath -PathType Leaf)) { return }
    $manualIds = New-Object -TypeName System.Collections.Generic.HashSet[string] -ArgumentList ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($rule in @($Definition.Rules)) {
        $manualProperty = $rule.PSObject.Properties['IsManual']
        $idProperty = $rule.PSObject.Properties['Id']
        if ($null -ne $manualProperty -and [bool]$manualProperty.Value -and $null -ne $idProperty) { [void]$manualIds.Add([string]$idProperty.Value) }
    }
    if ($manualIds.Count -eq 0) { return }
    $bytes = [System.IO.File]::ReadAllBytes($MofPath)
    $encoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) { $encoding = [System.Text.Encoding]::Unicode }
    elseif ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $encoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true }
    $text = [System.IO.File]::ReadAllText($MofPath)
    $instances = [regex]::Matches($text, '(?ms)^instance of\s+[^\r\n]+\s+as\s+\$\w+\r?\n\{\r?\n.*?^\};\s*(?:\r?\n)?')
    if ($instances.Count -eq 0) { return }
    $builder = New-Object -TypeName System.Text.StringBuilder
    $position = 0
    $changed = $false
    foreach ($instance in $instances) {
        $idMatch = [regex]::Match($instance.Value, 'ResourceID = "\[[^\]]+\]\[(V-\d+)(?:\.[a-z])?\]')
        if ($idMatch.Success -and $manualIds.Contains($idMatch.Groups[1].Value)) {
            [void]$builder.Append($text.Substring($position, $instance.Index - $position))
            $position = $instance.Index + $instance.Length
            $changed = $true
        }
    }
    if (-not $changed) { return }
    [void]$builder.Append($text.Substring($position))
    $proceed = $false
    try {
        $proceed = $PSCmdlet.ShouldProcess($MofPath, 'Remove compiled resources for manual rules')
    } catch {
        throw "The compiled MOF cleanup did not run because the confirmation prompt failed: $($_.Exception.Message)"
    }
    if ($proceed) { [System.IO.File]::WriteAllText($MofPath, $builder.ToString(), $encoding) }
}
