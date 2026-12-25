@tool
extends RefCounted
## Moves, copies and deletes project files while keeping references to them intact.

const TEXT := ["tscn", "tres", "gd", "cfg", "json", "import", "gdshader", "gdshaderinc"]
const SIDE := [".uid", ".import"]  # Godot's helper files, which travel with the real one


static func hidden(path: String) -> bool:
	var n := path.get_file()
	return (
		n.begins_with(".")
		or (
			path
			in [
				"res://addons",
				"res://tests",
				"res://tools",
				"res://project.godot",
				"res://export_presets.cfg"
			]
		)
		or n.get_extension() in ["uid", "import", "tmp"]
	)


static func folders(dir: String) -> Array:
	return (
		Array(DirAccess.get_directories_at(dir))
		. map(func(d): return dir.path_join(d))
		. filter(func(p): return not hidden(p))
	)


static func files(dir: String) -> Array:
	return (
		Array(DirAccess.get_files_at(dir))
		. map(func(f): return dir.path_join(f))
		. filter(func(p): return not hidden(p))
	)


static func all_folders(dir := "res://") -> Array:
	var out := []
	for d in folders(dir):
		out.append(d)
		out.append_array(all_folders(d))
	return out


static func all_files(dir := "res://") -> Array:
	var out := files(dir)
	for d in folders(dir):
		out.append_array(all_files(d))
	return out


static func exists(p: String) -> bool:
	return FileAccess.file_exists(p) or DirAccess.dir_exists_absolute(p)


static func clean(name: String) -> String:
	return name.strip_edges().validate_filename().to_snake_case().lstrip(".")


static func free_path(dir: String, name: String, ext := "") -> String:
	var p := dir.path_join(name + ext)
	var i := 2
	while exists(p):
		p = dir.path_join("%s_%d%s" % [name, i, ext])
		i += 1
	return p


static func title(p: String) -> String:
	return "Project" if p == "res://" else nice(p.get_file().get_basename())


static func nice(name: String) -> String:
	var fix_case := func(w): return w.to_upper() if w.to_lower() in ["2d", "3d", "ui"] else w
	return " ".join(Array(name.capitalize().split(" ")).map(fix_case))


static func inside(p: String, dir: String) -> bool:
	return p == dir or p.begins_with(dir.trim_suffix("/") + "/")


static func main_scene() -> String:
	var m: String = ProjectSettings.get_setting("application/run/main_scene", "")
	return ResourceUID.ensure_path(m) if m != "" else ""


## What kind of scene this is, without running it: [root type, has its own light or sky].
static func scene_kind(p: String) -> Array:
	var s := load(p) as PackedScene
	if s == null:
		return ["", false]
	var st := s.get_state()
	var level := false
	for i in st.get_node_count():
		if st.get_node_type(i) in ["DirectionalLight3D", "WorldEnvironment"]:
			level = true
	var t := String(st.get_node_type(0)) if st.get_node_count() else ""
	if t == "" and st.get_node_count() and st.get_node_instance(0):
		t = String(st.get_node_instance(0).get_state().get_node_type(0))
	return [t, level]


static func is_3d(p: String) -> bool:
	return ClassDB.is_parent_class(scene_kind(p)[0], "Node3D")


## Files this one uses directly.
static func needs(p: String) -> Array:
	var to_path := func(d):
		return (
			ResourceUID.ensure_path(d.get_slice("::", 0))
			if (
				d.begins_with("uid://")
				and ResourceUID.has_id(ResourceUID.text_to_id(d.get_slice("::", 0)))
			)
			else d.get_slice("::", 2) if "::" in d else d
		)
	return Array(ResourceLoader.get_dependencies(p)).map(to_path)


## Does scene p use the other one, at any depth.
static func contains(p: String, other: String, seen := {}) -> bool:
	if p == other:
		return true
	if seen.has(p):
		return false
	seen[p] = true
	for d in needs(p):
		if d.get_extension() in ["tscn", "scn"] and contains(d, other, seen):
			return true
	return false


## Files outside this list that need something in it.
static func users(gone: Array) -> Array:
	var out := []
	for f in all_files():
		if gone.any(func(g): return inside(f, g)):
			continue
		var hit: bool = needs(f).any(func(d): return gone.any(func(g): return inside(d, g)))
		if not hit and f.get_extension() == "gd":
			var t := FileAccess.get_file_as_string(f)
			hit = gone.any(func(g): return '"' + g in t or "'" + g in t)
		if hit:
			out.append(f)
	return out


