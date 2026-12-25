@tool
extends RefCounted
# An editable 3D shape: points, and faces that can have any number of corners.
# It is stored as plain data on a normal ArrayMesh, so projects open in Godot without GoPad.
# Faces list their corners clockwise seen from outside, like Godot. No interface code here.

const KEY := "gopad_model"
const VERSION := 1
const MANY := 2000  # above this many faces, editing may feel slow

var points := PackedVector3Array()
var faces: Array[PackedInt32Array] = []
var uvs: Array[PackedVector2Array] = []  # one per corner, matching faces
var mats := PackedInt32Array()  # one per face: its place in materials
var materials: Array[Material] = []  # may hold null

# ---- Reading a mesh ----


# Why this mesh can't be reshaped, or "" if it can.
static func why_not(m: Mesh) -> String:
	if m == null or m.get_surface_count() == 0:
		return "There is no shape here to change"
	if m.has_meta(KEY):
		var d: Variant = m.get_meta(KEY)
		return (
			"This shape was made with a newer GoPad Engine"
			if d is Dictionary and d.get("version") is int and d.version > VERSION
			else ""
		)
	if m is ArrayMesh:
		if m.get_blend_shape_count() > 0:
			return "Animated shapes can't be reshaped"
		for i in m.get_surface_count():
			if m.surface_get_format(i) & Mesh.ARRAY_FORMAT_BONES:
				return "Animated shapes can't be reshaped"
			if m.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
				return "Lines and dots can't be reshaped"
	elif m is PrimitiveMesh and m.get_mesh_arrays().is_empty():
		return "There is no shape here to change"
	return ""


# The shape of an object, with the materials you see on it. Null if why_not() gives a reason.
static func from_node(n: MeshInstance3D) -> RefCounted:
	if n.skin != null:
		return null
	var look: Array[Material] = []
	if n.mesh:
		for i in n.mesh.get_surface_count():
			look.append(n.get_active_material(i))
	return from_mesh(n.mesh, look)


# Vertex colors and smooth shading are not kept.
static func from_mesh(m: Mesh, look: Array[Material] = []) -> RefCounted:
	if why_not(m) != "":
		return null
	var s := new()
	for i in m.get_surface_count():
		s.materials.append(look[i] if i < look.size() else m.surface_get_material(i))
	if m.has_meta(KEY) and s.read(m.get_meta(KEY)):
		return s
	s.convert_mesh(m)
	return s if s.faces.size() > 0 else null


func convert_mesh(m: Mesh) -> void:
	points.clear()
	faces.clear()
	uvs.clear()
	mats.clear()
	var near := maxf(m.get_aabb().get_longest_axis_size() * .00001, .0000001)
	var exact := {}
	var cells := {}
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv := (
			PackedVector2Array() if a[Mesh.ARRAY_TEX_UV] == null else a[Mesh.ARRAY_TEX_UV]
			as PackedVector2Array
		)
		var ids := (
			(
				PackedInt32Array(range(v.size()))
				if a[Mesh.ARRAY_INDEX] == null
				else a[Mesh.ARRAY_INDEX]
			)
			as PackedInt32Array
		)
		var at := PackedInt32Array()
		for p in v:
			at.append(join(p, near, exact, cells))
		for i in range(0, ids.size() - 2, 3):
			var f := PackedInt32Array([at[ids[i]], at[ids[i + 1]], at[ids[i + 2]]])
			if f[0] == f[1] or f[1] == f[2] or f[0] == f[2] or area_of(f).length() < near * near:
				continue
			var c := PackedVector2Array()
			for k in 3:
				c.append(uv[ids[i + k]] if uv.size() == v.size() else Vector2.ZERO)
			faces.append(f)
			uvs.append(c)
			mats.append(s)
	merge_flat(near)
	drop_middles(near)
	tidy()


# Finds the point already at p, or adds it. Cells are searched with their neighbours, so a match can't fall between two.
func join(p: Vector3, near: float, exact: Dictionary, cells: Dictionary) -> int:
	if exact.has(p):
		return exact[p]
	var c := Vector3i((p / (near * 2)).round())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				for i: int in cells.get(c + Vector3i(x, y, z), []):
					if points[i].distance_to(p) <= near:
						exact[p] = i
						return i
	points.append(p)
	exact[p] = points.size() - 1
	if not cells.has(c):
		cells[c] = []
	cells[c].append(points.size() - 1)
	return points.size() - 1


