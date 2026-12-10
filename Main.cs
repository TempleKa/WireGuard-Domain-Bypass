using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using System.Reflection;
[assembly: AssemblyTitle("WireGuard Domain Bypass")]
[assembly: AssemblyVersion("0.3.9.0")]
[assembly: AssemblyFileVersion("0.3.9.0")]

namespace WireGuardDomainBypass {
  public class Settings { public bool Enabled {get;set;} public bool Startup {get;set;} public bool TrayStartup {get;set;} public bool Automatic {get;set;} public int Interval {get;set;} }
  public class Report { public string LastRefresh {get;set;} public string Tunnel {get;set;} public string Interface {get;set;} public string Gateway {get;set;} public string Message {get;set;} public bool Error {get;set;} public bool Offline {get;set;} public string[] Warnings {get;set;} }
  public class RouteEntry { public string Prefix {get;set;} public int Index {get;set;} public string Gateway {get;set;} public int Metric {get;set;} }
  public class DnsEntry { public string Domain {get;set;} public string[] IPs {get;set;} }
  public class State { public RouteEntry[] Routes {get;set;} public DnsEntry[] Dns {get;set;} }
  public class Result { public int Code; public string Text; }
  static class Program {
    [STAThread] static void Main(string[] args) {
      Application.EnableVisualStyles(); Application.SetCompatibleTextRenderingDefault(false);
      try {
        string expected = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "WireGuard-Domain-Bypass");
        if (!String.Equals(Path.GetFullPath(AppDomain.CurrentDomain.BaseDirectory).TrimEnd('\\'), expected, StringComparison.OrdinalIgnoreCase)) { MessageBox.Show("Run Install.ps1 first, then open the installed application.", "WireGuard Domain Bypass"); return; }
        bool startTray=args.Any(a=>String.Equals(a,"--tray",StringComparison.OrdinalIgnoreCase));
        if(startTray) {
          string config=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData),"WireGuard-Domain-Bypass","settings.json");
          var settings=new JavaScriptSerializer().Deserialize<Settings>(File.ReadAllText(config));
          if(settings==null||!settings.Startup||!settings.TrayStartup)return;
        }
        bool created;
        using (var mutex = new System.Threading.Mutex(true, @"Global\WireGuardDomainBypassGui", out created)) {
          if (!created) {
            if(startTray)return;
            // Wake the existing window in this interactive Windows session.
            for(int i=0;i<20;i++) {
              try { using(var signal=System.Threading.EventWaitHandle.OpenExisting(@"Local\WireGuardDomainBypassShow")) {signal.Set();return;} }
              catch(System.Threading.WaitHandleCannotBeOpenedException){System.Threading.Thread.Sleep(100);}
            }
            MessageBox.Show("The application is already running in another session or is still starting.","WireGuard Domain Bypass");return;
          }
          using(var signal=new System.Threading.EventWaitHandle(false,System.Threading.EventResetMode.AutoReset,@"Local\WireGuardDomainBypassShow"))
          using(var form=new MainForm(expected,signal,startTray)) {
            if(startTray) {
              // Do not pass a main form to Run: that overload would show it.
              using(var context=new ApplicationContext()) {
                form.FormClosed+=(s,e)=>context.ExitThread();
                form.StartInTray();
                Application.Run(context);
              }
            } else Application.Run(form);
          }
        }
      } catch(Exception ex) { MessageBox.Show(ex.Message, "WireGuard Domain Bypass", MessageBoxButtons.OK, MessageBoxIcon.Error); }
    }
  }
  // Standard accessible checkbox behavior with a compact switch appearance.
  class Switch : CheckBox {
    public Switch(string caption) { Text=caption; AccessibleName=caption; AutoSize=false; Width=255; Height=30; Cursor=Cursors.Hand; SetStyle(ControlStyles.UserPaint|ControlStyles.OptimizedDoubleBuffer, true); }
    protected override void OnPaint(PaintEventArgs e) {
      e.Graphics.Clear(BackColor); e.Graphics.SmoothingMode=System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
      Color color=Enabled?(Checked?Color.FromArgb(22,125,94):Color.FromArgb(130,140,151)):Color.LightGray;
      using(var b=new SolidBrush(color)) { e.Graphics.FillEllipse(b,1,6,18,18); e.Graphics.FillRectangle(b,10,6,18,18); e.Graphics.FillEllipse(b,19,6,18,18); }
      using(var b=new SolidBrush(Color.White)) e.Graphics.FillEllipse(b,Checked?20:3,8,14,14);
      TextRenderer.DrawText(e.Graphics,Text,Font,new Rectangle(45,0,Width-45,Height),Enabled?ForeColor:SystemColors.GrayText,TextFormatFlags.VerticalCenter|TextFormatFlags.Left);
      if(Focused) ControlPaint.DrawFocusRectangle(e.Graphics,new Rectangle(43,2,Width-45,Height-4));
    }
    protected override void OnCheckedChanged(EventArgs e) { Invalidate(); base.OnCheckedChanged(e); }
  }
  class MainForm : Form {
    readonly string root, data, config, domains, engine;
    readonly JavaScriptSerializer json = new JavaScriptSerializer();
    readonly Encoding utf8 = new UTF8Encoding(false);
    Settings settings;
    bool syncing, busy;
    readonly SortedSet<string> entries = new SortedSet<string>(StringComparer.OrdinalIgnoreCase);
    readonly ListView list = new ListView();
    readonly TextBox entry = new TextBox();
    readonly Switch enabled = new Switch("Enable domain bypass"), startup = new Switch("Start at Windows startup"), trayStartup = new Switch("Launch minimized to tray at startup"), automatic = new Switch("Automatic route refresh");
    readonly ComboBox interval = new ComboBox();
    readonly Label tunnel = new Label(), network = new Label(), bypassStatus = new Label(), counts = new Label(), status = new Label(), last = new Label(), automationInfo = new Label();
    readonly Button add = new Button(), remove = new Button(), import = new Button(), export = new Button(), refresh = new Button(), view = new Button(), logs = new Button(), clear = new Button();
    readonly Timer timer = new Timer();
    readonly ContextMenuStrip importMenu = new ContextMenuStrip(), uninstallMenu = new ContextMenuStrip(), trayMenu = new ContextMenuStrip();
    readonly Button exitOptions = new Button(), uninstallOptions = new Button();
    readonly NotifyIcon tray = new NotifyIcon();
    readonly Icon trayActive, trayInactive;
    bool? trayIsActive;
    bool uninstalling;
    DateTime next = DateTime.UtcNow;
    string lastRenderKey, operationError;
    readonly System.Threading.EventWaitHandle activation;
    readonly bool launchedInTray;
    public MainForm(string path, System.Threading.EventWaitHandle signal, bool startTray) {
      activation=signal; launchedInTray=startTray;
      root=path; data=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData),"WireGuard-Domain-Bypass");
      config=Path.Combine(data,"settings.json"); domains=Path.Combine(data,"domains.txt");
      engine=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),@"PowerShell\7\pwsh.exe");
      if(!File.Exists(engine)) engine=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),@"System32\WindowsPowerShell\v1.0\powershell.exe");
      settings=Read<Settings>(config); if(settings==null || !new[]{1,5,10}.Contains(settings.Interval)) throw new InvalidDataException("Invalid settings.json");
      foreach(var raw in File.ReadAllLines(domains)) { string val=raw.Split('#')[0].Trim(); if(val.Length>0) entries.Add(Normalize(val)); }
      Icon=System.Drawing.Icon.ExtractAssociatedIcon(Application.ExecutablePath); Text="WireGuard Domain Bypass  |  v0.3.9"; Font=new Font("Segoe UI",9F); StartPosition=FormStartPosition.CenterScreen;
      ClientSize=new Size(820,705); MinimumSize=new Size(810,685); AutoScaleMode=AutoScaleMode.Font; BackColor=Color.White;
      var panel=new TableLayoutPanel { Dock=DockStyle.Fill, Padding=new Padding(18), ColumnCount=1, RowCount=9 };
      panel.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));
      foreach(int height in new[]{52,98,27,0,39,150,43,43,42}) panel.RowStyles.Add(new RowStyle(height==0?SizeType.Percent:SizeType.Absolute,height==0?100:height));
      Controls.Add(panel);
      var heading=new Label{ Text="WireGuard Domain Bypass", Font=new Font("Segoe UI",19F,FontStyle.Bold), Dock=DockStyle.Fill, ForeColor=Color.FromArgb(29,48,68) }; panel.Controls.Add(heading,0,0);
      var summary=new TableLayoutPanel{ Dock=DockStyle.Fill, ColumnCount=1, RowCount=4, BackColor=Color.FromArgb(239,244,249), Padding=new Padding(9,4,9,4) };
      for(int i=0;i<4;i++)summary.RowStyles.Add(new RowStyle(SizeType.Percent,25F));
      foreach(var l in new[]{tunnel,network,bypassStatus,counts}) { l.Dock=DockStyle.Fill; l.AutoEllipsis=true; summary.Controls.Add(l); } panel.Controls.Add(summary,0,1);
      panel.Controls.Add(new Label{Text="Excluded domains / IPv4 addresses", Font=new Font(Font,FontStyle.Bold), Dock=DockStyle.Fill, TextAlign=ContentAlignment.MiddleLeft},0,2);
      list.Dock=DockStyle.Fill; list.View=View.Details; list.FullRowSelect=true; list.MultiSelect=true; list.HideSelection=false; list.Columns.Add("Domain / IPv4",290); list.Columns.Add("Resolved IPv4",255); list.Columns.Add("Status",155); panel.Controls.Add(list,0,3);
      var edit=new FlowLayoutPanel{Dock=DockStyle.Fill,WrapContents=false}; entry.Width=210; entry.Margin=new Padding(0,7,5,0); edit.Controls.Add(entry);
      Setup(add,"Add",65,edit); Setup(remove,"Remove",80,edit); Setup(import,"Import \u25BE",85,edit); Setup(export,"Export...",85,edit); panel.Controls.Add(edit,0,4);
      var opts=new TableLayoutPanel{Dock=DockStyle.Fill,ColumnCount=2,RowCount=4}; opts.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,52)); opts.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,48)); for(int i=0;i<4;i++)opts.RowStyles.Add(new RowStyle(SizeType.Percent,25F));
      opts.Controls.Add(enabled,0,0); opts.Controls.Add(startup,0,1); trayStartup.Width=360; opts.Controls.Add(trayStartup,0,2); opts.Controls.Add(automatic,0,3);
      var timing=new FlowLayoutPanel{Dock=DockStyle.Fill,WrapContents=false}; timing.Controls.Add(new Label{Text="Refresh interval",AutoSize=true,Margin=new Padding(0,8,6,0)}); interval.DropDownStyle=ComboBoxStyle.DropDownList; interval.Width=100; interval.Items.AddRange(new object[]{"1 minute","5 minutes","10 minutes"}); timing.Controls.Add(interval); opts.Controls.Add(timing,1,3);
      automationInfo.Dock=DockStyle.Fill; automationInfo.AutoEllipsis=true; automationInfo.ForeColor=Color.DimGray; opts.Controls.Add(automationInfo,1,0); opts.SetRowSpan(automationInfo,3); panel.Controls.Add(opts,0,5);
      var actionBar=new TableLayoutPanel{Dock=DockStyle.Fill,ColumnCount=2,RowCount=1,Margin=new Padding(0)};
      actionBar.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100)); actionBar.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,238));
      var actions=new FlowLayoutPanel{Dock=DockStyle.Fill,WrapContents=false,Margin=new Padding(0)};
      Setup(refresh,"Refresh routes",125,actions); Setup(view,"View routes",115,actions); Setup(logs,"Open logs",100,actions); Setup(clear,"Clear routes",115,actions);
      var rightActions=new FlowLayoutPanel{Dock=DockStyle.Fill,WrapContents=false,FlowDirection=FlowDirection.RightToLeft,Margin=new Padding(0)};
      Setup(uninstallOptions,"Uninstall \u25BE",100,rightActions); Setup(exitOptions,"To Tray",110,rightActions);
      actionBar.Controls.Add(actions,0,0); actionBar.Controls.Add(rightActions,1,0); panel.Controls.Add(actionBar,0,6);
      status.Dock=DockStyle.Fill; status.AutoEllipsis=true; status.TextAlign=ContentAlignment.MiddleLeft; panel.Controls.Add(status,0,7);
      last.Dock=DockStyle.Fill; last.ForeColor=Color.DimGray; last.TextAlign=ContentAlignment.MiddleLeft; panel.Controls.Add(last,0,8);
      trayActive=LoadTrayIcon("tray-active.ico"); trayInactive=LoadTrayIcon("tray-inactive.ico");
      UpdateTrayStatus(false,0,"Not checked");
      SyncControls(); Render(true);
      add.Click+=async(s,e)=>await EditAdd(); entry.KeyDown+=async(s,e)=>{if(e.KeyCode==Keys.Enter){e.SuppressKeyPress=true; await EditAdd();}};
      remove.Click+=async(s,e)=>await EditRemove(); importMenu.Items.Add("Merge...",null,async(s,e)=>await Import(false)); importMenu.Items.Add("Replace...",null,async(s,e)=>await Import(true));
      import.Click+=(s,e)=>{if(!busy)importMenu.Show(import,new Point(0,import.Height));}; export.Click+=(s,e)=>Export();
      enabled.CheckedChanged+=async(s,e)=>await ChangeSettings(); startup.CheckedChanged+=async(s,e)=>await ChangeSettings(); trayStartup.CheckedChanged+=async(s,e)=>await ChangeSettings(); automatic.CheckedChanged+=async(s,e)=>await ChangeSettings(); interval.SelectedIndexChanged+=async(s,e)=>await ChangeSettings();
      refresh.Click+=async(s,e)=>await Run(false); view.Click+=(s,e)=>ViewRoutes(); logs.Click+=(s,e)=>OpenLogs(); clear.Click+=(s,e)=>{if(!busy && MessageBox.Show("Disable bypass and remove managed routes? Your list will be kept.",Text,MessageBoxButtons.YesNo,MessageBoxIcon.Question)==DialogResult.Yes) enabled.Checked=false;};
      uninstallMenu.Items.Add("Exit and uninstall",null,(s,e)=>BeginUninstall(false));
      uninstallMenu.Items.Add("Exit and uninstall (purge)",null,(s,e)=>BeginUninstall(true));
      exitOptions.Click+=(s,e)=>MinimizeToTray();
      uninstallOptions.Click+=(s,e)=>{if(!busy&&!uninstalling)uninstallMenu.Show(uninstallOptions,new Point(0,uninstallOptions.Height));};
      tray.ContextMenuStrip=trayMenu;
      trayMenu.Items.Add("Open",null,(s,e)=>RestoreFromTray());
      var trayExit=trayMenu.Items.Add("Exit",null,(s,e)=>Close());
      trayMenu.Opening+=(s,e)=>{trayExit.Enabled=!busy&&!uninstalling;};
      tray.MouseClick+=(s,e)=>{if(e.Button==MouseButtons.Left)RestoreFromTray();};
      timer.Interval=2000; timer.Tick+=async(s,e)=>{if(activation.WaitOne(0))RestoreFromTray(); if(busy)return; if(settings.Enabled && settings.Automatic && !settings.Startup && DateTime.UtcNow>=next) await Run(false); else Render(false);};
      Shown+=async(s,e)=>{if(!launchedInTray){await Run(true); timer.Start();}else Render(true);};
      FormClosing+=(s,e)=>{if(busy){e.Cancel=true; MessageBox.Show("An operation is in progress. Close after it completes.");} else timer.Stop();};
      FormClosed+=(s,e)=>{tray.Visible=false;tray.Dispose();trayActive.Dispose();trayInactive.Dispose();timer.Dispose();importMenu.Dispose();uninstallMenu.Dispose();trayMenu.Dispose();};
    }
    static Icon LoadTrayIcon(string name) {
      using(var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream(name)) {
        if(stream==null)throw new InvalidDataException("Missing tray icon: "+name);
        using(var icon=new Icon(stream,SystemInformation.SmallIconSize))return (Icon)icon.Clone();
      }
    }
    void UpdateTrayStatus(bool active,int count,string reason) {
      if(trayIsActive!=active) {tray.Icon=active?trayActive:trayInactive;trayIsActive=active;}
      // NotifyIcon.Text is limited to 63 characters on .NET Framework.
      string tip="Bypass "+(settings.Enabled?"ON":"OFF")+" | Managed routes: "+count;
      if(active)tip+=" (last check)";
      else if(settings.Enabled)tip+=" | "+reason;
      if(tip.Length>63)tip=tip.Substring(0,63);
      if(tray.Text!=tip)tray.Text=tip;
    }
    public void StartInTray() {
      // Create a handle so Close() works even before the first visible Show().
      var handle=Handle;
      tray.Visible=true;
      timer.Start();
    }
    void MinimizeToTray() {
      if(busy||uninstalling)return;
      tray.Visible=true;
      Hide();
    }
    void RestoreFromTray() {
      if(uninstalling)return;
      Show(); WindowState=FormWindowState.Normal; Activate(); tray.Visible=false;
    }
    void BeginUninstall(bool purge) {
      if(busy||uninstalling)return;
      string description=purge?
        "Close the application, remove its scheduled tasks and managed routes, and permanently delete all saved domains, settings and logs? Export anything you want to keep first.":
        "Close and uninstall the application, including its scheduled tasks and managed routes? Saved domains, settings and logs will be retained.";
      if(MessageBox.Show(this,description+"\n\nWireGuard itself will not be removed or reconfigured.",purge?"Uninstall and purge":"Uninstall",MessageBoxButtons.YesNo,MessageBoxIcon.Warning,MessageBoxDefaultButton.Button2)!=DialogResult.Yes)return;
      try {
        string script=Path.Combine(root,"Uninstall.ps1");
        if(!File.Exists(script))throw new FileNotFoundException("Uninstall script not found.",script);
        int guiId; using(var current=Process.GetCurrentProcess())guiId=current.Id;
        // Use the protected installed script, not a user-writable temporary script.
        // The helper waits for this process to exit before touching installed files.
        string command="$ErrorActionPreference='Stop'; Add-Type -AssemblyName System.Windows.Forms; try { & '"+script.Replace("'","''")+"' -WaitForGuiProcessId "+guiId+(purge?" -Purge":"")+"; [void][System.Windows.Forms.MessageBox]::Show('Uninstall completed successfully.','WireGuard Domain Bypass'); exit 0 } catch { [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'Uninstall failed',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error); exit 1 }";
        string encoded=Convert.ToBase64String(Encoding.Unicode.GetBytes(command));
        var psi=new ProcessStartInfo(engine,"-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand "+encoded){UseShellExecute=false,CreateNoWindow=true,WorkingDirectory=Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles)};
        using(var helper=Process.Start(psi)){if(helper==null)throw new InvalidOperationException("Could not launch the uninstaller.");}
        uninstalling=true; timer.Stop(); Close();
      }catch(Exception ex){Error(ex);}
    }
    void Setup(Button b,string text,int width,Control parent) {b.Text=text;b.Width=width;b.Height=31;b.Margin=new Padding(0,3,5,0);parent.Controls.Add(b);}
    T Read<T>(string file) where T:class {if(!File.Exists(file))return null; return json.Deserialize<T>(File.ReadAllText(file));}
    void Atomic(string file,string contents) { string temp=file+".gui.tmp"; File.WriteAllText(temp,contents,utf8); if(File.Exists(file))File.Replace(temp,file,null);else File.Move(temp,file); }
    static string Normalize(string raw) {
      string val=raw.Trim(); if(val.IndexOf("://",StringComparison.Ordinal)>=0) {Uri uri; if(!Uri.TryCreate(val,UriKind.Absolute,out uri)||(uri.Scheme!="http"&&uri.Scheme!="https"))throw new FormatException("Enter an HTTP(S) URL, hostname, or public IPv4 address."); val=uri.IdnHost;}
      val=val.TrimEnd('.').ToLowerInvariant(); IPAddress ip;
      if(IPAddress.TryParse(val,out ip)) {if(ip.AddressFamily!=AddressFamily.InterNetwork || ip.ToString()!=val)throw new FormatException("Use a canonical IPv4 address."); byte[] b=ip.GetAddressBytes(); if(b[0]==0||b[0]==10||b[0]==127||b[0]>=224||(b[0]==169&&b[1]==254)||(b[0]==172&&b[1]>=16&&b[1]<=31)||(b[0]==192&&b[1]==168)||(b[0]==100&&b[1]>=64&&b[1]<=127))throw new FormatException("Only public IPv4 addresses are accepted.");return val;}
      val=new System.Globalization.IdnMapping().GetAscii(val); if(Uri.CheckHostName(val)!=UriHostNameType.Dns||!val.Contains(".")||val.All(c=>Char.IsDigit(c)||c=='.'))throw new FormatException("Enter a valid domain or public IPv4 address."); return val;
    }
    void SaveDomains() {Atomic(domains,"# WireGuard Domain Bypass\r\n# One domain or public IPv4 per line\r\n"+String.Join("\r\n",entries)+"\r\n");}
    void UpdateAutomationInfo() {
      if(!settings.Enabled) automationInfo.Text="Bypass disabled.\nAutomatic updates paused.";
      else if(settings.Automatic) {
        string frequency=settings.Interval==1?"1 minute":settings.Interval+" minutes";
        automationInfo.Text="Refreshes every "+frequency+".\n"+(settings.Startup?"Continues with the app closed.":"Only while the app is running (including tray).");
      } else if(settings.Startup) automationInfo.Text="One refresh at Windows startup.\nPeriodic refresh is off.";
      else automationInfo.Text="Periodic refresh is off.\nRefresh on app open or on demand.";
      if(settings.Startup) automationInfo.Text+="\n"+(settings.TrayStartup?"Tray icon starts at sign-in.":"No GUI at sign-in.");
      trayStartup.Enabled=!busy && settings.Startup;
      interval.Enabled=!busy && settings.Enabled && settings.Automatic;
    }
    void SyncControls() {syncing=true; enabled.Checked=settings.Enabled; startup.Checked=settings.Startup; trayStartup.Checked=settings.Startup&&settings.TrayStartup; automatic.Checked=settings.Automatic; interval.SelectedIndex=Array.IndexOf(new[]{1,5,10},settings.Interval); syncing=false; UpdateAutomationInfo();}
    void ShowStatus(string message) {status.Text=message; status.ForeColor=Color.FromArgb(35,91,75);}
    void SetBusy(bool value) {busy=value;foreach(Control c in new Control[]{entry,add,remove,import,export,refresh,view,logs,clear,exitOptions,uninstallOptions,enabled,startup,trayStartup,automatic,interval})c.Enabled=!value; UpdateAutomationInfo();}
    async Task ChangeSettings() {
      if(syncing||busy)return;
      var old=settings;
      settings=new Settings{Enabled=enabled.Checked,Startup=startup.Checked,TrayStartup=startup.Checked&&trayStartup.Checked,Automatic=automatic.Checked,Interval=new[]{1,5,10}[Math.Max(0,interval.SelectedIndex)]};
      bool bypassChanged=old.Enabled!=settings.Enabled, startupChanged=old.Startup!=settings.Startup;
      bool trayChanged=old.TrayStartup!=settings.TrayStartup, automaticChanged=old.Automatic!=settings.Automatic, intervalChanged=old.Interval!=settings.Interval;
      if(!bypassChanged&&!startupChanged&&!trayChanged&&!automaticChanged&&!intervalChanged)return;
      try{Atomic(config,json.Serialize(settings));}catch(Exception ex){settings=old;SyncControls();Error(ex);return;}
      SyncControls();
      // Startup settings control scheduling, not routing. Refresh immediately only
      // for a bypass state change or when periodic refresh is enabled with bypass on.
      bool refreshRoutes=bypassChanged||(automaticChanged&&settings.Automatic&&settings.Enabled);
      bool backendTask=startupChanged||(settings.Startup&&(bypassChanged||(settings.Enabled&&(automaticChanged||intervalChanged))));
      bool trayTask=startupChanged||trayChanged;
      string scope=backendTask?(trayTask?"All":"Backend"):(trayTask?"Tray":null);
      string message=bypassChanged?"Applying bypass settings...":startupChanged?"Applying startup settings...":trayChanged?"Configuring tray startup...":intervalChanged?"Updating refresh interval...":"Updating automatic refresh settings...";
      // Do not move the existing in-app deadline for an unrelated tray setting.
      bool resetTimer=bypassChanged||startupChanged||automaticChanged||intervalChanged;
      await ApplyOperation(scope,refreshRoutes,resetTimer,message,true);
    }
    async Task EditAdd() {if(busy)return;try{string val=Normalize(entry.Text);if(entries.Add(val)){try{SaveDomains();}catch{entries.Remove(val);throw;}entry.Clear();await Run(false);}else status.Text="Entry already exists.";}catch(Exception ex){Error(ex);}}
    async Task EditRemove() {if(busy||list.SelectedItems.Count==0)return;var selected=list.SelectedItems.Cast<ListViewItem>().Select(i=>i.Text).ToArray();try{foreach(var d in selected)entries.Remove(d);try{SaveDomains();}catch{foreach(var d in selected)entries.Add(d);throw;}await Run(false);}catch(Exception ex){Error(ex);}}
    async Task Import(bool replace) {
      if(busy)return;
      using(var dlg=new OpenFileDialog{Filter="Text lists (*.txt)|*.txt|All files (*.*)|*.*"}) {
        if(dlg.ShowDialog(this)!=DialogResult.OK)return;
        try {
          var vals=File.ReadAllLines(dlg.FileName).Select(x=>x.Split('#')[0].Trim()).Where(x=>x.Length>0).Select(Normalize).ToArray();
          if(replace && MessageBox.Show(this,"Replace the existing domain list with the selected file ("+vals.Distinct(StringComparer.OrdinalIgnoreCase).Count()+" unique entries)?","Replace domains",MessageBoxButtons.YesNo,MessageBoxIcon.Question,MessageBoxDefaultButton.Button2)!=DialogResult.Yes)return;
          var old=entries.ToArray(); if(replace)entries.Clear(); foreach(var v in vals)entries.Add(v);
          try{SaveDomains();}catch{entries.Clear();foreach(var v in old)entries.Add(v);throw;}
          await Run(false);
        }catch(Exception ex){Error(ex);}
      }
    }
    void Export() {using(var dlg=new SaveFileDialog{Filter="Text lists (*.txt)|*.txt",FileName="domains.txt"}){if(dlg.ShowDialog()==DialogResult.OK)try{File.WriteAllLines(dlg.FileName,entries,utf8);}catch(Exception ex){Error(ex);}}}
    Result Execute(string script, string arguments = "") {
      var psi=new ProcessStartInfo(engine,"-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File \""+Path.Combine(root,script)+"\""+arguments){UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true,RedirectStandardError=true,WorkingDirectory=root};
      using(var p=Process.Start(psi)){var stdout=p.StandardOutput.ReadToEndAsync();var stderr=p.StandardError.ReadToEndAsync();p.WaitForExit();Task.WaitAll(stdout,stderr);return new Result{Code=p.ExitCode,Text=(stdout.Result+"\n"+stderr.Result).Trim()};}
    }
    Task Run(bool configure) {return ApplyOperation(configure?"All":null,true,true,configure?"Applying startup settings...":"Refreshing routes...",false);}
    async Task ApplyOperation(string scope,bool refreshRoutes,bool resetTimer,string message,bool settingsChange) {
      if(busy)return;
      SetBusy(true);operationError=null;string failure=null;
      try {
        if(scope!=null) {
          ShowStatus(message);
          var taskResult=await Task.Run(()=>Execute("Configure-Task.ps1"," -Scope "+scope));
          if(taskResult.Code!=0)failure="Task setup failed: "+taskResult.Text;
        }
        if(refreshRoutes) {
          ShowStatus("Refreshing routes...");
          var r=await Task.Run(()=>Execute("Run-Scheduled.ps1"));
          if(r.Code!=0)failure=(failure==null?"":failure+"\n")+r.Text;
        }
      }catch(Exception ex){failure=ex.Message;}
      finally {
        if(resetTimer||refreshRoutes)next=DateTime.UtcNow.AddMinutes(settings.Interval);
        SetBusy(false);operationError=failure;Render(true);
      }
      if(failure!=null) {
        status.Text=failure;status.ForeColor=Color.Firebrick;
        if(settingsChange||scope!=null)MessageBox.Show(failure,"Configuration error",MessageBoxButtons.OK,MessageBoxIcon.Error);
      } else if(settingsChange&&!refreshRoutes) {
        ShowStatus("Settings saved.");
      }
    }
    static uint IPv4SortKey(string address) {
      IPAddress ip;
      if(!IPAddress.TryParse(address,out ip)||ip.AddressFamily!=AddressFamily.InterNetwork)return UInt32.MaxValue;
      byte[] b=ip.GetAddressBytes();
      return ((uint)b[0]<<24)|((uint)b[1]<<16)|((uint)b[2]<<8)|b[3];
    }
    void Render(bool force) {try{string reportPath=Path.Combine(data,"status.json"), statePath=Path.Combine(data,"state.json"); string key=File.GetLastWriteTimeUtc(reportPath).Ticks+"|"+File.GetLastWriteTimeUtc(statePath).Ticks; if(!force && key==lastRenderKey)return; var rep=Read<Report>(reportPath);var state=Read<State>(statePath);var routes=state==null||state.Routes==null?new RouteEntry[0]:state.Routes;var dns=state==null||state.Dns==null?new DnsEntry[0]:state.Dns;
      bool hasTunnel=rep!=null&&!String.IsNullOrEmpty(rep.Tunnel);
      bool trayReady=settings.Enabled&&hasTunnel&&!rep.Error&&!rep.Offline&&routes.Length>0&&operationError==null;
      string trayReason=!settings.Enabled?"Bypass disabled":rep==null?"Not checked":rep.Error||operationError!=null?"Check logs":rep.Offline?"Waiting for network":!hasTunnel?"Waiting for VPN":"Last check";
      UpdateTrayStatus(trayReady,routes.Length,trayReason);
      tunnel.Text="WireGuard: "+(rep==null?"Not checked":hasTunnel?rep.Tunnel+" (detected)":rep.Error?"Status unavailable":"No compatible tunnel detected");
      tunnel.ForeColor=hasTunnel?Color.FromArgb(22,125,94):Color.DimGray;
      network.Text="Interface: "+(rep==null||String.IsNullOrEmpty(rep.Interface)?"-":rep.Interface)+"    |    Gateway: "+(rep==null||String.IsNullOrEmpty(rep.Gateway)?"-":rep.Gateway);
      bypassStatus.Text="Domain bypass: "+(!settings.Enabled?"Disabled":rep==null?"Pending":rep.Error?"Check logs":rep.Offline?"Waiting for network":!hasTunnel?"Waiting for VPN":"Enabled");
      bypassStatus.ForeColor=settings.Enabled&&hasTunnel&&!rep.Error&&!rep.Offline?Color.FromArgb(22,125,94):Color.DimGray;
      counts.Text="Excluded entries: "+entries.Count+"    |    Managed routes (last saved): "+routes.Length;
      var selected=list.SelectedItems.Cast<ListViewItem>().Select(x=>x.Text).ToArray();list.BeginUpdate();list.Items.Clear();foreach(var d in entries){var ips=dns.Where(x=>String.Equals(x.Domain,d,StringComparison.OrdinalIgnoreCase)).SelectMany(x=>x.IPs??new string[0]).Distinct().OrderBy(IPv4SortKey).ToArray();int active=ips.Count(ip=>routes.Any(r=>r.Prefix==ip+"/32"));string label=!settings.Enabled?"Disabled":rep==null?"Pending":rep.Error?"Check logs":rep.Offline?"Waiting for network":String.IsNullOrEmpty(rep.Tunnel)?"Waiting for VPN":ips.Length==0?"Unresolved":active==ips.Length?"Managed":active>0?"Partial":"Not managed";var item=new ListViewItem(new[]{d,String.Join(", ",ips),label});list.Items.Add(item);item.Selected=selected.Contains(d);}list.EndUpdate();
      if(!busy){status.Text=rep==null?"Waiting for first refresh.":rep.Message+(rep.Warnings!=null&&rep.Warnings.Length>0?"  (Warnings: "+rep.Warnings.Length+")":"");status.ForeColor=rep!=null&&rep.Error?Color.Firebrick:rep!=null&&rep.Offline?Color.DimGray:Color.FromArgb(35,91,75);}last.Text="Last refresh: "+(rep==null?"Never":rep.LastRefresh)+"  |  IPv4 routes only; shared CDN IPs may bypass too."; if(operationError!=null){status.Text=operationError;status.ForeColor=Color.Firebrick;}lastRenderKey=key;
      }catch(IOException){}catch(Exception ex){UpdateTrayStatus(false,0,"Status unavailable");status.Text="Status unavailable: "+ex.Message;}}
    static Dictionary<int,string> InterfaceNames() {
      var names=new Dictionary<int,string>();
      foreach(var adapter in System.Net.NetworkInformation.NetworkInterface.GetAllNetworkInterfaces()) {
        try { var ipv4=adapter.GetIPProperties().GetIPv4Properties(); if(ipv4!=null)names[ipv4.Index]=adapter.Name; }
        catch(System.Net.NetworkInformation.NetworkInformationException){}
        catch(NotSupportedException){}
      }
      return names;
    }
    void ViewRoutes() {
      try {
        var state=Read<State>(Path.Combine(data,"state.json")); var interfaces=InterfaceNames();
        using(var form=new Form{Text="Managed routes (last saved)",Size=new Size(850,360),StartPosition=FormStartPosition.CenterParent}) {
          var grid=new ListView{Dock=DockStyle.Fill,View=View.Details,FullRowSelect=true};
          grid.Columns.Add("Prefix",150);grid.Columns.Add("Gateway",130);grid.Columns.Add("Interface",140);grid.Columns.Add("Index",65);grid.Columns.Add("Domains",315);
          if(state!=null)foreach(var r in (state.Routes??new RouteEntry[0]).OrderBy(x=>IPv4SortKey(x.Prefix.Split('/')[0]))) {
            var names=(state.Dns??new DnsEntry[0]).Where(d=>(d.IPs??new string[0]).Any(ip=>r.Prefix==ip+"/32")).Select(d=>d.Domain);
            string name; if(!interfaces.TryGetValue(r.Index,out name))name="Unavailable";
            grid.Items.Add(new ListViewItem(new[]{r.Prefix,r.Gateway,name,r.Index.ToString(),String.Join(", ",names)}));
          }
          form.Controls.Add(grid);form.ShowDialog(this);
        }
      }catch(Exception ex){Error(ex);}
    }
    // Use the same exclusive runner lock as the scheduled logger for log reads and clearing.
    string ReadActivity(string file) {
      using(var guard=File.Open(Path.Combine(data,"runner.lock"),FileMode.OpenOrCreate,FileAccess.ReadWrite,FileShare.None)) {
        var parts=new List<string>();
        foreach(var path in new[]{file+".1",file})if(File.Exists(path))parts.Add(File.ReadAllText(path));
        return String.Join(Environment.NewLine,parts);
      }
    }
    void OpenLogs() {
      try {
        var file=Path.Combine(data,"activity.log");
        using(var form=new Form{Text="Activity log",Size=new Size(780,470),MinimumSize=new Size(360,200),StartPosition=FormStartPosition.CenterParent}) {
          var text=new TextBox{Dock=DockStyle.Fill,Multiline=true,ReadOnly=true,ScrollBars=ScrollBars.Vertical,WordWrap=true,Font=new Font("Consolas",9F)};
          var bar=new FlowLayoutPanel{Dock=DockStyle.Bottom,Height=42,Padding=new Padding(5,2,0,0),WrapContents=false};
          var reload=new Button();var copy=new Button();var erase=new Button();
          Setup(reload,"Refresh",90,bar);Setup(copy,"Copy all",90,bar);Setup(erase,"Clear log",95,bar);
          Action load=()=>{try{text.Text=ReadActivity(file);text.Focus();text.SelectionStart=text.TextLength;text.SelectionLength=0;text.ScrollToCaret();copy.Enabled=text.TextLength>0;}catch(IOException){MessageBox.Show(form,"A refresh is in progress or the log is unavailable. Try again shortly.","Activity log");}catch(Exception ex){Error(ex);}};
          reload.Click+=(sender,args)=>load();
          copy.Click+=(sender,args)=>{try{if(text.TextLength>0)Clipboard.SetText(text.Text);}catch(Exception ex){Error(ex);}};
          erase.Click+=(sender,args)=>{
            if(MessageBox.Show(form,"Clear the current and rotated activity logs? This cannot be undone.","Clear log",MessageBoxButtons.YesNo,MessageBoxIcon.Warning,MessageBoxDefaultButton.Button2)!=DialogResult.Yes)return;
            try {
              using(var guard=File.Open(Path.Combine(data,"runner.lock"),FileMode.OpenOrCreate,FileAccess.ReadWrite,FileShare.None)) {
                if(File.Exists(file+".1"))File.Delete(file+".1");
                if(File.Exists(file))File.Delete(file);
              }
              load();
            }catch(IOException){MessageBox.Show(form,"A refresh is in progress or the log is unavailable. Try again shortly.","Activity log");}catch(Exception ex){Error(ex);}
          };
          form.Controls.Add(text);form.Controls.Add(bar);form.Shown+=(sender,args)=>load();form.ShowDialog(this);
        }
      }catch(Exception ex){Error(ex);}
    }
    void Error(Exception ex){MessageBox.Show(ex.Message,Text,MessageBoxButtons.OK,MessageBoxIcon.Error);}
  }
}
