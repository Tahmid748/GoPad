"""Makes the projects that "New project" starts from: create_templates.py <app folder> <out folder>.
The same as create() in app/addons/gopad/project_manager/project_store.gd, which makes them on a computer. GoPad's own folder is added when one is opened."""
import os, re, shutil, sys
app, out = sys.argv[1:3]
read = lambda f: open(os.path.join(app, f), encoding="utf-8").read()
def write(f, t):
    os.makedirs(os.path.dirname(f), exist_ok=True); open(f, "w", encoding="utf-8", newline="\n").write(t)
source = read("project.godot"); keys = source[source.index("\n[input]\n"):]; end = re.search(r"(?m)^\[[a-z_0-9]+\]$", keys[9:]); keys = keys[:9 + end.start()] if end else keys
version = re.search(r'config/features=PackedStringArray\("([\d.]+)"', source).group(1)
for kind, main, scene in [("3D game", "level", "templates/robot_world.tscn"), ("2D game", "game", "templates/robot_run.tscn"), ("Island sample", "island", "templates/island.tscn"), ("Empty", "", "")]:
    to = os.path.join(out, kind)
    t = 'config_version=5\n\n[application]\n\nconfig/name="%s"\n%sconfig/features=PackedStringArray("%s", "Mobile")\n' % ("Island" if main == "island" else kind, 'run/main_scene="res://%s.tscn"\n' % main if main else "", version)
    t += '\n[display]\n\nwindow/size/viewport_width=1180\nwindow/size/viewport_height=820\nwindow/stretch/mode="canvas_items"\nwindow/stretch/aspect="expand"\nwindow/handheld/orientation=4\n'
    if main: t += keys.rstrip() + "\n"
    t += '\n[rendering]\n\nrenderer/rendering_method="mobile"\ntextures/vram_compression/import_etc2_astc=true\nanti_aliasing/quality/msaa_3d=2\n'
    write(to + "/project.godot", t); write(to + "/.gitignore", ".godot/\n")
    if not main: continue
    level = read(scene); write(to + "/%s.tscn" % main, level); find = lambda x: re.findall(r"""res://([^"'\s]+)""", x); two = kind == "2D game"
    left = find(level) + ["objects/" + f for f in os.listdir(app + "/objects") if f.endswith(".tscn") and f.endswith("_2d.tscn") == two]; seen = set()
    while left: # the ready-made objects, and every file that they and the level use
        f = left.pop()
        if f in seen or not os.path.isfile(os.path.join(app, f)): continue
        seen.add(f); os.makedirs(os.path.dirname(os.path.join(to, f)), exist_ok=True)
        for x in (f, f + ".uid", f + ".import"):
            if os.path.isfile(os.path.join(app, x)): shutil.copy(os.path.join(app, x), os.path.join(to, x))
        if f.endswith((".tscn", ".tres", ".gd")): left += find(read(f))
