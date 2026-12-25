@tool
extends RefCounted
# Makes collision from what you see. The same choices as Godot's Mesh > Create Collision Shape, and it works on whole objects too.

# on a shape: which kind made it, "+" at the end for one for each part, or OWN
const KIND := "gopad_solid"
const FROM := "gopad_from"  # on a shape in a shared body: the part it was made for
const OWN := "own"  # the person changed it by hand, so nothing else may
const MANY := 300000  # points; splitting more than this takes too long


# ---- What goes where ----
# can this level change it?
static func theirs(n: Node, root: Node) -> bool:
	return n == root or n.owner == root


# What is seen in n, except parts that already have a body of their own.
static func parts(n: Node3D) -> Array:
	var out := []
	var todo: Array[Node] = [n]
	while todo:
		var x: Node = todo.pop_back()
		if x != n and x is CollisionObject3D or x is Node3D and not x.visible:
			continue
		if x is MeshInstance3D and x.mesh and not x.mesh.get_faces().is_empty():
			out.append(x)
		todo.append_array(x.get_children())
	return out


static func shapes_in(b: Node) -> Array:
	var keep := func(c): return c is CollisionShape3D or c is CollisionPolygon3D
	return b.get_children().filter(keep) if b else []


# The body this belongs to: itself, the one around it, or one made for it earlier. Null if there is none.
static func body_of(n: Node3D, root: Node) -> CollisionObject3D:
	var up: Node = n
	while up and up != root.get_parent():
		if up is CollisionObject3D:
			return up
		up = up.get_parent()
	for c in n.get_children():
		if c is StaticBody3D or c is Area3D:
			if c.owner == root and c.scene_file_path == "" and parts(c).is_empty():
				return c
	return null


static func made_body(b: Node, n: Node) -> bool:
	var matches := func(c): return c is CollisionShape3D or c is CollisionPolygon3D
	return (
		b != null
		and b.get_parent() == n
		and b.get_script() == null
		and b.get_children().all(matches)
	)


# The shapes that stand for n. In a body with other parts, only the ones made for n.
static func shapes_of(n: Node3D, b: CollisionObject3D) -> Array:
	if b == null:
		return []
	var all := shapes_in(b)
	if b == n or b.get_parent() == n:
		return all
	var mine := parts(n)
	if parts(b).all(func(m): return m in mine):
		return all
	var path := str(b.get_path_to(n))
	return all.filter(func(s): return s.get_meta(FROM, "") == path)


# "" if they don't agree
static func kind_of(all: Array) -> String:
	if all.is_empty():
		return ""
	var k: String = all[0].get_meta(KIND, "")
	return k if all.all(func(s): return s.get_meta(KIND, "") == k) else ""


static func why_not(n: Node3D, root: Node) -> String:
	if not theirs(n, root):
		return "%s is part of another scene. Open that one to change it" % n.name
	var b := body_of(n, root)
	if b and shapes_of(n, b).any(func(s): return s.owner != root):
		return "%s gets its collision from its own scene. Open that one to change it" % b.name
	if parts(n).is_empty():
		return (
			"Everything in %s has its own collision already. Pick one of them" % n.name
			if n.find_children("*", "CollisionObject3D", true, false)
			else "There is no shape here to make solid"
		)
	return ""


# ---- Making the shapes ----
static func turned(t: Transform3D) -> Transform3D:
	return Transform3D(Basis(t.basis.get_rotation_quaternion()), t.origin)


# Shapes for n, placed inside base (where the body is in the level). Each is [shape, transform].
static func build(kind: String, each: bool, n: Node3D, base: Transform3D) -> Array:
	var meshes := parts(n)
	var out := []
	var inv := base.affine_inverse()
	var groups: Array = (
		meshes.map(func(m): return [m, [m]]) if each or meshes.size() == 1 else [[n, meshes]]
	)
	for g in groups:
		var t := turned(inv * g[0].global_transform)
		var to := (base * t).affine_inverse()
		var tris := PackedVector3Array()
		for m: MeshInstance3D in g[1]:
			tris.append_array(to * m.global_transform * m.mesh.get_faces())
		for s in make(kind, tris):
			out.append([s[0], t * s[1]])
	return out


