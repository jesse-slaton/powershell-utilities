#Requires -Version 7.0
#Requires -Modules @{ ModuleName = 'ServiceNow'; ModuleVersion = '5.0.0' }

<#
.SYNOPSIS
    Prompts for domain credentials, checks them against Active Directory, and returns every
    ServiceNow user record.

.DESCRIPTION
    Get-UserCredential prompts for domain\username and password and binds over LDAP to
    the domain named in the entered domain\username (LDAP://<domain>), with them. On a
    wrong password it warns and asks again. After three failures the script stops with an
    error and sends nothing to ServiceNow, so that it does not lock the account. A domain
    that cannot be reached counts as a failure too; a blank password does not. Each run
    starts a new count, so wait about 15 minutes before you try again. Once the bind succeeds, the script opens a ServiceNow session with the
    username (without the domain) and the password, using New-ServiceNowSession from the
    ServiceNow module, and reads every record of the sys_user table with
    Get-ServiceNowRecord -IncludeTotalCount (which pages through all records and writes
    a "Getting <n> records..." warning). Despite its former name the script creates no
    incidents. Read-only.

    A normal run writes the records to the pipeline, and nothing when there are none. A
    dot-sourced run writes nothing: it puts the records in $users and leaves the
    functions in the session.

.PARAMETER ServiceNowUrl
    Host name of the ServiceNow instance, without https:// (for example
    <instance>.service-now.com). It has no default, because the script sends your user name
    and password to it.

.EXAMPLE
    .\Get-ServiceNowUserList.ps1 -ServiceNowUrl <instance>.service-now.com |
        Select-Object -Property user_name, name

    Prompts for credentials, reads the sys_user table of that instance and shows two
    properties of each record.

.EXAMPLE
    . .\Get-ServiceNowUserList.ps1 -ServiceNowUrl <instance>.service-now.com
    @($users).Count

    Dot-sources the script so that $users stays in the session, then counts the records.

.NOTES
    Requires the ServiceNow module 5.0.0 or later (Install-Module ServiceNow), which
    replaced the copy of v1.1.0 removed in #39. Needs network access to the domain and to
    the ServiceNow instance, and an account that ServiceNow accepts for basic
    authentication with read access to sys_user. Dot-sourcing the script sets strict mode
    -Version 3.0 in the caller's session.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Get-ServiceNowUserList/
#>
[CmdletBinding()]
param(
    # ServiceNow instance host name, without https://.
    [Parameter(Mandatory)]
    [string]$ServiceNowUrl
)

Set-StrictMode -Version 3.0

function Get-UserCredential {
    [CmdletBinding()]
    param()

    Set-StrictMode -Version 3.0
    $counter = 0
    $more = $true
    while ($more) {
        # Collect the username and password and store in credential object.
        $Script:UserName = Read-Host -Prompt 'Please enter your domain\username'
        $Script:Password = Read-Host -AsSecureString -Prompt 'Please enter your password'

        if ($Script:Password -and $Script:Password.Length -eq 0) {
            Write-Warning -Message 'The password is blank. Please try again.'
            continue
        }

        try {
            $credential = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList $userName, $password

            # Build the current domain
            $currentDomain = 'LDAP://{0}' -f $credential.GetNetworkCredential().Domain

            # Get the user\password. The GetNetworkCredential only works for the password because the current user
            # is the one who entered it.  Shouldn't be accessible to anything\one else.
            $Script:UserName = $credential.GetNetworkCredential().UserName

            $password2 = $credential.GetNetworkCredential().Password
        } catch {
            Write-Warning -Message ('There was a problem with what you entered: {0}' -f $_.exception.message)
            continue
        }

        # Do a quick query against the domain to authenticate the user.
        $dom = New-Object -TypeName System.DirectoryServices.DirectoryEntry -ArgumentList $currentDomain, $userName, $password2
        # A failed bind raises no error here: the name is null, for a wrong password and for an unreachable domain.
        # If we get a result back with a name property then we're good to go and we can store the credential.
        if ($dom.name) {
            Write-Output $credential
            $more = $false
            Remove-Variable password2 -Force
        } else {
            $counter++
            if ($counter -ge 3) {
                $message = "The domain check for $userName failed $counter times. The password is wrong, or the domain cannot be reached. Wait about 15 minutes before you run this again, so that the account does not lock."
                $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                        [System.Security.Authentication.AuthenticationException]::new($message), 'TooManyFailedAttempts',
                        [System.Management.Automation.ErrorCategory]::AuthenticationError, $null))
            }

            Write-Warning -Message ('The password you entered for {0} was incorrect.  Attempts {1}. Please try again.' -f $userName, $counter)
        }
    }
} #end Function Get-UserCredential

function Get-ServiceNowUserList {
    <#
    .SYNOPSIS
        Prompts for domain credentials, opens a ServiceNow session with them and returns every sys_user record.

    .PARAMETER ServiceNowUrl
        Host name of the ServiceNow instance, without https://.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$ServiceNowUrl
    )

    Set-StrictMode -Version 3.0
    # Passed on, because the error would otherwise end only this one statement.
    try { $null = Get-UserCredential } catch { $PSCmdlet.ThrowTerminatingError($_) }

    # ServiceNow gets the username without the domain, as the former hand-built Basic header did.
    $serviceNowCredential = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList $Script:UserName, $Script:Password
    $null = New-ServiceNowSession -Url $ServiceNowUrl -Credential $serviceNowCredential

    # Without -IncludeTotalCount the module returns only the first 10 records.
    Get-ServiceNowRecord -Table sys_user -IncludeTotalCount
}

# Emptied first, so a failed dot-sourced run does not leave the records of an earlier one.
$users = @()
$users = Get-ServiceNowUserList -ServiceNowUrl $ServiceNowUrl

# A dot-sourced run keeps the records in the session and writes nothing.
if ($MyInvocation.InvocationName -ne '.') {
    $users
}
