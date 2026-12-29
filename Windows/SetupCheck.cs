// The test compiler emits a separate wizard whose paths and registry keys
// contain a fresh GUID. Never run tests against a distributable installer.
using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Text;
using Microsoft.Win32;

public static class MikanSetupCheck {
    [StructLayout(LayoutKind.Sequential)] struct Rect { public int l,t,r,b; }
    [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr hwnd, IntPtr dc,uint flags);
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr w,out Rect r);
    [DllImport("user32.dll")] static extern IntPtr GetDlgItem(IntPtr w,int id);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowEnabled(IntPtr w);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr w);
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr awareness);
    [DllImport("user32.dll")] static extern bool PostMessageW(IntPtr w,uint m,IntPtr wp,IntPtr lp);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)]
    static extern IntPtr SendMessageTimeoutW(IntPtr w,uint m,int size,StringBuilder s,int flags,int ms,out IntPtr result);

    static void Check(bool test,string message) {
        if(!test) throw new Exception(message);
    }
    static void Wait(Func<bool> ready,string name) {
        for(int i=0;i<400;i++) {
            if(ready()) return;
            Thread.Sleep(50);
        }
        throw new Exception("Setup timeout: "+name);
    }
    static void Capture(IntPtr w,string path) {
        Rect r;
        Check(GetClientRect(w,out r) && r.r>300 && r.b>200,"wizard dimensions");
        using(var image=new Bitmap(r.r,r.b,PixelFormat.Format24bppRgb)) {
            using(var g=Graphics.FromImage(image)) {
                IntPtr dc=g.GetHdc();
                bool result=PrintWindow(w,dc,1);
                g.ReleaseHdc(dc);
                Check(result,"wizard snapshot");
            }
            image.Save(path,ImageFormat.Png);
        }
    }
    static string Advance(Process p,string previous,string path,string skip=null) {
        IntPtr button=IntPtr.Zero,window=IntPtr.Zero;
        string label="";
        Wait(delegate {
            Check(!p.HasExited,"wizard closed before confirmation");
            p.Refresh();
            window=p.MainWindowHandle;
            if(window==IntPtr.Zero || !IsWindowEnabled(window)) return false;
            button=GetDlgItem(window,1);
            uint owner;
            if(button==IntPtr.Zero || GetWindowThreadProcessId(button,out owner)==0 || owner!=p.Id ||
               !IsWindowEnabled(button) || !IsWindowVisible(button)) return false;
            var text=new StringBuilder(200);
            IntPtr result;
            if(SendMessageTimeoutW(button,13,text.Capacity,text,2,1000,out result)==IntPtr.Zero) return false;
            label=text.ToString();
            return label.Length>0 && label!=previous && label!=skip;
        },"wizard after "+previous);
        Thread.Sleep(skip==null ? 230 : 600);
        if(path!=null) Capture(window,path);
        Check(PostMessageW(button,0xf5,IntPtr.Zero,IntPtr.Zero),"confirm wizard page");
        return label;
    }
    static void Start(string exe,bool visible,int expected,string capture) {
        using(var p=Process.Start(new ProcessStartInfo(exe,visible?"":"/S"){UseShellExecute=false})) {
            try {
                if(visible) {
                    string start=Advance(p,"",capture+"-welcome.png");
                    string accept=Advance(p,start,capture+"-terms.png");
                    Advance(p,accept,capture+"-finish.png",start);
                }
                Check(p.WaitForExit(40000),"installer did not exit");
                Check(p.ExitCode==expected,"setup returned "+p.ExitCode+" instead of "+expected);
            } finally {
                if(!p.HasExited) {
                    p.CloseMainWindow();
                    if(!p.WaitForExit(3000)) {p.Kill();p.WaitForExit();}
                }
            }
        }
    }
    static bool Equal(string a,string b) {
        using(var one=File.OpenRead(a))
        using(var two=File.OpenRead(b)) {
            if(one.Length!=two.Length) return false;
            var x=new byte[32768];var y=new byte[x.Length];
            for(;;) {
                int n=one.Read(x,0,x.Length);
                if(n!=two.Read(y,0,y.Length)) return false;
                if(n==0) return true;
                for(int i=0;i<n;i++) if(x[i]!=y[i]) return false;
            }
        }
    }
    public static void Run(string build,string payload,string id,string suffix) {
        Guid guid;
        Check(Guid.TryParseExact(id,"N",out guid),"invalid test id");
        string file=Path.Combine(build,"setup-qa",id+".exe");
        string home=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                                 "Temp","MikanSetup-"+id);
        string root=@"Software\Mikan.SetupQA."+id;
        string dir=Path.Combine(home,"Programs","Mikan");
        string app=Path.Combine(dir,"Mikan.exe");
        string source=Path.Combine(payload,"Mikan-"+suffix+".exe");
        string uninstall=Path.Combine(dir,"Uninstall.exe");
        string link=Path.Combine(home,"Menu","Mikan.lnk");
        string note=Path.Combine(dir,"keep.txt");
        string capture=Path.Combine(build,"windows-setup-"+suffix);
        const string marker="User file";
        Check(File.Exists(file) && !Directory.Exists(home) && Registry.CurrentUser.OpenSubKey(root)==null,"test path already exists");
        IntPtr old=SetThreadDpiAwarenessContext(new IntPtr(-4));
        try {
            Directory.CreateDirectory(dir);
            File.WriteAllText(note,marker);
            Start(file,false,2,null);
            Check(File.ReadAllText(note)==marker && !File.Exists(app),"unrelated directory overwritten");
            File.Delete(note);
            Start(file,false,0,null);
            Check(File.Exists(link) && File.Exists(uninstall) && Equal(app,source),"application or shortcut");
            foreach(string name in new[]{"LICENSE.txt","Readme.txt","ThirdPartyNotices.txt","mikan_mcp.py"})
                Check(Equal(Path.Combine(dir,name),Path.Combine(payload,name)),name);
            using(var key=Registry.CurrentUser.OpenSubKey(root+@"\Uninstall"))
                Check(key!=null && (string)key.GetValue("InstallLocation")==dir &&
                      (string)key.GetValue("UninstallString")=="\""+uninstall+"\"","per-user registration");
            Console.WriteLine("PASS "+suffix+" conflict guard, files, menu and uninstall registration");
            File.WriteAllText(note,marker);
            File.WriteAllText(app,"older test payload");
            using(var key=Registry.CurrentUser.CreateSubKey(root+@"\Run"))
                key.SetValue("Mikan",suffix=="ARM64"?"\""+app+"\"":"another copy");
            using(var key=Registry.CurrentUser.CreateSubKey(root+@"\Url\shell\open\command"))
                key.SetValue("",suffix=="x64"?"\""+app+"\" --url \"%1\"":"another copy");
            Start(file,true,0,capture);
            Check(Equal(app,source) && File.ReadAllText(note)==marker,"update and preserve unrelated file");
            Start(uninstall,false,0,null);
            Wait(delegate{return !File.Exists(uninstall) && !File.Exists(app) && !File.Exists(link)
                                  && Registry.CurrentUser.OpenSubKey(root+@"\Uninstall")==null;},"uninstall");
            Check(File.ReadAllText(note)==marker && Directory.GetFiles(dir).Length==1,"uninstall preservation");
            using(var key=Registry.CurrentUser.OpenSubKey(root+@"\Run"))
                Check((string)key.GetValue("Mikan")==(suffix=="ARM64"?null:"another copy"),"startup ownership");
            using(var key=Registry.CurrentUser.OpenSubKey(root+@"\Url\shell\open\command"))
                Check(suffix=="x64"?key==null:(string)key.GetValue("")=="another copy","link ownership");
            Console.WriteLine("PASS "+suffix+" visible upgrade, uninstall, preserve other files and foreign registrations");
        } finally {
            SetThreadDpiAwarenessContext(old);
            Registry.CurrentUser.DeleteSubKeyTree(root,false);
            if(Directory.Exists(home)) Directory.Delete(home,true);
        }
    }
}
