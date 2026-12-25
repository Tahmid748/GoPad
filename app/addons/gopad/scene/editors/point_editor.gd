@tool
extends "res://addons/gopad/scene/editors/viewport_editor.gd"
# Edit points: paths, lines and outlines, with dots right in the level.
# Whatever the node, its points are read into loops of {p, i, o, ...}: place, handle in, handle out. props() turns them back.

const NAMES := {
	"Path2D": "Path",
	"Path3D": "Path",
	"Line2D": "Line",
	"Polygon2D": "Shape",
	"CollisionPolygon2D": "Solid outline",
	"CollisionPolygon3D": "Solid outline",
	"LightOccluder2D": "Shadow",
	"NavigationRegion2D": "Walk area"
}
const FINE := 16  # pieces per curve
var kind := ""
var curved := false
var ground := false  # points in space (Path3D), not on a flat sheet
var loops := []
var closed := false
var cur := 0  # the loop and the dot you touched last
var pick := -1
var placing := false  # the first dots of something new: each tap adds the next one
var ids := 0
var polys := []  # Polygon2D's inner pieces, as point ids
var inner := 0
var map: Variant = null  # Polygon2D: from points to picture, if one simple rule fits them all
var texted := false
var above := []  # the camera before looking from above


func begin() -> String:
	kind = node.get_class()
	for k in NAMES:
		if node.is_class(k):
			kind = k
	curved = kind in ["Path2D", "Path3D"]
	ground = kind == "Path3D"
	read()
	placing = count() < (2 if can_close() else 3)
	if (
		kind == "CollisionPolygon3D"
		and absf(node.global_basis.z.normalized().dot(v.cam.global_basis.z)) < .35
	):
		face_it()
	if deep:
		var b := AABB(node.global_position, Vector3.ZERO)
		for p in pts():
			b = b.expand(node.global_transform * deep3(p.p))
		show_3d(b, 160)
	else:
		var r := Rect2(pts()[0].p if count() else Vector2.ZERO, Vector2.ZERO)
		for p in pts():
			r = r.expand(p.p)
		show_2d(r, 110)
	return ""


# ---- Reading and writing the node ----
# the others are always closed
func can_close() -> bool:
	return curved or kind in ["Line2D", "LightOccluder2D"]


func pts() -> Array:
	return loops[cur] if cur < loops.size() else []


func rim(l := cur) -> int:
	return loops[l].size() - inner if l < loops.size() else 0


func count() -> int:
	return rim()


func zero() -> Variant:
	return Vector3.ZERO if ground else Vector2.ZERO


func fresh(p: Variant) -> Dictionary:
	ids += 1
	return {"p": p, "i": zero(), "o": zero(), "tilt": 0.0, "id": ids}


func outline(a: Array) -> Array:
	return a.map(fresh)


func read() -> void:
	ids = 0
	polys = []
	inner = 0
	map = null
	closed = not can_close()
	loops = [[]]
	match kind:
		"Path2D", "Path3D":
			var c = node.curve
			if c:
				for i in c.point_count:
					var q := fresh(c.get_point_position(i))
					q.i = c.get_point_in(i)
					q.o = c.get_point_out(i)
					q.tilt = c.get_point_tilt(i) if ground else 0.0
					loops[0].append(q)
				var l: Array = loops[0]
				closed = ground and c.closed
				if not closed and l.size() > 2 and l[0].p.is_equal_approx(l[-1].p):
					l[0].i = l[-1].i
					l.pop_back()
					closed = true
		"Line2D":
			loops = [outline(node.points)]
			closed = node.closed
		"LightOccluder2D":
			if node.occluder:
				loops = [outline(node.occluder.polygon)]
				closed = node.occluder.closed
		"NavigationRegion2D":
			var n: NavigationPolygon = node.navigation_polygon
			if n and n.get_outline_count():
				var convert := func(i): return outline(n.get_outline(i))
				loops = range(n.get_outline_count()).map(convert)
		"Polygon2D":
			read_polygon()
		_:
			loops = [outline(node.polygon)]
	cur = clampi(cur, 0, loops.size() - 1)
	if pick >= pts().size():
		pick = -1


