function ConvertTo-AgentItem {
    <#
    .SYNOPSIS
        Checks one planned item and returns a copy with sorted properties and normalized paths.

    .DESCRIPTION
        Only simple values are allowed, so the plan token covers all of the item. Each path
        property must be present and is checked against the allowed root.

    .PARAMETER InputObject
        The item that the script's GetItem block returned.

    .PARAMETER PathProperty
        The properties that hold a path.

    .PARAMETER Root
        The normalized allowed root.

    .PARAMETER Number
        The position of the item, for error messages.

    .EXAMPLE
        ConvertTo-AgentItem -InputObject @{ Path = $file } -PathProperty Path -Root $root -Number 1

    .EXAMPLE
        ConvertTo-AgentItem -InputObject $record -PathProperty Path, Destination -Root $root -Number 2

    .NOTES
        Private to the AgentContract module.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [string[]]$PathProperty,

        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [int]$Number
    )

    $source = [System.Collections.Generic.SortedDictionary[string, object]]::new([System.StringComparer]::Ordinal)
    if ($InputObject -is [System.Collections.IDictionary]) {
        foreach ($key in $InputObject.Keys) { $source[[string]$key] = $InputObject[$key] }
    } elseif ($InputObject -is [System.Management.Automation.PSCustomObject]) {
        foreach ($property in $InputObject.PSObject.Properties) { $source[$property.Name] = $property.Value }
    } else {
        Exit-AgentContract -Kind internal -Message "Item $Number is not a hashtable or custom object." -Hint 'Report this to the script owner.'
    }

    $item = [ordered]@{}
    foreach ($name in $source.Keys) {
        $value = $source[$name]
        if ($null -ne $value) {
            $value = $value.PSObject.BaseObject
            if ($value -isnot [string] -and $value -isnot [bool] -and $value -isnot [int] -and $value -isnot [long]) {
                Exit-AgentContract -Kind internal -Message "Item $Number has a $name value that is not a string, whole number or boolean." -Hint 'Report this to the script owner.'
            }
        }
        $item[$name] = $value
    }
    foreach ($name in $PathProperty) {
        if (-not $item.Contains($name)) {
            Exit-AgentContract -Kind internal -Message "Item $Number has no $name value." -Hint 'Report this to the script owner.'
        }
        $item[$name] = Resolve-AgentPath -Path $item[$name] -Root $Root -Label "Item $Number ($name)"
    }
    [pscustomobject]$item
}

function Get-AgentPlanToken {
    <#
    .SYNOPSIS
        Returns the plan token: a SHA-256 fingerprint of the operation, the root and the items.

    .DESCRIPTION
        The same operation, root and ordered item list always give the same token, and any
        difference gives another one. It holds no secret and proves no approval.

    .PARAMETER Operation
        The operation name.

    .PARAMETER Root
        The normalized allowed root.

    .PARAMETER Item
        The complete list from ConvertTo-AgentItem, in order.

    .EXAMPLE
        Get-AgentPlanToken -Operation 'create folders' -Root $root -Item $items

    .EXAMPLE
        Get-AgentPlanToken -Operation 'create folders' -Root $root -Item @()

    .NOTES
        Private to the AgentContract module.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [string]$Operation,

        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Item
    )

    $canonical = ConvertTo-AgentJson -InputObject ([ordered]@{ format = 1; operation = $Operation; root = $Root; items = $Item })
    $bytes = [System.Text.Encoding]::ASCII.GetBytes($canonical)
    [System.Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
}

function Confirm-AgentPlan {
    <#
    .SYNOPSIS
        Asks the script's ShouldProcess once for the whole plan, before the first change.

    .DESCRIPTION
        Stops with the confirmation_required kind when the answer is no, or when -Confirm is in
        effect and nobody can answer.

    .PARAMETER Cmdlet
        The script's $PSCmdlet.

    .PARAMETER Target
        What will be changed.

    .PARAMETER Action
        The operation name.

    .EXAMPLE
        Confirm-AgentPlan -Cmdlet $Cmdlet -Target '3 item(s)' -Action 'create folders'

    .EXAMPLE
        Confirm-AgentPlan -Cmdlet $contract.Cmdlet -Target $target -Action $contract.Operation

    .NOTES
        Private to the AgentContract module.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [System.Management.Automation.PSCmdlet]$Cmdlet,

        [Parameter(Mandatory)]
        [string]$Target,

        [Parameter(Mandatory)]
        [string]$Action
    )

    $approved = $false
    try {
        # With -Verbose, ShouldProcess writes to the console, which must stay out of stdout. A
        # person at a real console still gets the question.
        if ([System.Console]::IsOutputRedirected) {
            $approved = Invoke-AgentQuietly -QuietBlock { $Cmdlet.ShouldProcess($Target, $Action) }
        } else {
            $approved = $Cmdlet.ShouldProcess($Target, $Action)
        }
    } catch {
        $approved = $false
    }
    if (-not $approved) {
        Exit-AgentContract -Kind confirmation_required -Message 'The change was not confirmed.' -Hint 'Leave out -Confirm for an approved unattended run, or run the script at a console.'
    }
}

