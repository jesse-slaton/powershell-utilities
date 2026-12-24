function Invoke-ShortcutUrlFile {
    <#
    .SYNOPSIS
        Reads, writes or changes one .url file, which is a text file.
    .DESCRIPTION
        Microsoft does not describe the format, so this follows what Windows Server 2025 was seen
        to do. Windows reads the first URL of the first [InternetShortcut] section. It reads text
        other than ASCII correctly only from a UTF-16 file, so such a value is written as one.
        A change keeps every line that it does not have to touch.
    .PARAMETER Operation
        Read, Write or Change.
    .PARAMETER Path
        The full file system path of the .url file.
    .PARAMETER Link
        For Write: TargetPath, and IconPath and IconIndex when there is an icon. For Change:
        those to set; an empty IconPath removes it.
    .PARAMETER NewPath
        For Change: the file to save the changed text of Path to.
    .EXAMPLE
        Invoke-ShortcutUrlFile -Operation Read -Path 'C:\Users\Public\Desktop\Site.url'
    .EXAMPLE
        Invoke-ShortcutUrlFile -Operation Write -Path 'C:\Temp\Site.url' -Link @{ TargetPath = 'https://example.com/' }
    .NOTES
        Runs on any system.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Read', 'Write', 'Change')]
        [string]$Operation,

        [Parameter(Mandatory)]
        [string]$Path,

        [System.Collections.IDictionary]$Link,

        [string]$NewPath
    )

    if ($Operation -eq 'Write') {
        $lines = @('[InternetShortcut]', "URL=$($Link.TargetPath)")
        if ($Link['IconPath']) { $lines += "IconFile=$($Link['IconPath'])" }
        if ($Link['IconPath'] -or $Link['IconIndex']) { $lines += "IconIndex=$([int]$Link['IconIndex'])" }
        $text = ($lines -join "`r`n") + "`r`n"
        # Little-endian with a byte order mark, which Windows needs, and an error for half of a character pair.
        $encoding = if ($text -match '[^\x00-\x7F]') { [System.Text.UnicodeEncoding]::new($false, $true, $true) } else { [System.Text.Encoding]::ASCII }
        [System.IO.File]::WriteAllText($Path, $text, $encoding)
        return
    }

    $file = Read-ShortcutUrlText -Path $Path
    $section = $null
    $values = @{}
    foreach ($line in $file.Lines) {
        if ($line -match '^[ \t]*\[(.*?)\]') {
            # Windows ignores a second section of the same name.
            $section = if ($values.ContainsKey($Matches[1])) { @{} } else { $values[$Matches[1]] = @{}; $values[$Matches[1]] }
        } elseif ($null -ne $section -and $line.Contains('=') -and -not $line.TrimStart(' ', "`t").StartsWith(';')) {
            # Split, because a pattern takes minutes for a long line of spaces.
            $key, $value = $line.Split('=', 2).Trim(' ', "`t")
            if (-not $section.ContainsKey($key)) { $section[$key] = $value -replace '^(["''])(.*)\1$', '$2' }
        }
    }
    $main = $values['InternetShortcut']
    if (-not $main -or -not $main['URL']) {
        throw [System.FormatException]::new('There is no URL in an [InternetShortcut] section.')
    }
    # For text that ANSI cannot hold, Windows adds a copy in UTF-7 (.W), and the ANSI text again (.A).
    # It uses the copy only while the ANSI texts are equal: otherwise another program changed the main one.
    $ansi = $values['InternetShortcut.A']
    $wide = $values['InternetShortcut.W']
    $copied = @{}
    $read = foreach ($name in 'URL', 'IconFile') {
        $copy = if ($ansi -and $wide -and $wide[$name] -and $ansi[$name] -ceq $main[$name]) {
            [System.Text.UTF7Encoding]::new().GetString([System.Text.Encoding]::ASCII.GetBytes($wide[$name]))
        }
        # A damaged copy could hold a line break.
        if ($copy -and $copy -notmatch '\p{Cc}') {
            $copied[$name] = $copy
            $copy
        } elseif ($file.Raw) {
            ConvertFrom-ShortcutRawText -Text ([string]$main[$name])
        } else {
            [string]$main[$name]
        }
    }
    if ($Operation -eq 'Change') {
        $new = @{}
        if ($Link.Contains('TargetPath')) { $new['URL'] = $Link['TargetPath'] }
        if ($Link.Contains('IconPath')) { $new['IconFile'] = $Link['IconPath'] }
        if ($Link.Contains('IconIndex')) { $new['IconIndex'] = [string]$Link['IconIndex'] }
        # A value read from its UTF-7 copy moves to the main section, so that no copy is left to go stale.
        foreach ($name in $copied.Keys) { if (-not $new.ContainsKey($name)) { $new[$name] = $copied[$name] } }
        Save-ShortcutUrlChange -Path $Path -NewPath $NewPath -Value $new
        return
    }
    $index = 0
    $null = [int]::TryParse($main['IconIndex'], [ref]$index)
    [pscustomobject]@{
        TargetPath = $read[0]; IconPath = $read[1]; IconIndex = $index
        Arguments = $null; WorkingDirectory = $null; Description = $null; ShowCommand = $null; HotkeyCode = $null
    }
}

