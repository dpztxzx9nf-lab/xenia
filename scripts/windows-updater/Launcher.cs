using System;
using System.Diagnostics;
using System.IO;
using System.Threading;
using System.Windows.Forms;
using System.Drawing;
using XeniaUpdates;

// A stable launcher; game executables and signed records live in managed version directories.
internal sealed class LauncherForm : Form {
    readonly Label status = new Label();
    readonly ProgressBar progress = new ProgressBar();
    readonly Button playInstalled = new Button();
    readonly Engine engine;
    readonly string bootstrap;
    volatile bool skip;
    internal Installed Selected;
    internal LauncherForm(Engine engine, string bootstrap) {
        this.engine = engine; this.bootstrap = bootstrap;
        Text = "Xenia"; ClientSize = new Size(420, 150); StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedDialog; MaximizeBox = false; MinimizeBox = false;
        BackColor = Color.FromArgb(22,28,42); ForeColor = Color.White;
        status.Text = "Checking for updates..."; status.Location = new Point(22,20); status.Size = new Size(376,48); status.Font = new Font("Segoe UI",12,FontStyle.Regular);
        progress.Location = new Point(22,72); progress.Size = new Size(376,15); progress.Style = ProgressBarStyle.Marquee;
        playInstalled.Text = "Play installed version"; playInstalled.Location = new Point(190,105); playInstalled.Size = new Size(208,32); playInstalled.Enabled = false;
        playInstalled.Click += delegate { skip=true; playInstalled.Enabled=false; status.Text="Starting installed version..."; };
        Controls.Add(status); Controls.Add(progress); Controls.Add(playInstalled);
        Shown += delegate { var worker=new Thread(Work); worker.IsBackground=true; worker.Start(); };
    }
    void Ui(Action action) { try { if(!IsDisposed && IsHandleCreated) BeginInvoke(action); } catch (InvalidOperationException) {} }
    void Work() {
        Installed current = null;
        try {
            current = engine.Current();
            string record = Path.Combine(bootstrap,"bootstrap.manifest"), zip = Path.Combine(bootstrap,"bootstrap.zip");
            if(File.Exists(record) && File.Exists(zip) && new FileInfo(record).Length <= 16384) {
                try {
                    byte[] envelope = File.ReadAllBytes(record); Release release=Release.Verify(envelope,UpdateTrust.PublicKey);
                    if(release.Sequence > engine.HighestSignedSequence()) { Ui(delegate { status.Text="Installing Xenia..."; }); current=engine.Install(envelope,zip); }
                } catch(Exception) { if(current==null) throw; }
            }
            Ui(delegate { playInstalled.Enabled=current!=null; status.Text="Checking for updates..."; });
            if(!skip) {
                try {
                    byte[] envelope = engine.FetchManifest(); Release latest=Release.Verify(envelope,UpdateTrust.PublicKey);
                    if(latest.Sequence>engine.HighestSignedSequence() && !skip) {
                        Ui(delegate { status.Text="Downloading version " + latest.Version.ToUpperInvariant() + "..."; progress.Style=ProgressBarStyle.Continuous; progress.Value=0; });
                        int last = -1;
                        current=engine.FetchAndInstall(envelope,delegate(long done,long total) {
                            if(skip) throw new OperationCanceledException();
                            int percent=(int)(done*100/total); if(percent!=last){last=percent; Ui(delegate { progress.Value=percent; });}
                        });
                    }
                } catch(Exception) { if(current==null) throw; }
            }
            if(current==null) throw new InvalidDataException("No verified game installed");
            Selected=current; Ui(delegate { Close(); });
        } catch(Exception) {
            Ui(delegate { status.Text="Couldn't verify or download Xenia. Reopen the official download or try again."; progress.Style=ProgressBarStyle.Continuous; progress.Value=0; playInstalled.Enabled=false; });
        }
    }
}
internal static class Launcher {
    [STAThread] static void Main() {
        Application.EnableVisualStyles(); Application.SetCompatibleTextRenderingDefault(false);
        using(var mutex=new Mutex(false,@"Local\XeniaStableLauncher")) {
            bool owns=false;
            try { try { owns=mutex.WaitOne(0); } catch(AbandonedMutexException){owns=true;}
                if(!owns){MessageBox.Show("Xenia is already running.","Xenia");return;}
                var root=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"XeniaGame","versions");
                var engine=new Engine(root,UpdateTrust.PublicKey);
                var form = new LauncherForm(engine,AppDomain.CurrentDomain.BaseDirectory);
                Application.Run(form);
                if(form.Selected==null)return;
                using(var game=Process.Start(new ProcessStartInfo(form.Selected.Exe){UseShellExecute=false,WorkingDirectory=Path.GetDirectoryName(form.Selected.Exe)})) { if(game!=null)game.WaitForExit(); }
                engine.PruneOlderVerifiedVersions();
            } catch(Exception) { MessageBox.Show("Xenia couldn't start. Please try reopening the official download.","Xenia"); }
            finally { if(owns)mutex.ReleaseMutex(); }
        }
    }
}