func read_polygon() -> void:
	var l := outline(node.polygon)
	loops = [l]
	inner = clampi(node.internal_vertex_count, 0, l.size())
	texted = l.size() > 0 and node.uv.size() == l.size()
	var bones: Array = node.get("bones")
	for i in l.size():
		if texted:
			l[i].uv = node.uv[i]
		if node.vertex_colors.size() == l.size():
			l[i].color = node.vertex_colors[i]
		var convert_2 := func(b): return bones[b][i] if i < bones[b].size() else 0.0
		l[i].w = range(1, bones.size(), 2).map(convert_2)
	var convert_3 := func(a): return Array(a).map(func(k): return l[k].id if k < l.size() else -1)
	polys = Array(node.polygons).map(convert_3)
	# does one move, turn and stretch explain every point's place in the picture?
	if texted and l.size() > 2:
		var a: Dictionary = l[0]
		var b: Dictionary = l[0]
		var c: Dictionary = l[0]
		for q in l:
			if q.p.distance_to(a.p) > b.p.distance_to(a.p):
				b = q
		for q in l:
			if absf((q.p - a.p).cross(b.p - a.p)) > absf((c.p - a.p).cross(b.p - a.p)):
				c = q
		var from := Transform2D(b.p - a.p, c.p - a.p, a.p)
		if absf(from.determinant()) > .01:
			var m := Transform2D(b.uv - a.uv, c.uv - a.uv, a.uv) * from.affine_inverse()
			if l.all(func(q): return (m * q.p).distance_to(q.uv) < .5):
				map = m


# The node's properties for these points. done: the finger is up, so do the slow part too.
func props(done := true) -> Dictionary:
	var l: Array = loops[0]
	var flat := func(a): return PackedVector2Array(a.map(func(q): return q.p))
	match kind:
		"Path2D", "Path3D":
			var c = (
				node.curve.duplicate() if node.curve else Curve3D.new() if ground else Curve2D.new()
			)
			c.clear_points()
			for q in l:
				c.add_point(q.p, q.i, q.o)
			if ground:
				for i in l.size():
					c.set_point_tilt(i, l[i].tilt)
				c.closed = closed and l.size() > 1
			elif closed and l.size() > 1:
				c.add_point(l[0].p, l[0].i, l[0].o)
			return {"curve": c}
		"Line2D":
			return {"points": flat.call(l), "closed": closed}
		"LightOccluder2D":
			var o: OccluderPolygon2D = (
				node.occluder.duplicate() if node.occluder else OccluderPolygon2D.new()
			)
			o.polygon = flat.call(l)
			o.closed = closed
			return {"occluder": o}
		"NavigationRegion2D":
			var n: NavigationPolygon = (
				node.navigation_polygon.duplicate()
				if node.navigation_polygon
				else NavigationPolygon.new()
			)
			n.clear_outlines()
			for a in loops:
				if a.size() > 2 or loops.size() == 1:
					n.add_outline(flat.call(a))
			if done:
				bake(n)
			return {"navigation_polygon": n}
		"Polygon2D":
			return polygon_props(l, flat)
	return {"polygon": flat.call(l)}


func polygon_props(l: Array, flat: Callable) -> Dictionary:
	var out := {"polygon": flat.call(l), "internal_vertex_count": inner}
	if texted:
		var convert_4 := func(q): return map * q.p if map != null else q.get("uv", Vector2.ZERO)
		out.uv = PackedVector2Array(l.map(convert_4))
	if node.vertex_colors.size() > 0 and l.all(func(q): return q.has("color")):
		out.vertex_colors = PackedColorArray(l.map(func(q): return q.color))
	if polys:
		var at := {}
		for i in l.size():
			at[l[i].id] = i
		var convert_5 := func(a):
			return PackedInt32Array(a.filter(func(k): return at.has(k)).map(func(k): return at[k]))
		var keep := func(a): return a.size() > 2
		out.polygons = polys.map(convert_5).filter(keep)
	var bones: Array = node.get("bones")
	if bones:
		bones = bones.duplicate()
		for b in range(1, bones.size(), 2):
			var convert_6 := func(q): return q.w[(b - 1) / 2] if q.has("w") else 0.0
			bones[b] = PackedFloat32Array(l.map(convert_6))
		out.bones = bones
	return out


