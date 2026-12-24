function Invoke-ShortcutShellLink {
    <#
    .SYNOPSIS
        Reads, writes or changes one .lnk file through the compiled ShellLink class, or passes a .url file on.
    .DESCRIPTION
        Compiles the class on first use; the C# is text here so that it can be sent to a target.
    .PARAMETER Operation
        Read, Write or Change.
    .PARAMETER Path
        The full file system path of the .lnk file.
    .PARAMETER Link
        For Write: every property that Read returns. For Change: a hashtable of those to set.
    .PARAMETER NewPath
        For Change: the file to save the changed shortcut of Path to.
    .EXAMPLE
        Invoke-ShortcutShellLink -Operation Read -Path 'C:\Users\Public\Desktop\Tool.lnk'
    .EXAMPLE
        Invoke-ShortcutShellLink -Operation Write -Path 'C:\Temp\Tool.lnk' -Link $values
    .NOTES
        Windows only.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Read', 'Write', 'Change')]
        [string]$Operation,

        [Parameter(Mandatory)]
        [string]$Path,

        [psobject]$Link,

        [string]$NewPath
    )

    if ($Path -like '*.url') {
        if ($Operation -eq 'Change') { throw [System.NotSupportedException]::new('A .url file cannot be changed.') }
        return Invoke-ShortcutUrlFile @PSBoundParameters
    }

    if (-not ('PowerShellUtilities.Shortcut.ShellLinkV2' -as [type])) {
        Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;

namespace PowerShellUtilities.Shortcut
{
    // Raise the V number when this code changes: a loaded type cannot be replaced.
    public static class ShellLinkV2 {
        public class Data {
            public string TargetPath, Arguments, WorkingDirectory, Description, IconPath;
            public int IconIndex, ShowCommand;
            public ushort HotkeyCode;
        }

        [ComImport, Guid("00021401-0000-0000-C000-000000000046")] class CShellLink { }

        // The method order is the order of the interface's vtable; do not reorder or remove any.
        [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("000214F9-0000-0000-C000-000000000046")]
        interface IShellLinkW {
            void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder file, int length, IntPtr findData, uint flags);
            void GetIDList(out IntPtr list);
            void SetIDList(IntPtr list);
            void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder text, int length);
            void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string text);
            void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder text, int length);
            void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string text);
            void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder text, int length);
            void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string text);
            void GetHotkey(out ushort hotkey);
            void SetHotkey(ushort hotkey);
            void GetShowCmd(out int command);
            void SetShowCmd(int command);
            void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder text, int length, out int index);
            void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string text, int index);
            void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string path, uint reserved);
            void Resolve(IntPtr window, uint flags);
            void SetPath([MarshalAs(UnmanagedType.LPWStr)] string path);
        }

        static void Load(object instance, string file) {
            try { ((IPersistFile)instance).Load(file, 0); }
            catch (COMException e) when (e.HResult == unchecked((int)0x80004005)) { throw new FormatException(e.Message); }
        }

        // SetPath drops a web address, for example, without an error. A new object is asked,
        // because a loaded one could still hold its old target.
        static void CheckTarget(string target) {
            object instance = new CShellLink();
            try {
                IShellLinkW link = (IShellLinkW)instance;
                link.SetPath(target);
                StringBuilder stored = new StringBuilder(32768);
                link.GetPath(stored, stored.Capacity, IntPtr.Zero, 4);
                if (stored.Length == 0)
                    throw new ArgumentException("A shortcut cannot hold the target '" + target + "'.");
            } finally {
                Marshal.FinalReleaseComObject(instance);
            }
        }

        // Calls the setters of the named values only, or all of them when names is null.
        static void Apply(IShellLinkW link, Data data, string[] names) {
            Func<string, bool> has = name => names == null || Array.IndexOf(names, name) >= 0;
            if (has("TargetPath")) { CheckTarget(data.TargetPath); link.SetPath(data.TargetPath); }
            if (has("Arguments")) link.SetArguments(data.Arguments);
            if (has("WorkingDirectory")) link.SetWorkingDirectory(data.WorkingDirectory);
            if (has("Description")) link.SetDescription(data.Description);
            if (has("IconPath") || has("IconIndex")) { // one setter: keep the half that was not named
                StringBuilder path = new StringBuilder(32768);
                int index;
                link.GetIconLocation(path, path.Capacity, out index);
                link.SetIconLocation(has("IconPath") ? data.IconPath : path.ToString(), has("IconIndex") ? data.IconIndex : index);
            }
            if (has("ShowCommand")) link.SetShowCmd(data.ShowCommand);
            if (has("HotkeyCode")) link.SetHotkey(data.HotkeyCode);
        }

        public static Data Read(string file) {
            object instance = new CShellLink();
            try {
                Load(instance, file);
                IShellLinkW link = (IShellLinkW)instance;
                Data data = new Data();
                StringBuilder buffer = new StringBuilder(32768);
                link.GetPath(buffer, buffer.Capacity, IntPtr.Zero, 4); // SLGP_RAWPATH: keep %VARIABLES%
                data.TargetPath = buffer.ToString();
                link.GetArguments(buffer.Clear(), buffer.Capacity);
                data.Arguments = buffer.ToString();
                link.GetWorkingDirectory(buffer.Clear(), buffer.Capacity);
                data.WorkingDirectory = buffer.ToString();
                try { // fails for a description that names a missing text resource; it stays null
                    link.GetDescription(buffer.Clear(), buffer.Capacity);
                    data.Description = buffer.ToString();
                } catch (COMException) { }
                link.GetIconLocation(buffer.Clear(), buffer.Capacity, out data.IconIndex);
                data.IconPath = buffer.ToString();
                link.GetShowCmd(out data.ShowCommand);
                link.GetHotkey(out data.HotkeyCode);
                return data;
            } finally {
                Marshal.FinalReleaseComObject(instance);
            }
        }

        public static void Create(string file, Data data) {
            object instance = new CShellLink();
            try {
                Apply((IShellLinkW)instance, data, null);
                ((IPersistFile)instance).Save(file, true);
            } finally {
                Marshal.FinalReleaseComObject(instance);
            }
        }

        // Saving the loaded object keeps what this class does not know, such as "Run as administrator".
        public static void Change(string file, string newFile, Data data, string[] names) {
            object instance = new CShellLink();
            try {
                Load(instance, file);
                Apply((IShellLinkW)instance, data, names);
                ((IPersistFile)instance).Save(newFile, true);
            } finally {
                Marshal.FinalReleaseComObject(instance);
            }
        }
    }
}
'@
    }
    # Windows loads an empty file as a shortcut without a target.
    if ($Operation -ne 'Write' -and [System.IO.FileInfo]::new($Path).Length -eq 0) {
        throw [System.FormatException]::new('The file is empty.')
    }
    switch ($Operation) {
        'Read' { [PowerShellUtilities.Shortcut.ShellLinkV2]::Read($Path) }
        'Write' { [PowerShellUtilities.Shortcut.ShellLinkV2]::Create($Path, [PowerShellUtilities.Shortcut.ShellLinkV2+Data]$Link) }
        default { [PowerShellUtilities.Shortcut.ShellLinkV2]::Change($Path, $NewPath, [PowerShellUtilities.Shortcut.ShellLinkV2+Data]$Link, [string[]]@($Link.Keys)) }
    }
}

