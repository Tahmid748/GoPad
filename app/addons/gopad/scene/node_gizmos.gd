@tool
extends RefCounted
# Shows what has no picture of its own: outlines for collision, paths and the like in the selected object, and icons to tap.
# Used by both views. v is the view: view2d.gd or view3d.gd.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const ICONS := [
	[
		[
			"CollisionShape2D",
			"CollisionPolygon2D",
			"CollisionShape3D",
			"CollisionPolygon3D",
			"LightOccluder2D"
		],
		"shape"
	],
	[["Marker2D", "Marker3D"], "point"],
	[["AudioStreamPlayer2D", "AudioStreamPlayer3D"], "sound"],
	[["GPUParticles2D", "GPUParticles3D", "CPUParticles2D", "CPUParticles3D"], "sparkle"],
	[["Path2D", "Path3D"], "path"],
	[["RayCast2D", "RayCast3D"], "ray"],
	[["NavigationRegion2D"], "walk"],
	[["PointLight2D"], "lamp"],
	[["Camera2D"], "camera"]
]
const PICTURES := [
	"Sprite2D",
	"AnimatedSprite2D",
	"Polygon2D",
	"Line2D",
	"MeshInstance2D",
	"MultiMeshInstance2D",
	"TileMapLayer",
	"Control",
	"VisualInstance3D"
]
# shape id -> [points, lines], because asking Godot for them each time is slow
static var hulls := {}


# ---- Where things are on the screen ----
static func deep(v: Control) -> bool:
	return "cam" in v


static func shown(n: Node) -> bool:
	return (n is CanvasItem or n is Node3D) and n.is_visible_in_tree()


# From inside a 2D node to the screen, through its parents and its canvas layer.
static func xf2(v: Control, n: CanvasItem) -> Transform2D:
	var l := n.get_canvas_layer_node()
	var t := n.get_global_transform()
	return v.xf() * (l.get_final_transform() * t if l else t)


static func spot(v: Control, w: Vector3) -> Vector2:
	return Vector2.INF if v.cam.is_position_behind(w) else v.cam.unproject_position(w)


