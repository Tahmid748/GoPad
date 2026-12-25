@tool
extends RefCounted
# One painted picture: the pixels, the texture that shows them, and its file in res://textures.
# Every visit to Paint makes a new one, so copies of an object and other levels keep their own look.
# The file gets its pixels when the scene is saved. Files nothing uses any more are cleared away then.

const DIR := "res://textures"
const KEY := "gopad_paint"  # on a painted material: how its texture was laid out
static var all: Array[WeakRef] = []
static var ours := {}  # files that may be cleared away once nothing uses them
static var watching := false

var img: Image
var tex: ImageTexture
var fine := true  # smooth from far away. Off for sharp pixels
var dirty := false
var mips := false
var turns := 0  # counts undo and redo


static func create(from: Image, title: String, smooth: bool) -> RefCounted:
	var s := new()
	s.img = from
	s.fine = smooth
	s.tex = ImageTexture.create_from_image(from)
	DirAccess.make_dir_recursive_absolute(DIR)
	var base := DIR.path_join(title.to_snake_case().validate_filename() + "_paint")
	var f := base + ".res"
	var i := 2
	while ResourceLoader.exists(f) or FileAccess.file_exists(f):
		f = "%s_%d.res" % [base, i]
		i += 1
	s.tex.set_meta(KEY, true)
	s.tex.take_over_path(f)
	all.append(weakref(s))
	s.write()
	return s


# sends the pixels to the screen
func show() -> void:
	if mips:
		tex.set_image(img)
		mips = false
	else:
		tex.update(img)
	dirty = true


func write() -> void:
	if fine:
		var m := Image.new()
		m.copy_from(img)
		m.generate_mipmaps()
		tex.set_image(m)
		mips = true
	ours[tex.resource_path] = true
	var fresh := not FileAccess.file_exists(tex.resource_path)
	if ResourceSaver.save(tex, tex.resource_path, ResourceSaver.FLAG_COMPRESS) == OK:
		dirty = false
	if fresh and Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().update_file(tex.resource_path)


# Undo and redo. Each part is [where, before, after], squeezed.
static func squeeze(i: Image) -> PackedByteArray:
	return i.get_data().compress(FileAccess.COMPRESSION_ZSTD)


func patch(parts: Array, which: int) -> void:
	for p: Array in parts:
		var r: Rect2i = p[0]
		var d: PackedByteArray = p[which].decompress(r.get_area() * 4, FileAccess.COMPRESSION_ZSTD)
		img.blit_rect(
			Image.create_from_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, d),
			Rect2i(Vector2i.ZERO, r.size),
			r.position
		)
	turns += 1
	show()


static func of(t: Texture2D) -> RefCounted:
	for w in all:
		var s: Variant = w.get_ref()
		if s and s.tex == t:
			return s
	return null


# The pixels of any texture, ready to read and paint on.
static func pixels(t: Texture2D) -> Image:
	if t == null:
		return null
	var s := of(t)
	var i: Image = s.img if s else t.get_image()
	if i == null or i.is_empty():
		return null
	i = i.duplicate()
	if i.is_compressed() and i.decompress() != OK:
		return null
	i.clear_mipmaps()
	i.convert(Image.FORMAT_RGBA8)
	return i


# ---- Files ----
static func materials(n: MeshInstance3D) -> Array:
	var out := [n.material_override] if n.material_override else []
	if n.mesh:
		for i in n.mesh.get_surface_count():
			out.append_array([n.get_surface_override_material(i), n.mesh.surface_get_material(i)])
	return out.filter(func(m): return m is BaseMaterial3D and m.has_meta(KEY))


# everything painted in a scene
static func textures(root: Node) -> Dictionary:
	var out := {}
	var list := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		list.append(root)
	for n: MeshInstance3D in list:
		for m: BaseMaterial3D in materials(n):
			for t: Variant in [m.albedo_texture] + m.get_meta(KEY).get("bases", []):
				if t is ImageTexture:
					out[t] = true
	return out


# makes the files match what you see
static func flush(root: Node) -> void:
	for t: ImageTexture in textures(root):
		var s := of(t)
		if s and (s.dirty or not FileAccess.file_exists(t.resource_path)):
			s.write()
		elif (
			s == null
			and t.resource_path.begins_with(DIR)
			and not FileAccess.file_exists(t.resource_path)
		):
			DirAccess.make_dir_recursive_absolute(DIR)
			ResourceSaver.save(t, t.resource_path, ResourceSaver.FLAG_COMPRESS)


# Gives a loose copy of an object files of its own.
static func own(root: Node) -> void:
	var swapped := {}
	var made := {}
	for t: ImageTexture in textures(root):
		var i := pixels(t)
		if i:
			swapped[t] = (
				create(
					i,
					String(root.name),
					t.get_image().has_mipmaps() if of(t) == null else of(t).fine
				)
				. tex
			)
	if swapped.is_empty():
		return
	var mine := func(m: Material) -> Material:
		if not m is BaseMaterial3D or not m.has_meta(KEY):
			return m
		if not made.has(m):
			var d: BaseMaterial3D = m.duplicate()
			var k: Dictionary = m.get_meta(KEY).duplicate()
			d.albedo_texture = swapped.get(m.albedo_texture, m.albedo_texture)
			if k.has("bases"):
				k.bases = k.bases.map(func(b): return swapped.get(b, b))
			d.set_meta(KEY, k)
			made[m] = d
		return made[m]
	var list := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		list.append(root)
	for n: MeshInstance3D in list:
		if n.mesh == null or materials(n).is_empty():
			continue
		n.material_override = mine.call(n.material_override)
		n.mesh = n.mesh.duplicate()
		for i in n.mesh.get_surface_count():
			n.set_surface_override_material(i, mine.call(n.get_surface_override_material(i)))
			if n.mesh is ArrayMesh:
				n.mesh.surface_set_material(i, mine.call(n.mesh.surface_get_material(i)))


static func watch(plugin: EditorPlugin) -> void:
	if watching:
		return
	watching = true
	plugin.scene_saved.connect(func(_f): saved())
	plugin.scene_changed.connect(func(_r): tidy.call_deferred())


static func saved() -> void:
	for r in EditorInterface.get_open_scene_roots():
		if r:
			flush(r)
	tidy.call_deferred()


# never touch a picture the user brought in
static func made_here(f: String) -> bool:
	if not f.begins_with(DIR) or f.get_extension() != "res":
		return false
	var t := load(f) as ImageTexture
	return t != null and t.has_meta(KEY)


# Deletes our own files that no scene uses, on disk or open right now.
static func tidy() -> void:
	all = all.filter(func(w): return w.get_ref() != null)
	for f in ours.keys():
		if not FileAccess.file_exists(f):
			ours.erase(f)
	if ours.is_empty():
		return
	var Files := preload("res://addons/gopad/file_system/file_operations.gd")
	var kept := {}
	for r in EditorInterface.get_open_scene_roots():
		if r:
			for t: Texture2D in textures(r):
				kept[t.resource_path] = true
	var left := ours.keys().filter(func(f): return not kept.has(f))
	if left.is_empty():
		return
	var used: Array = Files.all_files()
	for f: String in used:
		if f.get_extension() in ["tscn", "scn", "tres", "res"]:
			for d in Files.needs(f):
				kept[d] = true
		elif f.get_extension() == "gd":
			var t := FileAccess.get_file_as_string(f)
			for x: String in left:
				if x in t:
					kept[x] = true
	for f: String in left:
		if kept.has(f) or not made_here(f):
			continue
		DirAccess.remove_absolute(f)
		ours.erase(f)
		EditorInterface.get_resource_filesystem().update_file(f)
