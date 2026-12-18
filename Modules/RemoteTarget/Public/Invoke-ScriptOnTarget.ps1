#Requires -Version 5.1

<#
.SYNOPSIS
    Defines Invoke-ScriptOnTarget, which runs a script block locally or on remote computers.
.DESCRIPTION
    This file defines Invoke-ScriptOnTarget; the function body has the parameter help. Running the
    file on its own only defines the function.
.EXAMPLE
    Import-Module ./Modules/RemoteTarget/RemoteTarget.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Part of the RemoteTarget module. Windows PowerShell 5.1 or PowerShell 7. Running the file
    changes nothing.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Invoke-ScriptOnTarget {
    <#
    .SYNOPSIS
        Runs a script block on the local computer, or on remote computers over WinRM or SSH.

    .DESCRIPTION
        Takes the target parameters of Invoke-Command, so a script that forwards them offers the
        same -ComputerName, -HostName and -Session parameters as the native cmdlets:

        - No target parameter: runs the script block in this process, with -ArgumentList as its
          arguments. The output is the script block's output, unchanged.
        - -ComputerName: opens one WinRM session per name with New-PSSession, runs the script
          block in them with Invoke-Command, and removes those sessions afterward, also when the
          script block fails.
        - -HostName, or -ComputerName with -SSHTransport: the same over SSH. SSH remoting needs
          PowerShell 7 on this computer and on the target, so on Windows PowerShell 5.1 this
          throws instead of falling back to WinRM.
        - -Session: runs in sessions the caller opened and leaves them open.
        - -BoundParameters: takes the caller's $PSBoundParameters, keeps only the target
          parameters above (ignoring the rest and any switch set to $false) and runs with them.

        Remote output carries PSComputerName, as Invoke-Command output does. A target that cannot
        be reached, or on which the script block throws, writes an error and the other targets
        still run, however many there are, unless -ErrorAction makes that error stop the command;
        the sessions that did open are removed either way. A module does not see a calling
        script's $ErrorActionPreference, so a script passes it as -ErrorAction. The script block
        runs on the target, so it must not call functions or modules that exist only on this
        computer; pass a repo module with -Module and the helper builds it in memory there. It
        gets its inputs from -ArgumentList, not from $using: variables, which do not work on the
        local path.

    .PARAMETER ScriptBlock
        The code to run. It receives -ArgumentList as its arguments.

    .PARAMETER ArgumentList
        The arguments passed to the script block, in order.

    .PARAMETER Module
        The path, on this computer, of each repo module manifest (.psd1) whose functions the
        script block needs on a remote target, for example
        Modules/SupportPath/SupportPath.psd1. Each module must be in the standard layout
        (README.md, "Module layout standard"). The helper sends the module source into the
        session and builds it in memory there, so nothing is installed on the target, and
        removes it afterward. On the target it checks the manifest's PowerShellVersion,
        CompatiblePSEditions and RequiredModules (by name) against the endpoint and refuses a mismatch
        with a message naming the module, what it needs and the remedy. The paths are also
        validated on the local path, where the calling script imports its modules itself and the
        helper does not. Needs a FullLanguage endpoint: a JEA endpoint refuses the wrapper before
        it can report anything, while a ConstrainedLanguage endpoint gets an error saying -Module
        needs FullLanguage. Inside a delivered module file $PSScriptRoot is empty, so a module
        that needs a path must take it from -ArgumentList. Aliases listed in AliasesToExport are
        exported.

    .PARAMETER ComputerName
        The computers to run on over WinRM, or over SSH with -SSHTransport. Scripts that used
        -Computer or -Server keep those names as aliases of their own -ComputerName.

    .PARAMETER Credential
        The account for the WinRM connection. Defaults to the current user.

    .PARAMETER Port
        The port for the WinRM or SSH connection. Defaults to the transport's default port.

    .PARAMETER UseSSL
        Connects over WinRM with HTTPS.

    .PARAMETER ConfigurationName
        The WinRM session configuration (endpoint) on the target, for example a JEA endpoint.

    .PARAMETER HostName
        The computers to run on over SSH. Each may be written user@host.

    .PARAMETER SSHTransport
        With -ComputerName, connects over SSH instead of WinRM.

    .PARAMETER UserName
        The account for the SSH connection. Defaults to the current user.

    .PARAMETER KeyFilePath
        The private key file for the SSH connection.

    .PARAMETER Subsystem
        The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

    .PARAMETER Session
        Sessions the caller opened. They are used as they are and never removed.

    .PARAMETER ThrottleLimit
        The most targets to connect to and run on at once. Defaults to the Invoke-Command
        default (32).

    .PARAMETER BoundParameters
        The caller's $PSBoundParameters. Only the target parameters of this command are used;
        every other key is ignored, so a script can forward all of its parameters in one call.

    .EXAMPLE
        Invoke-ScriptOnTarget -ScriptBlock { Get-Service -Name WinRM }

        Runs on the local computer. The output is the same as running Get-Service directly.

    .EXAMPLE
        Invoke-ScriptOnTarget -ComputerName PC01, PC02 -Credential $cred -ScriptBlock {
            param($Name)
            Get-Service -Name $Name
        } -ArgumentList 'WinRM'

        Opens WinRM sessions to PC01 and PC02, runs the script block in both, and removes the
        sessions. Each result has a PSComputerName property.

    .EXAMPLE
        Invoke-ScriptOnTarget -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519 -ScriptBlock { $PSVersionTable.PSVersion }

        Runs over SSH. Needs PowerShell 7 here and on server01.

    .EXAMPLE
        Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $Name -BoundParameters $PSBoundParameters

        Inside a script with the standard target parameters: runs locally when the user gave
        none, and on the targets the user named otherwise.

    .EXAMPLE
        Invoke-ScriptOnTarget -ComputerName PC01 -Module ./Modules/SupportPath/SupportPath.psd1 -ScriptBlock {
            param($Folder)
            Resolve-SupportPath -Kind Support -Path $Folder
        } -ArgumentList 'D:\Reports'

        Sends the SupportPath module source to PC01, builds it in memory there, and runs the
        script block against it. Nothing is installed on PC01.

    .NOTES
        Windows PowerShell 5.1 or PowerShell 7. WinRM needs PowerShell remoting enabled on each
        target and an account allowed to use it. SSH needs PowerShell 7 on both ends, with the
        powershell SSH subsystem configured on the target. Part of the RemoteTarget module.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/RemoteTarget/Invoke-ScriptOnTarget/
    .LINK
        Invoke-Command
    .LINK
        New-PSSession
    #>
    [CmdletBinding(DefaultParameterSetName = 'Local')]
    param (
        [Parameter(Mandatory = $true, Position = 0)]
        [scriptblock]$ScriptBlock,

        [object[]]$ArgumentList = @(),

        [string[]]$Module,

        [Parameter(Mandatory = $true, ParameterSetName = 'ComputerName')]
        [Parameter(Mandatory = $true, ParameterSetName = 'SSHComputerName')]
        [ValidateNotNullOrEmpty()]
        [string[]]$ComputerName,

        [Parameter(ParameterSetName = 'ComputerName')]
        [pscredential]$Credential,

        [Parameter(ParameterSetName = 'ComputerName')]
        [Parameter(ParameterSetName = 'SSHComputerName')]
        [Parameter(ParameterSetName = 'HostName')]
        [ValidateRange(1, 65535)]
        [int]$Port,

        [Parameter(ParameterSetName = 'ComputerName')]
        [switch]$UseSSL,

        [Parameter(ParameterSetName = 'ComputerName')]
        [ValidateNotNullOrEmpty()]
        [string]$ConfigurationName,

        [Parameter(Mandatory = $true, ParameterSetName = 'HostName')]
        [ValidateNotNullOrEmpty()]
        [string[]]$HostName,

        [Parameter(Mandatory = $true, ParameterSetName = 'SSHComputerName')]
        [switch]$SSHTransport,

        [Parameter(ParameterSetName = 'SSHComputerName')]
        [Parameter(ParameterSetName = 'HostName')]
        [ValidateNotNullOrEmpty()]
        [string]$UserName,

        [Parameter(ParameterSetName = 'SSHComputerName')]
        [Parameter(ParameterSetName = 'HostName')]
        [ValidateNotNullOrEmpty()]
        [string]$KeyFilePath,

        [Parameter(ParameterSetName = 'SSHComputerName')]
        [Parameter(ParameterSetName = 'HostName')]
        [ValidateNotNullOrEmpty()]
        [string]$Subsystem,

        [Parameter(Mandatory = $true, ParameterSetName = 'Session')]
        [ValidateNotNullOrEmpty()]
        [System.Management.Automation.Runspaces.PSSession[]]$Session,

        [Parameter(ParameterSetName = 'ComputerName')]
        [Parameter(ParameterSetName = 'SSHComputerName')]
        [Parameter(ParameterSetName = 'HostName')]
        [Parameter(ParameterSetName = 'Session')]
        [ValidateRange(1, 2147483647)]
        [int]$ThrottleLimit,

        [Parameter(Mandatory = $true, ParameterSetName = 'BoundParameters')]
        [AllowEmptyCollection()]
        [System.Collections.IDictionary]$BoundParameters
    )

    $arguments = @()
    if ($null -ne $ArgumentList) {
        $arguments = $ArgumentList
    }
    $setName = $PSCmdlet.ParameterSetName

    if ($setName -eq 'BoundParameters') {
        # The target parameters are the ones that belong to a target parameter set; -ScriptBlock,
        # -ArgumentList and the common parameters belong to every set. Reading them from this
        # command keeps the list from drifting when a parameter is added. Membership is read from
        # .Keys: a script's $PSBoundParameters has no callable one-argument Contains overload.
        $target = @{}
        foreach ($parameter in $MyInvocation.MyCommand.Parameters.Values) {
            $name = $parameter.Name
            if ($parameter.ParameterSets.ContainsKey('__AllParameterSets') -or $name -eq 'BoundParameters' -or $BoundParameters.Keys -notcontains $name) {
                continue
            }
            $value = $BoundParameters[$name]
            if ($parameter.SwitchParameter -and -not [bool]$value) {
                continue
            }
            $target[$name] = $value
        }
        # -Module belongs to every set, like -ScriptBlock and -ArgumentList, so the loop above
        # skips it; it is forwarded on its own so a script's -Module reaches the target. A
        # directly passed -Module wins over a Module key inside -BoundParameters, but the
        # dictionary's key still works when no -Module was bound.
        if ($PSBoundParameters.ContainsKey('Module')) {
            $target['Module'] = $Module
        } elseif ($BoundParameters.Keys -contains 'Module') {
            $target['Module'] = $BoundParameters['Module']
        }
        Invoke-ScriptOnTarget -ScriptBlock $ScriptBlock -ArgumentList $arguments @target
        return
    }

    if ($setName -eq 'Local') {
        if ($Module) {
            # Build and discard the payload so a bad -Module path fails locally too; the local
            # path still does not import the modules, the calling script imports its own.
            $null = Get-ScriptOnTargetModulePayload -Path $Module
        }
        # relative-import-ok: $ScriptBlock is a [scriptblock] parameter, not a path
        & $ScriptBlock @arguments
        return
    }

    if ($setName -eq 'HostName' -or $setName -eq 'SSHComputerName') {
        if (-not (Test-SshRemotingSupport)) {
            throw "SSH remoting (-HostName, or -ComputerName with -SSHTransport) needs PowerShell 7 on this computer and on the target, and this is Windows PowerShell $($PSVersionTable.PSVersion). Run the script from PowerShell 7, or use -ComputerName without -SSHTransport to connect over WinRM."
        }
    }

    $modulePayload = $null
    if ($Module) {
        # $using: cannot survive the text round trip, so refuse it here with a clear message
        # instead of letting it fail on the target.
        # Only a $using: of this script block itself; one inside a nested block, such as
        # ForEach-Object -Parallel on the target, is resolved there and still works.
        # The script block of a function (${function:Name}) has a FunctionDefinitionAst; its body is the block.
        $outerAst = $ScriptBlock.Ast
        if ($outerAst -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $outerAst = $outerAst.Body }
        $usingCount = @($outerAst.FindAll({
                    param($node)
                    if ($node -isnot [System.Management.Automation.Language.UsingExpressionAst]) { return $false }
                    $parent = $node.Parent
                    while ($parent -isnot [System.Management.Automation.Language.ScriptBlockAst]) { $parent = $parent.Parent }
                    $parent -eq $outerAst
                }, $true)).Count
        if ($usingCount -gt 0) {
            throw "-Module sends the script block to the target as text, so a `$using: variable cannot reach it. Pass the value with -ArgumentList instead."
        }
        # Read and validate the module sources before any session opens, so a bad -Module path
        # fails without leaving a session behind.
        $modulePayload = Get-ScriptOnTargetModulePayload -Path $Module
    }

    $sessions = $Session
    $sessionPrefix = "Invoke-ScriptOnTarget-$([guid]::NewGuid())"
    if ($setName -ne 'Session') {
        if ($setName -eq 'ComputerName') {
            $names = $ComputerName
            $nameParameter = 'ComputerName'
            $batchSize = $names.Count
            $optional = @('Credential', 'Port', 'UseSSL', 'ConfigurationName', 'ThrottleLimit')
        } else {
            $names = $HostName
            if ($setName -eq 'SSHComputerName') {
                $names = $ComputerName
            }
            $nameParameter = 'HostName'
            # New-PSSession has no -ThrottleLimit for SSH, so the limit is kept by connecting to
            # that many hosts per call. 32 is the default of the other remoting commands.
            $batchSize = [Math]::Min(32, $names.Count)
            if ($PSBoundParameters.ContainsKey('ThrottleLimit')) {
                $batchSize = [Math]::Min($ThrottleLimit, $names.Count)
            }
            $optional = @('UserName', 'KeyFilePath', 'Port', 'Subsystem')
        }
        $open = @{}
        foreach ($name in $optional) {
            if ($PSBoundParameters.ContainsKey($name)) {
                $open[$name] = $PSBoundParameters[$name]
            }
        }
    }

    try {
        if ($setName -ne 'Session') {
            Write-Verbose "Opening sessions to $($names -join ', ')."
            $returned = [System.Collections.Generic.List[object]]::new()
            for ($start = 0; $start -lt $names.Count; $start += $batchSize) {
                $end = [Math]::Min($start + $batchSize, $names.Count) - 1
                $open[$nameParameter] = $names[$start..$end]
                $open['Name'] = @($start..$end | ForEach-Object { "$sessionPrefix-$_" })
                $connectErrors = @()
                # A target that cannot be reached must not stop New-PSSession before it returns
                # the others; its error is written again here, so the caller's error preference
                # still applies to it. Assigning the output directly would put each error in the
                # caller's -ErrorVariable twice.
                New-PSSession @open -ErrorAction SilentlyContinue -ErrorVariable connectErrors |
                    ForEach-Object { $returned.Add($_) }
                foreach ($connectError in @($connectErrors)) {
                    $PSCmdlet.WriteError($connectError)
                }
            }
            $sessions = $returned.ToArray()
        }
        if (@($sessions).Count -eq 0) {
            return
        }
        $invoke = @{ Session = $sessions; ScriptBlock = $ScriptBlock }
        if ($null -ne $modulePayload) {
            # The wrapper builds the modules in memory and runs the caller's script block as
            # text, so the caller's arguments travel as data beside the payload.
            $invoke['ScriptBlock'] = Get-ScriptOnTargetModuleWrapper
            $invoke['ArgumentList'] = @($modulePayload, $ScriptBlock.ToString(), $arguments)
        } elseif ($arguments.Count -gt 0) {
            $invoke['ArgumentList'] = $arguments
        }
        if ($PSBoundParameters.ContainsKey('ThrottleLimit')) {
            $invoke['ThrottleLimit'] = $ThrottleLimit
        }
        try {
            Invoke-Command @invoke
        } catch [System.Management.Automation.RemoteException] {
            # With one open session, Invoke-Command lets a throw on the target stop the caller; with
            # several it writes an error. Writing it here gives the same result for any number.
            $PSCmdlet.WriteError($_)
        }
    } finally {
        if ($setName -ne 'Session') {
            # Found by name, not from the New-PSSession output: PowerShell registers a session
            # before it returns it, so an interruption can leave one that was never returned.
            $opened = @(Get-PSSession -Name "$sessionPrefix-*")
            if ($opened.Count -gt 0) {
                # A WhatIf or Confirm preference is about the script's work, not this cleanup.
                Remove-PSSession -Session $opened -WhatIf:$false -Confirm:$false
            }
        }
    }
}