## Close these scenes in the editor. Returns the ones that were open.
static func close(paths: Array) -> Array:
	var is_affected := func(p): return paths.any(func(g): return inside(p, g))
	var open := Array(EditorInterface.get_open_scenes()).filter(is_affected)
	for p in open:
		EditorInterface.open_scene_from_path(p)
		EditorInterface.close_scene()
	return open


## Move or rename files and folders. moves: {old path: new path}. Returns what went wrong, or "".
static func move(moves: Dictionary) -> String:
	for a in moves:
		var b: String = moves[a]
		if b != a and inside(b, a):
			return "A folder can't go inside itself"
		if exists(b) and b.to_lower() != a.to_lower():
			return "%s already exists there" % b.get_file().get_basename().capitalize()
	var combine := func(d, v):
		d[v] = 1
		return d
	if moves.values().size() != Dictionary(moves.values().reduce(combine, {})).size():
		return "Two of these have the same name"
	EditorInterface.save_all_scenes()
	var r := EditorInterface.get_edited_scene_root()
	var here := r.scene_file_path if r else ""
	var map := {}
	for a in moves:
		if DirAccess.dir_exists_absolute(a):
			for f in all_files(a):
				map[f] = moves[a] + f.substr(a.length())
		else:
			map[a] = moves[a]
	var ids := {}
	for a in map:
		ids[a] = ResourceLoader.get_resource_uid(a)
	var was_open := close(moves.keys())
	var done := {}
	var err := ""
	for a in moves:
		if DirAccess.rename_absolute(a, moves[a]) != OK:
			err = "Couldn't move %s" % title(a)
			continue
		done[a] = moves[a]
		for s in SIDE:
			if FileAccess.file_exists(a + s):
				DirAccess.rename_absolute(a + s, moves[a] + s)
	for a in map.keys():
		if not done.keys().any(func(d): return inside(a, d)):
			map.erase(a)
	for a in map:
		if ids[a] != ResourceUID.INVALID_ID and ResourceUID.has_id(ids[a]):
			ResourceUID.set_id(ids[a], map[a])
		if ResourceLoader.has_cached(a):
			var res := ResourceLoader.get_cached_ref(a)
			if res:
				res.take_over_path(map[a])
	var changed := rewrite(map.merged(done))
	for p in EditorInterface.get_open_scenes():
		if p in changed:
			EditorInterface.reload_scene_from_path(p)
	for p in was_open:
		EditorInterface.open_scene_from_path(map.get(p, p))
	if here != "":
		EditorInterface.open_scene_from_path(map.get(here, here))
	scan()
	return err


## Point every file that mentions an old path to the new one.
static func rewrite(map: Dictionary) -> Array:
	var changed := []
	var list := []
	for f in all_files():
		list.append(f)
		if FileAccess.file_exists(f + ".import"):
			list.append(f + ".import")
	for f in list:
		if not f.get_extension() in TEXT:
			continue
		var t := FileAccess.get_file_as_string(f)
		var u := t
		for a in map:
			for q in ['"', "'"]:
				u = u.replace(q + a + q, q + map[a] + q)
		if u == t:
			continue
		var w := FileAccess.open(f, FileAccess.WRITE)
		if w == null:
			continue
		w.store_string(u)
		w.close()
		changed.append(f)
		if f.get_extension() == "gd" and ResourceLoader.has_cached(f):
			var s: GDScript = load(f)
			s.source_code = u
			s.reload(true)
	var dirty := false
	for p in ProjectSettings.get_property_list():
		var v = ProjectSettings.get_setting(p.name) if ProjectSettings.has_setting(p.name) else null
		if v is String and map.has(v.trim_prefix("*")):
			ProjectSettings.set_setting(
				p.name, ("*" if v.begins_with("*") else "") + map[v.trim_prefix("*")]
			)
			dirty = true
	if dirty:
		ProjectSettings.save()
	return changed


static func make_copy(p: String) -> String:
	var to := free_path(
		p.get_base_dir(), p.get_file().get_basename() + "_copy", "." + p.get_extension()
	)
	if DirAccess.copy_absolute(p, to) != OK:
		return ""
	# The copy needs an identity of its own.
	if p.get_extension() in ["tscn", "tres"]:
		var t := FileAccess.get_file_as_string(to)
		var e := t.find("]")
		var re := RegEx.create_from_string(' uid="[^"]*"')
		var w := FileAccess.open(to, FileAccess.WRITE)
		w.store_string(re.sub(t.left(e), "") + t.substr(e))
		w.close()
	scan()
	return to


## A real iPad, iPhone or Android device. It has no recycle bin, and GoPad can't count on a second
## program. Tests switch it on.
static var android := OS.has_feature("android")
static var on_device := OS.has_feature("ios") or android
## The game runs in GoPad itself.
static var play_inside := on_device or "--gopad-inside" in OS.get_cmdline_user_args()