# Fill the outline with walkable ground, going around everything solid in the level.
func bake(n: NavigationPolygon) -> void:
	var lines := []
	for i in n.get_outline_count():
		lines.append(n.get_outline(i))
	n.clear_polygons()
	n.vertices = PackedVector2Array()
	if not lines.any(func(a): return a.size() > 2):
		return
	var look := NavigationPolygon.new()
	look.parsed_geometry_type = NavigationPolygon.PARSED_GEOMETRY_STATIC_COLLIDERS
	look.parsed_collision_mask = n.parsed_collision_mask
	var src := NavigationMeshSourceGeometryData2D.new()
	var r: Node = shell.root()
	NavigationServer2D.parse_source_geometry_data(look, src, r)
	var t: Transform2D = (
		node.get_global_transform().affine_inverse()
		* (r.get_global_transform() if r is Node2D else Transform2D())
	)
	src.set_traversable_outlines([])
	src.set_obstruction_outlines(src.get_obstruction_outlines().map(func(a): return t * a))
	NavigationServer2D.bake_from_source_geometry_data(n, src)
	# nothing left to walk on clears them too
	if n.get_outline_count() != lines.size():
		n.clear_outlines()
		for a in lines:
			n.add_outline(a)


func now() -> Dictionary:
	var out := {}
	for k in props(false):
		out[k] = node.get(k)
	return out


func put() -> void:
	var p := props(false)
	for k in p:
		node.set(k, p[k])


func save(what: String) -> void:
	shell.set_prop(what, node, props())


func dropped() -> void:
	var p := props()
	for k in p:
		node.set(k, p[k])
	shell.commit(act.word, node, act.before)


# ---- Between the node and the screen ----
func deep3(p: Variant) -> Vector3:
	return p if p is Vector3 else Vector3(p.x, p.y, 0)


func to_s(p: Variant) -> Vector2:
	return Outlines.spot(v, node.global_transform * deep3(p)) if deep else Outlines.xf2(v, node) * p


# Where the finger points, inside the node. Paths in 3D stay at the height given; flat outlines stay on their sheet. Null if it misses.
func from_s(s: Vector2, y := 0.0) -> Variant:
	if not deep:
		return Outlines.xf2(v, node).affine_inverse() * s
	if ground:
		var w = v.on_plane(s, y)
		return node.global_transform.affine_inverse() * w if w != null else null
	var o: Vector3 = v.cam.project_ray_origin(s)
	var hit = Plane(node.global_basis.z.normalized(), node.global_position).intersects_ray(
		o, v.cam.project_ray_normal(s)
	)
	if hit == null or hit.distance_to(o) > 150:
		return null
	var q: Vector3 = node.global_transform.affine_inverse() * hit
	return Vector2(q.x, q.y)


func snapped_p(p: Variant) -> Variant:
	if not v.snap:
		return p
	if ground:
		var w: Vector3 = node.global_transform * p
		w.x = snappedf(w.x, .5)
		w.z = snappedf(w.z, .5)
		return node.global_transform.affine_inverse() * w
	if deep:
		return p.snapped(Vector2(.25, .25))
	var t: Transform2D = v.xf().affine_inverse() * Outlines.xf2(v, node)
	return t.affine_inverse() * (t * p).snapped(Vector2(4, 4))


# Along the line from point i to the next, t from 0 to 1.
func along(k: int, i: int, t: float) -> Variant:
	var a: Dictionary = loops[k][i]
	var b: Dictionary = loops[k][(i + 1) % rim(k)]
	return (
		a.p.lerp(b.p, t)
		if a.o == zero() and b.i == zero()
		else a.p.bezier_interpolate(a.p + a.o, b.p + b.i, b.p, t)
	)


func pieces(k: int, i: int) -> int:
	return FINE if deep or loops[k][i].o != zero() or loops[k][(i + 1) % rim(k)].i != zero() else 1


func edges(k: int) -> int:
	var n := rim(k)
	return maxi(0, n if closed and n > 2 else n - 1)


# ---- Fingers ----
func lift_at() -> Vector2:
	var p := to_s(pts()[pick].p)
	return v.in_view(p - Vector2(0, 62) * UI.S) if p != Vector2.INF else p