function Read-ShortcutUrlText {
    <#
    .SYNOPSIS
        Returns the lines of a .url file, the encoding to write them with, and whether they are raw.
    .DESCRIPTION
        Without a byte order mark each byte becomes one character (Latin-1), so that reading and
        changing a file find the same lines and names, and untouched lines keep their bytes. Raw
        is then true, and ConvertFrom-ShortcutRawText gives the real text.
    .PARAMETER Path
        The .url file.
    .EXAMPLE
        Read-ShortcutUrlText -Path 'C:\Users\Public\Desktop\Site.url'
    .EXAMPLE
        (Read-ShortcutUrlText -Path $path).Lines
    .NOTES
        Runs on any system.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$Path)

    $reader = [System.IO.StreamReader]::new($Path, [System.Text.Encoding]::GetEncoding(28591), $true)
    try {
        $text = $reader.ReadToEnd()
        $encoding = $reader.CurrentEncoding
    } finally {
        $reader.Dispose()
    }
    [pscustomobject]@{ Lines = $text -split '\r\n|\r|\n'; Encoding = $encoding; Raw = $encoding.CodePage -eq 28591 }
}

function ConvertFrom-ShortcutRawText {
    <#
    .SYNOPSIS
        Turns text that holds one byte per character into the text of the ANSI code page.
    .DESCRIPTION
        Code page 0 is the ANSI code page of the system, which Windows uses for these files.
    .PARAMETER Text
        A part of a line from Read-ShortcutUrlText.
    .EXAMPLE
        ConvertFrom-ShortcutRawText -Text $line
    .EXAMPLE
        ConvertFrom-ShortcutRawText -Text 'plain ASCII stays as it is'
    .NOTES
        Runs on any system.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)

    [System.Text.Encoding]::GetEncoding(0).GetString([System.Text.Encoding]::GetEncoding(28591).GetBytes($Text))
}

function Save-ShortcutUrlChange {
    <#
    .SYNOPSIS
        Saves a copy of a .url file with other values in its [InternetShortcut] section.
    .DESCRIPTION
        Replaces the first line of each name, which is the one Windows reads, or adds one. The
        old copies in the .A and .W sections are left out. The encoding stays, unless a new value
        needs UTF-16.
    .PARAMETER Path
        The .url file to read.
    .PARAMETER NewPath
        The file to write.
    .PARAMETER Value
        The new values by name: URL, IconFile or IconIndex. An empty text removes the line.
    .EXAMPLE
        Save-ShortcutUrlChange -Path $path -NewPath $newPath -Value @{ URL = 'https://example.com/' }
    .EXAMPLE
        Save-ShortcutUrlChange -Path $path -NewPath $newPath -Value @{ IconFile = '' }
    .NOTES
        Runs on any system.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$NewPath,
        [Parameter(Mandatory)][hashtable]$Value
    )

    $file = Read-ShortcutUrlText -Path $Path
    $encoding = $file.Encoding
    $needsUnicode = ($Value.Values -join '') -match '[^\x00-\x7F]'
    if ($needsUnicode) { $encoding = [System.Text.UnicodeEncoding]::new($false, $true, $true) }

    $left = @{} + $Value
    # Windows can keep the location of the old target here, and empties it when it saves an address.
    if ($Value.ContainsKey('URL')) { $left['IDList'] = '' }
    $lines = [System.Collections.Generic.List[string]]::new()
    $section = ''
    $start = -1
    foreach ($line in $file.Lines) {
        if ($line -match '^[ \t]*\[(.*?)\]') {
            $section = $Matches[1]
            # Only the first section counts.
            if ($section -eq 'InternetShortcut') { if ($start -ge 0) { $section = '' } else { $start = $lines.Count } }
        } elseif ($line.Contains('=')) {
            $name = $line.Split('=', 2)[0].Trim(' ', "`t")
            if ($section -eq 'InternetShortcut' -and $left.ContainsKey($name)) {
                $item = $left[$name]
                # Without a new value every line of this name goes, or the next one would count.
                if ($item -or $name -eq 'IDList') { $lines.Add("$name=$item"); $left.Remove($name) }
                continue
            }
            if ($section -in 'InternetShortcut.A', 'InternetShortcut.W' -and $Value.ContainsKey($name)) { continue }
        }
        $lines.Add($(if ($needsUnicode -and $file.Raw) { ConvertFrom-ShortcutRawText -Text $line } else { $line }))
    }
    foreach ($name in $left.Keys) {
        if ($left[$name]) { $lines.Insert($start + 1, "$name=$($left[$name])") }
    }
    [System.IO.File]::WriteAllText($NewPath, $lines -join "`r`n", $encoding)
}

function Get-ShortcutUrlRefusal {
    <#
    .SYNOPSIS
        Returns the error id and message for a value that a .url file cannot hold, or nothing.
    .DESCRIPTION
        A line break would add lines of its own to the file. Windows does not open an address
        without a scheme or with more than 2083 characters.
    .PARAMETER Value
        The parameters of the command, such as $PSBoundParameters.
    .EXAMPLE
        Get-ShortcutUrlRefusal -Value $PSBoundParameters
    .EXAMPLE
        Get-ShortcutUrlRefusal -Value @{ TargetPath = 'example.com' }
    .NOTES
        Runs on any system.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Value)

    $other = @('Arguments', 'WorkingDirectory', 'Description', 'WindowStyle', 'Hotkey' | Where-Object { $Value.ContainsKey($_) })
    if ($other) {
        return 'NotForUrlFile', "A .url file holds only -TargetPath, -IconPath and -IconIndex, not -$($other -join ', -')."
    }
    if ($Value.ContainsKey('TargetPath') -and ($Value.TargetPath -cnotmatch '^[A-Za-z][A-Za-z0-9+.-]+:[^\s\p{Cc}]+\z' -or $Value.TargetPath.Length -gt 2083)) {
        return 'InvalidShortcutValue', '-TargetPath: Give a whole address, such as https://example.com/, without spaces and with at most 2083 characters.'
    }
    if ($Value.ContainsKey('IconPath') -and $Value.IconPath -match '\p{Cc}|^[\s"'']|[\s"'']\z') {
        return 'InvalidShortcutValue', '-IconPath: Give a path without control characters, and without a space or quote at either end: Windows drops those.'
    }
}
