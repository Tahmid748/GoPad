@tool
extends RefCounted
## Finds, creates, copies and switches projects. Each is a normal Godot project that contains the
## GoPad addon.

const Ops := preload("res://addons/gopad/file_system/file_operations.gd")
const ADDON := "/addons/gopad"
const SCENES := {
	"3D game": ["level", "/templates/platformer_3d.tscn"],
	"2D game": ["game", "/templates/platformer_2d.tscn"],
	"Island sample": ["island", "/templates/island.tscn"]
}
const KINDS := [
	["3D game", "3d", "Physics, animation, lights and more"],
	["2D game", "2d", "Tiles, coins, slimes and springs"],
	["Island sample", "island", "A small finished game to take apart"],
	["Empty", "panel", "Nothing in it yet"]
]


static func arg(name: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
	return ""


## Where new projects go.
static func home() -> String:
	var h := arg("--gopad-home")  # The Android app sets it.
	if h == "":
		h = OS.get_environment("GOPAD_HOME")
	return (
		h
		if h != ""
		else (
			OS.get_user_data_dir()
			if Ops.on_device
			else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).replace("\\", "/").path_join("GoPad")
		)
	)


static func cfg_path() -> String:
	return (
		home().path_join("gopad.cfg")
		if arg("--gopad-home") != ""
		else EditorInterface.get_editor_paths().get_config_dir().path_join("gopad.cfg")
	)


static func cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(cfg_path())
	return c


static func here() -> String:
	return ProjectSettings.globalize_path("res://").trim_suffix("/")


static func is_project(d: String) -> bool:
	return FileAccess.file_exists(d.path_join("project.godot"))


## GoPad's own code: never overwrite its add-on.
static func is_source(d: String) -> bool:
	return FileAccess.file_exists(d.get_base_dir().path_join("platform/ios/engine.patch"))


## The project whose add-on and sample objects the others get.
static func master() -> String:
	if is_source(here()):
		return here()
	var m: String = cfg().get_value("gopad", "master", "")
	return m if DirAccess.dir_exists_absolute(m + ADDON) else here()


## This project is open and working: remember it, so its add-on and samples can be found from the
## others.
static func opened() -> void:
	if "--gopad-test" in OS.get_cmdline_user_args() and arg("--gopad-home") == "":
		return
	Ops.make_dirs(cfg_path().get_base_dir())
	var c := cfg()
	var all: Dictionary = c.get_value("gopad", "projects", {})
	all[here()] = int(Time.get_unix_time_from_system())
	c.set_value("gopad", "projects", all)
	c.set_value("gopad", "last", here())
	if is_source(here()) or c.get_value("gopad", "master", "") == "":
		c.set_value("gopad", "master", here())
	c.save(cfg_path())


static func forget(d: String) -> void:
	var c := cfg()
	var all: Dictionary = c.get_value("gopad", "projects", {})
	all.erase(d)
	c.set_value("gopad", "projects", all)
	if c.get_value("gopad", "last", "") == d:
		c.set_value("gopad", "last", here())
	c.save(cfg_path())


static func remember(d: String) -> void:
	var c := cfg()
	var all: Dictionary = c.get_value("gopad", "projects", {})
	all[d] = all.get(d, 0)
	c.set_value("gopad", "projects", all)
	c.save(cfg_path())


## [folder, last opened], newest first
static func list() -> Array:
	var all: Dictionary = cfg().get_value("gopad", "projects", {}).duplicate()
	for d in DirAccess.get_directories_at(home()) if DirAccess.dir_exists_absolute(home()) else []:
		var p := home().path_join(d)
		if not all.has(p):
			all[p] = 0
	for p in [here(), master()]:
		if not all.has(p):
			all[p] = 0
	var out := all.keys().filter(is_project).map(func(p): return [p, all[p]])
	out.sort_custom(func(a, b): return a[1] > b[1] if a[1] != b[1] else a[0] < b[0])
	return out


