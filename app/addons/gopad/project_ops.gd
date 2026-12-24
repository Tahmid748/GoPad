@tool
extends RefCounted
# Finding, making, copying and switching projects. Every one is a normal Godot project with GoPad's folder in it.

const Ops := preload("res://addons/gopad/file_ops.gd")
const ADDON := "/addons/gopad"
const KINDS := [["3D game", "cube", "A level with a player who runs and jumps"], ["2D game", "image", "An empty 2D scene"], ["Island sample", "sun", "A small finished game to take apart"], ["Empty", "panel", "Nothing in it yet"]]

static func arg(name: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with(name + "="): return a.substr(name.length() + 1)
	return ""
static func home() -> String: # where new projects go
	var h := arg("--gopad-home"); if h == "": h = OS.get_environment("GOPAD_HOME") # the Android app sets it
	return h if h != "" else OS.get_user_data_dir() if Ops.on_device else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).replace("\\", "/").path_join("GoPad")
static func cfg_path() -> String: return home().path_join("gopad.cfg") if arg("--gopad-home") != "" else EditorInterface.get_editor_paths().get_config_dir().path_join("gopad.cfg")
static func cfg() -> ConfigFile: var c := ConfigFile.new(); c.load(cfg_path()); return c
static func here() -> String: return ProjectSettings.globalize_path("res://").trim_suffix("/")
static func is_project(d: String) -> bool: return FileAccess.file_exists(d.path_join("project.godot"))
static func is_source(d: String) -> bool: return FileAccess.file_exists(d.get_base_dir().path_join("launcher/iPadMode.cs")) # GoPad's own code: never overwrite its add-on
static func master() -> String: # the project whose add-on and sample objects the others get
	if is_source(here()): return here()
	var m: String = cfg().get_value("gopad", "master", ""); return m if DirAccess.dir_exists_absolute(m + ADDON) else here()

# This project is open and working: remember it, so the EXE comes back here.
static func opened() -> void:
	if "--gopad-test" in OS.get_cmdline_user_args() and arg("--gopad-home") == "": return
	DirAccess.make_dir_recursive_absolute(cfg_path().get_base_dir()); var c := cfg(); var all: Dictionary = c.get_value("gopad", "projects", {})
	all[here()] = int(Time.get_unix_time_from_system()); c.set_value("gopad", "projects", all); c.set_value("gopad", "last", here())
	if is_source(here()) or c.get_value("gopad", "master", "") == "": c.set_value("gopad", "master", here())
	c.save(cfg_path())
static func forget(d: String) -> void:
	var c := cfg(); var all: Dictionary = c.get_value("gopad", "projects", {}); all.erase(d); c.set_value("gopad", "projects", all)
	if c.get_value("gopad", "last", "") == d: c.set_value("gopad", "last", here())
	c.save(cfg_path())
static func remember(d: String) -> void:
	var c := cfg(); var all: Dictionary = c.get_value("gopad", "projects", {}); all[d] = all.get(d, 0); c.set_value("gopad", "projects", all); c.save(cfg_path())

static func list() -> Array: # [folder, last opened], newest first
	var all: Dictionary = cfg().get_value("gopad", "projects", {}).duplicate()
	for d in DirAccess.get_directories_at(home()) if DirAccess.dir_exists_absolute(home()) else []:
		var p := home().path_join(d)
		if not all.has(p): all[p] = 0
	for p in [here(), master()]: if not all.has(p): all[p] = 0
	var out := all.keys().filter(is_project).map(func(p): return [p, all[p]])
	out.sort_custom(func(a, b): return a[1] > b[1] if a[1] != b[1] else a[0] < b[0]); return out

static func name_of(d: String) -> String:
	var n: Variant = read(d).get_value("application", "config/name", ""); return n if n is String and n != "" else d.get_file()
static func read(d: String) -> ConfigFile: var c := ConfigFile.new(); c.load(d.path_join("project.godot")); return c
static func trouble(d: String) -> String: # why GoPad can't open it, or ""
	if not is_project(d): return "There is no Godot project in that folder"
	var c := read(d)
	if int(c.get_value("", "config_version", 0)) < 5: return "It was made with Godot 3. Open it once in Godot 4 first"
	if "C#" in c.get_value("application", "config/features", PackedStringArray()): return "It uses C#, which can't run on an iPad or iPhone"
	return ""

