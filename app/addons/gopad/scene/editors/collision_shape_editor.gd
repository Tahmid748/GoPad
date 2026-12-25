@tool
extends "res://addons/gopad/scene/editors/viewport_editor.gd"
# Shape: choose what kind of solid a body or area is, fit it to what you see, and pull its sides in the level.

# marks shapes changed by hand, so nothing replaces them
const Solid := preload("res://addons/gopad/modeler/collision_builder.gd")
const FLAT := [
	["Box", "square", "RectangleShape2D"],
	["Circle", "circle", "CircleShape2D"],
	["Capsule", "capsule", "CapsuleShape2D"],
	["Line", "line", "SegmentShape2D"],
	["Flat wall", "wall", "WorldBoundaryShape2D"]
]
const DEEP := [
	["Box", "cube", "BoxShape3D"],
	["Ball", "ball", "SphereShape3D"],
	["Capsule", "capsule", "CapsuleShape3D"],
	["Cylinder", "cylinder", "CylinderShape3D"],
	["Wrapped", "wrap", "ConvexPolygonShape3D"],
	["Exact", "exact", "ConcavePolygonShape3D"],
	["Flat wall", "wall", "WorldBoundaryShape3D"]
]


func begin() -> String:
	if node.shape == null and not things().is_empty():
		fit("RectangleShape2D" if not deep else "BoxShape3D")
	if deep:
		var b := (
			AABB(node.global_position, Vector3.ZERO)
			if node.shape == null or node.shape is WorldBoundaryShape3D
			else Outlines.box3(node)
		)
		# the object too, so it all stays in sight once fitted
		for n in things():
			b = b.merge(n.global_transform * n.get_aabb())
		show_3d(b, 230)
	elif not node.shape is WorldBoundaryShape2D:
		show_2d(Outlines.rect2(node), 170)
	return ""


# ---- Fitting ----
# The pictures or 3D shapes this one stands for: next to it, or what its body sits in.
func things() -> Array:
	var up := node.get_parent()
	for n in [up, up.get_parent() if up and up != shell.root() else null]:
		if n == null or n == shell.root().get_parent():
			continue
		var all := []
		for c in (
			["MeshInstance3D"]
			if deep
			else ["Sprite2D", "AnimatedSprite2D", "Polygon2D", "TextureRect"]
		):
			# the body sits inside the picture itself
			if n.is_class(c) and n != up:
				all.append(n)
			elif n == up:
				all.append_array(n.find_children("*", c, true, false))
			if n == up and n.is_class(c):
				all.append(n)
		all = all.filter(func(x): return x.is_visible_in_tree() and not (outline(x)).is_empty())
		if all:
			return all
	return []