static func name_of(d: String) -> String:
	var n: Variant = read(d).get_value("application", "config/name", "")
	return n if n is String and n != "" else d.get_file()


static func read(d: String) -> ConfigFile:
	var c := ConfigFile.new()
	c.load(d.path_join("project.godot"))
	return c


## Why GoPad can't open it, or ""
static func trouble(d: String) -> String:
	if not is_project(d):
		return "There is no Godot project in that folder"
	var c := read(d)
	if int(c.get_value("", "config_version", 0)) < 5:
		return "It was made with Godot 3. Open it once in Godot 4 first"
	if "C#" in c.get_value("application", "config/features", PackedStringArray()):
		return "It uses C#, which can't run on an iPad or iPhone"
	return ""


static func rename(d: String, name: String) -> void:
	if d == here():
		ProjectSettings.set_setting("application/config/name", name)
		ProjectSettings.save()
		return
	var f := d.path_join("project.godot")
	var t := FileAccess.get_file_as_string(f)
	var line := "config/name=" + JSON.stringify(name)
	var at := RegEx.create_from_string("(?m)^config/name=.*$").search(t)
	if at:
		t = t.left(at.get_start()) + line + t.substr(at.get_end())
	elif "[application]" in t:
		t = t.replace("[application]\n", "[application]\n\n%s\n" % line)
	else:
		t += "\n[application]\n\n%s\n" % line
	write(f, t)


static func write(f: String, t: String) -> bool:
	var w := FileAccess.open(f, FileAccess.WRITE)
	if w:
		w.store_string(t)
		w.close()
	return w != null


static func copy_tree(from: String, to: String, skip := []) -> bool:
	if not Ops.make_dirs(to):
		return false
	var d := DirAccess.open(from)
	if d == null:
		return false
	d.include_hidden = true
	var good := true
	for f in d.get_files():
		if not f in skip:
			good = DirAccess.copy_absolute(from.path_join(f), to.path_join(f)) == OK and good
	for s in d.get_directories():
		if not s in skip and not d.is_link(from.path_join(s)):
			good = copy_tree(from.path_join(s), to.path_join(s)) and good
	return good


## Put the current GoPad into a project and switch it on. Touches nothing else in it.
static func prepare(d: String) -> bool:
	var from := master()
	if d != from and not is_source(d):
		if not copy_tree(from + ADDON, d + ADDON):
			return false
		clean_old(from + ADDON, d + ADDON)
		if "--gopad-test" in OS.get_cmdline_user_args():
			copy_tree(from + "/tests", d + "/tests")
	var f := d.path_join("project.godot")
	var t := FileAccess.get_file_as_string(f)
	var me := '"res://addons/gopad/plugin.cfg"'
	if me in t:
		return true
	var at := RegEx.create_from_string("(?m)^enabled=PackedStringArray\\(").search(t)
	if at:
		t = (
			t.left(at.get_end())
			+ me
			+ ("" if t.substr(at.get_end(), 1) == ")" else ", ")
			+ t.substr(at.get_end())
		)
	else:
		t = t.strip_edges(false) + "\n\n[editor_plugins]\n\nenabled=PackedStringArray(%s)\n" % me
	return write(f, t)


## Files GoPad no longer has.
static func clean_old(from: String, to: String) -> void:
	for f in DirAccess.get_files_at(to):
		if not FileAccess.file_exists(from.path_join(f)) and f.get_extension() != "uid":
			DirAccess.remove_absolute(to.path_join(f))
	for s in DirAccess.get_directories_at(to):
		if DirAccess.dir_exists_absolute(from.path_join(s)):
			clean_old(from.path_join(s), to.path_join(s))


static func free_folder(name: String) -> String:
	var n := name.strip_edges().validate_filename().lstrip(".").rstrip(". ")
	var d := home().path_join(n if n != "" else "Project")
	var p := d
	var i := 2
	while Ops.exists(p):
		p = "%s %d" % [d, i]
		i += 1
	return p


