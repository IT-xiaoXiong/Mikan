// Run against a freshly launched test process, never against an arbitrary app.
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;

public static class MikanWindowCheck {
    [StructLayout(LayoutKind.Sequential)] struct Rect {
        public int l,t,r,b;
        public int Width { get { return r-l; } }
    }
    [StructLayout(LayoutKind.Sequential)] struct Point { public int x,y; }

    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr w);
    [DllImport("user32.dll")] static extern int GetWindowLongW(IntPtr w, int index);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point p);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr w, out Rect bounds);
    [DllImport("user32.dll")] static extern bool PostMessageW(IntPtr w, int m, int code, int arg);
    [DllImport("user32.dll")] static extern IntPtr SendMessageTimeoutW(IntPtr w, int m, int p, int l, int flags, int ms, out IntPtr result);
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr ctx);

    static void Require(bool value, string test) {
        if (!value) throw new Exception(test);
    }
    static void Wait(Func<bool> condition, string name) {
        for (int i=0; i<100; ++i) {
            if (condition()) return;
            Thread.Sleep(50);
        }
        throw new Exception(name);
    }
    static int Width(IntPtr w) {
        Rect r;
        return GetWindowRect(w,out r) ? r.Width : 0;
    }
    public static void Run(string path) {
        Process proc = Process.Start(new ProcessStartInfo(path) { UseShellExecute = false });
        IntPtr w = IntPtr.Zero;
        Wait(delegate {
            proc.Refresh();
            w = proc.MainWindowHandle;
            return w != IntPtr.Zero && proc.MainWindowTitle.Contains("Mikan for Windows") && Width(w)>1;
        }, "startup");
        uint pid;
        GetWindowThreadProcessId(w, out pid);
        Require(pid == proc.Id, "owner");
        IntPtr old = SetThreadDpiAwarenessContext(new IntPtr(-4));
        try {
            const int flags = 0x080800a8; // NOACTIVATE, LAYERED, TOOLWINDOW, TRANSPARENT, TOPMOST
            Require((GetWindowLongW(w, -20) & flags) == flags, "window style");
            Require(GetForegroundWindow() != w, "took focus");
            Rect r;
            Require(GetWindowRect(w, out r), "bounds");
            Point p = new Point { x=(r.l+r.r)/2, y=(r.t+r.b)/2 };
            IntPtr hit;
            Require(SendMessageTimeoutW(w,0x84,0,(p.y<<16)|(p.x&65535),2,1000,out hit)!=IntPtr.Zero &&
                    hit.ToInt64() == -1 && WindowFromPoint(p) != w, "click-through");
            // Exercise the actual tray callback and the same commands as the popup menu.
            PostMessageW(w,0x8001,1,0x202);
            Wait(delegate { return !IsWindowVisible(w); }, "tray pause");
            PostMessageW(w,0x8001,1,0x202);
            Wait(delegate { return IsWindowVisible(w); }, "tray resume");
            PostMessageW(w,0x111,205,0);
            PostMessageW(w,0x111,303,0);
            Wait(delegate { return Width(w)>r.Width; }, "resize");
            int bigger = Width(w);
            PostMessageW(w,0x111,400,0);
            Thread.Sleep(1400);
            Require(!proc.HasExited && proc.Responding, "keyboard preview");
            PostMessageW(w,0x111,102,0);
            PostMessageW(w,0x111,301,0);
            Wait(delegate { return Width(w)<bigger; }, "restore size");
            Console.WriteLine("PASS {0} overlay, nonactivation, hit test, tray pause/resume, {1}->{2}px, preview",
                              proc.ProcessName,r.Width,bigger);
            PostMessageW(w,0x111,103,0);
            Require(proc.WaitForExit(4000) && proc.ExitCode==0, "quit");
            Console.WriteLine("PASS normal exit");
        } finally { SetThreadDpiAwarenessContext(old); }
    }
}
