# Get-ServiceNowUserList

<!-- Generated from the comment-based help in Scripts/General/Get-ServiceNowUserList.ps1. Edit the help there, not this page. -->

Prompts for domain credentials, checks them against Active Directory, and reads every ServiceNow user record into \$Users.

Script: [`Scripts/General/Get-ServiceNowUserList.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Get-ServiceNowUserList.ps1)

## Description

Get-UserCredentials prompts for domain\\username and password and binds over LDAP to the domain named in the entered domain\\username (LDAP://&lt;domain&gt;), with them. On a wrong password it warns, counts the attempt and asks again; after three failures it also waits 30 seconds before each further prompt. Once the bind succeeds, the script opens a ServiceNow session with the username (without the domain) and the password, using New-ServiceNowSession from the ServiceNow module, and reads every record of the sys\_user table with Get-ServiceNowRecord -IncludeTotalCount (which pages through all records and writes a "Getting &lt;n&gt; records..." warning) into \$Users. Nothing is written to the pipeline, and despite its name the script creates no incidents. Read-only.

## Syntax

```powershell
Get-ServiceNowUserList.ps1 [[-ServiceNowUrl] <string>] [<CommonParameters>]
```

## Parameters

### -ServiceNowUrl

Host name of the ServiceNow instance, without https:// (for example &lt;instance&gt;.service-now.com). Defaults to a placeholder that must be replaced.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: `'contoso.service-now.com'`
- Pipeline input: No

## Examples

### Example 1

```powershell
.\Get-ServiceNowUserList.ps1 -ServiceNowUrl <instance>.service-now.com
```

Prompts for credentials and reads the sys\_user table of that instance.

### Example 2

```powershell
. .\Get-ServiceNowUserList.ps1 -ServiceNowUrl <instance>.service-now.com
$Users.Count
```

Dot-sources the script so that \$Users stays in the session, then counts the records.

## Notes

Requires the ServiceNow module 5.0.0 or later (Install-Module ServiceNow), which replaced the copy of v1.1.0 removed in \#39. Needs network access to the domain and to the ServiceNow instance, and an account that ServiceNow accepts for basic authentication with read access to sys\_user.
