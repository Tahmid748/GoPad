@tool
extends RefCounted
## Everything around a reshaped object: collision, saving for reuse and exporting.


## The object's collision, if it has exactly one that belongs to this level.
static func only_collider(n: Node, root: Node) -> CollisionShape3D:
	var all := n.find_children("*", "CollisionShape3D", true, false)
	return all[0] if all.size() == 1 and all[0].owner == root and all[0].shape else null


## The parts that collision stands for. A tree's collision covers its trunk, so its leaves don't
## count.
static func solid_parts(c: CollisionShape3D, meshes: Array) -> Array:
	if c == null:
		return []
	var room := c.shape.get_debug_mesh().get_aabb()
	room = room.grow(room.get_longest_axis_size() * .02)
	var inv := c.global_transform.affine_inverse()
	var is_covered := func(m):
		return room.has_point(inv * m.global_transform * m.mesh.get_aabb().get_center())
	return meshes.filter(is_covered)


## Things that stay put get their exact shape, holes and all. Things that move need a simple one
## without dents. Null if it is too thin.
static func solid(c: CollisionShape3D, meshes: Array) -> Shape3D:
	var tris := PackedVector3Array()
	var inv := c.global_transform.affine_inverse()
	for m: MeshInstance3D in meshes:
		tris.append_array(inv * m.global_transform * m.mesh.get_faces())
	if tris.is_empty():
		return null
	if c.get_parent() is StaticBody3D:
		var exact := ConcavePolygonShape3D.new()
		exact.set_faces(tris)
		return exact
	var box := AABB(tris[0], Vector3.ZERO)
	var once := {}
	for p in tris:
		box = box.expand(p)
		once[p] = true
	if box.get_shortest_axis_size() < .001:
		return null
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array(once.keys())
	return hull


static func free_name(dir: String, n: Node, ext: String) -> String:
	var base := dir.path_join(String(n.name).to_snake_case().validate_filename())
	var f := base + ext
	var i := 2
	while FileAccess.file_exists(f):
		f = "%s_%d%s" % [base, i, ext]
		i += 1
	return f


## A copy that stands on its own: at the middle of nowhere, sharing nothing with the level.
static func loose(n: Node3D) -> Node3D:
	var d: Node3D = n.duplicate()
	d.position = Vector3.ZERO
	d.scene_file_path = ""
	for c in d.find_children("*", "", true, false):
		c.owner = d
		if (
			c is MeshInstance3D
			and c.mesh
			and (c.mesh.resource_path == "" or "::" in c.mesh.resource_path)
		):
			c.mesh = c.mesh.duplicate()
		if c is CollisionShape3D and c.shape:
			c.shape = c.shape.duplicate()
	if d is MeshInstance3D and d.mesh:
		d.mesh = d.mesh.duplicate()
	return d


## Puts the object in the Add menu. Returns the file, or "" if it couldn't be saved.
static func save_object(n: Node3D) -> String:
	DirAccess.make_dir_recursive_absolute("res://objects")
	var f := free_name("res://objects", n, ".tscn")
	var d := loose(n)
	preload("res://addons/gopad/modeler/paint/paint_texture.gd").own(d)
	var p := PackedScene.new()
	var bad := p.pack(d)
	if bad == OK:
		bad = ResourceSaver.save(p, f)
	d.free()
	if bad != OK:
		return ""
	EditorInterface.get_resource_filesystem().update_file(f)
	return f


## For other 3D apps. The folder is hidden from Godot, so exports don't come back as new files in
## the project.
static func export_glb(n: Node3D) -> String:
	DirAccess.make_dir_recursive_absolute("res://exports")
	if not FileAccess.file_exists("res://exports/.gdignore"):
		FileAccess.open("res://exports/.gdignore", FileAccess.WRITE).close()
	var f := free_name("res://exports", n, ".glb")
	var d := loose(n)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var bad := doc.append_from_scene(d, st)
	if bad == OK:
		bad = doc.write_to_filesystem(st, f)
	d.free()
	return f if bad == OK else ""
