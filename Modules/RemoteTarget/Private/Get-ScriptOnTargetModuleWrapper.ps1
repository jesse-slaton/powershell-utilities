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
        installed. It builds each module with New-Module, dot-sourcing every Private/*.ps1 and
        Public/*.ps1 file's text as its own script block (each file has its own param() and
        #Requires, so the files are never concatenated), sets strict mode inside it, exports
        exactly the manifest's FunctionsToExport and AliasesToExport, and imports the modules in
        order so a later one may call an earlier one. It then runs the caller's script block with
        the caller's arguments and returns its output unchanged, and in a finally removes the
        modules it loaded, so a caller-owned session is left as it was found. The script block
        itself defines no functions and changes nothing.

    .EXAMPLE
        & (Get-ScriptOnTargetModuleWrapper) $payload $scriptBlockText $arguments

        Builds and imports the modules, runs the caller's script block, and removes the modules.

    .NOTES
        Needs a FullLanguage endpoint: a JEA or ConstrainedLanguage endpoint refuses New-Module and
        [scriptblock]::Create, and the script block throws an error that says so. Uses only syntax
        and APIs that Windows PowerShell 5.1 also has. Private to RemoteTarget.
    #>
    [CmdletBinding()]
    [OutputType([scriptblock])]
    param ()

    {
        param(
            $ModulePayload,
            $CallerScript,
            $CallerArgs
        )

        if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
            throw "-Module needs a FullLanguage endpoint. This session runs in $($ExecutionContext.SessionState.LanguageMode) language mode (a JEA or ConstrainedLanguage endpoint), which refuses New-Module and [scriptblock]::Create."
        }

        $loaded = [System.Collections.Generic.List[object]]::new()
        try {
            foreach ($entry in $ModulePayload) {
                $moduleArguments = @($entry.PrivateFiles), @($entry.PublicFiles), @($entry.FunctionsToExport), @($entry.AliasesToExport)
                $module = New-Module -Name $entry.Name -ScriptBlock {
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
                } -ArgumentList $moduleArguments
                Import-Module -ModuleInfo $module -ErrorAction Stop
                $loaded.Add($module)
            }
            $caller = [scriptblock]::Create($CallerScript)
            # relative-import-ok: the caller script block and its arguments, not a path
            & $caller @CallerArgs
        } finally {
            foreach ($module in $loaded) {
                # A failure to remove a module the wrapper loaded must not hide the script block's result.
                Remove-Module -ModuleInfo $module -Force -ErrorAction SilentlyContinue
            }
        }
    }
}
