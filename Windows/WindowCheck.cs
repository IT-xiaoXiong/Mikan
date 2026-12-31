// Run against a freshly launched test process, never against an arbitrary app.
using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.IO.MemoryMappedFiles;
using System.Runtime.InteropServices;
using System.Threading;
using System.Net.Sockets;
using System.Text;
using System.Text.RegularExpressions;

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
    static void CaptureSpeech(IntPtr popup,string folder,string name,uint pid) {
        Rect r;
        Require(GetClientRect(popup,out r) && r.r>0 && r.b>0,"bubble size");
        byte[] buffer=new byte[checked(4*r.r*r.b)];
        using(var mapping=MemoryMappedFile.CreateNew("Local\\Mikan.Speech.QA."+pid,buffer.Length))
        using(var view=mapping.CreateViewAccessor()) {
            IntPtr ok;
            Require(SendMessageTimeoutW(popup,0x8008,r.r,r.b,2,2000,out ok)!=IntPtr.Zero &&
                    ok.ToInt32()==1,"read bubble layer");
            view.ReadArray(0,buffer,0,buffer.Length);
        }
        using(var img=new Bitmap(r.r,r.b,PixelFormat.Format32bppPArgb)) {
            var pixels=img.LockBits(new Rectangle(0,0,r.r,r.b),ImageLockMode.WriteOnly,PixelFormat.Format32bppPArgb);
            Marshal.Copy(buffer,0,pixels.Scan0,buffer.Length);
            img.UnlockBits(pixels);
            Require(img.GetPixel(r.r/2,16).R>200 || img.GetPixel(r.r/2,r.b-22).R>200,"empty bubble frame");
            Require(img.GetPixel(0,0).A==0 && img.GetPixel(r.r/2,r.b/2).A==255,"bubble edge or interior");
            if(!String.IsNullOrEmpty(folder)) img.Save(Path.Combine(folder,name+".png"),ImageFormat.Png);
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
    [DllImport("user32.dll")] static extern IntPtr GetDlgItem(IntPtr w,int id);
    [DllImport("user32.dll",CharSet=CharSet.Unicode,ExactSpelling=true)]
    static extern IntPtr SendMessageTimeoutW(IntPtr w,int msg,int flags,string text,int mode,int timeout,out IntPtr result);
    static void Put(IntPtr window,int id,string value) {
        IntPtr edit=GetDlgItem(window,id);
        IntPtr result;
        Require(edit!=IntPtr.Zero && SendMessageTimeoutW(edit,0x0c,0,value,2,1000,out result)!=IntPtr.Zero &&
                result!=IntPtr.Zero,"write rule field "+id);
        Require(SendMessageTimeoutW(edit,0x0e,0,0,2,1000,out result)!=IntPtr.Zero &&
                result.ToInt32()==value.Length,"verify test field "+id+" length "+result);
    }
    static int Read(IntPtr window,int field) {
        IntPtr value;
        Require(SendMessageTimeoutW(window,0x8007,field,0,2,1000,out value)!=IntPtr.Zero,"state "+field);
        return value.ToInt32();
    }
    static IntPtr Own(string cls,uint pid) {
        IntPtr w=IntPtr.Zero;
        Wait(delegate {
            uint owner;
            w=FindWindowW(cls,null);
            return w!=IntPtr.Zero && IsWindowVisible(w) && GetWindowThreadProcessId(w,out owner)!=0 && owner==pid;
        },cls);
        return w;
    }
    static bool Request(int port,string token,string op,string data,int expected) {
        using(var c=new TcpClient("127.0.0.1",port)) {
            c.ReceiveTimeout=4000;c.SendTimeout=4000;
            var raw=Encoding.UTF8.GetBytes((op=="health"?"GET ":"POST ")+"/v1/"+op+" HTTP/1.1\r\n"+
                "Host: 127.0.0.1\r\nAuthorization: Bearer "+token+"\r\nContent-Length: "+
                Encoding.UTF8.GetByteCount(data)+"\r\n\r\n"+data);
            using(var s=c.GetStream()) {
                s.Write(raw,0,5);s.Write(raw,5,raw.Length-5);
                using(var reader=new StreamReader(s)) {
                    var text=reader.ReadToEnd();
                    Require(text.StartsWith("HTTP/1.1 "+expected+" "),"local request "+op+" expected "+expected);
                    return text.Contains("\"ok\":true");
                }
            }
        }
    }
    static void CheckAgent(IntPtr w,uint pid,string output) {
        string file=Path.Combine(Path.GetTempPath(),"Mikan.QA."+pid,"bridge.json");
        Require(!File.Exists(file),"unexpected QA discovery");
        OpenPage(w,641,431,11);
        Click(w,685,111);
        Wait(delegate{return File.Exists(file);},"start private bridge");
        string settings=File.ReadAllText(file);
        int port=int.Parse(Regex.Match(settings,"\"port\":([0-9]+)").Groups[1].Value);
        string key=Regex.Match(settings,"\"token\":\"([0-9a-f]{64})\"").Groups[1].Value;
        Require(key.Length==64,"empty QA token");
        Require(Read(w,6)==0,"clean helpers by default");
        Click(w,599,156);
        Wait(delegate{return Read(w,6)==1;},"single helper");
        Capture(w,output,"windows-agent");
        Click(w,682,156);
        Wait(delegate{return Read(w,6)==2;},"four helpers");
        Click(w,513,156);
        Wait(delegate{return Read(w,6)==0;},"return to clean");
        Request(port,"bad","health","",401);
        Require(Request(port,key,"health","",200),"health");
        Request(port,key,"notify","{\"title\":\"QA\",\"callback\":\"file:/QA/sample\"}",400);
        Request(port,key,"script","{\"steps\":[{\"op\":\"wait\",\"seconds\":35}]}",400);
        Request(port,key,"notify","{\"id\":\"qa\",\"text\":\"Test\"}",200);
        Request(port,key,"dismiss","{\"id\":\"qa\"}",200);
        Request(port,key,"status","{\"state\":\"waitingApproval\",\"ttl\":30,\"source\":\"QA\"}",200);
        IntPtr card=Own("Mikan.Speech.QA",pid);
        Wait(delegate{return Read(card,1)==1;},"approval card");
        CaptureSpeech(card,output,"windows-approval",pid);
        Request(port,key,"status","{\"state\":\"idle\",\"source\":\"QA\"}",200);
        Wait(delegate{return !IsWindowVisible(card);},"status cleared");
        Request(port,key,"status","{\"source\":\"QA\",\"task_id\":\"review\",\"state\":\"waitingApproval\"}",200);
        Wait(delegate{return Read(card,1)==1 && IsWindowVisible(card);},"task approval");
        Request(port,key,"status","{\"source\":\"QA\",\"task_id\":\"build\",\"state\":\"idle\"}",200);
        Request(port,key,"status","{\"source\":\"QA\",\"task_id\":\"review\",\"state\":\"working\",\"heartbeat\":true}",200);
        Request(port,key,"status","{\"state\":\"working\",\"task_id\":\"bad/id\"}",400);
        Require(IsWindowVisible(card),"another task must not close approval");
        Click(w,633,431);
        Click(w,423,431);
        Request(port,key,"status","{\"source\":\"QA\",\"task_id\":\"review\",\"state\":\"idle\"}",200);
        Wait(delegate{return !IsWindowVisible(card);},"task approval cleared");
        Request(port,key,"script","{\"steps\":[{\"op\":\"wait\",\"seconds\":0.5}]}",200);
        Click(w,510,229);
        Wait(delegate{return Read(w,5)==2;},"copy MCP prompt");
        Click(w,450,278);
        Wait(delegate{return Read(w,5)==1;},"copy standalone MCP JSON");
        Require(File.ReadAllText(file)==settings,"copy buttons must leave discovery unchanged");
        Click(w,635,278);
        Wait(delegate{return IsWindowVisible(card);},"send test reminder");
        Click(card,68,(int)(Read(card,2)*96.0/GetDpiForWindow(card))+13);
        Wait(delegate{return !IsWindowVisible(card);},"dismiss test reminder");
        Click(w,697,112);
        Wait(delegate{return !File.Exists(file);},"remove discovery");
        OpenPage(w,437,432,7);
        Console.WriteLine("PASS all helper modes, isolated opt-in HTTP, fixed test messages, approval and clear, MCP prompt, JSON and stop");
    }
    static void CheckAgenda(IntPtr pet,uint pid,IntPtr w,string output) {
        OpenPage(w,671,66,7);
        Require(Read(w,3)==5,"initial reminder presets");
        Capture(w,output,"windows-agenda");
        Click(w,610,146);
        IntPtr bubble=Own("Mikan.Speech.QA",pid);
        Require(Read(bubble,1)==0 && Read(bubble,0)!=0 && (GetWindowLongW(bubble,-20)&0x08000008)==0x08000008
                && GetForegroundWindow()!=bubble,"follow bubble, non-activating");
        Require(Read(bubble,4)==255,"transparent speech panel surface");
        CaptureSpeech(bubble,output,"windows-bubble",pid);
        int button=(int)(Read(bubble,2)*96.0/GetDpiForWindow(bubble))+13;
        Click(bubble,168,button);
        Wait(delegate{return !IsWindowVisible(bubble);},"snooze");
        Click(w,676,365);
        Click(w,618,188);
        bubble=Own("Mikan.Speech.QA",pid);
        Require(Read(bubble,0)==0 && Read(bubble,1)==0,"pinned reminder");
        CaptureSpeech(bubble,output,"windows-pinned",pid);
        PostMessageW(pet,0x111,101,0);
        Wait(delegate{return !IsWindowVisible(bubble);},"paused bubble");
        PostMessageW(pet,0x111,101,0);
        Wait(delegate{return IsWindowVisible(bubble);},"resumed bubble");
        Click(bubble,69,(int)(Read(bubble,2)*96.0/GetDpiForWindow(bubble))+13);
        Wait(delegate{return !IsWindowVisible(bubble);},"done");
        Click(w,529,364);
        OpenPage(w,665,101,8);
        IntPtr editor=w;
        Capture(w,output,"windows-new-rule");
        Put(editor,10,"站起来伸个懒腰");
        Put(editor,11,"你去接杯水，我在这里等你。");
        Put(editor,20,"1.5");
        Click(editor,672,470);
        Thread.Sleep(200);
        Require(Read(editor,0)==8 && Read(w,3)==5,"invalid interval accepted");
        OpenPage(editor,558,180,8);
        Put(editor,27,"08:30, 25:50");
        Click(editor,672,470);
        Thread.Sleep(180);
        Require(Read(editor,0)==8 && Read(w,3)==5,"invalid time accepted");
        Put(editor,27,"08:30，12:15");
        Capture(w,output,"windows-daily-rule");
        OpenPage(w,609,316,9);
        Capture(w,output,"windows-rule-actions");
        OpenPage(w,475,358,10);
        Put(editor,40,"{\"steps\":[{\"op\":\"wait\",\"seconds\":45}]}");
        Click(editor,672,470);
        Thread.Sleep(180);
        Require(Read(editor,0)==10 && Read(w,3)==5,"long script accepted");
        Put(editor,40,"{\"steps\":[{\"op\":\"say\",\"text\":\"Meow!\",\"duration\":2}]}");
        Click(editor,672,470);
        OpenPage(w,651,472,7);
        Require(Read(w,3)==6,"valid daily script");
        Click(w,666,146);
        Require(Read(w,3)==6 && Read(w,0)==8,"sixth reminder edit");
        OpenPage(w,653,316,10);
        Put(editor,40,"{");
        OpenPage(w,427,470,8); // Cancel script edits without damaging the applied action.
        OpenPage(w,661,180,8);
        Put(editor,27,"16:15");
        Click(editor,506,364);
        Capture(w,output,"windows-weekly-rule");
        Click(editor,672,470);
        Wait(delegate{return Read(editor,0)==7 && Read(w,3)==6;},"weekly script edit");
        Click(w,504,101);
        CheckAgent(w,pid,output);
        OpenPage(w,669,66,4);
        Console.WriteLine("PASS reminders, follow, snooze, pin, pause, done, reject invalid schedules and scripts, edit page 2");
    }
    static void CheckStudio(IntPtr w,string output) {
        IntPtr state;
        OpenPage(w,683,77,6);
        Click(w,650,220);
        Click(w,443,263);
        Click(w,650,263);
        Click(w,676,298);
        Click(w,692,334);
        Require(Read(w,4)==3,"long tail in the studio draft");
        Click(w,648,371);
        Capture(w,output,"windows-studio");
        OpenPage(w,541,73,6);
        Click(w,688,180);
        Capture(w,output,"windows-traits");
        OpenPage(w,677,73,6);
        Click(w,559,191);
        Capture(w,output,"windows-share");
        Require(SendMessageTimeoutW(w,0x8007,2,0,2,1000,out state)!=IntPtr.Zero && state.ToInt32()==0,"studio changed desktop before save");
        OpenPage(w,635,477,1);
        Require(SendMessageTimeoutW(w,0x8007,2,0,2,1000,out state)!=IntPtr.Zero && state.ToInt32()==101,"adoption");
        Require(Read(w,4)==3,"adoption kept the tail");
        Capture(w,output,"windows-adopted");
        Click(w,563,373);
        Require(Read(w,4)==1,"change adopted tail independently");
        OpenPage(w,443,274,6);
        Click(w,677,73);
        Click(w,554,237);
        Wait(delegate{return Read(w,4)==3;},"share code kept the long tail");
        OpenPage(w,638,474,1);
        Require(SendMessageTimeoutW(w,0x8007,2,0,2,1000,out state)!=IntPtr.Zero && state.ToInt32()==202,"paste as new draft");
        Click(w,654,128);
        Require(SendMessageTimeoutW(w,0x8007,2,0,2,1000,out state)!=IntPtr.Zero && state.ToInt32()==200,"back to catalog");
        Require(Read(w,4)==0,"a custom tail must not affect the stock cat");
        Click(w,454,207); // Hanami
        Click(w,695,371);
        Require(Read(w,4)==3,"override Hanami tail");
        Click(w,654,128);
        Require(Read(w,4)==0,"per-cat tail selection");
        Click(w,454,207);
        Require(Read(w,4)==3,"remember Hanami tail");
        Click(w,494,371);
        Click(w,654,128);
        Console.WriteLine("PASS Cat Studio, adopt, private clipboard, new draft, individual tails and shared length");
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
        CheckStudio(w,output);
        // Verify language changes do not lose the selected cat or section.
        OpenPage(w,683,34,4);
        Click(w,666,100);
        OpenPage(w,598,34,3);
        Capture(w,output,"windows-taskbar-en");
        OpenPage(w,427,34,1);
        Thread.Sleep(1430);
        Capture(w,output,"windows-settings-en");
        OpenPage(w,680,76,6);
        Capture(w,output,"windows-studio-en");
        OpenPage(w,423,473,1);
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
        Click(w,515,361);
        IntPtr barFlags;
        Require(SendMessageTimeoutW(w,0x8007,1,0,2,1000,out barFlags)!=IntPtr.Zero &&
                barFlags.ToInt32()==(2|16|(2<<8)|(1<<12)),"bar sizing, avoidance, edge and toys");
        Click(w,568,310);
        Click(w,432,361);
        Click(w,413,174);
        Click(w,425,245);
        Click(w,277,426);
        Thread.Sleep(1350);
        Capture(w,output,"windows-taskbar-butterfly");
        OpenPage(w,683,34,4);
        Capture(w,output,"windows-office");
        CheckAgenda(pet,pid,w,output);
        Click(w,666,100);
        Capture(w,output,"windows-office-en");
        OpenPage(w,678,65,7);
        Capture(w,output,"windows-agenda-en");
        OpenPage(w,664,145,8);
        Capture(w,output,"windows-rule-en");
        OpenPage(w,423,473,7);
        OpenPage(w,678,65,4);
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
        Require(Read(w,7)==1,"guide starts at the first lesson");
        for(int i=0;i<11;i++) {
            Click(w,i%2==0 ? 432 : 621,114+i/2*44);
            Require(Read(w,7)==i+1,"gesture guide selection "+(i+1));
            if(i==6) { Thread.Sleep(930); Capture(w,output,"windows-rally"); }
            if(i==7) { Thread.Sleep(2510); Capture(w,output,"windows-sulk"); }
        }
        PostMessageW(w,0x100,27,1);
        Thread.Sleep(280);
        Require(IsWindowVisible(w) && Read(w,7)==0,"Esc should leave the gesture guide and keep the panel open");
        PostMessageW(w,0x10,0,0);
        Wait(delegate {return !IsWindowVisible(w);},"close settings");
        Wait(delegate { return IsWindowVisible(pet); },"closing settings hid pet");
        Console.WriteLine("PASS preferences: live resize, four sections, remembered interaction page, all eleven gesture lessons, preview, independent close");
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
            PostMessageW(w,0x111,855,0); // Invite a second coat.
            IntPtr visitor=Own("Mikan.Guest.QA",pid);
            Wait(delegate{return IsWindowVisible(visitor) && Width(visitor)==Width(w);},"guest present");
            Rect second;
            Require(GetWindowRect(visitor,out second),"guest bounds");
            var center=new Point {x=(second.l+second.r)/2,y=(second.t+second.b)/2};
            Require((GetWindowLongW(visitor,-20)&flags)==flags && GetForegroundWindow()!=visitor &&
                    SendMessageTimeoutW(visitor,0x84,0,(center.y<<16)|(center.x&65535),2,1000,out hit)!=IntPtr.Zero &&
                    hit.ToInt64()==-1 && WindowFromPoint(center)!=visitor,"guest click-through");
            PostMessageW(w,0x111,849,0);
            Wait(delegate{return FindWindowW("Mikan.Guest.QA",null)==IntPtr.Zero;},"guest retired");
            int saved=Read(w,6),selected=Read(w,7);
            PostMessageW(w,0x111,848,0);
            Wait(delegate { return Read(w,5)!=0; },"invite prompt");
            IntPtr invitation=new IntPtr(Read(w,5));
            uint owner;
            GetWindowThreadProcessId(invitation,out owner);
            Require(owner==pid && IsWindowVisible(invitation),"invite window ownership");
            Put(invitation,11,"MIKAN1-damaged");
            Require(SendMessageTimeoutW(invitation,0x111,1,0,2,1000,out hit)!=IntPtr.Zero &&
                    IsWindowVisible(invitation) && FindWindowW("Mikan.Guest.QA",null)==IntPtr.Zero,"reject damaged guest");
            Put(invitation,11,"MIKAN2-i1Z6sqP76fYtSjpK-vohWeYFntpBIYbOBclmQY7ljo6OAdpmwY62tko60QZ6pjpoOFanWqk8I7Mk1TkjM0_JqqSoNFVHqUzJyqg2FgCJKUYh");
            PostMessageW(invitation,0x111,1,0);
            visitor=Own("Mikan.Guest.QA",pid);
            Wait(delegate { return Read(w,5)==0 && IsWindowVisible(visitor); },"code visitor");
            Require(Read(w,6)==saved && Read(w,7)==selected,"temporary visit leaves collection unchanged");
            PostMessageW(w,0x111,849,0);
            Wait(delegate { return FindWindowW("Mikan.Guest.QA",null)==IntPtr.Zero; },"code guest retired");
            Console.WriteLine("PASS visitor ownership, nonactivation, hit testing, code invitation and early departure");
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