static func rename(d: String, name: String) -> void:
	if d == here(): ProjectSettings.set_setting("application/config/name", name); ProjectSettings.save(); return
	var f := d.path_join("project.godot"); var t := FileAccess.get_file_as_string(f); var line := "config/name=" + JSON.stringify(name)
	var at := RegEx.create_from_string('(?m)^config/name=.*$').search(t)
	if at: t = t.left(at.get_start()) + line + t.substr(at.get_end())
	elif "[application]" in t: t = t.replace("[application]\n", "[application]\n\n%s\n" % line)
	else: t += "\n[application]\n\n%s\n" % line
	write(f, t)
static func write(f: String, t: String) -> bool:
	var w := FileAccess.open(f, FileAccess.WRITE)
	if w: w.store_string(t); w.close()
	return w != null

static func copy_tree(from: String, to: String, skip := []) -> bool:
	if DirAccess.make_dir_recursive_absolute(to) != OK: return false
	var d := DirAccess.open(from)
	if d == null: return false
	d.include_hidden = true; var good := true
	for f in d.get_files(): if not f in skip: good = DirAccess.copy_absolute(from.path_join(f), to.path_join(f)) == OK and good
	for s in d.get_directories(): if not s in skip and not d.is_link(from.path_join(s)): good = copy_tree(from.path_join(s), to.path_join(s)) and good
	return good

# Put the current GoPad into a project and switch it on. Touches nothing else in it.
static func prepare(d: String) -> bool:
	var from := master()
	if d != from and not is_source(d):
		if not copy_tree(from + ADDON, d + ADDON): return false
		clean_old(from + ADDON, d + ADDON)
		if "--gopad-test" in OS.get_cmdline_user_args(): copy_tree(from + "/tools", d + "/tools")
	var f := d.path_join("project.godot"); var t := FileAccess.get_file_as_string(f); var me := '"res://addons/gopad/plugin.cfg"'
	if me in t: return true
	var at := RegEx.create_from_string('(?m)^enabled=PackedStringArray\\(').search(t)
	if at: t = t.left(at.get_end()) + me + ("" if t.substr(at.get_end(), 1) == ")" else ", ") + t.substr(at.get_end())
	else: t = t.strip_edges(false) + "\n\n[editor_plugins]\n\nenabled=PackedStringArray(%s)\n" % me
	return write(f, t)
static func clean_old(from: String, to: String) -> void: # files GoPad no longer has
	for f in DirAccess.get_files_at(to): if not FileAccess.file_exists(from.path_join(f)) and f.get_extension() != "uid": DirAccess.remove_absolute(to.path_join(f))
	for s in DirAccess.get_directories_at(to): if DirAccess.dir_exists_absolute(from.path_join(s)): clean_old(from.path_join(s), to.path_join(s))

static func free_folder(name: String) -> String:
	var n := name.strip_edges().validate_filename().lstrip(".").rstrip(". "); var d := home().path_join(n if n != "" else "Project"); var p := d; var i := 2
	while Ops.exists(p): p = "%s %d" % [d, i]; i += 1
	return p

