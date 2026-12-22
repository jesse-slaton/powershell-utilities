#Requires -Version 5.1

<#
.SYNOPSIS
    Compiles the PowerSTIG baseline to a MOF file in a new temp folder.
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
    $matches = [regex]::Matches($text, '(?ms)^instance of\s+[^\r\n]+\s+as\s+\$\w+\r?\n\{\r?\n.*?^\};\s*(?:\r?\n)?')
    if ($matches.Count -eq 0) { return }
    $builder = New-Object -TypeName System.Text.StringBuilder
    $position = 0
    $changed = $false
    foreach ($instance in $matches) {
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

function Invoke-StigMofCompile {
    <#
    .SYNOPSIS
        Compiles the PowerSTIG baseline to a MOF file in a new temp folder.

    .DESCRIPTION
        Writes the configuration from Get-StigConfigurationText to a unique folder under $env:TEMP,
        dot-sources and runs it, and returns MofPath and TempDirectory; the caller removes the folder.
        When -Definition is given, removes compiled resource instances whose rule ID the definition
        marks as manual, because PowerSTIG 4.30.0 can emit a resource for a malformed rule with
        dscresource None inside an automated rule type (Windows Server 2025 STIG V-278193.c). The
        file keeps its original encoding and byte order mark. When compiling fails, the folder is
        removed and the original error is thrown. Compiling a MOF applies no configuration.

    .PARAMETER Target
        Target from Resolve-StigAuditTarget.

    .PARAMETER StigVersion
        STIG version from Select-StigRelease.

    .PARAMETER DomainName
        Domain name to pass to PowerSTIG. Empty by default.

    .PARAMETER ForestName
        Forest name to pass to PowerSTIG. Empty by default.

    .PARAMETER SkipRule
        Rule IDs for PowerSTIG to skip, such as 'V-253291'. Empty by default, which compiles the whole
        baseline. Each ID must match V-<digits> with an optional .<letter> suffix. PowerSTIG skips a
        rule whose full ID, or the part before the dot, is listed; it never matches by prefix.

    .PARAMETER Definition
        Optional definition from Get-StigDefinition for the target and STIG version. When given, any
        compiled resource instance whose rule ID the definition marks as manual is removed from the
        MOF. Empty by default, which leaves the compiled MOF unchanged.

    .EXAMPLE
        $compile = Invoke-StigMofCompile -Target $target -StigVersion '2.3'

        Compiles the MOF and keeps its path in $compile.MofPath.

    .EXAMPLE
        Invoke-StigMofCompile -Target $target -StigVersion $stigVersion -DomainName $domain.DomainName -ForestName $domain.ForestName

        Compiles the MOF with the domain and forest names.

    .EXAMPLE
        Invoke-StigMofCompile -Target $target -StigVersion $stigVersion -SkipRule 'V-253260', 'V-253261' -Definition $definition

        Compiles the MOF with the two rules turned into PowerSTIG skip resources and removes any
        leaked resource for a manual rule.

    .NOTES
        Part of the DisaStig module. Needs PowerSTIG 4.30.0 and its required modules. Writes only under
        $env:TEMP.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/DisaStig/Invoke-StigMofCompile/
    #>
    param($Target, [string]$StigVersion, [string]$DomainName = '', [string]$ForestName = '', [string[]]$SkipRule = @(), $Definition)
    $tempDirectory = Join-Path -Path $env:TEMP -ChildPath ('StigAudit-' + [guid]::NewGuid().ToString('N'))
    $configFile = Join-Path -Path $tempDirectory -ChildPath 'StigAuditConfiguration.ps1'
    $utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
    try {
        # Internal scratch files: the caller's single confirmation covers them, so they never prompt.
        $null = New-Item -ItemType Directory -Path $tempDirectory -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
        [System.IO.File]::WriteAllText($configFile, (Get-StigConfigurationText -Target $Target -StigVersion $StigVersion -DomainName $DomainName -ForestName $ForestName -SkipRule $SkipRule), $utf8NoBom)
        . $configFile
        $null = StigAuditConfiguration -OutputPath $tempDirectory
        $mofPath = Join-Path -Path $tempDirectory -ChildPath 'localhost.mof'
        if (-not (Test-Path -LiteralPath $mofPath -PathType Leaf)) { throw "PowerSTIG configuration did not produce $mofPath." }
        if ($null -ne $Definition) { Remove-StigManualRuleResource -MofPath $mofPath -Definition $Definition -Confirm:$false -WhatIf:$false }
        return [pscustomobject]@{ MofPath = $mofPath; TempDirectory = $tempDirectory }
    } catch {
        if (Test-Path -LiteralPath $tempDirectory) { Remove-Item -LiteralPath $tempDirectory -Recurse -Force -ErrorAction SilentlyContinue -WhatIf:$false -Confirm:$false }  # keep the original compile error
        throw
    }
}
