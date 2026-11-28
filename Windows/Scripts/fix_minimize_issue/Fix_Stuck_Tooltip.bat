@echo off
title Clear Stuck Tooltips

:: If the fast compiled executable is present, run it directly
if exist "%~dp0Fix_Stuck_Tooltip.exe" (
    "%~dp0Fix_Stuck_Tooltip.exe"
    goto :done
)

:: Otherwise, run the direct in-memory Windows API cleanup
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
"$c = [type]::GetType('System.Runtime.InteropServices.Marshal');^
$w = @'^
using System;^
using System.Text;^
using System.Runtime.InteropServices;^
public class TF {^
    public delegate bool E(IntPtr h, IntPtr l);^
    [DllImport(\"user32.dll\")] public static extern IntPtr OpenWindowStation(string s, bool i, uint a);^
    [DllImport(\"user32.dll\")] public static extern bool SetProcessWindowStation(IntPtr h);^
    [DllImport(\"user32.dll\")] public static extern IntPtr OpenDesktop(string s, uint f, bool i, uint a);^
    [DllImport(\"user32.dll\")] public static extern bool SetThreadDesktop(IntPtr h);^
    [DllImport(\"user32.dll\")] public static extern bool EnumDesktopWindows(IntPtr h, E f, IntPtr l);^
    [DllImport(\"user32.dll\")] public static extern int GetClassName(IntPtr h, StringBuilder s, int m);^
    [DllImport(\"user32.dll\")] public static extern bool ShowWindow(IntPtr h, int n);^
    [DllImport(\"user32.dll\")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);^
    public static void Clean() {^
        IntPtr ws = OpenWindowStation(\"WinSta0\", false, 0x037F);^
        if (ws != IntPtr.Zero) SetProcessWindowStation(ws);^
        IntPtr d = OpenDesktop(\"Default\", 0, false, 0x01FF);^
        if (d != IntPtr.Zero) SetThreadDesktop(d);^
        EnumDesktopWindows(d, (h, l) => {^
            StringBuilder sb = new StringBuilder(256);^
            GetClassName(h, sb, 256);^
            string s = sb.ToString();^
            if (s == \"MicrosoftWindowsTooltip\" || s == \"tooltips_class32\") {^
                ShowWindow(h, 0);^
                PostMessage(h, 0x0010, IntPtr.Zero, IntPtr.Zero);^
                PostMessage(h, 0x0002, IntPtr.Zero, IntPtr.Zero);^
            }^
            return true;^
        }, IntPtr.Zero);^
    }^
}^
'@; Add-Type -TypeDefinition $w; [TF]::Clean()"

:done
echo [SUCCESS] All stuck tooltips have been dismissed!
ping 127.0.0.1 -n 2 >nul
exit
