function Invoke-ShortcutShellLink {
    <#
    .SYNOPSIS
        Reads or writes one .lnk file through the compiled ShellLink class.
    .DESCRIPTION
        Compiles the class on first use; the C# is text here so that it can be sent to a target.
    .PARAMETER Operation
        Read or Write.
    .PARAMETER Path
        The full file system path of the .lnk file.
    .PARAMETER Link
        For Write: an object with the properties that Read returns.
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
        [ValidateSet('Read', 'Write')]
        [string]$Operation,

        [Parameter(Mandatory)]
        [string]$Path,

        [psobject]$Link
    )

    if (-not ('PowerShellUtilities.Shortcut.ShellLinkV1' -as [type])) {
        Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;

namespace PowerShellUtilities.Shortcut
{
    // Raise the V number when this code changes: a loaded type cannot be replaced.
    public static class ShellLinkV1 {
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

        public static Data Read(string file) {
            object instance = new CShellLink();
            try {
                try { ((IPersistFile)instance).Load(file, 0); }
                catch (COMException e) when (e.HResult == unchecked((int)0x80004005)) { throw new FormatException(e.Message); }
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
                IShellLinkW link = (IShellLinkW)instance;
                link.SetPath(data.TargetPath);
                StringBuilder stored = new StringBuilder(32768);
                link.GetPath(stored, stored.Capacity, IntPtr.Zero, 4);
                if (stored.Length == 0) // SetPath drops a web address, for example, without an error
                    throw new ArgumentException("A shortcut cannot hold the target '" + data.TargetPath + "'.");
                link.SetArguments(data.Arguments);
                link.SetWorkingDirectory(data.WorkingDirectory);
                link.SetDescription(data.Description);
                link.SetIconLocation(data.IconPath, data.IconIndex);
                link.SetShowCmd(data.ShowCommand);
                link.SetHotkey(data.HotkeyCode);
                ((IPersistFile)instance).Save(file, true);
            } finally {
                Marshal.FinalReleaseComObject(instance);
            }
        }
    }
}
'@
    }
    if ($Operation -eq 'Read') {
        [PowerShellUtilities.Shortcut.ShellLinkV1]::Read($Path)
    } else {
        [PowerShellUtilities.Shortcut.ShellLinkV1]::Create($Path, [PowerShellUtilities.Shortcut.ShellLinkV1+Data]$Link)
    }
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