# Its corner points, inside the thing itself.
func outline(n: Node) -> Variant:
	if n is MeshInstance3D:
		if n.mesh == null:
			return PackedVector3Array()
		var f: PackedVector3Array = n.mesh.get_faces()
		if f.size() > 0 and f.size() < 60000:
			return f
		var b: AABB = n.mesh.get_aabb()
		return PackedVector3Array(range(8).map(b.get_endpoint))
	if n is Polygon2D:
		return Transform2D(0, n.offset) * n.polygon
	var r := Rect2()
	if n is TextureRect:
		r = Rect2(Vector2.ZERO, n.size) if n.texture else r
	elif n is Sprite2D and n.texture:
		r = n.get_rect()
		var all: Rect2 = (
			n.region_rect if n.region_enabled else Rect2(Vector2.ZERO, n.texture.get_size())
		)
		var one := all.size / Vector2(n.hframes, n.vframes)
		r = seen(
			n.texture,
			Rect2(all.position + one * Vector2(n.frame_coords), one),
			r,
			n.flip_h,
			n.flip_v
		)
	elif (
		n is AnimatedSprite2D
		and n.sprite_frames
		and n.sprite_frames.has_animation(n.animation)
		and n.frame < n.sprite_frames.get_frame_count(n.animation)
	):
		var t: Texture2D = n.sprite_frames.get_frame_texture(n.animation, n.frame)
		if t:
			r = seen(
				t,
				Rect2(Vector2.ZERO, t.get_size()),
				Rect2(n.offset - (t.get_size() / 2 if n.centered else Vector2.ZERO), t.get_size()),
				n.flip_h,
				n.flip_v
			)
	return (
		PackedVector2Array(
			[r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		)
		if r.has_area()
		else PackedVector2Array()
	)


# Leaves out the see-through edges of a picture. part: which piece of it is shown, and r: where.
func seen(t: Texture2D, part: Rect2, r: Rect2, fx: bool, fy: bool) -> Rect2:
	if preload("res://addons/gopad/scene/node_presets.gd").is_blank(t):
		return r
	var im := t.get_image()
	if im == null or im.is_empty() or im.is_compressed() and im.decompress() != OK:
		return r
	var cut := Rect2i(part).intersection(Rect2i(Vector2i.ZERO, im.get_size()))
	if not cut.has_area():
		return r
	var u := Rect2(im.get_region(cut).get_used_rect())
	if not u.has_area():
		return r
	if fx:
		u.position.x = cut.size.x - u.end.x
	if fy:
		u.position.y = cut.size.y - u.end.y
	var k := r.size / Vector2(cut.size)
	return Rect2(r.position + u.position * k, u.size * k)


# All of it, as seen from a node placed at t beside us.
func cloud(t: Variant) -> Variant:
	var inv = (node.global_transform * node.transform.affine_inverse() * t).affine_inverse()
	var out = PackedVector3Array() if deep else PackedVector2Array()
	for n in things():
		out.append_array(
			inv * (n.global_transform if deep else n.get_global_transform()) * outline(n)
		)
	return out


func room(a: Variant) -> Variant:
	var b = AABB(a[0], Vector3.ZERO) if deep else Rect2(a[0], Vector2.ZERO)
	for p in a:
		b = b.expand(p)
	return b


func fit(c: String) -> void:
	var t = (
		Transform3D(node.basis.orthonormalized(), node.position)
		if deep
		else Transform2D(node.rotation, node.position)
	)
	var a = cloud(t)
	if a.is_empty():
		shell.toast(
			(
				"Nothing to fit to. Put it next to a picture"
				if not deep
				else "Nothing to fit to. Put it next to an object"
			)
		)
		return
	var b = room(a)
	var s = b.size
	# lies down along something long
	if c.begins_with("Capsule"):
		var turn = null
		if not deep:
			turn = Transform2D(PI / 2, Vector2.ZERO) if s.x > s.y * 1.1 else null
		elif s.x > s.y * 1.1 and s.x >= s.z:
			turn = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO)
		elif s.z > s.y * 1.1:
			turn = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)
		if turn != null:
			t = t * turn
			a = cloud(t)
			b = room(a)
	var mid = b.get_center()
	var shape: Resource
	if c.begins_with("Conc") or c.begins_with("Conv"):
		shape = exact(a) if c.begins_with("Conc") else hull(a)
		mid *= 0
	else:
		shape = make(c, b.size)
	if shape == null:
		shell.toast("It is too thin to wrap. Try Box")
		return
	t.origin = t * mid
	place(shape, t, "Fit shape")


func exact(a: PackedVector3Array) -> Shape3D:
	var s := ConcavePolygonShape3D.new()
	s.set_faces(a)
	return s


# the outside only, with few enough points to be quick
func hull(a: PackedVector3Array) -> Shape3D:
	var b: AABB = room(a)
	if b.get_shortest_axis_size() < .001:
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if a.size() % 3 == 0:
		for p in a:
			st.add_vertex(p)
	var s: ConvexPolygonShape3D = (
		st.commit().create_convex_shape(true, true) if a.size() % 3 == 0 else null
	)
	if s == null or s.points.size() < 4:
		s = ConvexPolygonShape3D.new()
		s.points = a
	return s


