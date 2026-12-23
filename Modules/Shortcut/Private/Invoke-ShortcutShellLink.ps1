# The shell link COM object behind the Shortcut commands. The C# stays as text in a .ps1 file,
# because Invoke-ScriptOnTarget -Module sends only those. Tests mock Invoke-ShortcutShellLink.

function Invoke-ShortcutShellLink {
    <#
    .SYNOPSIS
        Reads or writes one .lnk file through the compiled ShellLink class.
    .DESCRIPTION
        Compiles the class when it is not loaded yet. Read returns the values without resolving
        the link; Write saves the values of -Link to -Path, replacing a file there. Private to Shortcut.
    .PARAMETER Operation
        Read or Write.
    .PARAMETER Path
        The full file system path of the .lnk file.
    .PARAMETER Link
        For Write: TargetPath, Arguments, WorkingDirectory, Description, IconPath, IconIndex,
        ShowCommand and HotkeyCode.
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

    if (-not ('PowerShellUtilities.Shortcut.ShellLink' -as [type])) {
        # Compiles on any system; the COM object itself works only on Windows.
        Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;

namespace PowerShellUtilities.Shortcut
{
    public class ShellLinkData {
        public string TargetPath, Arguments, WorkingDirectory, Description, IconPath;
        public int IconIndex, ShowCommand;
        public ushort HotkeyCode;
    }

    public static class ShellLink {
        [ComImport, Guid("00021401-0000-0000-C000-000000000046")]
        class CShellLink { }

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

        public static ShellLinkData Read(string file) {
            object instance = new CShellLink();
            try {
                ((IPersistFile)instance).Load(file, 0);
                IShellLinkW link = (IShellLinkW)instance;
                ShellLinkData data = new ShellLinkData();
                StringBuilder buffer = new StringBuilder(32768);
                link.GetPath(buffer, buffer.Capacity, IntPtr.Zero, 4); // SLGP_RAWPATH: keep %VARIABLES%
                data.TargetPath = buffer.ToString();
                link.GetArguments(buffer.Clear(), buffer.Capacity);
                data.Arguments = buffer.ToString();
                link.GetWorkingDirectory(buffer.Clear(), buffer.Capacity);
                data.WorkingDirectory = buffer.ToString();
                link.GetDescription(buffer.Clear(), buffer.Capacity);
                data.Description = buffer.ToString();
                link.GetIconLocation(buffer.Clear(), buffer.Capacity, out data.IconIndex);
                data.IconPath = buffer.ToString();
                link.GetShowCmd(out data.ShowCommand);
                link.GetHotkey(out data.HotkeyCode);
                return data;
            } finally {
                Marshal.FinalReleaseComObject(instance);
            }
        }

        public static void Create(string file, string targetPath, string arguments, string workingDirectory,
            string description, string iconPath, int iconIndex, int showCommand, ushort hotkeyCode) {
            object instance = new CShellLink();
            try {
                IShellLinkW link = (IShellLinkW)instance;
                link.SetPath(targetPath);
                link.SetArguments(arguments);
                link.SetWorkingDirectory(workingDirectory);
                link.SetDescription(description);
                link.SetIconLocation(iconPath, iconIndex);
                link.SetShowCmd(showCommand);
                link.SetHotkey(hotkeyCode);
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
        [PowerShellUtilities.Shortcut.ShellLink]::Read($Path)
    } else {
        [PowerShellUtilities.Shortcut.ShellLink]::Create($Path, $Link.TargetPath, $Link.Arguments, $Link.WorkingDirectory,
            $Link.Description, $Link.IconPath, $Link.IconIndex, $Link.ShowCommand, $Link.HotkeyCode)
    }
}

function ConvertTo-ShortcutHotkeyText {
    <#
    .SYNOPSIS
        Turns a shell link hot key value into text such as Ctrl+Alt+F.
    .DESCRIPTION
        The low byte is the virtual key code and the high byte holds the modifiers (1 Shift,
        2 Ctrl, 4 Alt). No key gives an empty string. A key code that System.ConsoleKey does
        not name is written in hexadecimal. Private to Shortcut.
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
        The text is any of Ctrl, Alt and Shift, then one key: a digit or a System.ConsoleKey
        name (F, F12, Delete), joined with +. Empty text gives 0. Returns nothing when the
        text is not a hot key. Private to Shortcut.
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
    $code = 0
    $bits = @{ Shift = 0x100; Ctrl = 0x200; Alt = 0x400 }
    foreach ($modifier in @($parts | Select-Object -SkipLast 1)) {
        if (-not $bits.ContainsKey($modifier)) { return }
        $code = $code -bor $bits[$modifier]
    }
    # Matched by name only: a number such as 65 would otherwise pass as a key code.
    if ($key -notin [enum]::GetNames([System.ConsoleKey])) { return }
    $code -bor [int][System.ConsoleKey]$key
}