static func box_of(a: PackedVector3Array) -> AABB:
	var b := AABB(a[0], Vector3.ZERO)
	for p in a:
		b = b.expand(p)
	return b


static func make(kind: String, tris: PackedVector3Array) -> Array:
	if tris.size() < 3:
		return []
	var b := box_of(tris)
	var s := b.size.max(Vector3.ONE * .02)
	var at := Transform3D(Basis(), b.get_center())
	var here := Transform3D()
	match kind:
		"Box":
			var o := BoxShape3D.new()
			o.size = s
			return [[o, at]]
		"Ball":
			var o := SphereShape3D.new()
			o.radius = s[s.max_axis_index()] / 2
			return [[o, at]]
		"Capsule":
			var a := Vector3.AXIS_Y if s.y >= s[s.max_axis_index()] * .95 else s.max_axis_index()
			var o := CapsuleShape3D.new()
			var r := maxf(s[(a + 1) % 3], s[(a + 2) % 3]) / 2
			o.height = maxf(s[a], r * 2)
			o.radius = r
			return [[o, at * lie(a)]]
		# stands along the side that differs from the other two
		"Cylinder":
			var a := Vector3.AXIS_Y
			var off := func(i): return absf(s[(i + 1) % 3] - s[(i + 2) % 3])
			for i in [Vector3.AXIS_X, Vector3.AXIS_Z]:
				if off.call(i) < off.call(a) - s.length() * .05:
					a = i
			var o := CylinderShape3D.new()
			o.height = s[a]
			o.radius = maxf(s[(a + 1) % 3], s[(a + 2) % 3]) / 2
			return [[o, at * lie(a)]]
		"Exact":
			var o := ConcavePolygonShape3D.new()
			o.set_faces(tris)
			return [[o, here]]
		"Wrapped", "Simple wrap":
			if b.get_shortest_axis_size() < .001:
				return []
			var o: ConvexPolygonShape3D = mesh_of(tris).create_convex_shape(
				true, kind == "Simple wrap"
			)
			return [[o, here]] if o and o.points.size() > 3 else []
		"Pieces":
			if b.get_shortest_axis_size() < .001:
				return []
			var m := MeshInstance3D.new()
			m.mesh = mesh_of(tris)
			var how := MeshConvexDecompositionSettings.new()
			how.max_convex_hulls = 32
			how.max_concavity = .001
			m.create_multiple_convex_collisions(how)
			var out := []
			for c in m.find_children("*", "CollisionShape3D", true, false):
				out.append([c.shape, here])
			m.free()
			return out
	return []


static func lie(axis: int) -> Transform3D:
	return Transform3D(
		(
			Basis(Vector3.BACK, PI / 2)
			if axis == Vector3.AXIS_X
			else Basis(Vector3.RIGHT, PI / 2) if axis == Vector3.AXIS_Z else Basis()
		),
		Vector3.ZERO
	)


static func mesh_of(tris: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in tris:
		st.add_vertex(p)
	st.index()
	return st.commit()


static func node_for(s: Array, kind: String, from := "") -> CollisionShape3D:
	var c := CollisionShape3D.new()
	c.name = "Collision"
	c.shape = s[0]
	c.transform = s[1]
	c.set_meta(KIND, kind)
	if from != "":
		c.set_meta(FROM, from)
	return c


# ---- When the object changes later ----
# The new shape and place of a single shape, or {} to leave it alone. meshes: the parts it stands for.
static func again(c: CollisionShape3D, meshes: Array) -> Dictionary:
	var kind: String = c.get_meta(KIND, "")
	var b := c.get_parent() as Node3D
	if kind in ["", OWN] or kind.ends_with("+") or b == null or meshes.is_empty():
		return {}
	var t := turned(
		(
			b.global_transform.affine_inverse()
			* (meshes[0] if meshes.size() == 1 else b).global_transform
		)
	)
	var to := (b.global_transform * t).affine_inverse()
	var tris := PackedVector3Array()
	for m: MeshInstance3D in meshes:
		tris.append_array(to * m.global_transform * m.mesh.get_faces())
	var got := make(kind, tris)
	return {"shape": got[0][0], "transform": t * got[0][1]} if got.size() == 1 else {}
