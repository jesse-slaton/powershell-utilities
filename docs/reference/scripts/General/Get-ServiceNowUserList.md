# Get-ServiceNowUserList

<!-- Generated from the comment-based help in Scripts/General/Get-ServiceNowUserList.ps1. Edit the help there, not this page. -->

Prompts for domain credentials, checks them against Active Directory, and returns every ServiceNow user record.

Script: [`Scripts/General/Get-ServiceNowUserList.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Get-ServiceNowUserList.ps1)

## Description

Get-UserCredential prompts for domain\\username and password and binds over LDAP to the domain named in the entered domain\\username (LDAP://&lt;domain&gt;), with them. On a wrong password it warns and asks again. After three failures the script stops with an error and sends nothing to ServiceNow, so that it does not lock the account. A domain that cannot be reached counts as a failure too; a blank password does not. Each run starts a new count, so wait about 15 minutes before you try again. Once the bind succeeds, the script opens a ServiceNow session with the username (without the domain) and the password, using New-ServiceNowSession from the ServiceNow module, and reads every record of the sys\_user table with Get-ServiceNowRecord -IncludeTotalCount (which pages through all records and writes a "Getting &lt;n&gt; records..." warning). Despite its former name the script creates no incidents. Read-only.

A normal run writes the records to the pipeline, and nothing when there are none. A dot-sourced run writes nothing: it puts the records in \$users and leaves the functions in the session.

## Syntax

```powershell
Get-ServiceNowUserList.ps1 [-ServiceNowUrl] <string> [<CommonParameters>]
```

## Parameters

### -ServiceNowUrl

Host name of the ServiceNow instance, without https:// (for example &lt;instance&gt;.service-now.com). It has no default, because the script sends your user name and password to it.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
.\Get-ServiceNowUserList.ps1 -ServiceNowUrl <instance>.service-now.com |
    Select-Object -Property user_name, name
```

Prompts for credentials, reads the sys\_user table of that instance and shows two properties of each record.

### Example 2

```powershell
. .\Get-ServiceNowUserList.ps1 -ServiceNowUrl <instance>.service-now.com
@($users).Count
```

Dot-sources the script so that \$users stays in the session, then counts the records.

## Notes

Requires the ServiceNow module 5.0.0 or later (Install-Module ServiceNow), which replaced the copy of v1.1.0 removed in \#39. Needs network access to the domain and to the ServiceNow instance, and an account that ServiceNow accepts for basic authentication with read access to sys\_user. Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.
