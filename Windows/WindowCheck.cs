// Run against a freshly launched test process, never against an arbitrary app.
using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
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
    [DllImport("user32.dll",CharSet=CharSet.Unicode,ExactSpelling=true)] static extern IntPtr FindWindowW(string cls, string name);
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr w, out Rect r);
    [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr w,IntPtr dc,uint flags);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr w);
    static void Click(IntPtr w,int x,int y) {
        double k=GetDpiForWindow(w)/96.0;
        int xy=((int)(y*k)<<16)|(int)(x*k);
        PostMessageW(w,0x201,1,xy);
        PostMessageW(w,0x202,0,xy);
        Thread.Sleep(180);
    }
    static void Capture(IntPtr w, string folder, string name) {
        if (String.IsNullOrEmpty(folder)) return;
        Rect r;
        Require(GetClientRect(w,out r),"settings size");
        using(var img=new Bitmap(r.r,r.b,PixelFormat.Format24bppRgb)) {
            using(Graphics canvas=Graphics.FromImage(img)) {
                IntPtr dc=canvas.GetHdc();
                Require(PrintWindow(w,dc,1),"capture settings client area");
                canvas.ReleaseHdc(dc);
            }
            Require(img.GetPixel(r.r-16,r.b-16).R>200,"empty settings frame");
            img.Save(Path.Combine(folder,name+".png"),ImageFormat.Png);
        }
    }
    static void CheckPanel(IntPtr pet,uint pid,string output) {
        PostMessageW(pet,0x111,110,0);
        IntPtr w=IntPtr.Zero;
        Wait(delegate {
            w=FindWindowW("Mikan.Windows.Settings.QA",null);
            return w!=IntPtr.Zero && IsWindowVisible(w);
        },"open settings");
        uint owner;
        GetWindowThreadProcessId(w,out owner);
        Require(owner==pid,"wrong settings process");
        Thread.Sleep(650);
        Capture(w,output,"windows-settings");
        int before=Width(pet);
        Click(w,479,211);
        Click(w,650,352);
        Wait(delegate {return Width(pet)>before;},"size slider");
        Click(w,562,50);
        Click(w,506,232);
        Click(w,664,136);
        Capture(w,output,"windows-motion");
        Click(w,676,50);
        Thread.Sleep(1620);
        Capture(w,output,"windows-habits");
        Click(w,260,474);
        foreach(int key in new int[] {81,65,90,80,32,13}) {
            PostMessageW(w,0x100,key,1);
            Thread.Sleep(210);
        }
        Capture(w,output,"windows-keys");
        PostMessageW(w,0x100,27,1);
        Thread.Sleep(120);
        Require(IsWindowVisible(w),"Esc should end key practice and keep the panel open");
        Click(w,211,425);
        Thread.Sleep(900);
        Capture(w,output,"windows-belly");
        Click(w,557,139);
        Click(w,693,309);
        Click(w,680,139);
        Click(w,426,139);
        Click(w,410,309);
        PostMessageW(w,0x10,0,0);
        Wait(delegate {return !IsWindowVisible(w);},"close settings");
        Wait(delegate { return IsWindowVisible(pet); },"closing settings hid pet");
        Console.WriteLine("PASS preferences: live resize, three tabs, preview, independent close");
    }
    public static void Run(string path) { Run(path,null); }
    public static void Run(string path, string output) {
        Require(FindWindowW("Mikan.Windows.QA",null)==IntPtr.Zero &&
                FindWindowW("Mikan.Windows.Settings.QA",null)==IntPtr.Zero,"another QA session already running");
        var info = new ProcessStartInfo(path) { UseShellExecute = false };
        info.EnvironmentVariables["MIKAN_WINDOW_TEST"]="1";
        Process proc = Process.Start(info);
        IntPtr w = IntPtr.Zero;
        Wait(delegate {
            proc.Refresh();
            w = proc.MainWindowHandle;
            return w != IntPtr.Zero && proc.MainWindowTitle.Contains("Mikan for Windows") && Width(w)>1;
        }, "startup");
        uint pid;
        GetWindowThreadProcessId(w, out pid);
        Require(pid == proc.Id && w == FindWindowW("Mikan.Windows.QA",null), "QA instance owner");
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
            CheckPanel(w,pid,output);
            foreach(int cmd in new int[] {121, 501, 502, 500, 122, 102, 120}) {
                PostMessageW(w,0x111,cmd,0);
                Thread.Sleep(330);
                Require(!proc.HasExited && proc.Responding, "mode/trick menu");
            }
            PostMessageW(w,0x111,103,0);
            Require(proc.WaitForExit(4000) && proc.ExitCode==0, "quit");
            Console.WriteLine("PASS normal exit");
        } finally {
            if (!proc.HasExited) PostMessageW(w,0x111,103,0);
            SetThreadDpiAwarenessContext(old);
        }
    }
}