func grab(p: Vector2) -> Dictionary:
	var best := {"kind": "empty"}
	var near := REACH * UI.S
	var l := pts()
	if pick >= 0:
		if ground and lift_at().distance_to(p) < near:
			return {"kind": "lift", "from": l[pick].p}
		if curved:
			for h in ["i", "o"]:
				if l[pick][h] != zero():
					var d := to_s(l[pick].p + l[pick][h]).distance_to(p)
					if d < near:
						near = d
						best = {"kind": h, "from": l[pick].p + l[pick][h]}
	for k in loops.size():
		for i in loops[k].size():
			var d := to_s(loops[k][i].p).distance_to(p) - (.5 if i == pick and k == cur else 0.0)
			if d < near:
				near = d
				best = {"kind": "dot", "loop": k, "i": i, "from": loops[k][i].p}
	if best.kind != "empty":
		return best
	near = 18 * UI.S
	for k in loops.size():
		for i in edges(k):
			var n := pieces(k, i)
			var a := to_s(loops[k][i].p)
			for j in n:
				var b := to_s(along(k, i, (j + 1.0) / n))
				if a != Vector2.INF and b != Vector2.INF:
					var c := Geometry2D.get_closest_point_to_segment(p, a, b)
					if c.distance_to(p) < near:
						near = c.distance_to(p)
						best = {
							"kind": "edge",
							"loop": k,
							"i": i,
							"t": (j + a.distance_to(c) / maxf(a.distance_to(b), .001)) / n
						}
				a = b
	return best


func pull(p: Vector2) -> void:
	if act.kind == "edge":
		split(act)
		act.kind = "dot"
		act.from = pts()[pick].p
		act.word = "Add point"
	if act.kind == "dot":
		if act.has("loop"):
			cur = act.loop
			pick = act.get("new", act.i)
		if not act.has("word"):
			act.word = "Move point"
	var q: Dictionary = pts()[pick]
	if act.kind == "lift":
		act.word = "Change height"
		var w: Vector3 = node.global_transform * act.from
		w.y -= (p.y - act.at.y) * v.dist / v.size.y * .78
		if v.snap:
			w.y = snappedf(w.y, .25)
		q.p = node.global_transform.affine_inverse() * w
		show_tip("Height " + str(snappedf(w.y, .01)), lift_at())
	else:
		var y: float = (node.global_transform * act.from).y if ground else 0.0
		var a = from_s(act.at, y)
		var b = from_s(p, y)
		if a == null or b == null:
			return
		if act.kind == "dot":
			q.p = snapped_p(act.from + b - a)
		# the other handle turns along
		else:
			act.word = "Bend"
			var h: String = act.kind
			var other := "o" if h == "i" else "i"
			q[h] = act.from + b - a - q.p
			if q[h].length() < .0001:
				q[h] = act.from - q.p
			q[other] = -q[h].normalized() * q[other].length()
	put()


func tapped(p: Vector2) -> void:
	match act.kind:
		"dot":
			if placing and act.i == 0 and count() > 2:
				placing = false
				pick = -1
				closed = true
				save("Close outline")
				return
			cur = act.loop
			pick = act.i
			shell.refresh()
		"edge":
			placing = false
			split(act)
			save("Add point")
		"empty":
			add_at(p)


func add_at(p: Vector2) -> void:
	var q: Variant
	if ground:
		q = node.global_transform.affine_inverse() * v.ground(p)
	else:
		q = from_s(p)
	if q == null:
		shell.toast("Turn the view to face it first")
		return
	q = snapped_p(q)
	var l := pts()
	var n := rim()
	var at := n
	# the start is picked, so it grows from there
	# into the line it is closest to
	if not placing and closed and n > 2:
		var near := INF
		for i in n:
			var m := pieces(cur, i)
			for j in m:
				var d := (
					Geometry2D
					. get_closest_point_to_segment(
						p, to_s(along(cur, i, float(j) / m)), to_s(along(cur, i, (j + 1.0) / m))
					)
					. distance_to(p)
				)
				if d < near:
					near = d
					at = i + 1
	elif not closed and pick == 0 and n > 1:
		at = 0
	var new := fresh(q)
	var a: Dictionary = l[posmod(at - 1, n)] if n else {}
	var b: Dictionary = l[at % n] if n else {}
	if n:
		blend(new, a, b, .5)
		between(new.id, a.id, b.id)
	l.insert(at, new)
	pick = at
	if curved and n > 1:
		for k in [at, posmod(at - 1, n + 1), (at + 1) % (n + 1)]:
			if k == at and (a.i != zero() or b.i != zero()) or l[k].i != zero():
				smooth(l, k)
	save("Add point")