# Turns neighbouring triangles that lie flat together into one face.
func merge_flat(near: float) -> void:
	var use := edge_uses()
	var normals := PackedVector3Array()
	for i in faces.size():
		normals.append(normal(i))
	var taken := PackedByteArray()
	taken.resize(faces.size())
	var nf: Array[PackedInt32Array] = []
	var nu: Array[PackedVector2Array] = []
	var nm := PackedInt32Array()
	for first in faces.size():
		if taken[first]:
			continue
		taken[first] = 1
		var group := [first]  # edges inside the group, as "from, to"
		var open := {}
		var n := normals[first]
		var base := points[faces[first][0]]
		var g := 0
		while g < group.size():
			var f: int = group[g]
			g += 1
			for k in faces[f].size():
				var a := faces[f][k]
				var kb := (k + 1) % faces[f].size()
				var b := faces[f][kb]
				var there: Array = use.get(Vector2i(b, a), [])
				if there.size() != 1 or use[Vector2i(a, b)].size() != 1:
					continue
				var o: int = there[0]
				if taken[o] and not o in group:
					continue
				if mats[o] != mats[f] or normals[o].dot(n) < .99999:
					continue
				if (
					not uvs[o][faces[o].find(a)].is_equal_approx(uvs[f][k])
					or not uvs[o][faces[o].find(b)].is_equal_approx(uvs[f][kb])
				):
					continue
				var flat := true
				for p in faces[o]:
					if absf((points[p] - base).dot(n)) > near * 4:
						flat = false
				if not flat:
					continue
				if not taken[o]:
					taken[o] = 1
					group.append(o)
				open[Vector2i(a, b)] = true
				open[Vector2i(b, a)] = true
		var ring := outline(group, open)
		# has a hole or touches itself: leave its triangles alone
		if ring.is_empty():
			for f in group:
				nf.append(faces[f])
				nu.append(uvs[f])
				nm.append(mats[f])
		else:
			nf.append(ring[0])
			nu.append(ring[1])
			nm.append(mats[first])
	faces = nf
	uvs = nu
	mats = nm


# The single loop around a group of faces, as [corners, uvs]. Empty if there isn't exactly one.
func outline(group: Array, inside: Dictionary) -> Array:
	var next := {}
	var uv := {}
	for f: int in group:
		for k in faces[f].size():
			var a := faces[f][k]
			var b := faces[f][(k + 1) % faces[f].size()]
			if inside.has(Vector2i(a, b)):
				continue
			if next.has(a):
				return []
			next[a] = b
			uv[a] = uvs[f][k]
	if next.is_empty():
		return []
	var ring := PackedInt32Array()
	var out := PackedVector2Array()
	var start: int = next.keys()[0]
	var at := start
	while true:
		ring.append(at)
		out.append(uv[at])
		if not next.has(next[at]):
			return []
		at = next[at]
		if at == start:
			break
		if ring.size() > next.size():
			return []
	return [ring, out] if ring.size() == next.size() else []


# Removes points that sit in the middle of a straight edge and shape nothing.
func drop_middles(near: float) -> void:
	var users := {}
	for f in faces.size():
		for p in faces[f]:
			if not users.has(p):
				users[p] = []
			users[p].append(f)
	for p: int in users:
		var pair := []
		var ok := true
		for f: int in users[p]:
			var c := faces[f]
			var k := c.find(p)
			var a := c[k - 1] if k > 0 else c[c.size() - 1]
			var b := c[(k + 1) % c.size()]
			if c.size() < 4 or c.count(p) > 1:
				ok = false
				break
			var ends := [mini(a, b), maxi(a, b)]
			if pair.is_empty():
				pair = ends
			if ends != pair:
				ok = false
				break
			var way := points[b] - points[a]
			if (
				way.length() < near
				or (points[p] - points[a]).cross(way.normalized()).length() > near
				or (points[p] - points[a]).dot(points[p] - points[b]) >= 0
			):
				ok = false
				break
			var t := (points[p] - points[a]).length() / way.length()
			if not uvs[f][k].is_equal_approx(uvs[f][c.find(a)].lerp(uvs[f][c.find(b)], t)):
				ok = false
				break
		if not ok:
			continue
		for f: int in users[p]:
			var c := faces[f]
			var u := uvs[f]
			var k := c.find(p)
			c.remove_at(k)
			u.remove_at(k)
			faces[f] = c
			uvs[f] = u


