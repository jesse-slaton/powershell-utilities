# Reset-AclInheritance

<!-- Generated from the comment-based help in Scripts/System/Reset-AclInheritance.ps1. Edit the help there, not this page. -->

A function library: dot-source it to define `Reset-AclInheritance`, `Write-SecurityDescriptor`.

Script: [`Scripts/System/Reset-AclInheritance.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Reset-AclInheritance.ps1)

## Function Reset-AclInheritance

Resets all non-inherited ACEs and re-enables inheritance on an object's ACL.

### Description (Reset-AclInheritance)

This function removes all non-inherited Access Control Entries (ACEs) from a file or folder's Access Control List (ACL) and re-enables inheritance. If the target is a container (folder), the function will recursively apply these changes to all child objects. This is equivalent to running 'icacls.exe /reset /t' but using PowerShell .NET classes for better error handling and integration. Accepts paths from the pipeline by value and by property name (FullName or PSPath), so Get-ChildItem output can be piped in.

### Syntax (Reset-AclInheritance)

```powershell
Reset-AclInheritance [-Path] <String[]> [-WhatIf] [-Confirm] [<CommonParameters>]
```

### Parameters (Reset-AclInheritance)

#### -Path (Reset-AclInheritance)

One or more paths to the files or folders to reset. This parameter is mandatory. Supports both file system paths and registry paths. Accepts pipeline input by value and by property name; objects such as Get-ChildItem output bind through FullName or PSPath.

- Type: `String[]`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `FullName`, `PSPath`

### Inputs (Reset-AclInheritance)

System.String System.IO.FileInfo Paths, or objects with FullName or PSPath properties, such as Get-ChildItem output.

### Examples (Reset-AclInheritance)

#### Example 1 (Reset-AclInheritance)

```powershell
Reset-AclInheritance -Path "C:\temp"
```

Resets ACL inheritance for the C:\\temp folder and all its contents.

#### Example 2 (Reset-AclInheritance)

```powershell
Reset-AclInheritance -Path "C:\MyFile.txt" -Verbose
```

Resets ACL inheritance for a single file with detailed progress output.

#### Example 3 (Reset-AclInheritance)

```powershell
Reset-AclInheritance -Path "C:\SecureFolder" -WhatIf
```

Shows what would happen if you reset the ACL without actually making changes.

#### Example 4 (Reset-AclInheritance)

```powershell
'C:\temp', 'C:\SecureFolder' | Reset-AclInheritance
```

Resets ACL inheritance for both folders.

### Notes (Reset-AclInheritance)

Author: System Administrator Purpose: ACL management and security remediation Requires: Administrator privileges, SeBackupPrivilege and SeRestorePrivilege recommended Similar to: icacls.exe &lt;Path&gt; /reset /t

### Related links (Reset-AclInheritance)

- Get-Acl Set-Acl

## Function Write-SecurityDescriptor

Writes a security descriptor back to a path through Set-Acl.

### Description (Write-SecurityDescriptor)

Wraps Set-Acl so tests can replace it with a plain object: the real Set-Acl -AclObject parameter is typed as System.Security.AccessControl.ObjectSecurity, which a fake descriptor does not bind to. Reset-AclInheritance has already confirmed the change, so this helper performs no ShouldProcess check of its own.

### Syntax (Write-SecurityDescriptor)

```powershell
Write-SecurityDescriptor [[-Path] <string>] [[-AclObject] <object>] [<CommonParameters>]
```

### Parameters (Write-SecurityDescriptor)

#### -Path (Write-SecurityDescriptor)

The path whose security descriptor is written.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

#### -AclObject (Write-SecurityDescriptor)

The security descriptor to write.

- Type: `object`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

### Examples (Write-SecurityDescriptor)

#### Example 1 (Write-SecurityDescriptor)

```powershell
Write-SecurityDescriptor -Path 'C:\temp' -AclObject $descriptor
```

Writes the descriptor to the C:\\temp ACL.

#### Example 2 (Write-SecurityDescriptor)

```powershell
Write-SecurityDescriptor -Path 'HKLM:\Software\Example' -AclObject $descriptor
```

Writes the descriptor to a registry key ACL.

### Notes (Write-SecurityDescriptor)

Internal helper for Reset-AclInheritance.