func split(e: Dictionary) -> void:
	cur = e.loop
	var l := pts()
	var a: Dictionary = l[e.i]
	var b: Dictionary = l[(e.i + 1) % rim()]
	var t: float = e.t
	var new := fresh(along(cur, e.i, t))
	# keeps the bend exactly as it was
	if a.o != zero() or b.i != zero():
		var q0 = a.p.lerp(a.p + a.o, t)
		var q1 = (a.p + a.o).lerp(b.p + b.i, t)
		var q2 = (b.p + b.i).lerp(b.p, t)
		new.i = q0.lerp(q1, t) - new.p
		new.o = q1.lerp(q2, t) - new.p
		a.o = q0 - a.p
		b.i = q2 - b.p
	blend(new, a, b, t)
	between(new.id, a.id, b.id)
	l.insert(e.i + 1, new)
	pick = e.i + 1
	act.new = pick


func blend(new: Dictionary, a: Dictionary, b: Dictionary, t: float) -> void:
	new.tilt = lerpf(a.tilt, b.tilt, t)
	for k in ["uv", "color"]:
		if a.has(k):
			new[k] = a[k].lerp(b[k], t)
	if a.has("w"):
		new.w = range(a.w.size()).map(func(i): return lerpf(a.w[i], b.w[i], t))


# Polygon2D's inner pieces get the new point too
func between(id: int, a: int, b: int) -> void:
	for k in polys:
		for i in k.size():
			if [k[i], k[(i + 1) % k.size()]] in [[a, b], [b, a]]:
				k.insert(i + 1, id)
				break


# ---- Tools ----
func smooth(l: Array, i: int) -> void:
	var n := l.size()
	var q: Dictionary = l[i]
	if n < 2:
		return
	var a = l[posmod(i - 1, n)].p if i > 0 or closed else null
	var b = l[(i + 1) % n].p if i < n - 1 or closed else null
	if a == null:
		q.o = (b - q.p) / 3
		q.i = -q.o
		return
	if b == null:
		q.i = (a - q.p) / 3
		q.o = -q.i
		return
	var d = (b - a).normalized()
	q.i = -d * q.p.distance_to(a) / 3
	q.o = d * b.distance_to(q.p) / 3


func is_smooth(q: Dictionary) -> bool:
	return q.i != zero() or q.o != zero()


func toggle_smooth() -> void:
	var q: Dictionary = pts()[pick]
	if is_smooth(q):
		q.i = zero()
		q.o = zero()
		save("Make corner")
	else:
		smooth(pts(), pick)
		save("Smooth point")


func smooth_all() -> void:
	var on := pts().all(is_smooth)
	for i in count():
		if on:
			pts()[i].i = zero()
			pts()[i].o = zero()
		else:
			smooth(pts(), i)
	save("Sharp corners" if on else "Smooth all")


func toggle_loop() -> void:
	closed = not closed
	placing = false
	if curved:
		for i in [0, count() - 1]:
			if is_smooth(pts()[i]):
				smooth(pts(), i)
	save("Close loop" if closed else "Open loop")


func delete_point() -> void:
	var l := pts()
	if pick >= rim():
		inner -= 1
	l.remove_at(pick)
	pick = -1
	if l.is_empty() and loops.size() > 1:
		loops.remove_at(cur)
		cur = 0
	if count() < 3:
		closed = closed and not can_close()
	placing = placing or count() < (2 if can_close() else 3)
	save("Delete point")


