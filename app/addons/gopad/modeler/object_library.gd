@tool
extends "res://addons/gopad/file_system/file_browser.gd"
## Creates reusable objects. Each is a normal scene in res://objects, listed under Add > Ready-made.

const Share := preload("res://addons/gopad/modeler/mesh_export.gd")
const Solid := preload("res://addons/gopad/modeler/collision_builder.gd")
const SHAPES := ["Cube", "Ball", "Cylinder", "Cone", "Wedge", "Donut", "Pill", "Tile"]
const DIR := "res://objects"


## Few faces, so they stay easy to reshape.
static func mesh(shape: String) -> Mesh:
	var m: Mesh
	match shape:
		"Ball":
			m = SphereMesh.new()
			m.radial_segments = 16
			m.rings = 8
		"Cylinder":
			m = CylinderMesh.new()
			m.height = 1
			m.radial_segments = 16
			m.rings = 0
		"Cone":
			m = CylinderMesh.new()
			m.height = 1
			m.top_radius = 0
			m.radial_segments = 16
			m.rings = 0
		"Wedge":
			m = PrismMesh.new()
			m.left_to_right = 0
		"Donut":
			m = TorusMesh.new()
			m.inner_radius = .25
			m.outer_radius = .5
			m.rings = 16
			m.ring_segments = 8
		"Pill":
			m = CapsuleMesh.new()
			m.radius = .3
			m.height = 1.2
			m.radial_segments = 16
			m.rings = 4
		"Tile":
			m = BoxMesh.new()
			m.size = Vector3(1, .1, 1)
		_:
			m = BoxMesh.new()
	return m


static func part(shape: String) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name = shape
	n.mesh = mesh(shape)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("cfc8bb")
	mat.metallic_specular = .1
	n.mesh.surface_set_material(0, mat)
	n.position.y = n.mesh.get_aabb().size.y / 2
	return n


## A new object with one shape in it. Returns its file, or "".
static func create(shape: String) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f: String = Ops.free_path(DIR, "my_object", ".tscn")
	var r := StaticBody3D.new()
	r.name = f.get_file().get_basename().capitalize().validate_node_name()
	var p := part(shape)
	r.add_child(p)
	p.owner = r
	var s := PackedScene.new()
	var good := s.pack(r) == OK and ResourceSaver.save(s, f) == OK
	r.free()
	if good:
		EditorInterface.get_resource_filesystem().update_file(f)
	return f if good else ""


## One solid outline around everything, so the player can stand on it. The object's own extra bodies
## are left alone.
static func make_solid(r: Node3D) -> void:
	if not r is CollisionObject3D:
		return
	var all := r.get_children().filter(func(c): return c is CollisionShape3D)
	# The person picked a kind: make it again, in case parts were added.
	if all.any(func(c): return c.has_meta(Solid.KIND)):
		var kind: String = Solid.kind_of(all)
		if kind in ["", Solid.OWN]:
			return
		var got: Array = Solid.build(
			kind.trim_suffix("+"), kind.ends_with("+"), r, r.global_transform
		)
		if got.is_empty():
			return
		for c in all:
			r.remove_child(c)
			c.queue_free()
		for s in got:
			var c: Node = Solid.node_for(s, kind)
			r.add_child(c, true)
			c.owner = r
		return
	if all.size() > 1:
		return
	var is_shown := func(m): return m.mesh and m.visible
	var meshes := r.find_children("*", "MeshInstance3D", true, false).filter(is_shown)
	if meshes.is_empty():
		return
	var c: CollisionShape3D = all[0] if all else CollisionShape3D.new()
	if all.is_empty():
		c.name = "Collision"
		r.add_child(c)
		c.owner = r
	var s := Share.solid(c, meshes)
	if s:
		c.shape = s
	elif all.is_empty():
		c.free()


func home() -> void:
	var v := VBoxContainer.new()
	var cols := columns()
	v.add_child(UI.label("  Start with", 15, UI.SUB, true))
	var g := GridContainer.new()
	g.columns = cols
	g.set_meta("cell", true)
	v.add_child(g)
	for s in SHAPES:
		g.add_child(shell.tile(s, shell.shape_picture(s), shell.start_making.bind(s)))
	var is_object_scene := func(f):
		return (
			f.get_extension() == "tscn" and ClassDB.is_parent_class(Ops.scene_kind(f)[0], "Node3D")
		)
	var mine := Ops.files(DIR).filter(is_object_scene)
	if mine:
		v.add_child(UI.label("  Or change one you have", 15, UI.SUB, true))
		var h := GridContainer.new()
		h.columns = cols
		h.set_meta("cell", true)
		v.add_child(h)
		for f in mine:
			h.add_child(shell.tile(Ops.title(f), shell.picture(f), shell.edit_made.bind(f)))
	page("Make a 3D object", Callable(), [], UI.scroll(v))


func save_page(after: Callable) -> void:
	var on_save := func(n):
		var e: String = shell.save_made(n)
		if e == "":
			after.call()
		return e
	ask(
		"Save to Ready-made",
		"" if shell.made_new else String(shell.root().name),
		"Save",
		Callable(),
		on_save
	)


func save_or_ask(after: Callable) -> void:
	if shell.made_new:
		save_page(after)
		return
	shell.save_made(String(shell.root().name))
	after.call()


func leave_page(after: Callable) -> void:
	var v := VBoxContainer.new()
	var l := UI.label(
		(
			"This object isn't saved yet."
			if shell.made_new
			else "You changed %s since you last saved it." % shell.root().name
		),
		16,
		UI.SUB
	)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	v.add_child(line("Save to Ready-made", "keep", save_or_ask.bind(after), "main"))
	var on_trash := func():
		shell.drop_made()
		after.call()
	v.add_child(
		line(
			"Throw this object away" if shell.made_new else "Leave without saving",
			"trash",
			on_trash
		)
	)
	v.add_child(line("Keep editing", "back", shell.sheet.hide))
	page("Save before you leave?", Callable(), [], v)
