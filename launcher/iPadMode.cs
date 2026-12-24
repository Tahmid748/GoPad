// Opens GoPad in iPad Mode, or in iPhone Mode when built with IPHONE defined: finds Godot 4.8 and shows the Projects screen. Your last project is loaded behind it, so opening that one is instant.
// Build with launcher/build.cmd. Needs nothing but Windows.
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Windows.Forms;

static class IPadMode
{
    const string Need = "4.8";
#if IPHONE
    const string Title = "GoPad Engine iPhone Mode", Flag = "--gopad-iphone";
#else
    const string Title = "GoPad Engine iPad Mode", Flag = "--gopad-ipad";
#endif
    static readonly string Home = AppDomain.CurrentDomain.BaseDirectory;
    static readonly string Saved = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "GoPad", "godot.txt");
    // GoPad itself keeps this list, in Godot's own settings folder.
    static readonly string Projects = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Godot", "gopad.cfg");

    [STAThread]
    static int Main(string[] args)
    {
        Application.EnableVisualStyles();
        string project = new[] { Path.Combine(Home, "app"), Home, Path.Combine(Home, "..", "app") }
            .FirstOrDefault(p => File.Exists(Path.Combine(p, "project.godot")));
        if (project == null) return Fail("Can't find the GoPad Engine project. Keep this file in the GoPad folder, next to \"app\".");
        string godot = Find() ?? Ask();
        if (godot == null) return 1;
        project = Last(project) ?? project;

        // "--position x,y" goes to Godot itself. Everything else goes to GoPad.
        // Godot opens on the main monitor unless told otherwise.
        string engine = " --screen " + Math.Max(0, Array.FindIndex(Screen.AllScreens, x => x.Primary)), own = " " + Flag + " --gopad-projects";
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

    // The project that was open last, with this version of GoPad put into it.
    // It is struck off until GoPad reports it opened, so a broken project can't lock you out.
    static string Last(string own)
    {
        try
        {
            if (!File.Exists(Projects)) return null;
            var lines = File.ReadAllLines(Projects).ToList();
            int at = lines.FindIndex(l => l.StartsWith("last=\""));
            if (at < 0) return null;
            string dir = lines[at].Substring(6).TrimEnd('"');
            bool source = dir != "" && File.Exists(Path.Combine(dir, "..", "launcher", "iPadMode.cs")); // GoPad's own code is never overwritten
            if (source && !Same(dir, own)) return null; // another copy of the source may not know this mode
            lines[at] = "last=\"\"";
            File.WriteAllLines(Projects, lines);
            if (dir == "" || !File.Exists(Path.Combine(dir, "project.godot")) || !Directory.Exists(Path.Combine(dir, "addons", "gopad"))) return null;
            if (!source) Copy(Path.Combine(own, "addons", "gopad"), Path.Combine(dir, "addons", "gopad"));
            return dir;
        }
        catch (Exception) { return null; }
    }

    static bool Same(string a, string b)
    {
        return string.Equals(Path.GetFullPath(a).TrimEnd('\\', '/'), Path.GetFullPath(b).TrimEnd('\\', '/'), StringComparison.OrdinalIgnoreCase);
    }

    static void Copy(string from, string to)
    {
        Directory.CreateDirectory(to);
        foreach (string f in Directory.GetFiles(from)) File.Copy(f, Path.Combine(to, Path.GetFileName(f)), true);
        foreach (string f in Directory.GetFiles(to)) if (!f.EndsWith(".uid") && !File.Exists(Path.Combine(from, Path.GetFileName(f)))) File.Delete(f);
        foreach (string d in Directory.GetDirectories(from)) Copy(d, Path.Combine(to, Path.GetFileName(d)));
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
        var near = new System.Collections.Generic.List<string>(); // this folder and every one above it, each with its Engine folder
        for (var d = new DirectoryInfo(Home); d != null; d = d.Parent) { near.Add(d.FullName); near.Add(Path.Combine(d.FullName, "Engine")); }
        var places = near.Concat((Environment.GetEnvironmentVariable("PATH") ?? "").Split(';'));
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

    static int Fail(string text) { MessageBox.Show(text, Title, MessageBoxButtons.OK, MessageBoxIcon.Warning); return 1; }
}