func starter(shape: String) -> void:
	var t: Transform2D = Transform2D() if deep else node.get_global_transform()
	var big: float = (
		{"Path3D": 2.0, "CollisionPolygon3D": .5, "Path2D": 140.0, "NavigationRegion2D": 200.0}
		. get(kind, 80.0)
	)
	var r: float = (
		big / (node.global_basis.get_scale().x if deep else (t.get_scale().x + t.get_scale().y) / 2)
	)
	var a := []
	match shape:
		"Triangle":
			a = [Vector2(0, -r), Vector2(r, r * .8), Vector2(-r, r * .8)]
		"Square":
			a = [Vector2(-r, -r), Vector2(r, -r), Vector2(r, r), Vector2(-r, r)]
		"Circle":
			var n := 4 if curved else 12
			a = range(n).map(func(i): return Vector2.from_angle(TAU * i / n) * r)
	# up is up in 3D
	if kind == "CollisionPolygon3D":
		a = a.map(func(p): return Vector2(p.x, -p.y))
	loops[cur] = outline(a.map(func(p): return Vector3(p.x, 0, p.y) if ground else p))
	closed = true
	placing = false
	pick = -1
	if curved and shape == "Circle":
		for i in 4:
			smooth(pts(), i)
			for h in ["i", "o"]:
				pts()[i][h] = pts()[i][h].normalized() * r * .5523
	save("Place " + shape.to_lower())
	if deep:
		var b := AABB(node.global_position, Vector3.ZERO)
		for p in pts():
			b = b.expand(node.global_transform * deep3(p.p))
		show_3d(b, 160)
	else:
		show_2d(Rect2(-r, -r, r * 2, r * 2), 110)


func follow() -> void:
	var n: Node = PathFollow3D.new() if deep else PathFollow2D.new()
	n.name = "Follower"
	shell.insert("Follow path", n, node, [])
	shell.toast("Put things inside it. Change its Progress to move them")


# paths from above, flat outlines from the front. Again: back to how it was
func face_it() -> void:
	if above:
		v.yaw = above[0]
		v.tilt = above[1]
		above = []
	else:
		above = [v.yaw, v.tilt]
		if ground:
			v.tilt = 1.5
		else:
			var d: Vector3 = node.global_basis.z.normalized()
			if d.y < -.01:
				d = -d
			if absf(d.y) < .99:
				v.yaw = atan2(d.x, d.z)
			v.tilt = clampf(asin(d.y), .03, 1.5)
			v.target = node.global_position
	v.aim()


# ---- What is wrong ----
func crossings() -> Array:
	var out := []
	if (
		curved
		or kind == "Line2D"
		or not closed
		or kind == "CollisionPolygon2D" and node.build_mode == 1
	):
		return out
	for k in loops.size():
		var n := rim(k)
		if n < 4 or n > 200:
			continue
		for i in n:
			for j in range(i + 2, n):
				if i == 0 and j == n - 1:
					continue
				var c = Geometry2D.segment_intersects_segment(
					loops[k][i].p, loops[k][(i + 1) % n].p, loops[k][j].p, loops[k][(j + 1) % n].p
				)
				if c != null:
					out.append(c)
	return out


func trouble() -> String:
	if crossings():
		return "The outline crosses itself. Move a dot to untangle it"
	if closed and not curved and kind != "Line2D" and count() > 2 and not placing:
		var a := 0.0
		for i in count():
			a += pts()[i].p.cross(pts()[(i + 1) % count()].p)
		if absf(a) < .001:
			return "It is flat. Pull a dot to the side"
		if (
			kind == "NavigationRegion2D"
			and node.navigation_polygon
			and node.navigation_polygon.get_polygon_count() == 0
		):
			return "Too small to walk on. Make it bigger"
	return ""


# ---- The card ----
func refresh() -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	read()
	var n := count()
	var kids := []
	var bad := trouble()
	var hint := "Drag a dot, or tap a line to add one"
	if n == 0:
		placing = true
		hint = "Tap to place points, or start with a shape"
		for s in [["Triangle", "tri"], ["Square", "square"], ["Circle", "circle"]]:
			kids.append(tool_b(s[0], s[1], starter.bind(s[0])))
	else:
		if placing:
			hint = (
				"Tap to place the next point"
				+ (". Tap the first dot to finish" if n > 2 and not can_close() else "")
			)
		elif not closed:
			hint = "Drag a dot, or tap to make it longer"
		if curved:
			kids.append(
				tool_b(
					"Smooth",
					"smooth",
					toggle_smooth,
					pick >= 0 and is_smooth(pts()[pick]),
					pick < 0 or n < 2
				)
			)
			var all := pts().all(is_smooth)
			kids.append(
				tool_b(
					"Sharp all" if all else "Smooth all",
					"sharp" if all else "smooth",
					smooth_all,
					false,
					n < 2
				)
			)
		if can_close():
			kids.append(tool_b("Close loop", "loop", toggle_loop, closed, n < 3))
		kids.append(tool_b("Delete", "trash", delete_point, false, pick < 0))
		if curved:
			kids.append(tool_b("Follow this path", "follow", follow, false, n < 2))
		if kind == "NavigationRegion2D":
			var on_walk := func():
				save("Go around walls")
				shell.toast("Updated")
			kids.append(tool_b("Go around walls", "walk", on_walk, false, n < 3))
	if deep:
		kids.append(tool_b("From above" if ground else "Face it", "eye", face_it))
	show_card(NAMES[kind], bad if bad else hint, bad != "", kids)
	v.overlay.queue_redraw()


