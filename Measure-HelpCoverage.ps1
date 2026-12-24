#Requires -Version 7.0

<#
.SYNOPSIS
    Grades comment-based help in Scripts/ and Modules/ against the repository help standard.

.DESCRIPTION
    Parses every .ps1 and .psm1 file under Scripts/ and Modules/ with the PowerShell
    language parser (no file is executed or dot-sourced) and grades its help against
    the standard in README.md ("Comment-based help standard"):

    - .SYNOPSIS and .DESCRIPTION
    - one .PARAMETER for every declared parameter
    - at least one .EXAMPLE, or two when the script or function takes parameters
    - .NOTES (prerequisites such as admin rights, a vendor agent, or required modules)

    A .ps1 file is graded once, on its script-level help, except a function library: a file
    with no script-level help whose top-level statements are all function definitions (no
    param() block, no begin/process blocks, no other top-level code) is graded per function,
    since the standard allows help as the first thing inside a function body.
    Libraries include module function files such as Modules/<Name>/Public/*.ps1 and
    Private/*.ps1; Private helpers are graded too, because the standard covers every .ps1
    under Modules/. A .ps1 that also runs code at top level is graded at script level,
    because its help must describe what running the script does; when such a file has no
    script-level help but defines functions, its Missing list starts with "top-level code
    outside functions; graded at script level", so the report says why any function help
    was not counted. A .psm1 file is graded per exported function:
    functions named in Export-ModuleMember -Function, or every top-level function when
    the module has no Export-ModuleMember call.

    A function defined inside another function is not a top-level item and cannot be
    graded at file level, so the scan also reports every such nested function in an
    "ungraded nested helpers" list. Known nested helpers that predate the check are listed
    in Tests/NestedHelpersBaseline.psd1; the list and -FailOnIncomplete cover only the
    nested helpers not in that baseline. Each baseline entry names one helper as
    'EnclosingFunction/NestedFunction', so it matches only that helper inside that function;
    list an entry twice to cover two such definitions. An entry that matches nothing is
    reported as stale and fails -FailOnIncomplete too, so the baseline only shrinks.

    Each item is Complete (meets every rule), Partial (has a .SYNOPSIS but misses at
    least one rule), or None (no .SYNOPSIS). Tests/ is exempt and never scanned. The
    standards gate fails on any item outside Tests/ that is not Complete (#156).

.PARAMETER RepoRoot
    Repository root that contains Scripts/ and Modules/. Defaults to the folder this
    script lives in.

.PARAMETER OutputPath
    Path of the JSON report. Defaults to help-coverage-report.json in RepoRoot (the
    file is gitignored). Pass an empty string to skip writing the report.

.PARAMETER FailOnIncomplete
    Exit with code 1 when any item is not Complete, the ungraded nested helpers list is
    not empty, or a nested-helper baseline entry is stale. Use this once help coverage is meant to be a blocking CI check.

.EXAMPLE
    .\Measure-HelpCoverage.ps1

    Prints a summary and the files missing help, and writes help-coverage-report.json.

.EXAMPLE
    .\Measure-HelpCoverage.ps1 -OutputPath '' -FailOnIncomplete

    Prints the summary without writing a report and exits 1 if any item is incomplete.

.NOTES
    Requires PowerShell 7.x. Reads files only; makes no changes outside
    OutputPath.

    Tests/Test-PowerShellStandards.ps1 dot-sources this file and calls Get-HelpCoverage, so the
    grading rules have one implementation and the gate fails on a grade below Complete (#156).
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$RepoRoot = $PSScriptRoot,

    [AllowEmptyString()]
    [string]$OutputPath,

    [switch]$FailOnIncomplete
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'

function Get-HelpGrade {
    <#
    .SYNOPSIS
        Grades one help block against the standard and returns Complete, Partial, or None plus the missing rules.
    #>
    param(
        [System.Management.Automation.Language.CommentHelpInfo]$Help,
        [string[]]$ParameterNames
    )

    # A caller that passes an empty array can arrive with $null: a function that emits nothing
    # returns nothing, and an empty array unrolls to nothing on the way in. @($null) is a
    # one-element array holding $null, so filter the empty entries out too.
    $names = @($ParameterNames | Where-Object { $_ })
    $missing = New-Object System.Collections.Generic.List[string]
    $hasSynopsis = $Help -and -not [string]::IsNullOrWhiteSpace($Help.Synopsis)
    if (-not $hasSynopsis) { $missing.Add('SYNOPSIS') }
    if (-not $Help -or [string]::IsNullOrWhiteSpace($Help.Description)) { $missing.Add('DESCRIPTION') }

    $documented = if ($Help) { @($Help.Parameters.Keys | ForEach-Object { $_.ToUpperInvariant() }) } else { @() }
    foreach ($name in $names) {
        if ($documented -notcontains $name.ToUpperInvariant()) { $missing.Add("PARAMETER $name") }
    }

    $requiredExamples = if ($names.Count -gt 0) { 2 } else { 1 }
    $exampleCount = if ($Help -and $Help.Examples) { $Help.Examples.Count } else { 0 }
    if ($exampleCount -lt $requiredExamples) {
        $missing.Add("EXAMPLE (have $exampleCount, need $requiredExamples)")
    }

    if (-not $Help -or [string]::IsNullOrWhiteSpace($Help.Notes)) { $missing.Add('NOTES') }

    $grade = if (-not $hasSynopsis) { 'None' } elseif ($missing.Count -eq 0) { 'Complete' } else { 'Partial' }
    [pscustomobject]@{ Grade = $grade; Missing = @($missing) }
}

function Get-ParameterName {
    param([System.Management.Automation.Language.ParameterAst[]]$Parameter)
    @($Parameter | Where-Object { $_ } | ForEach-Object { $_.Name.VariablePath.UserPath })
}

function Get-FunctionParameterName {
    param([System.Management.Automation.Language.FunctionDefinitionAst]$Function)
    $params = if ($Function.Body.ParamBlock) { $Function.Body.ParamBlock.Parameters } else { $Function.Parameters }
    Get-ParameterName $params
}

function Test-FunctionLibrary {
    <#
    .SYNOPSIS
        True when a parsed .ps1 holds only function definitions: no param() block, no
        begin/process/dynamicparam blocks, and every top-level statement defines a function.
    #>
    param([System.Management.Automation.Language.ScriptBlockAst]$Ast)
    if ($Ast.ParamBlock -or $Ast.BeginBlock -or $Ast.ProcessBlock -or $Ast.DynamicParamBlock) { return $false }
    if (-not $Ast.EndBlock -or $Ast.EndBlock.Statements.Count -eq 0) { return $false }
    foreach ($statement in $Ast.EndBlock.Statements) {
        if ($statement -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { return $false }
    }
    $true
}

function Get-HelpCoverage {
    <#
    .SYNOPSIS
        Grades the comment-based help of every file the standard covers.

    .DESCRIPTION
        Returns the grade of every script, function library function and exported module
        function under Scripts/ and Modules/, with the rules each one misses. The scan reads
        files and never executes them. Tests/ is exempt and is never scanned.

    .PARAMETER RepoRoot
        Repository root that contains Scripts/ and Modules/.

    .OUTPUTS
        An object with FilesScanned, Items, UngradedNestedHelpers and
        StaleNestedHelperEntries. Each item has File, Function, Grade and Missing. Each
        ungraded nested helper has File, Function, EnclosingFunction and Line. Each stale
        entry has File and Entry.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $RepoRoot
    )

    $root = (Resolve-Path -LiteralPath $RepoRoot -ErrorAction Stop).ProviderPath.TrimEnd('\', '/')
    $scanRoots = @('Scripts', 'Modules') | ForEach-Object { Join-Path -Path $root -ChildPath $_ } | Where-Object { Test-Path -LiteralPath $_ }
    if (@($scanRoots).Count -eq 0) {
        return [pscustomobject]@{ FilesScanned = 0; Items = @(); UngradedNestedHelpers = @(); StaleNestedHelperEntries = @() }
    }

    # Known nested helpers that predate the check: file -> list of 'Enclosing/Nested' entries.
    # Each entry is a count, so it covers exactly as many definitions as it is listed.
    $nestedBaseline = @{}
    $nestedBaselinePath = Join-Path -Path $root -ChildPath 'Tests/NestedHelpersBaseline.psd1'
    if (Test-Path -LiteralPath $nestedBaselinePath) {
        $baselineData = Import-PowerShellDataFile -LiteralPath $nestedBaselinePath
        foreach ($baselineFile in $baselineData.Keys) {
            foreach ($baselineEntry in @($baselineData[$baselineFile])) {
                $baselineKey = "$baselineFile|$baselineEntry"
                if ($nestedBaseline.ContainsKey($baselineKey)) {
                    $nestedBaseline[$baselineKey]++
                } else {
                    $nestedBaseline[$baselineKey] = 1
                }
            }
        }
    }

    $files = @(Get-ChildItem -Path $scanRoots -Recurse -File -Include '*.ps1', '*.psm1' | Sort-Object FullName)
    $nestedHelpers = @()

    $items = foreach ($file in $files) {
        $relative = $file.FullName.Substring($root.Length + 1) -replace '\\', '/'
        $tokens = $null
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)

        if ($null -ne $parseErrors -and $parseErrors.Count -gt 0) {
            [pscustomobject]@{ File = $relative; Function = $null; Grade = 'None'; Missing = @("parse error: $($parseErrors[0].Message)") }
            continue
        }

        foreach ($function in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) {
            $parent = $function.Parent
            $enclosing = $null
            while ($parent) {
                if ($parent -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                    $enclosing = $parent
                    break
                }
                $parent = $parent.Parent
            }
            if (-not $enclosing) {
                continue
            }
            $baselineKey = "$relative|$($enclosing.Name)/$($function.Name)"
            if ($nestedBaseline.ContainsKey($baselineKey) -and $nestedBaseline[$baselineKey] -gt 0) {
                $nestedBaseline[$baselineKey]--
            } else {
                $nestedHelpers += [pscustomobject]@{
                    File              = $relative
                    Function          = $function.Name
                    EnclosingFunction = $enclosing.Name
                    Line              = $function.Extent.StartLineNumber
                }
            }
        }

        if ($file.Extension -eq '.psm1') {
            $functions = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))

            $exportCalls = @($ast.FindAll({
                        param($n)
                        $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Export-ModuleMember'
                    }, $true))
            if ($exportCalls.Count -gt 0) {
                $exported = foreach ($call in $exportCalls) {
                    $call.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $_ -is [System.Management.Automation.Language.ArrayLiteralAst] } |
                        ForEach-Object { $_.SafeGetValue() }
                }
                $exported = @($exported | ForEach-Object { $_ } | Where-Object { $_ -is [string] -and $_ -ne 'Export-ModuleMember' })
                # Names passed in variables cannot be resolved statically; grade every function then.
                if ($exported.Count -gt 0 -and $exported -notcontains '*') {
                    $functions = @($functions | Where-Object { $exported -contains $_.Name })
                }
            }

            if ($functions.Count -eq 0) {
                # The standard applies per exported function; a module that defines none has nothing to grade.
                Write-Verbose "$relative defines no functions to grade; skipped."
                continue
            }

            foreach ($function in $functions) {
                $result = Get-HelpGrade -Help $function.GetHelpContent() -ParameterNames (Get-FunctionParameterName $function)
                [pscustomobject]@{ File = $relative; Function = $function.Name; Grade = $result.Grade; Missing = $result.Missing }
            }
        } else {
            $scriptHelp = $ast.GetHelpContent()
            $functions = @()
            if (-not $scriptHelp -and (Test-FunctionLibrary $ast)) {
                # A function library: nothing but function definitions. The standard allows help as
                # the first thing inside each function body, so grade the functions.
                $functions = @($ast.EndBlock.Statements)
            }

            if ($functions.Count -gt 0) {
                foreach ($function in $functions) {
                    $result = Get-HelpGrade -Help $function.GetHelpContent() -ParameterNames (Get-FunctionParameterName $function)
                    [pscustomobject]@{ File = $relative; Function = $function.Name; Grade = $result.Grade; Missing = $result.Missing }
                }
            } else {
                $params = if ($ast.ParamBlock) { $ast.ParamBlock.Parameters } else { @() }
                $result = Get-HelpGrade -Help $scriptHelp -ParameterNames (Get-ParameterName $params)
                $scriptMissing = @($result.Missing)
                $definesFunctions = $ast.EndBlock -and @($ast.EndBlock.Statements | Where-Object {
                        $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] }).Count -gt 0
                if (-not $scriptHelp -and $definesFunctions) {
                    # Say why any function help in the file was not counted, so the report does not
                    # read as if the file had no help at all.
                    $scriptMissing = @('top-level code outside functions; graded at script level') + $scriptMissing
                }
                [pscustomobject]@{ File = $relative; Function = $null; Grade = $result.Grade; Missing = $scriptMissing }
            }
        }
    }

    # An entry still holding a count matched no definition: the helper moved or was renamed.
    $staleEntries = @(foreach ($baselineKey in @($nestedBaseline.Keys | Sort-Object)) {
            for ($i = 0; $i -lt $nestedBaseline[$baselineKey]; $i++) {
                $parts = $baselineKey -split '\|', 2
                [pscustomobject]@{ File = $parts[0]; Entry = $parts[1] }
            }
        })

    [pscustomobject]@{
        FilesScanned             = $files.Count
        Items                    = @($items)
        UngradedNestedHelpers    = @($nestedHelpers)
        StaleNestedHelperEntries = $staleEntries
    }
}

# Run the report only when this file is invoked directly. The standards gate dot-sources the
# file to reuse Get-HelpCoverage, and a dot-source must not scan the tree or exit.
if ($MyInvocation.InvocationName -ne '.') {
    $repositoryRoot = (Resolve-Path -LiteralPath $RepoRoot -ErrorAction Stop).ProviderPath.TrimEnd('\', '/')

    $reportPath = $OutputPath
    if (-not $PSBoundParameters.ContainsKey('OutputPath')) {
        $reportPath = Join-Path -Path $repositoryRoot -ChildPath 'help-coverage-report.json'
    }

    $coverage = Get-HelpCoverage -RepoRoot $repositoryRoot
    $filesScanned = $coverage.FilesScanned
    $items = @($coverage.Items)
    $nestedHelpers = @($coverage.UngradedNestedHelpers)
    $staleEntries = @($coverage.StaleNestedHelperEntries)

    $total = $items.Count
    $byGrade = @{}
    foreach ($grade in 'Complete', 'Partial', 'None') { $byGrade[$grade] = @($items | Where-Object { $_.Grade -eq $grade }) }

    function Format-Percent([int]$Count) { if ($total) { [math]::Round($Count / $total * 100, 1) } else { 0 } }

    Write-Output "`n=== Comment-based help coverage (Scripts/ and Modules/) ==="
    Write-Output "Files scanned: $($filesScanned)   Items graded: $total (one per .ps1 or .ps1 library function, one per exported .psm1 function)"
    Write-Output "Complete: $($byGrade.Complete.Count) ($(Format-Percent $byGrade.Complete.Count)%)"
    Write-Output "Partial:  $($byGrade.Partial.Count) ($(Format-Percent $byGrade.Partial.Count)%)"
    Write-Output "None:     $($byGrade.None.Count) ($(Format-Percent $byGrade.None.Count)%)"

    Write-Output "`n=== Items without help, by folder ==="
    $byGrade.None | Group-Object { ($_.File -split '/')[0..1] -join '/' } | Sort-Object Count -Descending |
        ForEach-Object { Write-Output ("{0}: {1}" -f $_.Name, $_.Count) }

    Write-Output "`n=== Ungraded nested helpers ==="
    if ($nestedHelpers.Count -eq 0) {
        Write-Output 'None.'
    } else {
        foreach ($nested in $nestedHelpers) {
            Write-Output ("{0}:{1}: {2} nested inside {3}" -f $nested.File, $nested.Line, $nested.Function, $nested.EnclosingFunction)
        }
    }

    Write-Output "`n=== Stale nested-helper baseline entries ==="
    if ($staleEntries.Count -eq 0) {
        Write-Output 'None.'
    } else {
        foreach ($stale in $staleEntries) {
            Write-Output ("{0}: '{1}' matches no nested helper; remove it from Tests/NestedHelpersBaseline.psd1" -f $stale.File, $stale.Entry)
        }
    }

    if ($reportPath) {
        $writeReport = $false
        try {
            $writeReport = $PSCmdlet.ShouldProcess($reportPath, 'write the help-coverage report')
        } catch {
            # A non-interactive -Confirm cannot prompt; skip writing the report.
            $writeReport = $false
        }
        if ($writeReport) {
            [ordered]@{
                Standard              = 'README.md#comment-based-help-standard'
                FilesScanned          = $filesScanned
                ItemsGraded           = $total
                Complete              = $byGrade.Complete.Count
                Partial               = $byGrade.Partial.Count
                None                  = $byGrade.None.Count
                UngradedNestedHelpers = $nestedHelpers
                StaleNestedHelperEntries = $staleEntries
                Items                 = $items
            } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $reportPath -Encoding UTF8 -Confirm:$false
            Write-Output "`nReport written to: $reportPath"
        }
    }

    $incomplete = $byGrade.Partial.Count + $byGrade.None.Count
    if ($FailOnIncomplete -and ($incomplete -gt 0 -or $nestedHelpers.Count -gt 0 -or $staleEntries.Count -gt 0)) {
        $messages = @()
        if ($incomplete -gt 0) { $messages += "$incomplete item(s) do not meet the help standard." }
        if ($nestedHelpers.Count -gt 0) { $messages += "$($nestedHelpers.Count) ungraded nested helper(s) remain." }
        if ($staleEntries.Count -gt 0) { $messages += "$($staleEntries.Count) stale nested-helper baseline entr(ies) remain." }
        Write-Error ($messages -join ' ')
        exit 1
    }
}
