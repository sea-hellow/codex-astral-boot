using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;

namespace AstralBoot {
[ComImport, Guid("2e941141-7f97-4756-ba1d-9decde894a3d"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IActivation {
    [PreserveSig] int ActivateApplication([MarshalAs(UnmanagedType.LPWStr)] string app,
        [MarshalAs(UnmanagedType.LPWStr)] string args, uint flags, out uint pid);
}

static class Native {
    public static string AppID="OpenAI.Codex_2p2nqsd0c76g0!App";
    public static string DesktopExe;
    public static void ReadTarget() {
        string path=Path.Combine(Program.Root,"target.txt");
        if(!File.Exists(path)) return;
        string target=File.ReadAllText(path).Trim();
        if(System.Text.RegularExpressions.Regex.IsMatch(target,@"^OpenAI\.Codex_[A-Za-z0-9]+!App$")) {
            AppID=target; return;
        }
        if (Path.IsPathRooted(target) && Path.GetFullPath(target)==target &&
            Path.GetFileName(target).Equals("Codex.exe",StringComparison.OrdinalIgnoreCase) &&
            File.Exists(target)) {
            DesktopExe=target; return;
        }
        throw new InvalidDataException("Unknown Codex desktop target. Please reinstall the shortcut.");
    }
    [StructLayout(LayoutKind.Sequential)] public struct P { public int X,Y; }
    [StructLayout(LayoutKind.Sequential)] public struct R { public int X,Y,Right,Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct MI { public int size; public R monitor,work; public int flags; }
    [DllImport("user32")] static extern bool GetCursorPos(out P p);
    [DllImport("user32")] static extern IntPtr MonitorFromPoint(P p,uint flags);
    [DllImport("user32", CharSet=CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr h, ref MI m);
    [DllImport("user32")] public static extern bool SetWindowPos(IntPtr w,IntPtr i,int x,int y,int cx,int cy,uint flags);
    [DllImport("user32")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32")] public static extern bool ShowWindowAsync(IntPtr h,int code);
    [DllImport("user32")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint id);
    [DllImport("user32")] static extern bool GetWindowRect(IntPtr h, out R r);
    [DllImport("user32")] static extern IntPtr GetWindow(IntPtr h,uint mode);
    [DllImport("kernel32")] static extern IntPtr OpenProcess(uint access,bool inherit,uint id);
    [DllImport("kernel32")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32",CharSet=CharSet.Unicode)] static extern int GetApplicationUserModelId(IntPtr h,ref int n,StringBuilder b);
    [DllImport("user32",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr hwnd,StringBuilder name,int size);
    delegate bool Enumerate(IntPtr win,IntPtr unused);
    [DllImport("user32")] static extern bool EnumWindows(Enumerate f,IntPtr ignored);
    public static R Monitor() {
        P p; GetCursorPos(out p);
        MI m=new MI { size=Marshal.SizeOf(typeof(MI)) };
        if(!GetMonitorInfo(MonitorFromPoint(p,1),ref m)) throw new InvalidOperationException("Monitor not available");
        return m.monitor;
    }
    public static uint PID(IntPtr h) { uint p; GetWindowThreadProcessId(h,out p); return p; }
    public static bool IsCodex(IntPtr h) {
        if (h==IntPtr.Zero || !IsWindowVisible(h)) return false;
        if(DesktopExe!=null) {
            try {
                using(var procInfo=Process.GetProcessById((int)PID(h))) {
                    return string.Equals(procInfo.MainModule.FileName,DesktopExe,StringComparison.OrdinalIgnoreCase);
                }
            } catch {return false;}
        }
        IntPtr proc=OpenProcess(0x1000,false,PID(h));
        if(proc==IntPtr.Zero) return false;
        try {
            int len=256; StringBuilder app=new StringBuilder(len);
            return GetApplicationUserModelId(proc,ref len,app)==0 && app.ToString().Equals(AppID,StringComparison.OrdinalIgnoreCase);
        } finally { CloseHandle(proc); }
    }
    public static IntPtr Find() {
#if SIMULATE
        return Program.StubReady ? new IntPtr(1) : IntPtr.Zero;
#else
        IntPtr result=IntPtr.Zero; long score=0;
        EnumWindows(delegate(IntPtr w,IntPtr unused) {
            if (!IsWindowVisible(w) || GetWindow(w,4)!=IntPtr.Zero) return true;
            R r; if (!GetWindowRect(w,out r)) return true;
            int width=r.Right-r.X,height=r.Bottom-r.Y;
            bool iconic=IsIconic(w);
            if (!iconic && (width<320 || height<220)) return true;
            StringBuilder cls=new StringBuilder(96);
            GetClassName(w,cls,96);
            if(!cls.ToString().StartsWith("Chrome_WidgetWin",StringComparison.Ordinal) || !IsCodex(w)) return true;
            long candidate=iconic ? 1L : (long)width*height;
            if (candidate>score) {result=w; score=candidate;}
            return true;
        },IntPtr.Zero);
        return result;
#endif
    }
}

static class Program {
    public static readonly Stopwatch Watch=Stopwatch.StartNew();
    public static double T { get {return Math.Round(Watch.Elapsed.TotalSeconds,4);} }
    public static readonly string Root=AppDomain.CurrentDomain.BaseDirectory;
    public static readonly string Media=Path.Combine(Root,"startup.mp4");
    public static bool Preview, Check;
    public static double SkipAt=-1;
    static Dictionary<string,object> data=new Dictionary<string,object>();
    static bool launched;
    static ManualResetEvent finished=new ManualResetEvent(false);
    public static readonly ManualResetEvent OverlayReady=new ManualResetEvent(false);
    static string file;
#if SIMULATE
    public static volatile bool StubReady;
#endif
    public static void Mark(string name,object value) {lock(data) data[name]=value;}
    public static void Save() {
        try {
            lock(data) {
                string logs=Path.Combine(Root,"logs");
                Directory.CreateDirectory(logs);
                File.WriteAllText(Path.Combine(logs,file),new JavaScriptSerializer().Serialize(data),new UTF8Encoding(false));
            }
        } catch {}
    }
    // First-second dispatch is independent of the video decoder and playback duration.
    static void StartTarget() {
        if (Preview || Check || launched) return;
        launched=true;
        Thread activation=new Thread(delegate() {
            try {
                Mark("activation_check_seconds",T);
                IntPtr found=Native.Find();
                Mark("activation_reused",found!=IntPtr.Zero);
                if(found!=IntPtr.Zero) {
                    Mark("app_pid",Native.PID(found)); Mark("activation_succeeded",true); return;
                }
                // Give the topmost surface time to appear. Never wait for media loading.
                OverlayReady.WaitOne(280);
                Mark("activation_attempted",true);
#if SIMULATE
                Mark("dispatch_seconds",T);
                using (var process=Process.Start(new ProcessStartInfo(Process.GetCurrentProcess().MainModule.FileName,"--stub") {UseShellExecute=false, CreateNoWindow=true})) {
                    Mark("app_pid",process.Id);
                    StubReady=process.WaitForExit(3000) && process.ExitCode==0;
                    Mark("activation_succeeded",StubReady);
                }
#else
                if(Native.DesktopExe!=null) {
                    var info=new ProcessStartInfo(Native.DesktopExe) {
                        UseShellExecute=false,WorkingDirectory=Path.GetDirectoryName(Native.DesktopExe)
                    };
                    Mark("dispatch_seconds",T);
                    using(var proc=Process.Start(info)) {Mark("app_pid",proc.Id);}
                    Mark("activation_succeeded",true);
                    return;
                }
                object com=null;
                try {
                    com=Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C"),true));
                    IActivation manager=(IActivation)com;
                    uint id; Mark("dispatch_seconds",T);
                    int hr=manager.ActivateApplication(Native.AppID,null,0,out id);
                    Marshal.ThrowExceptionForHR(hr);
                    Mark("app_pid",id);Mark("activation_succeeded",true);
                } catch(Exception e) {
                    Mark("activation_error",e.Message);
                    Mark("fallback_seconds",T);
                    Process.Start(new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"explorer.exe"),
                        "shell:AppsFolder\\"+Native.AppID) {UseShellExecute=false});
                    Mark("fallback_dispatched",true);
                } finally { if(com!=null) Marshal.ReleaseComObject(com); }
#endif
            } catch (Exception e) {Mark("dispatch_error",e.Message);}
            finally {Mark("activation_return_seconds",T); finished.Set();}
        });
        activation.IsBackground=true;
        activation.SetApartmentState(ApartmentState.MTA);
        activation.Start();
    }
    [STAThread]
    public static int Main(string[] args) {
        for(int i=0;i<args.Length;i++) {
            if(args[i]=="--preview") Preview=true;
            else if(args[i]=="--check") Check=true;
            else if(args[i]=="--skip-after" && i+1<args.Length) {
                if(!double.TryParse(args[++i],NumberStyles.Float,CultureInfo.InvariantCulture,out SkipAt) || SkipAt<0 || double.IsNaN(SkipAt) || double.IsInfinity(SkipAt)) return 2;
            }
#if SIMULATE
            else if(args[i]=="--stub") {Thread.Sleep(400);return 0;}
            else if(args[i]=="--warm") StubReady=true;
#endif
            else return 2;
        }
        bool owner;
#if SIMULATE
        const string MutexName=@"Local\CodexAstralBoot.1.Test";
#else
        const string MutexName=@"Local\CodexAstralBoot.1";
#endif
        using(var mutex=new Mutex(true,MutexName+(Check?".Check":""),out owner)) {
            if(!owner) return 0;
            file=Check?"last-check.json":Preview?"last-preview.json":"last-session.json";
            Mark("started_utc",DateTime.UtcNow.ToString("o"));Mark("preview",Preview);
            Mark("completed",false);Mark("activation_attempted",false);
            Mark("media_opened",false);
            try {
                if(!Preview) Native.ReadTarget();
                Mark("target_kind",Native.DesktopExe==null?"packaged":"desktop");
                if (Check) {
                    bool ok=File.Exists(Media) && new FileInfo(Media).Length>4096;
                    Mark("reason",ok?"check_passed":"missing_media");
                    Mark("app_window_visible",Native.Find()!=IntPtr.Zero);
                    return ok?0:1;
                }
                StartTarget();
                if (!File.Exists(Media)) {
                    Mark("reason","missing_media");
                    if (!Preview) {
                        OverlayReady.Set();
#if !SIMULATE
                        IntPtr h=Native.Find();
                        if (h!=IntPtr.Zero) {
                            if(Native.IsIconic(h)) Native.ShowWindowAsync(h,9);
                            Native.SetForegroundWindow(h);
                        }
#endif
                    }
                    return Preview?1:0;
                }
                var app = new Application();
                app.ShutdownMode=ShutdownMode.OnMainWindowClose;
                var view = new Splash();
                app.DispatcherUnhandledException += delegate(object s,DispatcherUnhandledExceptionEventArgs e) {
                    e.Handled=true; Mark("playback_error",e.Exception.Message);
                    app.Shutdown(1);
                };
                int result=app.Run(view);
                if(Preview && data.ContainsKey("playback_error")) return 1;
                return result;
            } catch (Exception ex) {
                Mark("reason","runtime_error");Mark("error",ex.Message);
                return 1;
            } finally {
                OverlayReady.Set();
                if(launched) finished.WaitOne(5500);
                Mark("elapsed_seconds",T);Save();mutex.ReleaseMutex();
            }
        }
    }
}

sealed class Splash:Window {
    readonly MediaElement media = new MediaElement();
    readonly DispatcherTimer clock=new DispatcherTimer(DispatcherPriority.Normal);
    readonly Border skip = new Border();
    IntPtr self,appWindow;
    double position,advanced,endingAt,readyAt,checkedAt=-1,lastMouse=-10;
    double duration=72;
    bool opened,ending,exitAllowed,finishing;
    public Splash() {
        Background=Brushes.Black; WindowStyle=WindowStyle.None;
        ShowInTaskbar=false; ResizeMode=ResizeMode.NoResize;
        WindowStartupLocation=WindowStartupLocation.Manual;
        Width=640;Height=360;
#if SIMULATE
        Left=-6000;Top=-5000;ShowActivated=false;Opacity=0;
        Focusable=false;IsHitTestVisible=false;
#else
        Topmost=true;
#endif
        var grid=new Grid();
        media.LoadedBehavior=MediaState.Manual;
        media.UnloadedBehavior=MediaState.Close;
        media.Stretch=Stretch.Uniform;media.IsMuted=true;
        media.ScrubbingEnabled=true;
        grid.Children.Add(media);
        skip.Child=new TextBlock { Text=CultureInfo.CurrentUICulture.TwoLetterISOLanguageName=="zh"?"跳过   Esc":"Skip   Esc",Foreground=Brushes.White,FontSize=13,
            FontFamily=new FontFamily("Microsoft YaHei UI") };
        skip.HorizontalAlignment=HorizontalAlignment.Right;
        skip.VerticalAlignment=VerticalAlignment.Bottom;
        skip.Margin=new Thickness(24);skip.Padding=new Thickness(14,7,14,7);
        skip.BorderBrush=new SolidColorBrush(Color.FromArgb(88,230,240,255));
        skip.Background=new SolidColorBrush(Color.FromArgb(118,8,13,24));
        skip.BorderThickness=new Thickness(1);
        skip.CornerRadius=new CornerRadius(16); skip.Cursor=Cursors.Hand;
        skip.Opacity=.36;
        grid.Children.Add(skip);
        Content=grid;
#if !SIMULATE
        skip.MouseLeftButtonDown+=delegate(object s,MouseButtonEventArgs e){e.Handled=true;Finish("skipped");};
        MouseMove+=delegate {lastMouse=Program.T;};
        PreviewKeyDown+=delegate(object sender,KeyEventArgs e){
            if (e.Key==Key.Escape || e.Key==Key.Enter || e.Key==Key.Space) {e.Handled=true;Finish("skipped");}
        };
#endif
        Closing+=delegate(object s,System.ComponentModel.CancelEventArgs e){
            if(!exitAllowed) {e.Cancel=true;Dispatcher.BeginInvoke(new Action(delegate { Finish("closed"); }));}
        };
        Closed+=delegate {clock.Stop();media.Close();};
        media.MediaOpened+=delegate {
            opened=true; advanced=Program.T;
            if(media.NaturalDuration.HasTimeSpan)duration=media.NaturalDuration.TimeSpan.TotalSeconds;
            Program.Mark("duration_seconds",duration);
            Program.Mark("media_opened",true);Program.Mark("opened_seconds",advanced);
            Program.Mark("video_width",media.NaturalVideoWidth);Program.Mark("video_height",media.NaturalVideoHeight);
        };
        media.MediaEnded+=delegate {Finish("completed");};
        media.MediaFailed+=delegate(object s,ExceptionRoutedEventArgs e) {
            Program.Mark("playback_error",e.ErrorException.Message);
            Finish("decode_failed");
        };
        SourceInitialized+=delegate {
            self=new WindowInteropHelper(this).Handle;
#if !SIMULATE
            var screen=Native.Monitor();
            Native.SetWindowPos(self,new IntPtr(-1),screen.X,screen.Y,screen.Right-screen.X,screen.Bottom-screen.Y,0x0040);
            Program.Mark("screen_width",screen.Right-screen.X);Program.Mark("screen_height",screen.Bottom-screen.Y);
#endif
        };
        Loaded+=delegate {
            Program.Mark("splash_seconds",Program.T);
            Program.OverlayReady.Set();
            clock.Interval=TimeSpan.FromMilliseconds(40);
            clock.Tick+=Tick;clock.Start();
            media.Source=new Uri(Program.Media,UriKind.Absolute);media.Play();
        };
    }
    void Tick(object sender,EventArgs args) {
        double t=Program.T;
        if (!Program.Preview && (ending || t-checkedAt>.23)) {
            checkedAt=t;
            if (appWindow==IntPtr.Zero || !Native.IsWindowVisible(appWindow)) appWindow=Native.Find();
            if (appWindow!=IntPtr.Zero && readyAt==0) {
                readyAt=t;Program.Mark("window_seen_seconds",readyAt);
#if !SIMULATE
                if(Native.IsIconic(appWindow)) Native.ShowWindowAsync(appWindow,9);
#endif
            }
#if !SIMULATE
            if(!ending && appWindow!=IntPtr.Zero && Native.GetForegroundWindow()==appWindow && !IsActive) Activate();
#endif
        }
        if (ending) { HandOff();return; }
        bool pointer=t-lastMouse<1.6;
        Cursor=pointer?Cursors.Arrow:Cursors.None;
        skip.Opacity=skip.IsMouseOver?1:pointer?.85:.25;
        double now=media.Position.TotalSeconds;
        if(now>position+.001) { position=now;advanced=t; }
        if (Program.SkipAt>=0 && t>=Program.SkipAt) Finish("skipped");
        else if (!opened && t>8) Finish("open_timeout");
        else if (opened && t-advanced>5) Finish("stalled");
        else if (t>duration+12) Finish("timeout");
    }
    void Finish(string reason) {
        if(ending) return;
        ending=true;endingAt=Program.T;
        Program.Mark("end_seconds",endingAt);
        Program.Mark("reason",reason);Program.Mark("completed",reason=="completed");
        Program.Mark("max_position_seconds",position);
        if(reason!="completed" && opened) media.Pause();
        if(!Program.Preview) appWindow=Native.Find();
        HandOff();
    }
    void HandOff() {
        if(finishing)return;
        bool seen=appWindow!=IntPtr.Zero;
        double delay=Program.T-endingAt;
        if(!Program.Preview && !seen && delay<8) return;
        finishing=true;
        Program.Mark("handoff_immediate",delay<.15 && seen);
        Program.Mark("app_window_visible",seen);
        if(seen) {
            Program.Mark("visible_app_pid",Native.PID(appWindow));
#if !SIMULATE
            if(Native.IsIconic(appWindow)) Native.ShowWindowAsync(appWindow,9);
            bool focus=Native.SetForegroundWindow(appWindow);
            Program.Mark("foreground_requested",focus);
#endif
        }
        Program.Mark("dismiss_seconds",Math.Round(Program.T-endingAt,4));
        exitAllowed=true;
        clock.Stop();
        Dispatcher.BeginInvoke(new Action(Close),DispatcherPriority.Background);
    }
}
}
