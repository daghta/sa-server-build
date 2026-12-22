using System;
using System.Collections.Generic;
using System.Data.SqlClient;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net.Sockets;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

namespace SALauncher
{
    public class MainForm : Form
    {
        private Label lblTitle;
        private Label lblStatus;
        private TextBox txtLog;
        private Button btnRun;
        private Button btnCopy;
        private string root;
        private string logPath;
        private bool running;
        private string lastError;

        public MainForm()
        {
            root = Path.GetDirectoryName(Application.ExecutablePath);
            logPath = Path.Combine(root, "launcher.log");
            BuildUi();
        }

        private void BuildUi()
        {
            Text = "Sudden Attack - نسخة التجربة المحلية";
            RightToLeft = RightToLeft.Yes;
            RightToLeftLayout = true;
            StartPosition = FormStartPosition.CenterScreen;
            ClientSize = new Size(760, 584);
            MinimumSize = new Size(620, 500);
            BackColor = Color.FromArgb(24, 26, 32);
            ForeColor = Color.White;
            Font = new Font("Segoe UI", 10f);

            lblTitle = new Label();
            lblTitle.Text = "Sudden Attack";
            lblTitle.Font = new Font("Segoe UI", 22f, FontStyle.Bold);
            lblTitle.ForeColor = Color.FromArgb(255, 196, 0);
            lblTitle.TextAlign = ContentAlignment.MiddleCenter;
            lblTitle.SetBounds(20, 14, 720, 46);
            Controls.Add(lblTitle);

            Label sub = new Label();
            sub.Text = "تشغيل السيرفر واللعبة على هذا الجهاز";
            sub.TextAlign = ContentAlignment.MiddleCenter;
            sub.SetBounds(20, 58, 720, 24);
            Controls.Add(sub);

            btnRun = new Button();
            btnRun.Text = "تشغيل اللعبة";
            btnRun.Font = new Font("Segoe UI", 16f, FontStyle.Bold);
            btnRun.SetBounds(20, 92, 720, 62);
            btnRun.BackColor = Color.FromArgb(255, 196, 0);
            btnRun.ForeColor = Color.Black;
            btnRun.FlatStyle = FlatStyle.Flat;
            btnRun.Click += new EventHandler(btnRun_Click);
            Controls.Add(btnRun);

            lblStatus = new Label();
            lblStatus.Text = "جاهز. اضغط الزر للبدء.";
            lblStatus.SetBounds(20, 164, 720, 26);
            Controls.Add(lblStatus);

            txtLog = new TextBox();
            txtLog.Multiline = true;
            txtLog.ReadOnly = true;
            txtLog.ScrollBars = ScrollBars.Vertical;
            txtLog.BackColor = Color.FromArgb(14, 16, 20);
            txtLog.ForeColor = Color.FromArgb(190, 200, 210);
            txtLog.Font = new Font("Segoe UI", 9f);
            txtLog.SetBounds(20, 196, 720, 296);
            txtLog.RightToLeft = RightToLeft.No;
            Controls.Add(txtLog);

            btnCopy = new Button();
            btnCopy.Text = "نسخ الرسالة";
            btnCopy.SetBounds(20, 506, 180, 40);
            btnCopy.Enabled = false;
            btnCopy.Click += new EventHandler(btnCopy_Click);
            Controls.Add(btnCopy);

            Label hint = new Label();
            hint.Text = "السجل الكامل: server\\Event.txt و launcher.log";
            hint.SetBounds(212, 514, 528, 26);
            hint.TextAlign = ContentAlignment.MiddleLeft;
            hint.ForeColor = Color.FromArgb(150, 160, 170);
            Controls.Add(hint);
        }

        public bool Running { get { return running; } }
        public string LastErrorText { get { return lastError; } }
        public void StartPipeline() { if (!running) btnRun_Click(null, null); }
        public void SetTestError(string msg) { Fail(msg); }
        public void SaveShot(string path)
        {
            Bitmap bmp = new Bitmap(ClientSize.Width, ClientSize.Height);
            DrawToBitmap(bmp, new Rectangle(0, 0, ClientSize.Width, ClientSize.Height));
            bmp.Save(path, System.Drawing.Imaging.ImageFormat.Png);
        }

        private void Ui(Action a)
        {
            try
            {
                if (InvokeRequired) BeginInvoke(a);
                else a();
            }
            catch { }
        }

        private void Log(string line)
        {
            string stamp = DateTime.Now.ToString("HH:mm:ss");
            string full = "[" + stamp + "] " + line;
            try { File.AppendAllText(logPath, full + Environment.NewLine, Encoding.UTF8); }
            catch { }
            Ui(delegate { txtLog.AppendText(full + Environment.NewLine); });
        }

