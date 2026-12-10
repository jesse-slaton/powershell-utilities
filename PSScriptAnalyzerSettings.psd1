# PSScriptAnalyzer settings for this repository.
#
# Enables the compatibility rules so Windows PowerShell 5.1 problems show up without a
# Windows host. Every other default rule still runs. CI reports these findings in the
# "PSScriptAnalyzer compatibility (informational)" step of the "PSScriptAnalyzer
# (informational)" job; to run them locally:
#
#   Invoke-ScriptAnalyzer -Path ./Scripts -Recurse -Settings ./PSScriptAnalyzerSettings.psd1 `
#       -IncludeRule PSUseCompatibleSyntax, PSUseCompatibleCommands, PSUseCompatibleTypes
#
# Invoke-ScriptAnalyzer (and the VS Code extension) also loads this file on its own when
# no -Settings is given and -Path is the repository root or a file directly in it.
# PSUseCompatibleSyntax reports at Error severity, so such a run with -Severity Error treats
# 7-only syntax as an error. Runs on files under Scripts/ or Modules/ (the Smoke tests) and
# -Path ./Scripts (CI) do not pick it up.
#
# The layout rules below (rules 2 and 10 of STANDARDS.md) are enforced by
# Tests/Test-PowerShellStandards.ps1, which runs the analyzer over the tree and compares the
# findings with Tests/StandardsBaseline.psd1 in both directions. Enable them here so editors
# and ad hoc runs use the same settings; the test is what fails the build.
#
# Profiles are the ones bundled with PSScriptAnalyzer 1.23.0 (compatibility_profiles/):
#   win-48_x64_10.0.17763.0_5.1.17763.316_x64_4.0.30319.42000_framework
#       Windows PowerShell 5.1 on Windows 10 1809 (client)
#   win-8_x64_10.0.17763.0_7.0.0_x64_3.1.2_core
#       PowerShell 7.0 on Windows Server 2019
@{
    Rules = @{
        PSUseCompatibleSyntax   = @{
            Enable         = $true
            TargetVersions = @('5.1', '7.0')
        }
        PSUseCompatibleCommands = @{
            Enable         = $true
            TargetProfiles = @(
                'win-48_x64_10.0.17763.0_5.1.17763.316_x64_4.0.30319.42000_framework'
                'win-8_x64_10.0.17763.0_7.0.0_x64_3.1.2_core'
            )
        }
        PSUseCompatibleTypes    = @{
            Enable         = $true
            TargetProfiles = @(
                'win-48_x64_10.0.17763.0_5.1.17763.316_x64_4.0.30319.42000_framework'
                'win-8_x64_10.0.17763.0_7.0.0_x64_3.1.2_core'
            )
        }

        # Layout rules (STANDARDS.md rules 2 and 10). Tests/Standards.Tests.ps1 fails on any
        # finding from these rules that Tests/StandardsBaseline.psd1 does not list, and on a
        # listed finding that no longer occurs, so the baseline can only shrink. The CI
        # analyzer job runs the same rules without continue-on-error.
        PSAvoidTrailingWhitespace = @{
            Enable = $true
        }
        PSUseConsistentIndentation = @{
            Enable              = $true
            Kind                = 'space'
            IndentationSize     = 4
            PipelineIndentation = 'IncreaseIndentationForFirstPipeline'
        }
        PSUseConsistentWhitespace  = @{
            Enable                          = $true
            CheckInnerBrace                 = $true
            CheckOpenBrace                  = $true
            CheckOpenParen                  = $true
            CheckOperator                   = $true
            CheckSeparator                  = $true
            CheckParameter                  = $true
            CheckPipe                      = $true
            CheckPipeForRedundantWhitespace = $true
            IgnoreAssignmentOperatorInsideHashTable = $true
        }
        PSPlaceOpenBrace           = @{
            Enable             = $true
            OnSameLine         = $true
            NewLineAfter       = $true
            IgnoreOneLineBlock = $true
        }
        PSPlaceCloseBrace          = @{
            Enable             = $true
            # False so `} else {`, `} catch {` and `} finally {` stay on one line, which is what
            # STANDARDS.md rule 10 requires. With $true the rule rejects the documented form.
            NewLineAfter       = $false
            IgnoreOneLineBlock = $true
            NoEmptyLineBefore  = $true
        }
        PSUseApprovedVerbs         = @{
            Enable = $true
        }
        # Reported at Warning by the rule itself; the gate fails on any finding from the rules it
        # runs, so it is an error there even though PSScriptAnalyzer settings cannot promote a
        # rule's severity.
        PSAvoidUsingInvokeExpression = @{
            Enable = $true
        }
    }
}