# Returns the new project's folder, or "" if it couldn't be made.
static func create(kind: String, name: String) -> String:
	var made := OS.get_environment("GOPAD_NEW") # an iPad has them ready in the app
	if made != "":
		var to := free_folder(name); if not copy_tree(made.path_join(kind), to): return ""
		rename(to, name.strip_edges()); return to if prepare(to) else ""
	var d := free_folder(name); var from := master(); var kit := DirAccess.dir_exists_absolute(from + "/objects") and FileAccess.file_exists(from + "/scripts/player.gd")
	if DirAccess.make_dir_recursive_absolute(d) != OK: return ""
	var main: String = {"3D game": "level", "2D game": "game", "Island sample": "island"}.get(kind, ""); var v := Engine.get_version_info()
	var t := 'config_version=5\n\n[application]\n\nconfig/name=%s\n%sconfig/features=PackedStringArray("%d.%d", "Mobile")\n' % [JSON.stringify(name.strip_edges()), 'run/main_scene="res://%s.tscn"\n' % main if main != "" else "", v.major, v.minor]
	t += '\n[display]\n\nwindow/size/viewport_width=1180\nwindow/size/viewport_height=820\nwindow/stretch/mode="canvas_items"\nwindow/stretch/aspect="expand"\n'
	if main in ["level", "island"] and kit:
		var src := FileAccess.get_file_as_string(from + "/project.godot"); var a := src.find("\n[input]\n") # the left, right and jump buttons
		if a >= 0: var b := RegEx.create_from_string('(?m)^\\[[a-z_0-9]+\\]$').search(src, a + 9); t += src.substr(a, (b.get_start() if b else src.length()) - a).strip_edges(false) + "\n"
	t += '\n[rendering]\n\nrenderer/rendering_method="mobile"\ntextures/vram_compression/import_etc2_astc=true\nanti_aliasing/quality/msaa_3d=2\n'
	var good := write(d + "/project.godot", t) and write(d + "/.gitignore", ".godot/\n")
	match main:
		"level", "island":
			var level := LEVEL
			if main == "island" and FileAccess.file_exists(from + "/tools/test_level.tscn"): level = FileAccess.get_file_as_string(from + "/tools/test_level.tscn")
			if not kit: level = '[gd_scene format=3]\n\n[node name="Level" type="Node3D"]\n'
			else: good = copy_kit(from, d, level) and good
			good = write(d + "/%s.tscn" % main, level) and good
		"game": good = write(d + "/game.tscn", '[gd_scene format=3]\n\n[node name="Game" type="Node2D"]\n') and good
	return d if good and prepare(d) else ""

# The sample objects, and only the scripts they use.
static func copy_kit(from: String, to: String, level: String) -> bool:
	var good := copy_tree(from + "/objects", to + "/objects"); var all := level; DirAccess.make_dir_absolute(to + "/scripts")
	for f in DirAccess.get_files_at(to + "/objects"): if f.get_extension() == "tscn": all += FileAccess.get_file_as_string(to + "/objects/" + f)
	for f in DirAccess.get_files_at(from + "/scripts"):
		if "res://scripts/" + f.trim_suffix(".uid") in all: good = DirAccess.copy_absolute(from + "/scripts/" + f, to + "/scripts/" + f) == OK and good
	return good

static func make_copy(d: String, name: String) -> String:
	var to := free_folder(name)
	if not copy_tree(d, to, [".godot", ".git", "tools"] if is_source(d) else [".godot", ".git"]): return ""
	rename(to, name.strip_edges()); return to