func make(c: String, s: Variant) -> Resource:
	var o: Resource = ClassDB.instantiate(c)
	if deep:
		s = s.max(Vector3.ONE * .02)
	else:
		s = s.max(Vector2.ONE)
	match c:
		"RectangleShape2D", "BoxShape3D":
			o.size = s
		"CircleShape2D":
			o.radius = maxf(s.x, s.y) / 2
		"SphereShape3D":
			o.radius = maxf(s.x, maxf(s.y, s.z)) / 2
		"CapsuleShape2D":
			o.height = maxf(s.y, s.x)
			o.radius = s.x / 2
		"CapsuleShape3D", "CylinderShape3D":
			var r := maxf(s.x, s.z) / 2
			o.height = maxf(s.y, r * 2) if c[0] == "C" and c[1] == "a" else s.y
			o.radius = r
		"SegmentShape2D":
			o.a = Vector2(-s.x / 2, 0)
			o.b = Vector2(s.x / 2, 0)
	return o


func place(s: Resource, t: Variant, what: String) -> void:
	var p := {"shape": s}
	if deep:
		if not t.is_equal_approx(node.transform):
			p.transform = t
	else:
		if not t.origin.is_equal_approx(node.position):
			p.position = t.origin
		if absf(angle_difference(t.get_rotation(), node.rotation)) > .0001:
			p.rotation = t.get_rotation()
		if not node.scale.is_equal_approx(t.get_scale()):
			p.scale = t.get_scale()
	p["metadata/" + Solid.KIND] = Solid.OWN
	shell.set_prop(what, node, p)


func choose(c: String) -> void:
	if c.begins_with("Conc") or c.begins_with("Conv"):
		fit(c)
		return
	if node.shape and node.shape.is_class(c):
		return
	var b = (
		Outlines.rect2(node)
		if not deep
		else room(Outlines.shape3(node.shape)) if node.shape else AABB()
	)
	if node.shape == null or b.size.length() < .001 or node.shape.get_class().begins_with("World"):
		if things() and not c.begins_with("World"):
			fit(c)
			return
		b = AABB(-Vector3.ONE / 2, Vector3.ONE) if deep else Rect2(-32, -32, 64, 64)
	var t = node.transform
	t.origin = t * b.get_center()
	place(make(c, b.size), t, "Change shape")


# ---- Pulling the sides ----
# from the middle to each side, or null
func half() -> Variant:
	var s: Resource = node.shape
	if s is RectangleShape2D or s is BoxShape3D:
		return s.size / 2
	if s is CircleShape2D:
		return Vector2(s.radius, s.radius)
	if s is SphereShape3D:
		return Vector3.ONE * s.radius
	if s is CapsuleShape2D:
		return Vector2(s.radius, s.height / 2)
	if s is CapsuleShape3D or s is CylinderShape3D:
		return Vector3(s.radius, s.height / 2, s.radius)
	return null


func along(axis: int, sign: float) -> Variant:
	var d = Vector3.ZERO if deep else Vector2.ZERO
	d[axis] = sign
	return d


func on_screen(p: Variant) -> Vector2:
	return Outlines.spot(v, node.global_transform * p) if deep else Outlines.xf2(v, node) * p


func pace(p: Variant, d: Variant) -> Vector2:
	return way(p, d) if deep else Outlines.xf2(v, node).basis_xform(d)


