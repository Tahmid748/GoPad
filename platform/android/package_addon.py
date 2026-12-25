"""Packs GoPad and what new projects start from into one file for the app: package_addon.py <repository> <out.zip>.
One file, because Android's packer leaves out files that start with a dot. Takes the files Git knows, as they are now."""
import os, shutil, subprocess, sys, tempfile, zipfile
repo, out = map(os.path.abspath, sys.argv[1:3])
with tempfile.TemporaryDirectory() as t:
    app = os.path.join(t, "app")
    for f in subprocess.run(["git", "-C", repo, "ls-files", "-z", "--cached", "--others", "--exclude-standard", "app"], capture_output=True, check=True).stdout.decode().split("\0"):
        if f and os.path.isfile(os.path.join(repo, f)):
            to = os.path.join(t, f); os.makedirs(os.path.dirname(to), exist_ok=True); shutil.copyfile(os.path.join(repo, f), to)
    subprocess.run([sys.executable, os.path.join(repo, "platform", "common", "create_templates.py"), app, os.path.join(t, "new")], check=True)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for top, base in [(os.path.join(app, "addons"), app), (os.path.join(t, "new"), t)]:
            for d, _, names in os.walk(top):
                for n in sorted(names): p = os.path.join(d, n); z.write(p, os.path.relpath(p, base).replace(os.sep, "/"))
        for name, f in [("GoPad.txt", "LICENSE"), ("GoPad parts under MIT.txt", "LICENSE-MIT")]: z.write(os.path.join(repo, f), "licences/" + name)
        print(len(z.namelist()), "files")
