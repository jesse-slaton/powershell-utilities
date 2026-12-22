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

Replaces the Microsoft.VisualBasic StrConv call that Set-ProperCase used. No admin rights or network access needed. Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.

## Function ConvertTo-TextCase

Converts text to Proper, Upper, Lower, Sentence, Camel, Pascal, Snake, or Kebab case.

### Description (ConvertTo-TextCase)

Converts each value of InputObject separately and returns one string per value. The input is not changed.

Proper, Upper, Lower, and Sentence keep the original separators and spacing. Proper capitalizes the first letter of each word and lower-cases the rest (acronyms are not preserved). Sentence capitalizes the first letter of the text and of each sentence after a period, exclamation mark, or question mark, also when a closing quote or bracket comes between that mark and the space.

Camel, Pascal, Snake, and Kebab first split the text into words, then join them without the original separators. Words split at spaces, hyphens, underscores, and other punctuation; at a lower-case to upper-case change ("fooBar" gives "foo" and "Bar"); and where an acronym meets a word ("HTTPServer" gives "HTTP" and "Server"). Digits stay attached to the letters around them ("Base64" and "version2beta" are one word each), and a capital after a digit starts a new word ("Base64Value" gives "Base64" and "Value"). Accented letters, including ones written with a separate combining mark, and letters of every script stay in their word. Every word is lower-cased before it is joined, so an acronym is treated as an ordinary word: "HTTPServer" becomes "httpServer" (Camel), "HttpServer" (Pascal), "http\_server" (Snake), and "http-server" (Kebab). Case changes use the casing rules of Culture.

### Syntax (ConvertTo-TextCase)

```powershell
ConvertTo-TextCase [-InputObject] <object> [[-Case] <string>] [-Culture <cultureinfo>] [<CommonParameters>]
```

### Parameters (ConvertTo-TextCase)

#### -InputObject (ConvertTo-TextCase)

Text to convert. Accepts pipeline input; each piped value is converted. Values that are not strings are converted with their string form. Empty strings are allowed and returned unchanged; null is rejected.

- Type: `object`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: ByValue

#### -Case (ConvertTo-TextCase)

Target case: Proper (alias Title), Upper, Lower, Sentence, Camel, Pascal, Snake, or Kebab. Defaults to Proper.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: `'Proper'`
- Pipeline input: No
- Accepted values: `Proper`, `Title`, `Upper`, `Lower`, `Sentence`, `Camel`, `Pascal`, `Snake`, `Kebab`

#### -Culture (ConvertTo-TextCase)

Culture whose casing rules apply, for example 'tr-TR'. Defaults to the current culture.

- Type: `cultureinfo`
- Mandatory: No
- Position: Named
- Default value: `(Get-Culture)`
- Pipeline input: No

### Examples (ConvertTo-TextCase)

#### Example 1 (ConvertTo-TextCase)

```powershell
ConvertTo-TextCase -InputObject 'JOHN SMITH'
```

Returns "John Smith".

#### Example 2 (ConvertTo-TextCase)

```powershell
'first_name', 'Last-Name' | ConvertTo-TextCase -Case Camel
```

Returns "firstName" and "lastName".

#### Example 3 (ConvertTo-TextCase)

```powershell
ConvertTo-TextCase 'parseHTTPResponse' -Case Kebab
```

Returns "parse-http-response".

## Function Set-ProperCase

Returns a string converted to proper case (each word capitalized, the rest lower case).

### Description (Set-ProperCase)

Thin wrapper kept for existing callers. Calls ConvertTo-TextCase -Case Proper on each InputString value and returns the result. The input is not changed.

### Syntax (Set-ProperCase)

```powershell
Set-ProperCase [-InputString] <object> [<CommonParameters>]
```

### Parameters (Set-ProperCase)

#### -InputString (Set-ProperCase)

Text to convert. Accepts pipeline input; each piped value is converted.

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