        private void Status(string text)
        {
            Ui(delegate { lblStatus.Text = text; });
        }

        private void btnRun_Click(object sender, EventArgs e)
        {
            if (running) return;
            running = true;
            btnRun.Enabled = false;
            btnCopy.Enabled = false;
            lastError = null;
            txtLog.Clear();
            Thread t = new Thread(new ThreadStart(Work));
            t.IsBackground = true;
            t.Start();
        }

        private void btnCopy_Click(object sender, EventArgs e)
        {
            string text = txtLog.Text;
            if (text == null) text = "";
            if (lastError != null && text.IndexOf(lastError) < 0)
            {
                text = text + Environment.NewLine + lastError;
            }
            if (text.Trim().Length == 0) return;
            try { Clipboard.SetText(text); Status("تم نسخ السجل كله. ابعته زي ما هو."); }
            catch { }
        }

        private void Fail(string message)
        {
            lastError = message;
            Log("خطأ: " + message);
            Status("توقف: " + FirstLine(message));
            Ui(delegate { btnCopy.Enabled = true; btnRun.Enabled = true; });
            running = false;
        }

        private static string FirstLine(string s)
        {
            if (s == null) return "";
            int i = s.IndexOf('\n');
            return i < 0 ? s : s.Substring(0, i);
        }

        private void Work()
        {
            try
            {
                Log("مجلد التشغيل: " + root);
                string schema = Path.Combine(root, Path.Combine("db", "schema.sql"));
                if (!File.Exists(schema)) { Fail("ملف db\\schema.sql غير موجود داخل الفولدر.\nتأكد إنك فكيت الضغط كامل، وإن مجلد db جوه نفس مجلد البرنامج."); return; }

                string serverDir = Path.Combine(root, "server");
                string serverExe = Path.Combine(serverDir, "GameServerDebug.exe");
                if (!File.Exists(serverExe)) { Fail("مجلد server\\GameServerDebug.exe غير موجود.\nالفولدر لازم يكون فيه مجلد server زي ما نزلته."); return; }

                Status("بدور على SQL Server...");
                Log("بدور على SQL Server على الجهاز.");
                string inst = FindInstance();
                if (inst == null)
                {
                    Fail("مش لاقي SQL Server على الجهاز.\n\nالمطلوب: SQL Server Express (مجاني) من صفحة مايكروسوفت، وبعد التثبيت شغّل البرنامج تاني.\nلو هو متثبت بالفعل، اتأكد إن خدمة SQL Server شغالة من Services.");
                    return;
                }
                Log("لقيت SQL Server على: " + inst);

                Status("بجهز الداتابيز LOW_DB...");
                EnsureDatabase(inst);
                Log("الداتابيز LOW_DB جاهزة.");

                Status("بحمّل السكيما (25 جدول)...");
                RunSchema(inst, schema);
                Log("السكيما اتحملت.");

                Status("بضيف الحساب ID1...");
                SeedUser(inst);
                Log("الحساب ID1 جاهز.");

                Status("بظبط إعدادات السيرفر...");
                FixConfig(inst);
                Log("Config.ini اتظبط على " + inst);

                Status("بشغل السيرفر...");
                StartServer(serverDir, serverExe);
                Status("مستني السيرفر يفتح بورت 12000...");
                if (!WaitPort("127.0.0.1", 12000, 45))
                {
                    Fail("السيرفر اشتغل بس بورت 12000 مفتحش في 45 ثانية.\nافتح server\\Event.txt وشوف آخر سطور، وابعتلي الصورة.");
                    return;
                }
                Log("السيرفر شغال على بورت 12000.");

                Status("بدور على SuddenAttack.exe...");
                string clientExe = FindClient();
                if (clientExe == null)
                {
                    Fail("مش لاقي SuddenAttack.exe جوه الفولدر.\nنزّل اللعبة من اللينك اللي في README وفك ضغطها جوه نفس الفولدر، وبعدين شغل البرنامج تاني.");
                    return;
                }
                Log("الكلاينت: " + clientExe);

                Status("بشغل اللعبة...");
                StartClient(clientExe);
                Log("اللعبة اشتغلت. لو قفلت اللعبة، اقفل السيرفر من Task Manager.");
                Status("تمام. اللعبة شغالة.");
                Ui(delegate { btnRun.Enabled = true; });
                running = false;
            }
            catch (Exception ex)
            {
                Fail(ex.Message + "\n\n" + ex.GetType().Name);
            }
        }