const LEVEL := """[gd_scene format=3]

[ext_resource type="PackedScene" path="res://objects/player.tscn" id="1"]
[ext_resource type="Script" path="res://scripts/touch_area.gd" id="2"]
[ext_resource type="Script" path="res://scripts/touch_button.gd" id="4"]
[ext_resource type="Script" path="res://scripts/coin_counter.gd" id="3"]

[sub_resource type="BoxMesh" id="ground"]
size = Vector3(24, 1, 24)

[sub_resource type="StandardMaterial3D" id="grass"]
albedo_color = Color(0.4862745, 0.7607843, 0.2901961, 1)
metallic_specular = 0.1

[sub_resource type="BoxShape3D" id="solid"]
size = Vector3(24, 1, 24)

[sub_resource type="Environment" id="sky"]
background_mode = 1
background_color = Color(0.56078434, 0.8156863, 0.91764706, 1)
ambient_light_source = 2
ambient_light_color = Color(0.8745098, 0.9019608, 0.9490196, 1)
ambient_light_energy = 0.55

[sub_resource type="StyleBoxFlat" id="stick_ring"]
bg_color = Color(0, 0, 0, 0.35)
corner_radius_top_left = 200
corner_radius_top_right = 200
corner_radius_bottom_right = 200
corner_radius_bottom_left = 200
corner_detail = 16

[sub_resource type="StyleBoxFlat" id="stick_knob"]
bg_color = Color(1, 1, 1, 1)
corner_radius_top_left = 100
corner_radius_top_right = 100
corner_radius_bottom_right = 100
corner_radius_bottom_left = 100
corner_detail = 16

[sub_resource type="StyleBoxFlat" id="button_up"]
bg_color = Color(0, 0, 0, 0.45)
corner_radius_top_left = 100
corner_radius_top_right = 100
corner_radius_bottom_right = 100
corner_radius_bottom_left = 100
corner_detail = 16

[sub_resource type="StyleBoxFlat" id="button_down"]
bg_color = Color(0, 0, 0, 0.7)
corner_radius_top_left = 100
corner_radius_top_right = 100
corner_radius_bottom_right = 100
corner_radius_bottom_left = 100
corner_detail = 16

[node name="Level" type="Node3D"]

[node name="Ground" type="StaticBody3D" parent="."]
metadata/_edit_lock_ = true

[node name="Main" type="MeshInstance3D" parent="Ground"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.5, 0)
mesh = SubResource("ground")
surface_material_override/0 = SubResource("grass")

[node name="Collision" type="CollisionShape3D" parent="Ground"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.5, 0)
shape = SubResource("solid")

[node name="Player" parent="." instance=ExtResource("1")]

[node name="Sun" type="DirectionalLight3D" parent="."]
transform = Transform3D(0.7431448, 0.5125838, -0.4301089, 0, 0.64278764, 0.76604444, 0.6691306, -0.56928194, 0.4776843, -6, 8, 5)
light_color = Color(1, 0.94509804, 0.8392157, 1)
shadow_enabled = true
directional_shadow_max_distance = 60.0

[node name="Sky" type="WorldEnvironment" parent="."]
environment = SubResource("sky")

[node name="Screen" type="CanvasLayer" parent="."]

[node name="Touch controls" type="Control" parent="Screen"]
layout_mode = 3
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0
mouse_filter = 2
script = ExtResource("2")
metadata/_edit_lock_ = true

[node name="Stick" type="VirtualJoystick" parent="Screen/Touch controls"]
layout_mode = 1
anchors_preset = 2
anchor_top = 1.0
anchor_bottom = 1.0
offset_left = 16.0
offset_top = -246.0
offset_right = 246.0
offset_bottom = -16.0
grow_vertical = 0
theme_override_styles/normal_joystick = SubResource("stick_ring")
theme_override_styles/normal_tip = SubResource("stick_knob")
theme_override_styles/pressed_joystick = SubResource("stick_ring")
theme_override_styles/pressed_tip = SubResource("stick_knob")
joystick_mode = 1
joystick_size = 170.0
tip_size = 76.0
action_left = &"left"
action_right = &"right"
action_up = &"forward"
action_down = &"back"

[node name="Jump" type="Button" parent="Screen/Touch controls"]
layout_mode = 1
anchors_preset = 3
anchor_left = 1.0
anchor_top = 1.0
anchor_right = 1.0
anchor_bottom = 1.0
offset_left = -154.0
offset_top = -164.0
offset_right = -34.0
offset_bottom = -44.0
grow_horizontal = 0
grow_vertical = 0
focus_mode = 0
theme_override_font_sizes/font_size = 26
theme_override_styles/normal = SubResource("button_up")
theme_override_styles/hover = SubResource("button_up")
theme_override_styles/pressed = SubResource("button_down")
text = "Jump"
script = ExtResource("4")

[node name="Coin counter" type="Label" parent="Screen" groups=["coins"]]
offset_left = 28.0
offset_top = 20.0
offset_right = 248.0
offset_bottom = 72.0
theme_override_font_sizes/font_size = 34
theme_override_colors/font_outline_color = Color(0.10980392, 0.22745098, 0.28235295, 1)
theme_override_constants/outline_size = 10
text = "Coins: 0"
script = ExtResource("3")

[node name="Win message" type="Label" parent="Screen" groups=["win"]]
visible = false
anchors_preset = 8
anchor_left = 0.5
anchor_top = 0.5
anchor_right = 0.5
anchor_bottom = 0.5
offset_left = -260.0
offset_top = -210.0
offset_right = 260.0
offset_bottom = -110.0
theme_override_font_sizes/font_size = 72
theme_override_colors/font_outline_color = Color(0.10980392, 0.22745098, 0.28235295, 1)
theme_override_constants/outline_size = 16
text = "You made it!"
horizontal_alignment = 1
vertical_alignment = 1
"""
