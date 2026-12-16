# Set-ProperCase

<!-- Generated from the comment-based help in Scripts/General/Set-ProperCase.ps1. Edit the help there, not this page. -->

Defines Set-ProperCase, which converts a string to proper case.

Script: [`Scripts/General/Set-ProperCase.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Set-ProperCase.ps1)

## Description

Defines the Set-ProperCase function and does nothing else: running the script without dot-sourcing it produces no output and leaves nothing defined. The function loads the Microsoft.VisualBasic assembly and returns its input converted with StrConv ProperCase. See Get-Help Set-ProperCase -Full.

## Syntax

```powershell
Set-ProperCase.ps1
```

## Examples

### Example 1

```powershell
. .\Set-ProperCase.ps1
Set-ProperCase 'JOHN SMITH'
```

Dot-sources the script, then returns "John Smith".

## Notes

Needs the Microsoft.VisualBasic assembly, which is loaded with Add-Type. No admin rights or network access needed.

## Function Set-ProperCase

Returns a string converted to proper case (each word capitalized, the rest lower case).

### Description (Set-ProperCase)

Calls \[Microsoft.VisualBasic.Strings\]::StrConv with the ProperCase option on InputString and returns the result. The input is not changed.

### Syntax (Set-ProperCase)

```powershell
Set-ProperCase [-InputString] <object> [<CommonParameters>]
```

### Parameters (Set-ProperCase)

#### -InputString (Set-ProperCase)

Text to convert. Accepts pipeline input, but only the last piped value is converted because the function has no process block.

- Type: `object`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: ByValue

### Examples (Set-ProperCase)

#### Example 1 (Set-ProperCase)

```powershell
Set-ProperCase -InputString 'JOHN SMITH'
```

Returns "John Smith".

#### Example 2 (Set-ProperCase)

```powershell
'hello world' | Set-ProperCase
```

Returns "Hello World".