## Returns the new project's folder, or "" if it couldn't be made.
static func create(kind: String, name: String) -> String:
	var made := OS.get_environment("GOPAD_NEW")  # An iPad has them ready in the app.
	if made != "":
		var to := free_folder(name)
		if not copy_tree(made.path_join(kind), to):
			return ""
		rename(to, name.strip_edges())
		return to if prepare(to) else ""
	var d := free_folder(name)
	var from := master()
	if not Ops.make_dirs(d):
		return ""
	var main: String = SCENES[kind][0] if SCENES.has(kind) else ""
	var level := FileAccess.get_file_as_string(from + SCENES[kind][1]) if main != "" else ""
	var v := Engine.get_version_info()
	var t := (
		'config_version=5\n\n[application]\n\nconfig/name=%s\n%sconfig/features=PackedStringArray("%d.%d", "Mobile")\n'
		% [
			JSON.stringify(name.strip_edges()),
			'run/main_scene="res://%s.tscn"\n' % main if main != "" else "",
			v.major,
			v.minor
		]
	)
	t += '\n[display]\n\nwindow/size/viewport_width=1180\nwindow/size/viewport_height=820\nwindow/stretch/mode="canvas_items"\nwindow/stretch/aspect="expand"\nwindow/handheld/orientation=4\n'
	if level != "":
		# The left, right and jump buttons.
		var src := FileAccess.get_file_as_string(from + "/project.godot")
		var a := src.find("\n[input]\n")
		if a >= 0:
			var b := RegEx.create_from_string("(?m)^\\[[a-z_0-9]+\\]$").search(src, a + 9)
			t += src.substr(a, (b.get_start() if b else src.length()) - a).strip_edges(false) + "\n"
	t += '\n[rendering]\n\nrenderer/rendering_method="mobile"\ntextures/vram_compression/import_etc2_astc=true\nanti_aliasing/quality/msaa_3d=2\n'
	var good := write(d + "/project.godot", t) and write(d + "/.gitignore", ".godot/\n")
	if level != "":
		good = copy_kit(from, d, level, kind == "2D game") and good
	elif main != "":
		level = (
			'[gd_scene format=3]\n\n[node name="%s" type="%s"]\n'
			% [main.capitalize(), "Node2D" if kind == "2D game" else "Node3D"]
		)
	if main != "":
		good = write(d + "/%s.tscn" % main, level) and good
	return d if good and prepare(d) else ""


## The ready-made objects for 3D or for 2D (their names end in _2d), and every file that they and
## the level use.
static func copy_kit(from: String, to: String, level: String, two: bool) -> bool:
	var good := true
	var find := RegEx.create_from_string("res://[^\"'\\s]+")
	var left := find.search_all(level).map(func(m): return m.get_string().trim_prefix("res://"))
	var seen := {}
	for f in DirAccess.get_files_at(from + "/objects"):
		if f.get_extension() == "tscn" and f.ends_with("_2d.tscn") == two:
			left.append("objects/" + f)
	while left:
		var f: String = left.pop_back()
		if seen.has(f) or not FileAccess.file_exists(from.path_join(f)):
			continue
		seen[f] = true
		good = Ops.make_dirs(to.path_join(f).get_base_dir()) and good
		for x in [f, f + ".uid", f + ".import"]:
			if FileAccess.file_exists(from.path_join(x)):
				good = DirAccess.copy_absolute(from.path_join(x), to.path_join(x)) == OK and good
		if f.get_extension() in ["tscn", "tres", "gd"]:
			var to_file := func(m): return m.get_string().trim_prefix("res://")
			left.append_array(
				find.search_all(FileAccess.get_file_as_string(from.path_join(f))).map(to_file)
			)
	return good


static func make_copy(d: String, name: String) -> String:
	var to := free_folder(name)
	if not copy_tree(
		d, to, [".godot", ".git", "tests", "tools"] if is_source(d) else [".godot", ".git"]
	):
		return ""
	rename(to, name.strip_edges())
	return to