func view_paint(w: Control) -> void:
	if w != v or not is_instance_valid(node) or not node.is_inside_tree():
		return
	if kind == "NavigationRegion2D":
		Outlines.floor_of(v, node)
	if kind == "CollisionPolygon3D" and count() > 2:
		Outlines.draw(v, Outlines.lines(v, node), Color(UI.INK, .5), 1)
	for k in loops.size():
		var l: Array = loops[k]
		var open := PackedVector2Array()
		var mids := []
		for i in edges(k):
			var n := pieces(k, i)
			var last: bool = placing and closed and i == rim(k) - 1
			var mid := to_s(along(k, i, .5))
			var a := to_s(l[i].p)
			if last:
				v.overlay.draw_dashed_line(a, to_s(l[0].p), UI.SUB, 2 * UI.S, 8 * UI.S)
				continue
			for j in n:
				var b := to_s(along(k, i, (j + 1.0) / n))
				if a != Vector2.INF and b != Vector2.INF:
					open.append(a)
					open.append(b)
				a = b
			if to_s(l[i].p).distance_to(to_s(l[(i + 1) % rim(k)].p)) > 76 * UI.S:
				mids.append([mid, to_s(along(k, i, .52)) - mid])
		Outlines.draw(v, open, UI.ACCENT, 3)
		for m in mids:
			v.overlay.draw_circle(m[0], 5 * UI.S, UI.PANEL, true, -1, true)
			v.overlay.draw_arc(m[0], 5 * UI.S, 0, TAU, 20, UI.INK, 1.5 * UI.S, true)
		# which way it runs
		if curved and edges(k) and mids:
			var m: Array = mids[0]
			for z in [[19, UI.PANEL], [12, UI.INK]]:
				var d: Vector2 = m[1].normalized() * z[0] * UI.S
				if d:
					v.overlay.draw_colored_polygon(
						PackedVector2Array(
							[
								m[0] + d,
								m[0] - d * .6 + d.orthogonal() * .75,
								m[0] - d * .6 - d.orthogonal() * .75
							]
						),
						z[1]
					)
		if ground:
			for q in l:
				var g: Vector3 = node.global_transform * q.p
				if absf(g.y) > .05:
					Outlines.draw(
						v,
						Outlines.project(
							v, Transform3D(), PackedVector3Array([g, Vector3(g.x, 0, g.z)])
						),
						Color(UI.INK, .5),
						1
					)
	for c in crossings():
		var p := to_s(c)
		if p != Vector2.INF:
			v.overlay.draw_circle(p, 15 * UI.S, Color(UI.ACCENT, .35), true, -1, true)
			v.overlay.draw_arc(p, 15 * UI.S, 0, TAU, 30, UI.ACCENT, 3 * UI.S, true)
	for k in loops.size():
		for i in loops[k].size():
			var p := to_s(loops[k][i].p)
			if p == Vector2.INF:
				continue
			if placing and i == 0 and count() > 2 and closed:
				v.overlay.draw_arc(p, 18 * UI.S, 0, TAU, 30, UI.ACCENT, 3 * UI.S, true)
			dot(p, k == cur and i == pick, 11 if k == cur and i == pick else 9)
	if pick >= 0 and pick < pts().size():
		var q: Dictionary = pts()[pick]
		var p := to_s(q.p)
		if p == Vector2.INF:
			return
		if curved:
			for h in ["i", "o"]:
				if q[h] != zero():
					var e := to_s(q.p + q[h])
					if e != Vector2.INF:
						v.overlay.draw_line(p, e, UI.INK, 2 * UI.S, true)
						dot(e, act.get("kind", "") == h, 7)
		if ground:
			v.overlay.draw_dashed_line(p, lift_at(), UI.INK, 2 * UI.S, 5 * UI.S)
			v.draw_handle(lift_at(), "lift", act.get("kind", "") == "lift")
	v.draw_tip()