function ConvertTo-ShortcutData {
    <#
    .SYNOPSIS
        Checks shortcut values and turns them into the fields of the shell link class.
    .DESCRIPTION
        Takes the values of the parameters of New-Shortcut and Set-Shortcut by name, and ignores
        other names. Returns Data, a hashtable of the fields for the given values only, and
        Refusal, the error id and message for a value that cannot be saved.
    .PARAMETER Value
        The parameters, such as $PSBoundParameters.
    .EXAMPLE
        ConvertTo-ShortcutData -Value @{ Arguments = '/a'; WindowStyle = 'Maximized' }
    .EXAMPLE
        ConvertTo-ShortcutData -Value $PSBoundParameters
    .NOTES
        Runs on any system.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Value)

    $data = @{}
    $refusal = $null
    # Windows cuts longer text off without an error.
    $limits = [ordered]@{ TargetPath = 0; Arguments = 32767; WorkingDirectory = 260; Description = 260; IconPath = 260 }
    foreach ($name in $limits.Keys) {
        if (-not $Value.ContainsKey($name)) { continue }
        $text = [string]$Value[$name]
        $data[$name] = $text
        $nul = $text.Contains([char]0)
        if ($name -eq 'TargetPath') {
            if ($nul -or -not $text) { $refusal = 'InvalidShortcutValue', '-TargetPath: Give a target without a NUL character.' }
        } elseif ($nul -or $text.Length -gt $limits[$name]) {
            $refusal = 'InvalidShortcutValue', "-${name}: Use at most $($limits[$name]) characters, without a NUL character: Windows cuts the rest off."
        }
    }
    if ($Value.ContainsKey('IconIndex')) { $data.IconIndex = $Value.IconIndex }
    if ($Value.ContainsKey('WindowStyle')) { $data.ShowCommand = @{ Normal = 1; Maximized = 3; Minimized = 7 }[[string]$Value.WindowStyle] }
    if ($Value.ContainsKey('Hotkey')) {
        $data.HotkeyCode = ConvertFrom-ShortcutHotkeyText -Text $Value.Hotkey
        if ($null -eq $data.HotkeyCode) {
            $refusal = 'InvalidHotkey', "'$($Value.Hotkey)' is not a hot key. Use Ctrl or Alt with one key, such as Ctrl+Alt+F."
        }
    }
    [pscustomobject]@{ Data = $data; Refusal = $refusal }
}

