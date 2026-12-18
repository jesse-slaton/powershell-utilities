#Requires -Version 5.1

<#
.SYNOPSIS
    Defines the private RemoteTarget helper that builds the script block -Module runs on a target.
.DESCRIPTION
    RemoteTarget.psm1 dot-sources this file to define Get-ScriptOnTargetModuleWrapper. Running the
    file on its own only defines the function.
.EXAMPLE
    Import-Module ./Modules/RemoteTarget/RemoteTarget.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Private to the RemoteTarget module. Invoke-ScriptOnTarget reaches the wrapper only through
    this function so tests can run it in a clean runspace.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Get-ScriptOnTargetModuleWrapper {
    <#
    .SYNOPSIS
        Returns the fixed script block that builds -Module modules in memory on a target.

    .DESCRIPTION
        Returns a script block that takes a module payload, the caller's script block text and the
        caller's arguments, and runs them so the payload is never written to a file and nothing is
        installed. Before building anything it checks that the session is FullLanguage, that no
        module with one of the payload's names is already loaded, and that each manifest's
        PowerShellVersion, CompatiblePSEditions and RequiredModules are met by the session, throwing
        one error per refusal that names the module, what it needs, what the session is, and the
        remedy. It then builds each module with New-Module, dot-sourcing every Private/*.ps1 and
        Public/*.ps1 file's text as its own script block (each file has its own param() and
        #Requires, so the files are never concatenated), sets strict mode inside it, exports
        exactly the manifest's FunctionsToExport and AliasesToExport, and imports the modules in
        order so a later one may call an earlier one. It then runs the caller's script block with
        the caller's arguments, having cleared its own variables so the block cannot resolve them,
        and returns the block's output unchanged; in a finally it removes the modules it loaded, so
        a session is left as it was found. The script block itself defines no functions and changes
        nothing.

    .EXAMPLE
        & (Get-ScriptOnTargetModuleWrapper) $payload $scriptBlockText $arguments

        Builds and imports the modules, runs the caller's script block, and removes the modules.

    .NOTES
        Needs a FullLanguage endpoint. A JEA endpoint (NoLanguage) refuses the wrapper script block
        itself before any check runs; only a ConstrainedLanguage endpoint reaches the friendly
        message that -Module needs FullLanguage. Aliases listed in a manifest's AliasesToExport are
        exported, also for a module whose own loader exports functions only. RequiredModules are
        checked by name only, not by version; a module earlier in the payload counts as available.
        Variables the caller block can still see all start with isot. $PSScriptRoot and $MyInvocation are empty inside a
        delivered module file, because the file text is dot-sourced in memory. Uses only syntax and
        APIs that Windows PowerShell 5.1 also has. Private to RemoteTarget.
    #>
    [CmdletBinding()]
    [OutputType([scriptblock])]
    param ()

    {
        param(
            $__iso_ModulePayload,
            $__iso_CallerScript,
            $__iso_CallerArgs
        )

        if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
            throw "-Module needs a FullLanguage endpoint. This session runs in $($ExecutionContext.SessionState.LanguageMode) language mode (a JEA or ConstrainedLanguage endpoint), which refuses New-Module and [scriptblock]::Create."
        }

        # Verify every module can run here, and that none shadows a module the session already has,
        # before building anything, so a refusal leaves the session untouched. Every local is named
        # isot* so the caller block, which sees this scope, finds none of its own names here.
        $isotEarlier = [System.Collections.Generic.List[string]]::new()
        foreach ($isotEntry in $__iso_ModulePayload) {
            if (@(Get-Module -Name $isotEntry.Name).Count -gt 0) {
                throw "-Module refuses to build '$($isotEntry.Name)': this session already has a module with that name. Remove it first, or open a fresh session."
            }
            # An export would hide a function or alias the session already has, and removing the
            # module afterward would not bring it back.
            foreach ($isotExport in @($isotEntry.FunctionsToExport) + @($isotEntry.AliasesToExport)) {
                # A name that is not defined is the expected case, so the lookup's not-found error is ignored.
                if (@(Get-Command -Name $isotExport -CommandType Function, Alias -ErrorAction Ignore).Count -gt 0) {
                    throw "-Module refuses to build '$($isotEntry.Name)': this session already has a command named '$isotExport', which the module would replace. Open a fresh session."
                }
            }
            $isotRemedy = 'Pass -ConfigurationName PowerShell.7, or use SSH, for this module.'
            if (@($isotEntry.CompatiblePSEditions) -contains 'Desktop' -and @($isotEntry.CompatiblePSEditions) -notcontains 'Core') {
                $isotRemedy = 'Connect over WinRM to the default Microsoft.PowerShell endpoint (Windows PowerShell 5.1) for this module; SSH cannot reach it.'
            }
            if ($isotEntry.PowerShellVersion -and $PSVersionTable.PSVersion -lt [version]$isotEntry.PowerShellVersion) {
                throw "-Module needs PowerShell $($isotEntry.PowerShellVersion) or later for '$($isotEntry.Name)', but this endpoint runs PowerShell $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition)). $isotRemedy"
            }
            if (@($isotEntry.CompatiblePSEditions).Count -gt 0 -and @($isotEntry.CompatiblePSEditions) -notcontains $PSVersionTable.PSEdition) {
                throw "-Module needs the $(@($isotEntry.CompatiblePSEditions) -join ', ') edition(s) for '$($isotEntry.Name)', but this endpoint is the $($PSVersionTable.PSEdition) edition. $isotRemedy"
            }
            foreach ($isotRequired in @($isotEntry.RequiredModules)) {
                # Checked by name only: a string, or the ModuleName of a hashtable specification.
                if ($isotRequired -is [System.Collections.IDictionary]) {
                    $isotRequired = $isotRequired['ModuleName']
                }
                if ([string]::IsNullOrWhiteSpace([string]$isotRequired) -or $isotEarlier -contains $isotRequired) {
                    continue
                }
                if (@(Get-Module -ListAvailable -Name $isotRequired).Count -eq 0 -and @(Get-Module -Name $isotRequired).Count -eq 0) {
                    throw "-Module needs the module '$isotRequired' for '$($isotEntry.Name)', but it is not available in this session ($($PSVersionTable.PSVersion) $($PSVersionTable.PSEdition)). Install it on the target first."
                }
            }
            $isotEarlier.Add($isotEntry.Name)
        }

        $isotLoaded = [System.Collections.Generic.List[object]]::new()
        try {
            foreach ($isotEntry in $__iso_ModulePayload) {
                $isotBuildArguments = @($isotEntry.PrivateFiles), @($isotEntry.PublicFiles), @($isotEntry.FunctionsToExport), @($isotEntry.AliasesToExport)
                $isotBuilt = New-Module -Name $isotEntry.Name -ScriptBlock {
                    param($PrivateFiles, $PublicFiles, $FunctionsToExport, $AliasesToExport)
                    Set-StrictMode -Version 3.0
                    foreach ($file in $PrivateFiles) {
                        # relative-import-ok: dot-sources a script block built from module file text, not a path
                        . ([scriptblock]::Create($file))
                    }
                    foreach ($file in $PublicFiles) {
                        # relative-import-ok: dot-sources a script block built from module file text, not a path
                        . ([scriptblock]::Create($file))
                    }
                    if (@($AliasesToExport).Count -gt 0) {
                        Export-ModuleMember -Function $FunctionsToExport -Alias $AliasesToExport
                    } else {
                        Export-ModuleMember -Function $FunctionsToExport
                    }
                } -ArgumentList $isotBuildArguments
                if ($null -eq $isotBuilt) {
                    # A parse error in a source file is written as an error and New-Module returns nothing.
                    throw "-Module could not build '$($isotEntry.Name)'. Check its source files for parse errors."
                }
                Import-Module -ModuleInfo $isotBuilt -ErrorAction Stop
                $isotLoaded.Add($isotBuilt)
            }
            $isotCallerBlock = [scriptblock]::Create($__iso_CallerScript)
            $isotCallerArguments = $__iso_CallerArgs
            # The caller block would otherwise resolve the wrapper's variables through dynamic
            # scoping; clear all but the three still needed, which keep their isot names.
            Remove-Variable -Name __iso_ModulePayload, __iso_CallerScript, __iso_CallerArgs, isotEntry, isotBuilt, isotBuildArguments, isotEarlier, isotRemedy, isotRequired, isotExport -ErrorAction Ignore
            # relative-import-ok: the caller script block and its arguments, not a path
            & $isotCallerBlock @isotCallerArguments
        } finally {
            foreach ($isotBuilt in $isotLoaded) {
                # A failure to remove a module the wrapper loaded must not hide the script block's result.
                # A WhatIf or Confirm preference set by the caller block is about its own work, not this cleanup.
                Remove-Module -ModuleInfo $isotBuilt -Force -WhatIf:$false -Confirm:$false -ErrorAction SilentlyContinue
            }
        }
    }
}
