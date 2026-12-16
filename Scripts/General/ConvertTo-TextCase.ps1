<#
.SYNOPSIS
    Defines ConvertTo-TextCase, which converts text to a chosen case, and Set-ProperCase.

.DESCRIPTION
    Defines the ConvertTo-TextCase and Set-ProperCase functions and does nothing else:
    running the script without dot-sourcing it produces no output and leaves nothing
    defined. ConvertTo-TextCase converts text to Proper, Upper, Lower, Sentence, Camel,
    Pascal, Snake, or Kebab case using the .NET TextInfo class for the chosen culture.
    Set-ProperCase is kept as a thin wrapper that calls ConvertTo-TextCase -Case Proper,
    so existing callers keep working. See Get-Help ConvertTo-TextCase -Full.

.EXAMPLE
    . .\ConvertTo-TextCase.ps1
    ConvertTo-TextCase 'JOHN SMITH' -Case Proper

    Dot-sources the script, then returns "John Smith".

.EXAMPLE
    . .\ConvertTo-TextCase.ps1
    'HTTPServer' | ConvertTo-TextCase -Case Snake

    Dot-sources the script, then returns "http_server".

.NOTES
    Replaces the Microsoft.VisualBasic StrConv call that Set-ProperCase used. No admin
    rights or network access needed.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/ConvertTo-TextCase/
#>

# The comment-based help above describes this script, not the functions below.
function ConvertTo-TextCase {
    <#
    .SYNOPSIS
        Converts text to Proper, Upper, Lower, Sentence, Camel, Pascal, Snake, or Kebab case.

    .DESCRIPTION
        Converts each value of InputObject separately and returns one string per value.
        The input is not changed.

        Proper, Upper, Lower, and Sentence keep the original separators and spacing.
        Proper capitalizes the first letter of each word and lower-cases the rest
        (acronyms are not preserved). Sentence capitalizes the first letter of the text
        and of each sentence after a period, exclamation mark, or question mark.

        Camel, Pascal, Snake, and Kebab first split the text into words, then join them
        without the original separators. Words split at spaces, hyphens, underscores,
        and other punctuation; at a lower-case to upper-case change ("fooBar" gives
        "foo" and "Bar"); and where an acronym meets a word ("HTTPServer" gives "HTTP"
        and "Server"). Digits stay attached to the letters before them ("Base64" is one
        word). Every word is lower-cased before it is joined, so an acronym is treated as
        an ordinary word: "HTTPServer" becomes "httpServer" (Camel), "HttpServer"
        (Pascal), "http_server" (Snake), and "http-server" (Kebab). Case changes use the
        casing rules of Culture.

    .PARAMETER InputObject
        Text to convert. Accepts pipeline input; each piped value is converted. Values
        that are not strings are converted with their string form. Empty strings are
        allowed and returned unchanged; null is rejected.

    .PARAMETER Case
        Target case: Proper (alias Title), Upper, Lower, Sentence, Camel, Pascal, Snake,
        or Kebab. Defaults to Proper.

    .PARAMETER Culture
        Culture whose casing rules apply, for example 'tr-TR'. Defaults to the current
        culture.

    .EXAMPLE
        ConvertTo-TextCase -InputObject 'JOHN SMITH'

        Returns "John Smith".

    .EXAMPLE
        'first_name', 'Last-Name' | ConvertTo-TextCase -Case Camel

        Returns "firstName" and "lastName".

    .EXAMPLE
        ConvertTo-TextCase 'parseHTTPResponse' -Case Kebab

        Returns "parse-http-response".
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/ConvertTo-TextCase/
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [AllowEmptyString()]
        [ValidateNotNull()]
        [object]$InputObject,

        [Parameter(Position = 1)]
        [ValidateSet('Proper', 'Title', 'Upper', 'Lower', 'Sentence', 'Camel', 'Pascal', 'Snake', 'Kebab')]
        [string]$Case = 'Proper',

        [cultureinfo]$Culture = (Get-Culture)
    )
    begin {
        $textInfo = $Culture.TextInfo
        $wordPattern = '\p{Lu}+(?!\p{Ll})\d*|\p{Lu}?\p{Ll}+\d*|\d+|\p{Lo}+'
    }
    process {
        $text = [string]$InputObject
        switch ($Case) {
            { $_ -in 'Proper', 'Title' } {
                $textInfo.ToTitleCase($textInfo.ToLower($text))
                break
            }
            'Upper' { $textInfo.ToUpper($text); break }
            'Lower' { $textInfo.ToLower($text); break }
            'Sentence' {
                $lower = $textInfo.ToLower($text)
                $capitalize = {
                    param($match)
                    $match.Groups[1].Value + $textInfo.ToUpper($match.Groups[2].Value)
                }
                [regex]::Replace($lower, '(^\P{L}*|[.!?]\s+\P{L}*)(\p{L})', $capitalize)
                break
            }
            default {
                $words = @([regex]::Matches($text, $wordPattern) | ForEach-Object { $textInfo.ToLower($_.Value) })
                switch ($Case) {
                    'Snake' { $words -join '_'; break }
                    'Kebab' { $words -join '-'; break }
                    default {
                        $parts = for ($i = 0; $i -lt $words.Count; $i++) {
                            $word = $words[$i]
                            if ($i -eq 0 -and $Case -eq 'Camel') { $word }
                            else { $textInfo.ToUpper($word.Substring(0, 1)) + $word.Substring(1) }
                        }
                        -join $parts
                        break
                    }
                }
            }
        }
    }
}

function Set-ProperCase {
    <#
    .SYNOPSIS
        Returns a string converted to proper case (each word capitalized, the rest lower case).

    .DESCRIPTION
        Thin wrapper kept for existing callers. Calls ConvertTo-TextCase -Case Proper on
        each InputString value and returns the result. The input is not changed.

    .PARAMETER InputString
        Text to convert. Accepts pipeline input; each piped value is converted.

    .EXAMPLE
        Set-ProperCase -InputString 'JOHN SMITH'

        Returns "John Smith".

    .EXAMPLE
        'hello world' | Set-ProperCase

        Returns "Hello World".
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/ConvertTo-TextCase/
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [AllowEmptyString()]
        [ValidateNotNull()]
        $InputString
    )
    process {
        ConvertTo-TextCase -InputObject $InputString -Case Proper
    }
}