function ConvertTo-ShortcutHotkeyText {
    <#
    .SYNOPSIS
        Turns a shell link hot key value into text such as Ctrl+Alt+F.
    .DESCRIPTION
        The low byte is the virtual key code and the high byte holds the modifiers (1 Shift,
        2 Ctrl, 4 Alt). A key code that System.ConsoleKey does not name is written as 0xNN.
    .PARAMETER Code
        The hot key value.
    .EXAMPLE
        ConvertTo-ShortcutHotkeyText -Code 0x0646
    .EXAMPLE
        ConvertTo-ShortcutHotkeyText -Code 0
    .NOTES
        Runs on any system.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][int]$Code)

    $key = $Code -band 0xFF
    if ($key -eq 0) { return '' }
    $parts = @(
        if ($Code -band 0x200) { 'Ctrl' }
        if ($Code -band 0x400) { 'Alt' }
        if ($Code -band 0x100) { 'Shift' }
        if ([enum]::IsDefined([System.ConsoleKey], $key)) {
            ([System.ConsoleKey]$key).ToString() -replace '^D(?=\d$)'
        } else {
            '0x{0:X2}' -f $key
        }
    )
    $parts -join '+'
}

function ConvertFrom-ShortcutHotkeyText {
    <#
    .SYNOPSIS
        Turns hot key text such as Ctrl+Alt+F into the shell link value.
    .DESCRIPTION
        Modifiers and one key (digit, System.ConsoleKey name or 0xNN), joined with +. Ctrl or
        Alt is required except for F1 to F24. Returns 0 for empty text, nothing for bad text.
    .PARAMETER Text
        The hot key text.
    .EXAMPLE
        ConvertFrom-ShortcutHotkeyText -Text 'Ctrl+Alt+F'
    .EXAMPLE
        ConvertFrom-ShortcutHotkeyText -Text 'Shift+F12'
    .NOTES
        Runs on any system.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param([string]$Text)

    if (-not $Text) { return 0 }
    $parts = @($Text.Split('+'))
    $key = $parts[-1] -replace '^(\d)$', 'D$1'
    $modifiers = 0
    $bits = @{ Shift = 0x100; Ctrl = 0x200; Alt = 0x400 }
    foreach ($modifier in @($parts | Select-Object -SkipLast 1)) {
        if (-not $bits.ContainsKey($modifier)) { return }
        $modifiers = $modifiers -bor $bits[$modifier]
    }
    # Names only: a number such as 65 would otherwise pass as a key code.
    $code = if ($key -match '^0x[0-9a-f]{2}$') { [int]$key } elseif ($key -in [enum]::GetNames([System.ConsoleKey])) { [int][System.ConsoleKey]$key }
    # 0x70 to 0x87 are F1 to F24.
    if (-not $code -or (($code -lt 0x70 -or $code -gt 0x87) -and -not ($modifiers -band 0x600))) { return }
    $modifiers -bor $code
}

function Resolve-ShortcutPath {
    <#
    .SYNOPSIS
        Returns the full path of a shortcut file that a command may change or delete.
    .DESCRIPTION
        For a missing file, a path outside the file system or a symbolic link it returns nothing
        and writes a non-terminating error in the name of the calling command.
    .PARAMETER LiteralPath
        The path as the user gave it.
    .PARAMETER Cmdlet
        The $PSCmdlet of the calling command.
    .EXAMPLE
        Resolve-ShortcutPath -LiteralPath $item -Cmdlet $PSCmdlet
    .EXAMPLE
        Resolve-ShortcutPath -LiteralPath '.\Tool.lnk' -Cmdlet $PSCmdlet
    .NOTES
        Runs on any system. Does not check that the file is a shortcut.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$LiteralPath,
        [Parameter(Mandatory)][System.Management.Automation.PSCmdlet]$Cmdlet
    )

    $provider = $null
    $drive = $null
    $isLink = $false
    try {
        $path = $Cmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LiteralPath, [ref]$provider, [ref]$drive)
        $problem = if ($provider.Name -ne 'FileSystem') {
            "'$LiteralPath' is not a file system path."
        } elseif (-not [System.IO.File]::Exists($path)) {
            "No shortcut file at '$path'."
        } else {
            $isLink = (Get-Item -LiteralPath "Microsoft.PowerShell.Core\FileSystem::$path" -Force -ErrorAction Stop).LinkType -eq 'SymbolicLink'
        }
    } catch {
        $problem = "Cannot resolve '$LiteralPath': $($_.Exception.Message)"
    }
    if ($problem) {
        $Cmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                [System.IO.FileNotFoundException]::new($problem), 'ShortcutNotFound', 'ObjectNotFound', $LiteralPath))
    } elseif ($isLink) {
        $Cmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                [System.IO.IOException]::new("'$path' is a symbolic link. Give the path of the shortcut it points to."), 'ShortcutIsLink', 'InvalidArgument', $LiteralPath))
    } else {
        $path
    }
}