function Invoke-AgentRun {
    <#
    .SYNOPSIS
        Does the whole run of an agent-callable script and returns the exit code and JSON text.

    .DESCRIPTION
        Checks in this order: the script's own table, the parameter values, the allowed root, the
        paths, every item, the item cap, the plan token. Only then are items tested and changed.
        Prints nothing.

    .PARAMETER Contract
        The contract hashtable built by Invoke-AgentContract.

    .EXAMPLE
        Invoke-AgentRun -Contract $contract

    .EXAMPLE
        $outcome = Invoke-AgentRun -Contract $contract
        $outcome.ExitCode

    .NOTES
        Private to the AgentContract module. Returns ExitCode and Json.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [hashtable]$Contract
    )

    $changedCount = 0
    $hasStarted = $false
    try {
        $cmdlet = $Contract.Cmdlet
        $rules = @(Get-AgentParameterRule -Contract $Contract)
        $bound = $cmdlet.MyInvocation.BoundParameters
        if ($bound.ContainsKey('Describe') -and $bound['Describe']) {
            $description = [ordered]@{
                operation  = $Contract.Operation
                maxItems   = $Contract.MaxItem
                parameters = $rules
                exitCodes  = @(Get-AgentExitCode)
            }
            return [pscustomobject]@{ ExitCode = 0; Json = ConvertTo-AgentJson -InputObject $description }
        }

        $ownRules = @($rules | Where-Object { $_.name -in @($Contract.Parameter.Keys) })
        $values = [ordered]@{}
        if ($ownRules.Count -gt 0) {
            $values = Get-AgentParameterValue -Rule $ownRules -BoundParameter $bound
        }
        $root = Get-AgentAllowedRoot
        foreach ($rule in $ownRules) {
            if ($rule.type -eq 'path' -and $null -ne $values[$rule.name]) {
                $values[$rule.name] = Resolve-AgentPath -Path $values[$rule.name] -Root $root -Label "-$($rule.name)" -MustExist:$rule.mustExist
            }
        }

        # The script's blocks run in the script's scope, so its preferences are set there: errors
        # and failing native commands stop the run, and warnings are always collected.
        $scope = $cmdlet.SessionState.PSVariable
        $isApply = $bound.ContainsKey('Apply') -and [bool]$bound['Apply'] -and -not $scope.GetValue('WhatIfPreference')
        $scope.Set('ErrorActionPreference', 'Stop')
        $scope.Set('PSNativeCommandUseErrorActionPreference', $true)
        $scope.Set('WarningPreference', 'Continue')
        $scope.Set('ProgressPreference', 'SilentlyContinue')  # a progress bar is console text

        $warnings = [System.Collections.Generic.List[string]]::new()
        $number = 0
        $items = @(
            foreach ($raw in @(Invoke-AgentCallback -ScriptBlock $Contract.GetItem -ArgumentObject ([pscustomobject]$values) -Warning $warnings)) {
                $number++
                ConvertTo-AgentItem -InputObject $raw -PathProperty $Contract.PathProperty -Root $root -Number $number
            }
        )
        $isTruncated = $items.Count -gt $Contract.MaxItem
        if ($isTruncated -and $isApply) {
            Exit-AgentContract -Kind refused -Message "The plan has $($items.Count) items and the limit is $($Contract.MaxItem)." -Hint 'Narrow the request and start again with a dry run.'
        }
        $token = $null
        if ($isTruncated) {
            $warnings.Add("The plan has $($items.Count) items and the limit is $($Contract.MaxItem). Only the first $($Contract.MaxItem) are listed, and there is no plan token.")
        } else {
            $token = Get-AgentPlanToken -Operation $Contract.Operation -Root $root -Item $items
        }
        if ($isApply) {
            $given = [string]$bound['PlanToken']
            if ([string]::IsNullOrWhiteSpace($given)) {
                Exit-AgentContract -Kind confirmation_required -Message 'Apply needs a plan token.' -Hint 'Run without -Apply, review the items, and pass its planToken as -PlanToken.'
            }
            if (-not [string]::Equals($given, $token, [System.StringComparison]::Ordinal)) {
                Exit-AgentContract -Kind confirmation_required -Message 'The plan token does not match the current plan.' -Hint 'The items changed since the dry run. Run without -Apply and review them again.'
            }
        }

        $steps = @(
            foreach ($item in ($items | Select-Object -First $Contract.MaxItem)) {
                $answer = @(Invoke-AgentCallback -ScriptBlock $Contract.TestItem -ArgumentObject $item -Warning $warnings)
                if ($answer.Count -ne 1 -or $answer[0] -isnot [bool]) {
                    Exit-AgentContract -Kind internal -Message 'The TestItem block did not return one boolean.' -Hint 'Report this to the script owner.'
                }
                [pscustomobject][ordered]@{ state = if ($answer[0]) { 'unchanged' } else { 'pending' }; item = $item }
            }
        )
        $pending = @($steps | Where-Object { $_.state -eq 'pending' })
        if ($isApply -and $pending.Count -gt 0) {
            Confirm-AgentPlan -Cmdlet $cmdlet -Target "$($pending.Count) item(s) under $root" -Action $Contract.Operation
            # The plan is confirmed as a whole; a second question halfway would leave it half done.
            $scope.Set('ConfirmPreference', 'None')
            foreach ($step in $pending) {
                foreach ($name in $Contract.PathProperty) {
                    $null = Resolve-AgentPath -Path $step.item.$name -Root $root -Label "A planned item ($name)"
                }
                $hasStarted = $true
                $null = Invoke-AgentCallback -ScriptBlock $Contract.SetItem -ArgumentObject $step.item -Warning $warnings
                $step.state = 'changed'
                $changedCount++
            }
        }

        $result = [ordered]@{
            operation  = $Contract.Operation
            mode       = if ($isApply) { 'apply' } else { 'dry_run' }
            changed    = $changedCount -gt 0
            root       = $root
            totalItems = $items.Count
            maxItems   = $Contract.MaxItem
            truncated  = $isTruncated
            planToken  = $token
            items      = $steps
            warnings   = @($warnings)
        }
        [pscustomobject]@{ ExitCode = 0; Json = ConvertTo-AgentJson -InputObject $result }
    } catch {
        ConvertTo-AgentFailure -ErrorRecord $_ -ChangedCount $changedCount -HasStarted:$hasStarted
    }
}