# Each one: where it is, which side it pulls, and whether it makes the shape rounder or longer.
func handles() -> Array:
	var h = half()
	var s: Resource = node.shape
	var out := []
	if s is SegmentShape2D:
		return [{"end": "a", "p": on_screen(s.a)}, {"end": "b", "p": on_screen(s.b)}]
	if s is WorldBoundaryShape2D:
		return [
			{
				"end": "normal",
				"p":
				on_screen(s.normal * (s.distance + 70 / node.get_global_transform().get_scale().x))
			}
		]
	if h == null:
		return out
	var sides := []
	if s is CircleShape2D or s is CapsuleShape2D:
		sides = [[0, 1, true]]
	# the side you see best
	elif s is SphereShape3D or s is CapsuleShape3D or s is CylinderShape3D:
		var best := 0.0
		for a in [0, 1, 2] if s is SphereShape3D else [0, 2]:
			for g in [1, -1]:
				var w := pace(along(a, g) * h[a], along(a, g))
				if w.x > best:
					best = w.x
					sides = [[a, g, true]]
	if not (s is CircleShape2D or s is SphereShape3D):
		for a in (
			[1]
			if sides or not (s is RectangleShape2D or s is BoxShape3D)
			else range(3 if deep else 2)
		):
			for g in [1, -1]:
				sides.append([a, g, false])
	for x in sides:
		var d = along(x[0], x[1])
		var at = d * h[x[0]]
		var w := pace(at, d)
		var p := on_screen(at)
		# it points right at you
		if p == Vector2.INF or w.length() * (1.0 if not deep else v.dist) < 60 * UI.S and deep:
			continue
		var push := w.normalized() * 16 * UI.S  # just outside, so the edge stays in sight
		out.append(
			{
				"axis": x[0],
				"sign": x[1],
				"round": x[2],
				"p": p + push,
				"way": w,
				"far":
				(
					deep
					and not x[2]
					and (
						(node.global_basis * d).dot(
							v.cam.global_position - node.global_transform * at
						)
						< 0
					)
				)
			}
		)
	return out


func now() -> Dictionary:
	return {"shape": node.shape, "position": node.position}


func grab(p: Vector2) -> Dictionary:
	var best := {"kind": "empty"}
	var near := REACH * UI.S
	for h in handles():
		var d: float = h.p.distance_to(p) + (10 * UI.S if h.get("far", false) else 0.0)
		if d < near:
			near = d
			best = h.merged({"kind": "side", "half": half(), "pos": node.position})
	if best.kind == "empty" and not deep and half() != null:
		var q: Vector2 = Outlines.xf2(v, node).affine_inverse() * p
		if Rect2(-half(), half() * 2).has_point(q):
			best = {"kind": "move", "pos": node.position}
	return best


func pull(p: Vector2) -> void:
	var d: Vector2 = p - act.at
	act.word = "Resize shape"
	if act.kind == "move":
		var up: Transform2D = Outlines.xf2(v, node) * node.transform.affine_inverse()
		var n: Vector2 = act.pos + up.affine_inverse().basis_xform(d)
		node.position = n.snapped(Vector2(4, 4)) if v.snap else n
		act.word = "Move shape"
		return
	var s: Resource = act.before.shape.duplicate()
	if act.has("end"):
		var q: Vector2 = Outlines.xf2(v, node).affine_inverse() * p
		if act.end == "normal":
			s.normal = Vector2.from_angle(snappedf(q.angle(), PI / 12) if v.snap else q.angle())
		else:
			s.set(act.end, q.snapped(Vector2(4, 4)) if v.snap else q)
		node.shape = s
		return
	var step := .1 if deep else 4.0
	var more: float = d.dot(act.way) / act.way.length_squared()
	var h: Variant = act.half
	var a: int = act.axis
	var size: float = h[a] * 2 + more * (2.0 if act.round else 1.0)
	size = maxf(snappedf(size, step) if v.snap else size, step)
	if s is CircleShape2D or s is SphereShape3D:
		s.radius = size / 2
	elif act.round:
		s.radius = size / 2
		if s is CapsuleShape2D or s is CapsuleShape3D:
			s.height = maxf(h[1] * 2, size)
	elif s is RectangleShape2D or s is BoxShape3D:
		var z = s.size
		z[a] = size
		s.size = z
	else:
		if not s is CylinderShape3D:
			size = maxf(size, h[0] * 2)
		s.height = size
	node.shape = s
	# the other side stays put
	if not act.round:
		node.position = (
			act.pos
			+ (
				(
					node.transform.basis
					if deep
					else node.transform.translated(-node.transform.origin)
				)
				* (along(a, act.sign) * (size / 2 - h[a]))
			)
		)
	var spot := on_screen(along(a, act.sign) * size / 2)
	show_tip(str(snappedf(size, .01)), spot)


