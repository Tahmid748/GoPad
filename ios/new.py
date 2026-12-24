"""Makes the projects that "New project" starts from: new.py <app folder> <out folder>.
The same as create() in app/addons/gopad/project_ops.gd, which makes them on a computer. GoPad's own folder is added when one is opened."""
import os, re, shutil, sys
app, out = sys.argv[1:3]
read = lambda f: open(os.path.join(app, f), encoding="utf-8").read()
def write(f, t):
    os.makedirs(os.path.dirname(f), exist_ok=True); open(f, "w", encoding="utf-8", newline="\n").write(t)
ops = read("addons/gopad/project_ops.gd")
level = ops.split('const LEVEL := """')[1].split('"""')[0]
source = read("project.godot"); keys = source[source.index("\n[input]\n"):]; end = re.search(r"(?m)^\[[a-z_0-9]+\]$", keys[9:]); keys = keys[:9 + end.start()] if end else keys
version = re.search(r'config/features=PackedStringArray\("([\d.]+)"', source).group(1)
for kind, main in [("3D game", "level"), ("2D game", "game"), ("Island sample", "island"), ("Empty", "")]:
    to = os.path.join(out, kind)
    t = 'config_version=5\n\n[application]\n\nconfig/name="%s"\n%sconfig/features=PackedStringArray("%s", "Mobile")\n' % ("Island" if main == "island" else kind, 'run/main_scene="res://%s.tscn"\n' % main if main else "", version)
    t += '\n[display]\n\nwindow/size/viewport_width=1180\nwindow/size/viewport_height=820\nwindow/stretch/mode="canvas_items"\nwindow/stretch/aspect="expand"\nwindow/handheld/orientation=4\n'
    if main in ("level", "island"): t += keys.rstrip() + "\n"
    t += '\n[rendering]\n\nrenderer/rendering_method="mobile"\ntextures/vram_compression/import_etc2_astc=true\nanti_aliasing/quality/msaa_3d=2\n'
    write(to + "/project.godot", t); write(to + "/.gitignore", ".godot/\n")
    if main == "game": write(to + "/game.tscn", '[gd_scene format=3]\n\n[node name="Game" type="Node2D"]\n')
    if main in ("level", "island"):
        scene = read("tools/test_level.tscn") if main == "island" else level
        write(to + "/%s.tscn" % main, scene)
        shutil.copytree(app + "/objects", to + "/objects"); os.makedirs(to + "/scripts")
        used = scene + "".join(read("objects/" + f) for f in os.listdir(app + "/objects") if f.endswith(".tscn"))
        for f in os.listdir(app + "/scripts"):
            if "res://scripts/" + f.removesuffix(".uid") in used: shutil.copy(app + "/scripts/" + f, to + "/scripts/" + f)
