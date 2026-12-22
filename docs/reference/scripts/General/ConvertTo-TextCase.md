# ConvertTo-TextCase

<!-- Generated from the comment-based help in Scripts/General/ConvertTo-TextCase.ps1. Edit the help there, not this page. -->

Defines ConvertTo-TextCase, which converts text to a chosen case, and Set-ProperCase.

Script: [`Scripts/General/ConvertTo-TextCase.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/ConvertTo-TextCase.ps1)

## Description

Defines the ConvertTo-TextCase and Set-ProperCase functions and does nothing else: running the script without dot-sourcing it produces no output and leaves nothing defined. ConvertTo-TextCase converts text to Proper, Upper, Lower, Sentence, Camel, Pascal, Snake, or Kebab case using the .NET TextInfo class for the chosen culture. Set-ProperCase is kept as a thin wrapper that calls ConvertTo-TextCase -Case Proper, so existing callers keep working. See Get-Help ConvertTo-TextCase -Full.

## Syntax

```powershell
ConvertTo-TextCase.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
. .\ConvertTo-TextCase.ps1
ConvertTo-TextCase 'JOHN SMITH' -Case Proper
```

Dot-sources the script, then returns "John Smith".

### Example 2

```powershell
. .\ConvertTo-TextCase.ps1
'HTTPServer' | ConvertTo-TextCase -Case Snake
```

Dot-sources the script, then returns "http\_server".

## Notes

Replaces the Microsoft.VisualBasic StrConv call that Set-ProperCase used. No admin rights or network access needed.