func dropped() -> void:
	act.before["metadata/" + Solid.KIND] = node.get_meta(Solid.KIND, null)
	node.set_meta(Solid.KIND, Solid.OWN)
	shell.commit(act.word, node, act.before)


# ---- The card ----
func trouble() -> String:
	var up := node.get_parent()
	var stays: bool = up is StaticBody3D
	if node.shape == null:
		return "Pick a shape"
	if not (up is CollisionObject2D or up is CollisionObject3D):
		return "This only works inside a body or an area"
	if node.shape is ConcavePolygonShape3D and not stays:
		return "Exact is for things that don't move. Use Wrapped"
	if not node.scale.is_equal_approx(Vector3.ONE if deep else Vector2.ONE) and things():
		return "It is stretched, so bumps may feel wrong. Fit it again"
	return ""


func refresh() -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var kids := []
	var bad := trouble()
	var hint := "Pull the dots to change its size"
	var any := not things().is_empty()
	for k in DEEP if deep else FLAT:
		if k[0] in ["Wrapped", "Exact"] and not any:
			continue
		var b := UI.button(k[0], k[1], choose.bind(k[2]), "tile")
		b.add_theme_font_size_override("font_size", int(13 * UI.S))
		if node.shape and node.shape.is_class(k[2]):
			for s in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(s, UI.box(UI.TINT))
			for c in ["font_color", "font_hover_color", "icon_normal_color", "icon_hover_color"]:
				b.add_theme_color_override(c, UI.ACCENT)
		b.custom_minimum_size.x = 76 * UI.S
		kids.append(b)
	if any and node.shape and not node.shape.get_class().begins_with("World"):
		var on_fit := func(): fit(node.shape.get_class())
		var f := UI.button("Fit to object" if deep else "Fit to picture", "fit", on_fit, "tile")
		f.custom_minimum_size.x = 76 * UI.S
		f.add_theme_font_size_override("font_size", int(13 * UI.S))
		kids.append(f)
	if node.shape is ConvexPolygonShape3D:
		hint = "Follows the outside, without dents"
	elif node.shape is ConcavePolygonShape3D:
		hint = "Every dent and hole"
	elif node.shape is WorldBoundaryShape3D or node.shape is WorldBoundaryShape2D:
		hint = "It never ends. The arrow points to the free side"
	elif node.shape is ConvexPolygonShape2D or node.shape is ConcavePolygonShape2D:
		hint = "Pick a simple shape to change its size"
	show_card("Shape", bad if bad else hint, bad != "", kids)
	v.overlay.queue_redraw()


func view_paint(w: Control) -> void:
	if w != v or not is_instance_valid(node) or not node.is_inside_tree():
		return
	Outlines.draw(v, Outlines.lines(v, node), UI.ACCENT, 2.5)
	var hs := handles()
	hs.sort_custom(func(a, b): return a.get("far", false) and not b.get("far", false))
	for h in hs:
		if h.get("far", false):
			v.overlay.draw_circle(h.p, 8 * UI.S, Color(0, 0, 0, .4), true, -1, true)
			v.overlay.draw_circle(h.p, 6 * UI.S, Color(UI.INK, .6), true, -1, true)
		else:
			dot(
				h.p,
				(
					act.get("moved", false)
					and act.kind == "side"
					and act.get("axis") == h.get("axis")
					and act.get("sign") == h.get("sign")
					and act.get("end") == h.get("end")
				)
			)
	v.draw_tip()