        private string FindInstance()
        {
            string[] cands = new string[] {
                @".\SQLEXPRESS", @"(local)\SQLEXPRESS", @".\MSSQLSERVER", @".",
                @"(local)", @"(localdb)\MSSQLLocalDB", @"(localdb)\v11.0", @"localhost"
            };
            for (int i = 0; i < cands.Length; i++)
            {
                string cs = "Server=" + cands[i] + ";Integrated Security=True;Connect Timeout=4;";
                try
                {
                    using (SqlConnection c = new SqlConnection(cs))
                    {
                        c.Open();
                        c.Close();
                        return cands[i];
                    }
                }
                catch { }
            }
            return null;
        }

        private SqlConnection Open(string inst, string db)
        {
            string cs = "Server=" + inst + ";Database=" + db + ";Integrated Security=True;Connect Timeout=15;";
            SqlConnection c = new SqlConnection(cs);
            c.Open();
            return c;
        }

        private void EnsureDatabase(string inst)
        {
            using (SqlConnection c = Open(inst, "master"))
            {
                using (SqlCommand cmd = new SqlCommand("IF DB_ID('LOW_DB') IS NULL CREATE DATABASE [LOW_DB]", c))
                {
                    cmd.CommandTimeout = 120;
                    cmd.ExecuteNonQuery();
                }
            }
        }

        private void RunSchema(string inst, string schemaPath)
        {
            string text = File.ReadAllText(schemaPath, Encoding.UTF8);
            string[] raw = Regex.Split(text, "\\r?\\n");
            List<string> batches = new List<string>();
            StringBuilder cur = new StringBuilder();
            for (int i = 0; i < raw.Length; i++)
            {
                string line = raw[i];
                if (line.Trim().Equals("GO", StringComparison.OrdinalIgnoreCase))
                {
                    if (cur.Length > 0) { batches.Add(cur.ToString()); cur.Length = 0; }
                }
                else cur.AppendLine(line);
            }
            if (cur.ToString().Trim().Length > 0) batches.Add(cur.ToString());
            Log("عدد دفعات السكيما: " + batches.Count.ToString());
            using (SqlConnection c = Open(inst, "LOW_DB"))
            {
                for (int i = 0; i < batches.Count; i++)
                {
                    string b = batches[i].Trim();
                    if (b.Length == 0) continue;
                    try
                    {
                        using (SqlCommand cmd = new SqlCommand(b, c))
                        {
                            cmd.CommandTimeout = 180;
                            cmd.ExecuteNonQuery();
                        }
                    }
                    catch (Exception ex)
                    {
                        Log("فشلت الدفعة " + (i + 1).ToString() + ": " + FirstLine(ex.Message));
                        throw new Exception("السكيما وقفت عند الدفعة " + (i + 1).ToString() + " من " + batches.Count.ToString() + ".\n" + ex.Message);
                    }
                    if ((i + 1) % 10 == 0) Status("بحمّل السكيما: " + (i + 1).ToString() + " من " + batches.Count.ToString());
                }
            }
        }

        private void SeedUser(string inst)
        {
            string sql = "IF NOT EXISTS (SELECT 1 FROM MB_USR WHERE user_id = 'ID1') " +
                         "INSERT INTO MB_USR (user_no, user_id, user_pwd, user_nick, user_sex, user_type, login_flag, user_age) " +
                         "VALUES ('1', 'ID1', '1', 'GM', 'M', 0, 0, 20)";
            try
            {
                using (SqlConnection c = Open(inst, "LOW_DB"))
                {
                    using (SqlCommand cmd = new SqlCommand(sql, c))
                    {
                        cmd.CommandTimeout = 60;
                        cmd.ExecuteNonQuery();
                    }
                }
            }
            catch (Exception ex)
            {
                Log("تحذير: الحساب ID1 متضافش: " + FirstLine(ex.Message));
            }
        }

        private void FixConfig(string inst)
        {
            string cfg = Path.Combine(root, Path.Combine("server", "Config.ini"));
            if (!File.Exists(cfg)) { Log("تحذير: server\\Config.ini مش موجود."); return; }
            string text = File.ReadAllText(cfg, Encoding.Default);
            string replaced = Regex.Replace(text, "Data Source='[^']*'", "Data Source='" + inst + "'");
            if (replaced != text)
            {
                File.WriteAllText(cfg, replaced, Encoding.Default);
            }
            else Log("تحذير: مش لاقي Data Source في Config.ini.");
        }

