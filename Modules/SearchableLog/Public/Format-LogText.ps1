#Requires -Version 7.0
function Format-LogText {
    <#
    .SYNOPSIS
        Turns a message into one plain-ASCII line that grep, findstr and Ctrl+F can find.

    .DESCRIPTION
        Applies the logging half of the searchability rule (#193, #194):

        - typographic quotes become ' and ", and en and em dashes become -;
        - a no-break space becomes a space;
        - zero-width characters and bidirectional controls are removed;
        - a byte-order mark is removed;
        - every other non-ASCII character becomes \uXXXX, or \UXXXXXXXX outside the BMP, so it is
          still findable and nothing turns into ?;
        - a control character other than tab becomes \uXXXX, so the result is always one line.

        The escape uses uppercase hex digits. The function does not split a multi-line message;
        Write-Log does that before calling it.

    .PARAMETER Text
        The message text to sanitize. Empty and null are allowed and return an empty string.

    .EXAMPLE
        Format-LogText -Text "It's a dash - here"

        Returns the same text with ASCII quotes and dash.

    .EXAMPLE
        Format-LogText -Text "cafe$([char]0x00E9)"

        Returns "cafe\u00E9", so the character is still findable by its escape.

    .NOTES
        Added by #194. Part of Modules/SearchableLog.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/SearchableLog/Format-LogText/
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Text
    )

    process {
        if ($null -eq $Text) { return '' }

        $result = for ($index = 0; $index -lt $Text.Length; $index++) {
            $code = [int]$Text[$index]

            if ($code -ge 0xD800 -and $code -le 0xDBFF -and ($index + 1) -lt $Text.Length) {
                $low = [int]$Text[$index + 1]
                if ($low -ge 0xDC00 -and $low -le 0xDFFF) {
                    $codePoint = 0x10000 + (($code - 0xD800) * 0x400) + ($low - 0xDC00)
                    $index++
                    '\U{0:X8}' -f $codePoint
                    continue
                }
            }

            if ($code -eq 0x2018 -or $code -eq 0x2019) { "'"; continue }
            if ($code -eq 0x201C -or $code -eq 0x201D) { '"'; continue }
            if ($code -eq 0x2013 -or $code -eq 0x2014) { '-'; continue }
            if ($code -eq 0x00A0) { ' '; continue }
            if (($code -ge 0x200B -and $code -le 0x200D) -or $code -eq 0x2060) { continue }
            if (($code -ge 0x202A -and $code -le 0x202E) -or ($code -ge 0x2066 -and $code -le 0x2069)) { continue }
            if ($code -eq 0xFEFF) { continue }
            if ($code -eq 0x09) { "`t"; continue }
            if ($code -lt 0x20 -or $code -eq 0x7F) { '\u{0:X4}' -f $code; continue }
            if ($code -le 0x7E) { [string][char]$code; continue }

            '\u{0:X4}' -f $code
        }

        -join $result
    }
}
