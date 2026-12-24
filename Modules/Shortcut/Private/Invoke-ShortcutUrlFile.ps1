function Invoke-ShortcutUrlFile {
    <#
    .SYNOPSIS
        Reads or writes one .url file, which is a text file.
    .DESCRIPTION
        Microsoft does not describe the format, so this follows what Windows Server 2025 was seen
        to do. Windows reads the first URL of the first [InternetShortcut] section. It reads text
        other than ASCII correctly only from a UTF-16 file, so such a value is written as one.
    .PARAMETER Operation
        Read or Write.
    .PARAMETER Path
        The full file system path of the .url file.
    .PARAMETER Link
        For Write: TargetPath, and IconPath and IconIndex when there is an icon.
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
        [ValidateSet('Read', 'Write')]
        [string]$Operation,

        [Parameter(Mandatory)]
        [string]$Path,

        [System.Collections.IDictionary]$Link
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

    # Code page 0 is the ANSI code page of the system. A byte order mark in the file wins.
    $section = $null
    $values = @{}
    foreach ($line in [System.IO.File]::ReadAllLines($Path, [System.Text.Encoding]::GetEncoding(0))) {
        if ($line -match '^\s*\[(.*?)\]') {
            # Windows ignores a second section of the same name.
            $section = if ($values.ContainsKey($Matches[1])) { @{} } else { $values[$Matches[1]] = @{}; $values[$Matches[1]] }
        } elseif ($null -ne $section -and $line.Contains('=') -and -not $line.TrimStart().StartsWith(';')) {
            # Split, because a pattern takes minutes for a long line of spaces.
            $key, $value = $line.Split('=', 2).Trim()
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
    $read = foreach ($name in 'URL', 'IconFile') {
        if ($ansi -and $wide -and $wide[$name] -and $ansi[$name] -ceq $main[$name]) {
            [System.Text.UTF7Encoding]::new().GetString([System.Text.Encoding]::ASCII.GetBytes($wide[$name]))
        } else {
            [string]$main[$name]
        }
    }
    $index = 0
    $null = [int]::TryParse($main['IconIndex'], [ref]$index)
    [pscustomobject]@{
        TargetPath = $read[0]; IconPath = $read[1]; IconIndex = $index
        Arguments = $null; WorkingDirectory = $null; Description = $null; ShowCommand = $null; HotkeyCode = $null
    }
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
