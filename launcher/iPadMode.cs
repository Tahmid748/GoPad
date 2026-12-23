// Opens GoPad in iPad Mode: finds Godot 4.8 and starts the project with --gopad-ipad.
// Build with launcher/build.cmd. Needs nothing but Windows.
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Windows.Forms;

static class IPadMode
{
    const string Need = "4.8";
    static readonly string Home = AppDomain.CurrentDomain.BaseDirectory;
    static readonly string Saved = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "GoPad", "godot.txt");

    [STAThread]
    static int Main(string[] args)
    {
        Application.EnableVisualStyles();
        string project = new[] { Path.Combine(Home, "app"), Home, Path.Combine(Home, "..", "app") }
            .FirstOrDefault(p => File.Exists(Path.Combine(p, "project.godot")));
        if (project == null) return Fail("Can't find the GoPad project. Keep this file in the GoPad folder, next to \"app\".");
        string godot = Find() ?? Ask();
        if (godot == null) return 1;

        // "--position x,y" goes to Godot itself. Everything else goes to GoPad.
        // Godot opens on the main monitor unless told otherwise.
        string engine = " --screen " + Math.Max(0, Array.FindIndex(Screen.AllScreens, x => x.Primary)), own = " --gopad-ipad";
        for (int i = 0; i < args.Length; i++)
            if (args[i] == "--position" && i + 1 < args.Length) engine = " --position " + args[++i];
            else own += " \"" + args[i] + "\"";
        try
        {
            Process.Start(new ProcessStartInfo(godot, "--editor --path \"" + Path.GetFullPath(project).TrimEnd('\\') + "\"" + engine + " --" + own) { UseShellExecute = false });
            return 0;
        }
        catch (Exception e) { return Fail("Godot would not start.\n\n" + godot + "\n" + e.Message); }
    }

    static bool Good(string p)
    {
        try { return p != null && File.Exists(p) && (FileVersionInfo.GetVersionInfo(p).ProductVersion ?? "").StartsWith(Need); }
        catch (Exception) { return false; }
    }

    static string Find()
    {
        string fromEnv = Environment.GetEnvironmentVariable("GODOT");
        if (Good(fromEnv)) return fromEnv;
        if (File.Exists(Saved)) { string s = File.ReadAllText(Saved).Trim(); if (Good(s)) return s; }
        var places = new[] { Home, Path.Combine(Home, "Engine"), Path.Combine(Home, "..", "Engine"), Path.Combine(Home, "..") }
            .Concat((Environment.GetEnvironmentVariable("PATH") ?? "").Split(';'));
        foreach (string place in places)
        {
            try
            {
                if (place.Trim() == "" || !Directory.Exists(place)) continue;
                string hit = Directory.GetFiles(place, "godot*.exe").Where(f => !f.ToLower().Contains("console")).FirstOrDefault(Good);
                if (hit != null) return Path.GetFullPath(hit);
            }
            catch (Exception) { } // a folder we may not read
        }
        return null;
    }

    static string Ask()
    {
        while (true)
        {
            using (var d = new OpenFileDialog { Title = "Where is Godot " + Need + "?", Filter = "Godot|*.exe" })
            {
                if (d.ShowDialog() != DialogResult.OK) return null;
                if (Good(d.FileName))
                {
                    Directory.CreateDirectory(Path.GetDirectoryName(Saved));
                    File.WriteAllText(Saved, d.FileName);
                    return d.FileName;
                }
            }
            Fail("That isn't Godot " + Need + ". Get it free from godotengine.org.");
        }
    }

    static int Fail(string text) { MessageBox.Show(text, "GoPad iPad Mode", MessageBoxButtons.OK, MessageBoxIcon.Warning); return 1; }
}
