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
    rights or network access needed. Dot-sourcing the script sets strict mode -Version 3.0
    in the caller's session.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/ConvertTo-TextCase/
#>

#Requires -Version 7.0
[CmdletBinding()]
param ()

Set-StrictMode -Version 3.0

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
        and of each sentence after a period, exclamation mark, or question mark, also when
        a closing quote or bracket comes between that mark and the space.

        Camel, Pascal, Snake, and Kebab first split the text into words, then join them
        without the original separators. Words split at spaces, hyphens, underscores,
        and other punctuation; at a lower-case to upper-case change ("fooBar" gives
        "foo" and "Bar"); and where an acronym meets a word ("HTTPServer" gives "HTTP"
        and "Server"). Digits stay attached to the letters around them ("Base64" and
        "version2beta" are one word each), and a capital after a digit starts a new word
        ("Base64Value" gives "Base64" and "Value"). Accented letters, including ones written
        with a separate combining mark, and letters of every script stay in their word. Every word is lower-cased before it is joined, so an acronym is treated as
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
        # Words are found by Unicode scalar value (System.Text.Rune), not by UTF-16 code unit,
        # so a letter outside the Basic Multilingual Plane is classified as the letter it is
        # rather than as two surrogates. A run of letters, combining marks and digits is one
        # candidate word; everything else separates words. Inside a run, a word ends before an
        # upper-case or title-case letter that follows a lower-case letter, another letter
        # without case, or a decimal digit ("fooBar", "Base64Value"), and before the last
        # capital of an acronym that is followed by a lower-case letter ("HTTPServer").
        # Combining marks stay with the letter they follow.
        $splitWords = {
            param([string]$Value)
            $runes = @($Value.EnumerateRunes())
            $categories = @(foreach ($rune in $runes) { [int][System.Globalization.CharUnicodeInfo]::GetUnicodeCategory($rune.Value) })
            # UnicodeCategory values: 0-4 letters (upper, lower, title, modifier, other), 5-7 marks,
            # 8 decimal digit, 9-10 other numbers; anything higher separates words.
            $current = [System.Text.StringBuilder]::new()
            $previous = -1
            for ($i = 0; $i -lt $runes.Count; $i++) {
                $category = $categories[$i]
                if ($category -gt 10) {
                    if ($current.Length -gt 0) { $current.ToString(); $null = $current.Clear() }
                    $previous = -1
                    continue
                }
                $isMark = $category -ge 5 -and $category -le 7
                if ($current.Length -gt 0 -and -not $isMark) {
                    $split = $false
                    if ($category -in 0, 2 -and $previous -in 1, 3, 4, 8) {
                        $split = $true
                    } elseif ($category -eq 0 -and $previous -eq 0) {
                        $next = $i + 1
                        while ($next -lt $runes.Count -and $categories[$next] -ge 5 -and $categories[$next] -le 7) { $next++ }
                        $split = $next -lt $runes.Count -and $categories[$next] -eq 1
                    }
                    if ($split) { $current.ToString(); $null = $current.Clear() }
                }
                $null = $current.Append($runes[$i].ToString())
                if (-not $isMark) { $previous = $category }
            }
            if ($current.Length -gt 0) { $current.ToString() }
        }
        # A sentence ends at . ! or ?, optionally followed by closing quotes or brackets, then
        # white space. Its first letter is capitalized. The text is read by Unicode scalar value,
        # so a letter outside the Basic Multilingual Plane counts as a letter and an emoji or
        # other symbol does not; a lone surrogate is copied unchanged.
        $toSentence = {
            param([string]$Value)
            $builder = [System.Text.StringBuilder]::new($Value.Length)
            $atStart = $true
            $afterEnd = $false
            $i = 0
            while ($i -lt $Value.Length) {
                $rune = [System.Text.Rune]::ReplacementChar
                if ([System.Text.Rune]::TryGetRuneAt($Value, $i, [ref]$rune)) {
                    $piece = $rune.ToString()
                    $category = [System.Globalization.CharUnicodeInfo]::GetUnicodeCategory($rune.Value)
                    $isSpace = [System.Text.Rune]::IsWhiteSpace($rune)
                } else {
                    $piece = [string]$Value[$i]
                    $category = [System.Globalization.UnicodeCategory]::Surrogate
                    $isSpace = $false
                }
                $i += $piece.Length
                if ($atStart -and [int]$category -le 4) {
                    # UnicodeCategory 0-4: upper, lower, title, modifier and other letters.
                    $piece = $textInfo.ToUpper($piece)
                    $atStart = $false
                }
                $null = $builder.Append($piece)
                if ($piece -in '.', '!', '?') {
                    $afterEnd = $true
                } elseif ($afterEnd) {
                    if ($isSpace) {
                        $atStart = $true
                        $afterEnd = $false
                    } elseif (-not ($piece -in '"', "'" -or $category -in [System.Globalization.UnicodeCategory]::ClosePunctuation, [System.Globalization.UnicodeCategory]::FinalQuotePunctuation)) {
                        $afterEnd = $false
                    }
                }
            }
            $builder.ToString()
        }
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
                & $toSentence $textInfo.ToLower($text)
                break
            }
            default {
                $words = @(foreach ($word in & $splitWords $text) { $textInfo.ToLower($word) })
                switch ($Case) {
                    'Snake' { $words -join '_'; break }
                    'Kebab' { $words -join '-'; break }
                    default {
                        $parts = for ($i = 0; $i -lt $words.Count; $i++) {
                            $word = $words[$i]
                            if ($i -eq 0 -and $Case -eq 'Camel') { $word }
                            else {
                                # The first text element keeps a letter with its combining
                                # marks or surrogate pair; title case turns "dž" into "ǅ".
                                $first = [System.Globalization.StringInfo]::GetNextTextElement($word)
                                $textInfo.ToTitleCase($first) + $word.Substring($first.Length)
                            }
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
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'Converts text to a string and changes no state; the Set- name is kept for existing callers.')]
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