# Pairs of level positions to pairs on the screen. Lines that pass behind you are cut there.
static func project(v: Control, t: Transform3D, a: PackedVector3Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var to: Transform3D = v.cam.global_transform.affine_inverse() * t
	var s := Vector2(v.port.size)
	var k := s.y / 2 / tan(deg_to_rad(v.cam.fov) / 2)
	var near := -.06
	for i in range(0, a.size() - 1, 2):
		var p := to * a[i]
		var q := to * a[i + 1]
		if p.z > near and q.z > near:
			continue
		if p.z > near:
			p = q.lerp(p, (near - q.z) / (p.z - q.z))
		elif q.z > near:
			q = p.lerp(q, (near - p.z) / (q.z - p.z))
		out.append(s / 2 + Vector2(p.x, -p.y) / -p.z * k)
		out.append(s / 2 + Vector2(q.x, -q.y) / -q.z * k)
	return out


static func draw(v: Control, pairs: PackedVector2Array, color: Color, wide := 2.0) -> void:
	if pairs.size() < 2:
		return
	v.overlay.draw_multiline(pairs, Color(0, 0, 0, .4), (wide + 2) * UI.S)
	v.overlay.draw_multiline(pairs, color, wide * UI.S)


# ---- The shape of each kind of node, as pairs of points inside it ----
static func pairs(line: Array, closed := false) -> Array:
	var out := []
	for i in line.size() - (0 if closed else 1):
		out.append(line[i])
		out.append(line[(i + 1) % line.size()])
	return out


static func has_lines(n: Node) -> bool:
	return (
		n is CollisionShape2D
		or n is CollisionPolygon2D
		or n is Path2D
		or n is RayCast2D
		or n is Marker2D
		or n is NavigationRegion2D
		or n is LightOccluder2D
		or n is CollisionShape3D
		or n is CollisionPolygon3D
		or n is Path3D
		or n is RayCast3D
		or n is Marker3D
	)


static func arrow2(a: Vector2, b: Vector2, k: float) -> Array:
	var d := (b - a).normalized() * minf(k, a.distance_to(b) * .4)
	return [a, b, b, b - d.rotated(.5), b, b - d.rotated(-.5)]


static func arrow3(a: Vector3, b: Vector3, k: float) -> Array:
	var d := (b - a).normalized() * minf(k, a.distance_to(b) * .4)
	if d == Vector3.ZERO:
		return []
	var side := (
		d.cross(Vector3.UP if absf(d.normalized().y) < .9 else Vector3.RIGHT).normalized()
		* d.length()
		* .5
	)
	return [a, b, b, b - d + side, b, b - d - side]


static func lines2(n: Node) -> PackedVector2Array:
	var o := []
	if n is CollisionShape2D:
		return shape2(n.shape)
	if n is CollisionPolygon2D:
		o = pairs(n.polygon, true)
	elif n is Path2D and n.curve:
		o = pairs(n.curve.get_baked_points())
	elif n is RayCast2D:
		o = arrow2(Vector2.ZERO, n.target_position, 12)
	elif n is Marker2D:
		var k: float = n.gizmo_extents
		o = [Vector2(-k, 0), Vector2(k, 0), Vector2(0, -k), Vector2(0, k)]
	elif n is LightOccluder2D and n.occluder:
		o = pairs(n.occluder.polygon, n.occluder.closed)
	elif n is NavigationRegion2D and n.navigation_polygon:
		for i in n.navigation_polygon.get_outline_count():
			o.append_array(pairs(n.navigation_polygon.get_outline(i), true))
	return PackedVector2Array(o)


static func shape2(s: Shape2D) -> PackedVector2Array:
	var o := []
	if s is RectangleShape2D:
		var h: Vector2 = s.size / 2
		o = pairs([-h, Vector2(h.x, -h.y), h, Vector2(-h.x, h.y)], true)
	elif s is CircleShape2D:
		var convert := func(i): return Vector2.from_angle(TAU * i / 48) * s.radius
		o = pairs(range(48).map(convert), true)
	elif s is CapsuleShape2D:
		var m: float = s.height / 2 - s.radius
		var convert_2 := func(i):
			return (
				Vector2.from_angle(PI * (i if i < 25 else i - 1) / 24) * s.radius
				+ Vector2(0, m if i < 25 else -m)
			)
		o = pairs(range(50).map(convert_2), true)
	elif s is SegmentShape2D:
		o = [s.a, s.b]
	elif s is SeparationRayShape2D:
		o = arrow2(Vector2.ZERO, Vector2(0, s.length), 12)
	# an endless wall: draw a long piece and which side is free
	elif s is WorldBoundaryShape2D:
		var c: Vector2 = s.normal * s.distance
		var d: Vector2 = s.normal.orthogonal()
		o = [c - d * 4000, c + d * 4000] + arrow2(c, c + s.normal * 60, 14)
	elif s is ConvexPolygonShape2D:
		o = pairs(s.points, true)
	elif s is ConcavePolygonShape2D:
		return s.segments
	return PackedVector2Array(o)


static func ring(r: float, y := 0.0, axis := 1) -> Array:
	var convert_3 := func(i):
		var a := Vector2.from_angle(TAU * i / 32) * r
		return (
			Vector3(a.x, y, a.y)
			if axis == 1
			else Vector3(a.x, a.y + y, 0) if axis == 2 else Vector3(0, a.x + y, a.y)
		)
	return pairs(range(32).map(convert_3), true)


static func box_lines(b: AABB) -> Array:
	var o := []
	for i in 8:
		for bit in [1, 2, 4]:
			if not i & bit:
				o.append(b.get_endpoint(i))
				o.append(b.get_endpoint(i | bit))
	return o


static func lines3(n: Node) -> PackedVector3Array:
	var o := []
	if n is CollisionShape3D:
		return shape3(n.shape)
	if n is CollisionPolygon3D:
		for z in [-n.depth / 2, n.depth / 2]:
			var convert_4 := func(p): return Vector3(p.x, p.y, z)
			o.append_array(pairs(Array(n.polygon).map(convert_4), true))
		for p in n.polygon:
			o.append(Vector3(p.x, p.y, -n.depth / 2))
			o.append(Vector3(p.x, p.y, n.depth / 2))
	elif n is Path3D and n.curve:
		o = pairs(n.curve.get_baked_points())
	elif n is RayCast3D:
		o = arrow3(Vector3.ZERO, n.target_position, .2)
	elif n is Marker3D:
		for i in 3:
			var a := Vector3.ZERO
			a[i] = n.gizmo_extents
			o.append(-a)
			o.append(a)
	return PackedVector3Array(o)


static func shape3(s: Shape3D) -> PackedVector3Array:
	var o := []
	if s is BoxShape3D:
		o = box_lines(AABB(-s.size / 2, s.size))
	elif s is SphereShape3D:
		o = ring(s.radius) + ring(s.radius, 0, 2) + ring(s.radius, 0, 0)
	elif s is CylinderShape3D or s is CapsuleShape3D:
		var r: float = s.radius
		var h: float = s.height / 2 - (r if s is CapsuleShape3D else 0.0)
		o = ring(r, h) + ring(r, -h)
		for d in [Vector3(r, h, 0), Vector3(-r, h, 0), Vector3(0, h, r), Vector3(0, h, -r)]:
			o.append(d)
			o.append(d - Vector3(0, h * 2, 0))
		# half rings on both ends
		if s is CapsuleShape3D:
			for axis in [2, 0]:
				for e in [1, -1]:
					var a := ring(r, 0, axis)
					for i in range(0, a.size(), 2):
						if (a[i].y + a[i + 1].y) * e > 0:
							o.append(a[i] + Vector3(0, h * e, 0))
							o.append(a[i + 1] + Vector3(0, h * e, 0))
	elif s is SeparationRayShape3D:
		o = arrow3(Vector3.ZERO, Vector3(0, 0, s.length), .2)
	# an endless wall: draw a piece of it and which side is free
	elif s is WorldBoundaryShape3D:
		var p: Plane = s.plane
		var c := p.normal * p.d
		var x := p.normal.cross(Vector3.RIGHT if absf(p.normal.x) < .9 else Vector3.UP).normalized()
		var y := p.normal.cross(x)
		for i in range(-3, 4):
			o.append_array(
				[c + x * i - y * 3, c + x * i + y * 3, c + y * i - x * 3, c + y * i + x * 3]
			)
		o.append_array(arrow3(c, c + p.normal * 1.5, .3))
	elif s is ConvexPolygonShape3D or s is ConcavePolygonShape3D:
		var pts: PackedVector3Array = s.points if s is ConvexPolygonShape3D else s.get_faces()
		var id := s.get_instance_id()
		if not hulls.has(id) or hulls[id][0] != pts:
			if hulls.size() > 60:
				hulls.clear()
			hulls[id] = [pts, wires(s, pts)]
		return hulls[id][1]
	return PackedVector3Array(o)


static func wires(s: Shape3D, pts: PackedVector3Array) -> PackedVector3Array:
	var o := []
	if pts.is_empty():
		return PackedVector3Array()
	if s is ConvexPolygonShape3D:
		var m := s.get_debug_mesh()
		for i in m.get_surface_count():
			if m.surface_get_primitive_type(i) == Mesh.PRIMITIVE_LINES:
				return m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
	# each edge once, and none between two triangles that lie flat together
	elif pts.size() < 4000:
		var seen := {}
		for i in range(0, pts.size() - 2, 3):
			var side := (pts[i + 1] - pts[i]).cross(pts[i + 2] - pts[i]).normalized()
			for j in 3:
				var a := pts[i + j]
				var b := pts[i + (j + 1) % 3]
				var key := [a.snappedf(.001), b.snappedf(.001)]
				key.sort()
				if not seen.has(key):
					seen[key] = [a, b, side, true]
				elif absf(seen[key][2].dot(side)) > .999:
					seen[key][3] = false
				else:
					seen[key][3] = true
		for k in seen:
			if seen[k][3]:
				o.append(seen[k][0])
				o.append(seen[k][1])
		return PackedVector3Array(o)
	var b := AABB(pts[0], Vector3.ZERO)
	for p in pts:
		b = b.expand(p)
	return PackedVector3Array(box_lines(b))


# Room it takes, inside the node. Nothing if it has none.
static func rect2(n: Node) -> Rect2:
	var a := PackedVector2Array()
	if n is Polygon2D:
		a = Transform2D(0, n.offset) * n.polygon
	elif n is Line2D:
		a = n.points
	elif has_lines(n) and not (n is CollisionShape2D and n.shape is WorldBoundaryShape2D):
		a = lines2(n)
	if a.is_empty():
		return Rect2()
	var r := Rect2(a[0], Vector2.ZERO)
	for p in a:
		r = r.expand(p)
	return r.grow(n.width / 2 if n is Line2D else 0.0)


# in the level, with everything inside it
static func box3(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for x in [n] + n.find_children("*", "Node3D", true, false):
		if not has_lines(x):
			continue
		for p in x.global_transform * lines3(x):
			if first:
				out = AABB(p, Vector3.ZERO)
				first = false
			else:
				out = out.expand(p)
	return out


# ---- Icons ----
static func icon_of(n: Node) -> String:
	for e in ICONS:
		for c in e[0]:
			if n.is_class(c):
				return e[1]
	# a body or area you can't see
	if n is CollisionObject2D or n is CollisionObject3D:
		if PICTURES.all(func(c): return n.find_children("*", c, true, false).is_empty()):
			return "zone"
	return ""


# Drawn and tappable where they are, if they stand on their own in the level or belong to the selected object.
static func icons(v: Control) -> Array:
	var out := []
	if not v.live():
		return out
	var mine: Node = v.sel if v.has_sel() and v.sel != v.root else null
	for n in v.root.find_children("*", "Node3D" if deep(v) else "Node2D", true, false):
		if n.owner != v.root or not (shown(n) or n == v.sel):
			continue
		var up: Node = n.get_parent()
		var own: bool = mine != null and mine.is_ancestor_of(n)
		if n != v.sel and not own and up != v.root and not up is CanvasLayer:
			continue
		var ic := icon_of(n)
		if ic == "" or (ic == "shape" and n != v.sel and up != v.sel):
			continue
		var p: Vector2 = spot(v, n.global_position) if deep(v) else xf2(v, n) * Vector2.ZERO
		if p == Vector2.INF:
			continue
		# beside its corner, so the middle stays free for dragging the object
		if ic == "shape":
			var l := lines(v, n)
			if l:
				var r := Rect2(l[0], Vector2.ZERO)
				for q in l:
					r = r.expand(q)
				p = v.in_view(r.position - Vector2(12, 12) * UI.S)
		while out.any(func(o): return o.at.distance_to(p) < 37 * UI.S):
			p.x += 39 * UI.S
		out.append({"node": n, "at": p, "icon": ic})
	return out


static func icon_at(v: Control, p: Vector2) -> Node:
	var best: Node = null
	var near := 24 * UI.S
	for o in icons(v):
		if o.at.distance_to(p) < near:
			near = o.at.distance_to(p)
			best = o.node
	return best


# Part of the selected object without a picture: dragging it moves the whole object, tapping picks it.
static func inner(v: Control, n: Node) -> bool:
	return (
		v.has_sel()
		and n != v.sel
		and v.sel != v.root
		and v.sel.is_ancestor_of(n)
		and icon_of(n) != ""
	)


# Is the finger really on it, and not only on the box around it?
static func over(v: Control, n: Node, p: Vector2) -> bool:
	if n == v.sel:
		return true
	if n is Polygon2D and n.polygon.size() > 2:
		return Geometry2D.is_point_in_polygon(xf2(v, n).affine_inverse() * p - n.offset, n.polygon)
	if n is Line2D and n.points.size() > 1:
		var t := xf2(v, n)
		var l: PackedVector2Array = t * PackedVector2Array(pairs(n.points, n.closed))
		var r: float = n.width / 2 * t.get_scale().x + 12 * UI.S
		var matches := func(i):
			return Geometry2D.get_closest_point_to_segment(p, l[i], l[i + 1]).distance_to(p) < r
		return range(0, l.size(), 2).any(matches)
	return icon_of(n) == ""


# ---- Drawing ----
static func lines(v: Control, n: Node) -> PackedVector2Array:
	return project(v, n.global_transform, lines3(n)) if n is Node3D else xf2(v, n) * lines2(n)


static func paint(v: Control) -> void:
	var busy: Node = v.guest.node if is_instance_valid(v.guest) else null
	if v.has_sel() and (v.sel is Node3D) == deep(v):
		for n in (
			[v.sel]
			+ (
				v.sel.get_children()
				if v.sel == v.root
				else v.sel.find_children("*", "", true, false)
			)
		):
			if n == busy or not has_lines(n) or (n is Node3D) != deep(v) or not shown(n):
				continue
			if n is NavigationRegion2D:
				floor_of(v, n)
			draw(v, lines(v, n), UI.ACCENT if n == v.sel else UI.INK)
	# an editor of dots needs a calm view
	if busy and "own_handles" in v.guest:
		return
	for o in icons(v):
		var on: bool = o.node == v.sel
		var t := UI.icon(o.icon, 20)
		v.overlay.draw_circle(
			o.at, 17 * UI.S, UI.ACCENT if on else Color(UI.PANEL, .85), true, -1, true
		)
		v.overlay.draw_texture(t, o.at - t.get_size() / 2, UI.ON if on else UI.INK)


# where characters can really walk
static func floor_of(v: Control, n: NavigationRegion2D) -> void:
	if n.navigation_polygon == null:
		return
	var t := xf2(v, n)
	var pts := t * n.navigation_polygon.vertices
	for i in n.navigation_polygon.get_polygon_count():
		var a := PackedVector2Array()
		for k in n.navigation_polygon.get_polygon(i):
			a.append(pts[k])
		if a.size() > 2 and not Geometry2D.triangulate_polygon(a).is_empty():
			v.overlay.draw_colored_polygon(a, Color(UI.ACCENT, .22))