# Forgets points no face uses.
func tidy() -> void:
	var to := {}
	var kept := PackedVector3Array()
	for i in faces.size():
		var f := faces[i]
		for k in f.size():
			if not to.has(f[k]):
				to[f[k]] = kept.size()
				kept.append(points[f[k]])
			f[k] = to[f[k]]
		faces[i] = f
	points = kept


# ---- Facts about the shape ----


# Which faces use each edge, in the direction they use it.
func edge_uses() -> Dictionary:
	var out := {}
	for f in faces.size():
		for k in faces[f].size():
			var e := Vector2i(faces[f][k], faces[f][(k + 1) % faces[f].size()])
			if not out.has(e):
				out[e] = []
			out[e].append(f)
	return out


# Every edge once, smaller point first.
func edges() -> Array[Vector2i]:
	var seen := {}
	for f in faces:
		var a := f[f.size() - 1]
		for b in f:
			seen[Vector2i(a, b) if a < b else Vector2i(b, a)] = true
			a = b
	var out: Array[Vector2i] = []
	out.assign(seen.keys())
	return out


# Closed means no holes: every edge has as many faces on one side as on the other.
func is_closed() -> bool:
	var use := edge_uses()
	for e: Vector2i in use:
		if use.get(Vector2i(e.y, e.x), []).size() != use[e].size():
			return false
	return faces.size() > 0


# Points outwards, as long as the face's area.
func area_of(f: PackedInt32Array) -> Vector3:
	var sum := Vector3.ZERO
	for k in range(1, f.size() - 1):
		sum += (points[f[k + 1]] - points[f[0]]).cross(points[f[k]] - points[f[0]])
	return sum / 2.0


func normal(face: int) -> Vector3:
	return area_of(faces[face]).normalized()


func center(face: int) -> Vector3:
	var sum := Vector3.ZERO
	for p in faces[face]:
		sum += points[p]
	return sum / faces[face].size()


func size_box() -> AABB:
	if points.is_empty():
		return AABB()
	var b := AABB(points[0], Vector3.ZERO)
	for p in points:
		b = b.expand(p)
	return b


# Everything wrong with the data. Empty means it is safe to bake.
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var used := {}
	if uvs.size() != faces.size() or mats.size() != faces.size():
		out.append("lists differ in length")
		return out
	for i in points.size():
		if not points[i].is_finite():
			out.append("point %d is not a real position" % i)
	for i in faces.size():
		var f := faces[i]
		var seen := {}
		var good := true
		if f.size() < 3:
			out.append("face %d has too few corners" % i)
			good = false
		if uvs[i].size() != f.size():
			out.append("face %d has the wrong number of uvs" % i)
		if mats[i] < 0 or mats[i] >= materials.size():
			out.append("face %d has no material" % i)
		for p in f:
			if p < 0 or p >= points.size():
				out.append("face %d uses a missing point" % i)
				good = false
				break
			if seen.has(p):
				out.append("face %d uses a point twice" % i)
			seen[p] = true
			used[p] = true
		if good and area_of(f).length() < .0000000001:
			out.append("face %d has no size" % i)
	if used.size() < points.size():
		out.append("some points are not used")
	return out


# ---- Making a mesh ----