        private void StartServer(string serverDir, string serverExe)
        {
            ProcessStartInfo psi = new ProcessStartInfo(serverExe);
            psi.WorkingDirectory = serverDir;
            psi.UseShellExecute = true;
            Process p = Process.Start(psi);
            Log("السيرفر بدأ، PID " + (p == null ? "?" : p.Id.ToString()));
        }

        private bool WaitPort(string host, int port, int seconds)
        {
            DateTime end = DateTime.Now.AddSeconds(seconds);
            while (DateTime.Now < end)
            {
                try
                {
                    using (TcpClient c = new TcpClient())
                    {
                        IAsyncResult ar = c.BeginConnect(host, port, null, null);
                        if (ar.AsyncWaitHandle.WaitOne(1500))
                        {
                            c.EndConnect(ar);
                            return true;
                        }
                    }
                }
                catch { }
                Thread.Sleep(1000);
            }
            return false;
        }

        private string FindClient()
        {
            string direct = Path.Combine(root, Path.Combine("client", "SuddenAttack.exe"));
            if (File.Exists(direct)) return direct;
            try
            {
                string[] hits = Directory.GetFiles(root, "SuddenAttack.exe", SearchOption.AllDirectories);
                for (int i = 0; i < hits.Length; i++)
                {
                    if (hits[i].IndexOf("server", StringComparison.OrdinalIgnoreCase) >= 0) continue;
                    return hits[i];
                }
                if (hits.Length > 0) return hits[0];
            }
            catch { }
            return null;
        }

        private void StartClient(string clientExe)
        {
            string dir = Path.GetDirectoryName(clientExe);
            string args = "-rez engine.rez -rez Game -windowtitle \"SA_DEBUG\" +windowed 1 +errorlog 1 " +
                          "+UserID \"ID1\" +UseF12 1 +skiptitle 1 +ServerIP \"127.0.0.1\" +ServerPort 12000";
            ProcessStartInfo psi = new ProcessStartInfo(clientExe, args);
            psi.WorkingDirectory = dir;
            psi.UseShellExecute = true;
            Process.Start(psi);
        }
    }

    static class Program
    {
        [STAThread]
        static int Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.ThreadException += new ThreadExceptionEventHandler(OnThread);
            AppDomain.CurrentDomain.UnhandledException += new UnhandledExceptionEventHandler(OnDomain);
            MainForm f = new MainForm();
            if (args.Length > 0 && args[0] == "/run")
            {
                f.Show();
                Application.DoEvents();
                f.StartPipeline();
                DateTime end = DateTime.Now.AddMinutes(4);
                while (f.Running && DateTime.Now < end) { Application.DoEvents(); System.Threading.Thread.Sleep(200); }
                Application.DoEvents();
                return f.LastErrorText == null ? 0 : 2;
            }
            if (args.Length > 1 && args[0] == "/shot")
            {
                f.Show();
                Application.DoEvents();
                f.SaveShot(args[1]);
                return 0;
            }
            if (args.Length > 1 && args[0] == "/shoterror")
            {
                f.Show();
                Application.DoEvents();
                f.SetTestError("مش لاقي SQL Server على الجهاز.\n\nالمطلوب: SQL Server Express (مجاني) من صفحة مايكروسوفت، وبعد التثبيت شغّل البرنامج تاني.\nلو هو متثبت بالفعل، اتأكد إن خدمة SQL Server شغالة من Services.");
                Application.DoEvents();
                f.SaveShot(args[1]);
                return 0;
            }
            Application.Run(f);
            return 0;
        }

        static void OnThread(object sender, ThreadExceptionEventArgs e)
        {
            try
            {
                File.AppendAllText(Path.Combine(Path.GetDirectoryName(Application.ExecutablePath), "launcher.log"),
                    "EXCEPTION: " + e.Exception.ToString() + Environment.NewLine, Encoding.UTF8);
            }
            catch { }
            MessageBox.Show("حصل خطأ غير متوقع:\n" + e.Exception.Message, "سودن أتاك", MessageBoxButtons.OK, MessageBoxIcon.Error, MessageBoxDefaultButton.Button1, MessageBoxOptions.RtlReading | MessageBoxOptions.RightAlign);
        }

        static void OnDomain(object sender, UnhandledExceptionEventArgs e)
        {
            Exception ex = e.ExceptionObject as Exception;
            try
            {
                File.AppendAllText(Path.Combine(Path.GetDirectoryName(Application.ExecutablePath), "launcher.log"),
                    "FATAL: " + (ex == null ? "unknown" : ex.ToString()) + Environment.NewLine, Encoding.UTF8);
            }
            catch { }
        }
    }
}