static func throw(p: String) -> Error:
	if not on_device:
		return OS.move_to_trash(p)
	if DirAccess.dir_exists_absolute(p):
		var d := DirAccess.open(p)
		if d == null:
			return FAILED
		d.include_hidden = true
		for f in d.get_files():
			if d.remove(f) != OK:
				return FAILED
		for s in d.get_directories():
			if d.is_link(s):
				d.remove(s)
			elif throw(p.path_join(s)) != OK:
				return FAILED
	return DirAccess.remove_absolute(p)


static func bin_note() -> String:
	return (
		"You can't get it back."
		if on_device
		else "You can get it back from your PC's Recycle Bin." if OS.get_name() == "Windows" else ""
	)


## To the recycle bin where there is one. Returns what went wrong, or "".
static func trash(paths: Array) -> String:
	EditorInterface.save_all_scenes()
	close(paths)
	for p in paths:
		if throw(ProjectSettings.globalize_path(p)) != OK:
			scan()
			return "Couldn't delete %s" % title(p)
		for s in SIDE:
			if FileAccess.file_exists(p + s):
				throw(ProjectSettings.globalize_path(p + s))
	scan()
	return ""


## Makes a folder and those above it. Godot's own way starts at the top of the device, and iOS
## refuses even to look there.
static func make_dirs(d: String) -> bool:
	if DirAccess.dir_exists_absolute(d):
		return true
	var up := d.trim_suffix("/").get_base_dir()
	return up != d and make_dirs(up) and DirAccess.make_dir_absolute(d) == OK


static func scan() -> void:
	var fs := EditorInterface.get_resource_filesystem()
	if not fs.is_scanning():
		fs.scan()


const SCENES := [
	["3D level", "cube", "Ground, sun, sky and a camera"],
	["3D object", "shape3", "Empty, to build something you can reuse"],
	["2D scene", "image", "For 2D games"],
	["UI screen", "screen", "For menus and buttons"]
]


static func new_scene(kind: String, p: String, name: String) -> bool:
	var r: Node
	match kind:
		"3D level":
			r = Node3D.new()
			var ground := StaticBody3D.new()
			ground.name = "Ground"
			r.add_child(ground)
			var m := MeshInstance3D.new()
			m.name = "Main"
			m.mesh = BoxMesh.new()
			m.mesh.size = Vector3(20, 1, 20)
			m.position.y = -.5
			ground.add_child(m)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("7cc24a")
			m.set_surface_override_material(0, mat)
			var c := CollisionShape3D.new()
			c.name = "Collision"
			c.shape = BoxShape3D.new()
			c.shape.size = Vector3(20, 1, 20)
			c.position.y = -.5
			ground.add_child(c)
			var sun := DirectionalLight3D.new()
			sun.name = "Sun"
			sun.rotation_degrees = Vector3(-50, 30, 0)
			sun.position = Vector3(-6, 6, -6)
			sun.shadow_enabled = true
			r.add_child(sun)
			var sky := WorldEnvironment.new()
			sky.name = "Sky"
			var e := Environment.new()
			e.background_mode = Environment.BG_SKY
			e.sky = Sky.new()
			var tint := ProceduralSkyMaterial.new()
			tint.ground_bottom_color = Color("6f8fa8")
			tint.ground_horizon_color = tint.sky_horizon_color
			e.sky.sky_material = tint
			sky.environment = e
			r.add_child(sky)
			var cam := Camera3D.new()
			cam.name = "Camera"
			cam.position = Vector3(0, 6, 12)
			cam.rotation_degrees = Vector3(-25, 0, 0)
			r.add_child(cam)
		"3D object":
			r = Node3D.new()
		"2D scene":
			r = Node2D.new()
		_:
			r = Control.new()
			r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.name = name.validate_node_name()
	for n in r.find_children("*", "", true, false):
		n.owner = r
	var s := PackedScene.new()
	var good := s.pack(r) == OK and ResourceSaver.save(s, p) == OK
	r.free()
	if good:
		EditorInterface.get_resource_filesystem().update_file(p)
	# The first scene is where the game starts.
	if good and main_scene() == "" and kind != "3D object":
		ProjectSettings.set_setting("application/run/main_scene", p)
		ProjectSettings.save()
	return good


static func new_script(p: String, base := "Node") -> void:
	var w := FileAccess.open(p, FileAccess.WRITE)
	w.store_string("extends %s\n\nfunc _ready():\n\tpass\n\nfunc _process(delta):\n\tpass\n" % base)
	w.close()
	EditorInterface.get_resource_filesystem().update_file(p)