# Three corner places (not point numbers) for each triangle of a face, clockwise like the face.
func triangles(face: int) -> PackedInt32Array:
	var f := faces[face]
	if f.size() == 3:
		return PackedInt32Array([0, 1, 2])
	var n := normal(face)
	# split along the shorter way, so mirrored faces bend alike
	if f.size() == 4:
		var a := points[f[0]]
		var b := points[f[1]]
		var c := points[f[2]]
		var d := points[f[3]]
		var one := (c - a).cross(b - a).dot(n) > 0 and (d - a).cross(c - a).dot(n) > 0
		var two := (d - b).cross(c - b).dot(n) > 0 and (a - b).cross(d - b).dot(n) > 0
		if one and (not two or a.distance_squared_to(c) <= b.distance_squared_to(d)):
			return PackedInt32Array([0, 1, 2, 0, 2, 3])
		if two:
			return PackedInt32Array([1, 2, 3, 1, 3, 0])
	var x := n.cross(Vector3.UP if absf(n.y) < .9 else Vector3.RIGHT).normalized()
	var y := n.cross(x)
	var flat := PackedVector2Array()
	var big := .0
	for p in f:
		var d := points[p] - points[f[0]]
		flat.append(Vector2(d.dot(x), d.dot(y)))
		big = maxf(big, d.length())
	# Godot's splitter ignores tiny shapes
	for i in flat.size():
		flat[i] /= maxf(big, .0000001)
	var out := Geometry2D.triangulate_polygon(flat)
	if out.size() != (f.size() - 2) * 3:
		out = PackedInt32Array()
		for k in range(1, f.size() - 1):
			out.append_array([0, k, k + 1])
		return out
	# corner order gives the direction
	for i in range(0, out.size(), 3):
		var a := out[i]
		var b := out[i + 1]
		var c := out[i + 2]
		var turns := int(a < b) + int(b < c) + int(c < a)
		if turns != 2:
			out[i + 1] = c
			out[i + 2] = b
	return out


func bake() -> ArrayMesh:
	var m := ArrayMesh.new()
	var by := {}
	for i in faces.size():
		if not by.has(mats[i]):
			by[mats[i]] = []
		by[mats[i]].append(i)
	var order := by.keys()
	order.sort()
	for s: int in order:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var u := PackedVector2Array()
		for i: int in by[s]:
			var dir := normal(i)
			var f := faces[i]
			var c := uvs[i]
			for k in triangles(i):
				v.append(points[f[k]])
				n.append(dir)
				u.append(c[k])
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = u
		var mat := materials[s]
		if mat is BaseMaterial3D and mat.normal_enabled:
			var st := SurfaceTool.new()
			st.create_from_arrays(a)
			st.generate_tangents()
			a = st.commit_to_arrays()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(m.get_surface_count() - 1, mat)
	m.set_meta(KEY, write(order))
	return m


# ---- Saving ----


# Plain data. Materials stay on the mesh: face material 0 is its first surface, and so on.
func write(order: Array) -> Dictionary:
	var sizes := PackedInt32Array()
	var corners := PackedInt32Array()
	var uv := PackedVector2Array()
	var m := PackedInt32Array()
	for i in faces.size():
		sizes.append(faces[i].size())
		corners.append_array(faces[i])
		uv.append_array(uvs[i])
		m.append(order.find(mats[i]))
	return {
		"version": VERSION,
		"points": points.duplicate(),
		"sizes": sizes,
		"corners": corners,
		"uvs": uv,
		"mats": m
	}


# False if the data is damaged; the mesh itself can still be converted then.
func read(d: Variant) -> bool:
	if not d is Dictionary or not d.get("version") is int or d.version > VERSION:
		return false
	if not (
		d.get("points") is PackedVector3Array
		and d.get("sizes") is PackedInt32Array
		and d.get("corners") is PackedInt32Array
		and d.get("uvs") is PackedVector2Array
		and d.get("mats") is PackedInt32Array
	):
		return false
	var total := 0
	for s: int in d.sizes:
		if s < 3:
			return false
		total += s
	if total != d.corners.size() or total != d.uvs.size() or d.sizes.is_empty():
		return false
	points = d.points.duplicate()
	mats = d.mats.duplicate()
	faces.clear()
	uvs.clear()
	var at := 0
	for s: int in d.sizes:
		faces.append(d.corners.slice(at, at + s))
		uvs.append(d.uvs.slice(at, at + s))
		at += s
	return problems().is_empty()


func copy() -> RefCounted:
	var o := new_one()
	o.points = points.duplicate()
	o.mats = mats.duplicate()
	o.materials = materials.duplicate()
	for i in faces.size():
		o.faces.append(faces[i].duplicate())
		o.uvs.append(uvs[i].duplicate())
	return o


static func new_one() -> RefCounted:
	return new()


func same_as(o: RefCounted) -> bool:
	return (
		points == o.points
		and faces == o.faces
		and uvs == o.uvs
		and mats == o.mats
		and materials.size() == o.materials.size()
	)
