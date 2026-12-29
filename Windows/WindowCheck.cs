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
    static string Diagnostics(IntPtr w) {
        string log="";
        for(int i=0;i<5;++i) {
            IntPtr v;
            SendMessageTimeoutW(w,0x8007,i,0,2,1000,out v);
            log+=" "+v;
        }
        return log;
    }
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
    static void CheckPlay(IntPtr cat,uint pid) {
        PostMessageW(cat,0x111,503,0); // box
        IntPtr prop=IntPtr.Zero;
        Wait(delegate {
            prop=FindWindowW("Static","Mikan.Prop.QA");
            return prop!=IntPtr.Zero && IsWindowVisible(prop);
        },"separate desktop box");
        uint owner;
        GetWindowThreadProcessId(prop,out owner);
        Require(owner==pid && (GetWindowLongW(prop,-20)&0x080800a8)==0x080800a8,"prop style and process");
        Require(GetForegroundWindow()!=prop,"prop took focus");
        Rect r=new Rect(),a=new Rect();
        Require(GetWindowRect(prop,out a) && GetWindowRect(cat,out r),"prop bounds");
        Require(Math.Abs((a.l+a.r)-(r.l+r.r))+Math.Abs((a.b+a.t)-(r.t+r.b))>50,"independent prop anchor");
        PostMessageW(cat,0x111,101,0);
        Wait(delegate {return !IsWindowVisible(prop) && !IsWindowVisible(cat);},"pause hides both");
        PostMessageW(cat,0x111,101,0);
        Wait(delegate {return IsWindowVisible(cat);},"resume");
        int before=Width(cat);
        PostMessageW(cat,0x111,602,0);
        PostMessageW(cat,0x111,611,0);
        IntPtr monitor=MonitorFromWindow(cat,2);
        MonitorBounds info=new MonitorBounds();
        info.cb=Marshal.SizeOf(typeof(MonitorBounds));
        Require(GetMonitorInfoW(monitor,ref info),"monitor work area");
        int bottom=info.monitor.b-info.work.b, top=info.work.t-info.monitor.t;
        if(Math.Max(bottom,top)>=12*GetDpiForWindow(cat)/96) {
            Wait(delegate {
                Rect pos;
                if(!GetWindowRect(cat,out pos)) return false;
                int mid=(pos.b+pos.t)/2;
                return Width(cat)<before && (bottom>0 ? mid<info.work.b && mid>info.work.b-2*bottom :
                                                         mid>info.monitor.t && mid<info.work.t);
            },"real taskbar edge");
            Console.WriteLine("PASS live taskbar work area top {0} bottom {1}",top,bottom);
        } else {
            Thread.Sleep(480);
            Require(Width(cat)==before,"no taskbar fallback");
            Console.WriteLine("PASS no reserved taskbar, desktop fallback");
        }
        PostMessageW(cat,0x111,102,0);
        Wait(delegate {return Width(cat)==before;},"recall restores desktop size");
        Console.WriteLine("PASS separate passive prop, pause and recall");
    }
    [StructLayout(LayoutKind.Sequential)] struct MonitorBounds {
        public int cb; public Rect monitor,work; public int flags;
    }
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr window,uint flags);
    [DllImport("user32.dll")] static extern bool GetMonitorInfoW(IntPtr monitor,ref MonitorBounds info);

    static void OpenPage(IntPtr panel,int x,int y,int expected) {
        Click(panel,x,y);
        IntPtr page;
        Require(SendMessageTimeoutW(panel,0x8007,0,0,2,1000,out page)!=IntPtr.Zero &&
                page.ToInt32()==expected,"settings navigation at "+x+","+y+" expected "+expected+" got "+page);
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
        Thread.Sleep(1610);
        Capture(w,output,"windows-settings");
        // Verify language changes do not lose the selected cat or section.
        OpenPage(w,683,34,4);
        Click(w,666,100);
        OpenPage(w,598,34,3);
        Capture(w,output,"windows-taskbar-en");
        OpenPage(w,427,34,1);
        Thread.Sleep(1430);
        Capture(w,output,"windows-settings-en");
        OpenPage(w,683,34,4);
        Click(w,557,100);
        OpenPage(w,427,34,1);
        int before=Width(pet);
        Console.WriteLine("Before (size, side, frames, paused, fps)"+Diagnostics(pet));
        Click(w,657,205);
        Click(w,589,394);
        Capture(w,output,"windows-accessory");
        Click(w,479,211);
        Click(w,650,352);
        Capture(w,output,"windows-resized");
        Console.WriteLine("Resize preview width {0} -> {1}",before,Width(pet));
        Console.WriteLine("After (size, side, frames, paused, fps)"+Diagnostics(pet));
        Wait(delegate {return Width(pet)>before;},"size slider");
        OpenPage(w,512,34,2);
        Click(w,508,204);
        Click(w,691,100);
        Click(w,691,141);
        Capture(w,output,"windows-motion");
        Click(w,600,303);
        Click(w,672,336);
        Click(w,678,303);
        Capture(w,output,"windows-hover");
        Click(w,500,303);
        OpenPage(w,656,68,5);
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
        OpenPage(w,598,34,3);
        Capture(w,output,"windows-taskbar");
        Click(w,554,173);
        Click(w,552,244);
        Click(w,568,310);
        Click(w,589,350);
        IntPtr barFlags;
        Require(SendMessageTimeoutW(w,0x8007,1,0,2,1000,out barFlags)!=IntPtr.Zero &&
                barFlags.ToInt32()==(2|16|(2<<8)|(1<<12)),"bar sizing, avoidance, edge and toys");
        Click(w,568,310);
        Click(w,589,350);
        Click(w,413,174);
        Click(w,425,245);
        Click(w,277,426);
        Thread.Sleep(1350);
        Capture(w,output,"windows-taskbar-butterfly");
        OpenPage(w,683,34,4);
        Capture(w,output,"windows-office");
        Click(w,666,100);
        Capture(w,output,"windows-office-en");
        OpenPage(w,427,34,1);
        Capture(w,output,"windows-appearance-en");
        // Re-opening Interact returns to Habits. Its link goes back to Motion.
        OpenPage(w,512,34,5);
        Thread.Sleep(1620);
        Capture(w,output,"windows-habits-en");
        OpenPage(w,656,68,2);
        Click(w,600,303);
        Capture(w,output,"windows-motion-en");
        Click(w,500,303);
        OpenPage(w,683,34,4);
        Click(w,557,100);
        Click(w,420,477);
        Thread.Sleep(740);
        Capture(w,output,"windows-guide");
        Click(w,503,218);
        Click(w,503,292);
        Click(w,503,364);
        Click(w,503,378);
        Thread.Sleep(930);
        Capture(w,output,"windows-rally");
        Click(w,503,421);
        Thread.Sleep(2510);
        Capture(w,output,"windows-sulk");
        PostMessageW(w,0x100,27,1);
        Thread.Sleep(280);
        Require(IsWindowVisible(w),"Esc should leave the gesture guide and keep the panel open");
        PostMessageW(w,0x10,0,0);
        Wait(delegate {return !IsWindowVisible(w);},"close settings");
        Wait(delegate { return IsWindowVisible(pet); },"closing settings hid pet");
        Console.WriteLine("PASS preferences: live resize, four sections, remembered interaction page, gesture guide, preview, independent close");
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
            CheckPlay(w,pid);
            foreach(int cmd in new int[] {121, 501, 502, 500, 122, 102, 120, 651, 652, 653, 650}) {
                PostMessageW(w,0x111,cmd,0);
                Thread.Sleep(330);
                Require(!proc.HasExited && proc.Responding, "mode/trick menu");
            }
            PostMessageW(w,0x111,103,0);
            Require(proc.WaitForExit(4000), "quit timeout");
            Require(proc.ExitCode==0,"quit exit code "+proc.ExitCode);
            Console.WriteLine("PASS normal exit");
        } finally {
            if (!proc.HasExited) PostMessageW(w,0x111,103,0);
            SetThreadDpiAwarenessContext(old);
        }
    }
}
