@tool
extends "res://addons/gopad/scene/scene_viewport.gd"
## Viewport for 3D scenes. Drag an object to slide it, or its arrows to move it along one axis.

var box: SubViewportContainer
var port: SubViewport
var cam: Camera3D
var target := Vector3(4, .2, 0)
var dist := 22.0
var yaw := .5
var tilt := .5
var tris := {}
var ed := {}
## In Make a 3D object: one object in empty space, so there is no floor to keep to.
var making := false
var lamps := []  # Only for looking, in scenes without a light or sky of their own.
var plain: Environment


func _init() -> void:
	super()
	box = SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_preset(PRESET_FULL_RECT)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	port = SubViewport.new()
	port.gui_disable_input = true
	port.msaa_3d = Viewport.MSAA_4X
	cam = Camera3D.new()
	cam.fov = 42
	cam.cull_mask = (1 << 20) - 1
	port.add_child(cam)
	lamps = studio()
	for l in lamps:
		l.hide()
		port.add_child(l)
	plain = studio_air(Color("2a3448"))
	box.add_child(port)
	add_child(box)
	make_overlay()


func set_root(r: Node) -> void:
	root = r
	tris.clear()
	if live():
		port.world_3d = r.get_viewport().find_world_3d()
		cam.current = true
	aim()


func preview_light() -> void:
	if not live():
		return
	var sky := not root.find_children("*", "WorldEnvironment", true, false).is_empty()
	var sun := (
		root is DirectionalLight3D
		or not root.find_children("*", "DirectionalLight3D", true, false).is_empty()
	)
	lamps[0].visible = not sun
	lamps[1].visible = not sun and not sky
	cam.environment = null if sky else plain


## Soft light from all around, for building things. No side is dark, none is burnt out, each has its
## own shade, and nothing shines differently when you look from elsewhere.
static func studio() -> Array:
	var out := []
	for x in [[Vector3(-.27, -.77, -.58), .55], [Vector3(.8, .5, .3), .25]]:
		var l := DirectionalLight3D.new()
		l.basis = Basis.looking_at(x[0])
		l.light_energy = x[1]
		l.light_specular = 0
		l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		out.append(l)
	return out


static func studio_air(behind: Color) -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = behind
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = .58
	return e


func aim() -> void:
	cam.position = target + Vector3(sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt)) * dist
	cam.look_at_from_position(cam.position, target)
	overlay.queue_redraw()


func look(d: Vector2) -> void:
	yaw -= d.x * .007 / UI.scale
	tilt = clampf(tilt + d.y * .006 / UI.scale, -1.5, 1.5)  # Also from below.
	aim()


func pan(d: Vector2) -> void:
	var k := dist / size.y * .78
	target -= Vector3(cos(yaw), 0, -sin(yaw)) * d.x * k
	# Up and down as you see it from above: across the ground.
	if making or tilt < .35:
		target += cam.global_basis.y * d.y * k
	else:
		target -= Vector3(sin(yaw), 0, cos(yaw)) * d.y * k
	aim()


func zoom(f: float, _at: Vector2) -> void:
	dist = clampf(dist / f, .5, farthest())
	aim()


func farthest() -> float:
	return maxf(8, bounds(root).size.length() * 8) if making and live() else 120.0


## The part of a phone's screen that no button covers.
func gap() -> Rect2:
	var e := UI.safe_edges(self)
	var at := Vector2(e[0] + 12 * UI.scale, e[1] + (74 if UI.wide else 138) * UI.scale)
	return Rect2(
		at,
		(
			Vector2(
				size.x - e[2] - 12 * UI.scale,
				size.y - UI.safe_bottom(self) - (88 if UI.wide else 180) * UI.scale
			)
			- at
		)
	)


## Shows all of a box in that part, from the same side.
func fill_gap(b: AABB) -> void:
	target = b.get_center()
	dist = clampf(b.size.length() * 2.4, .4, 60)
	aim()
	var free := gap()
	for i in 6:
		var r := on_glass(b)
		dist = clampf(dist * maxf(r.size.x / free.size.x, r.size.y / free.size.y) / .85, .3, 120)
		aim()
	into_gap(b)


func into_gap(b: AABB) -> void:
	for i in 3:
		var off := (on_glass(b).get_center() - gap().get_center()) / px_at(b.get_center())
		target += cam.global_basis.x * off.x - cam.global_basis.y * off.y
		aim()


## The box as it shows on screen.
func on_glass(b: AABB) -> Rect2:
	var r := Rect2(cam.unproject_position(b.position), Vector2.ZERO)
	for i in 8:
		r = r.expand(cam.unproject_position(b.get_endpoint(i)))
	return r


func focus_on(n: Node) -> void:
	var b := bounds(n)
	if UI.phone and making and b.size != Vector3.ZERO:
		fill_gap(b)
		return
	target = b.get_center()
	dist = clampf(b.size.length() * 3.0, 4, 40)
	aim()


## True when there is something to see but it is off the screen or no more than a speck.
func what() -> Node:
	return root


## Everything worth looking at: huge things like the sea don't count.
func things() -> AABB:
	if what() != root or making:
		return bounds(what())
	var out := AABB()
	for n in root.get_children():
		if not n is Node3D or n is Light3D or n is Camera3D or not n.visible:
			continue
		var b := bounds(n)
		if b.size.length() < 60:
			out = b if out.size == Vector3.ZERO else out.merge(b)
	return out


var seen_from := Transform3D()
var was_lost := false


func lost() -> bool:
	if not live() or not what() is Node3D or (what() == root and root.get_child_count() == 0):
		return false
	# A level can be big: look again only when you move.
	if what() == root and not making and cam.global_transform == seen_from:
		return was_lost
	seen_from = cam.global_transform
	was_lost = false
	var b := things()
	if b.size == Vector3.ZERO:
		return false
	var hides_box := func(p):
		return range(8).all(func(i): return p.is_point_over(b.get_endpoint(i)))
	was_lost = (
		b.size.length() * px_at(b.get_center()) < size.y * .1 or cam.get_frustum().any(hides_box)
	)
	return was_lost


## Screen distance for one metre there.
func px_at(p: Vector3) -> float:
	return (
		size.y / (2 * tan(deg_to_rad(cam.fov) / 2) * maxf(p.distance_to(cam.global_position), .05))
	)


## Too close to see what it is, inside it, or looking somewhere else.
func bad_view(n: Node) -> bool:
	var b := bounds(n)
	if b.size == Vector3.ZERO:
		return false
	var is_behind := func(p): return p.is_point_over(b.get_center())
	return (
		b.grow(b.size.length() * .1).has_point(cam.global_position)
		or b.size.length() * px_at(b.get_center()) > size.length() * 1.6
		or cam.get_frustum().any(is_behind)
	)


func find() -> void:
	seen_from = Transform3D()
	if making:
		focus_on(root)
	elif has_sel() and sel is Node3D:
		focus_on(sel)
	elif UI.phone and things().size != Vector3.ZERO:
		fill_gap(things())
	else:
		var b := things()
		target = b.get_center()
		dist = clampf(b.size.length(), 4, 60)
		aim()


func bounds(n: Node) -> AABB:
	var out := AABB()
	var first := true
	var list := n.find_children("*", "VisualInstance3D", true, false)
	if n is VisualInstance3D:
		list.append(n)
	for v in list:
		if v is Light3D:
			continue
		var b: AABB = v.global_transform * v.get_aabb()
		out = b if first else out.merge(b)
		first = false
	if first and n is Node3D:
		out = Outlines.box3(n)
		first = out.size == Vector3.ZERO
	if first and n is Node3D:
		out = AABB(n.global_position - Vector3.ONE * .3, Vector3.ONE * .6)
	return out


func marks() -> Array:
	var lights_scene := func(n):
		return (n is Light3D or n is Camera3D) and n.get_parent() == root and n.is_visible_in_tree()
	return root.find_children("*", "", true, false).filter(lights_scene) if live() else []


func hit(p: Vector2) -> Dictionary:
	var from := cam.project_ray_origin(p)
	var to := from + cam.project_ray_normal(p) * 500.0
	for n in marks():
		if (
			not cam.is_position_behind(n.global_position)
			and cam.unproject_position(n.global_position).distance_to(p) < 24 * UI.scale
		):
			return {"node": n, "point": n.global_position}
	var best := {}
	var near := INF
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		var inv := m.global_transform.affine_inverse()
		var a := inv * from
		var b := inv * to
		if m.mesh.get_aabb().grow(.001).intersects_segment(a, b) == null:
			continue
		var id := m.mesh.get_instance_id()
		if not tris.has(id):
			tris[id] = m.mesh.generate_triangle_mesh()
		if tris[id] == null:
			continue
		var r: Dictionary = tris[id].intersect_segment(a, b)
		if r.is_empty():
			continue
		var w: Vector3 = m.global_transform * r.position
		if w.distance_to(from) < near:
			near = w.distance_to(from)
			best = {"node": m, "point": w}
	# Pictures in 3D, which may always face you.
	for q: SpriteBase3D in root.find_children("*", "SpriteBase3D", true, false):
		if not q.is_visible_in_tree():
			continue
		var x := q.global_transform
		var size := x.basis.get_scale()
		if q.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
			x.basis = cam.global_basis * Basis.from_scale(size)
		var t := q.generate_triangle_mesh()
		if t:
			var inv := x.affine_inverse()
			var r: Dictionary = t.intersect_segment(inv * from, inv * to)
			if r and (x * r.position).distance_to(from) < near:
				near = (x * r.position).distance_to(from)
				best = {"node": q, "point": x * r.position}
	return best


func pick(p: Vector2) -> Node:
	var mark: Node = Outlines.icon_at(self, p)
	if mark:
		return mark
	var h := hit(p)
	return top_object(h.node) if h else null


## In Make a drag looks around until you tap a shape.
func can_drag(n: Node) -> bool:
	return n is Node3D and (not making or n == sel)


func ground(p: Vector2) -> Vector3:
	var h := hit(p)
	if h:
		return h.point
	var g = Plane(Vector3.UP, 0).intersects_ray(
		cam.project_ray_origin(p), cam.project_ray_normal(p)
	)
	return g if g != null and g.distance_to(target) < 60 else target


func screen_box() -> Rect2:
	var b := bounds(sel)
	var r := Rect2(cam.unproject_position(b.get_center()), Vector2.ZERO)
	for i in 8:
		if not cam.is_position_behind(b.get_endpoint(i)):
			r = r.expand(cam.unproject_position(b.get_endpoint(i)))
	return r


func handles() -> Dictionary:
	if (
		not has_sel()
		or not sel is Node3D
		or locked(sel)
		or cam.is_position_behind(sel.global_position)
	):
		return {}
	var r := screen_box()
	var k := 34 * UI.scale
	var h := {
		"lift": in_view(Vector2(r.get_center().x, r.position.y - k)),
		"slide": in_view(Vector2(r.position.x - k, r.get_center().y)),
		"turn": in_view(Vector2(r.end.x + k, r.get_center().y))
	}
	if not (sel is Light3D or sel is Camera3D):
		h.size = in_view(r.end + Vector2(k, k) * .7)
	if h.has("size") and h.size.distance_to(h.turn) < 50 * UI.scale:
		h.size.y = h.turn.y + 50 * UI.scale
	return h


func handle_at(p: Vector2) -> String:
	var hs := handles()
	for h in hs:
		if hs[h].distance_to(p) < 27 * UI.scale:
			return h
	return ""


## Sideways as you see it now: the level direction closest to the screen's left-right.
func side_axis() -> Vector3:
	return Vector3.RIGHT if absf(cos(yaw)) >= absf(sin(yaw)) else Vector3.BACK


func state(n: Node) -> Dictionary:
	return {"transform": n.transform}


func top_at(x: float, z: float) -> float:
	var y := -INF
	for b: AABB in ed.solids:
		if x >= b.position.x and x <= b.end.x and z >= b.position.z and z <= b.end.z:
			y = maxf(y, b.end.y)
	return y


func start_edit(p: Vector2, mode: String) -> void:
	var h := hit(p) if mode == "move" else {}
	var y: float = h.point.y if h else sel.global_position.y
	ed = {
		"mode": mode,
		"at": p,
		"pos": sel.global_position,
		"rot": sel.rotation,
		"scale": sel.scale,
		"y": y,
		"from": on_plane(p, y),
		"solids": []
	}
	# Nearly level with the floor, where a small drag would send things far away.
	var toward := cam.global_basis.z
	ed.flat = absf(toward.y) < .25
	# Along the side you are looking at: up and down from the front, across from above.
	if making:
		var n := (
			Vector3.RIGHT
			if absf(toward.x) > maxf(absf(toward.y), absf(toward.z))
			else Vector3.UP if absf(toward.y) > absf(toward.z) else Vector3.BACK
		)
		ed.plane = Plane(n, n.dot(h.point if h else ed.pos))
		ed.from = ed.plane.intersects_ray(cam.project_ray_origin(p), cam.project_ray_normal(p))
	ed.depth = maxf((ed.pos - cam.global_position).dot(-toward), .1)
	ed.up = -1.0 if toward.y < 0 else 1.0
	ed.axis = side_axis()
	var way := cam.unproject_position(ed.pos + ed.axis) - cam.unproject_position(ed.pos)
	ed.pull = way / maxf(way.length_squared(), 1.0)  # Finger distance to level distance.
	for n in root.get_children():
		if n != sel and n is PhysicsBody3D and n.visible:
			ed.solids.append(bounds(n))
	var t := top_at(ed.pos.x, ed.pos.z)
	ed.above = ed.pos.y - (t if t > -INF and t <= ed.pos.y + .01 else 0.0)


func on_plane(p: Vector2, y: float) -> Variant:
	var v = Plane(Vector3.UP, y).intersects_ray(
		cam.project_ray_origin(p), cam.project_ray_normal(p)
	)
	return v if v != null and v.distance_to(cam.position) < 150 else null


func edit(p: Vector2) -> void:
	var d: Vector2 = p - ed.at
	var s := func(v, g): return snappedf(v, g) if snap else v
	match ed.mode:
		"move":
			if making:
				var to: Variant = ed.plane.intersects_ray(
					cam.project_ray_origin(p), cam.project_ray_normal(p)
				)
				if to != null and ed.from != null:
					sel.global_position = (
						ed.pos
						+ ((to - ed.from).snapped(Vector3.ONE * .1) if snap else to - ed.from)
					)
				return
			var by: Vector3
			if ed.flat:
				var k: float = 2 * tan(deg_to_rad(cam.fov) / 2) * ed.depth / size.y
				by = (
					Vector3(cos(yaw), 0, -sin(yaw)) * d.x * k
					+ Vector3(sin(yaw), 0, cos(yaw)) * d.y * k * 4 * ed.up
				)
			else:
				var w = on_plane(p, ed.y)
				if w == null or ed.from == null:
					return
				by = w - ed.from
			var n: Vector3 = ed.pos + by.limit_length(ed.depth * 3)
			n.x = s.call(n.x, .5)
			n.z = s.call(n.z, .5)
			n.y = ed.pos.y
			if snap and not (sel is Light3D or sel is Camera3D):
				var t := top_at(n.x, n.z)
				n.y = (t if t > -INF else 0.0) + ed.above
			sel.global_position = n
		"lift":
			sel.global_position.y = s.call(ed.pos.y - d.y * dist / size.y * .78, .25)
			tip = "Height " + str(snappedf(sel.global_position.y, .01))
		"slide":
			var a: Vector3 = ed.axis
			sel.global_position = ed.pos + a * d.dot(ed.pull)
			if snap:
				sel.global_position = (
					ed.pos * (Vector3.ONE - a) + a * snappedf(sel.global_position.dot(a), .5)
				)
			tip = (
				("Side " if a == Vector3.RIGHT else "Depth ")
				+ str(snappedf(sel.global_position.dot(a), .01))
			)
		"turn":
			sel.rotation.y = s.call(ed.rot.y + d.x * .012 / UI.scale, PI / 12)
			tip = str(roundi(rad_to_deg(wrapf(sel.rotation.y, -PI, PI)))) + "°"
		"size":
			var f := clampf(1 + (d.x + d.y) * .005 / UI.scale, .1, 10)
			if snap:
				f = maxf(snappedf(f, .1), .1)
			sel.scale = ed.scale * f
			tip = str(roundi(f * 100)) + "%"
	var r := screen_box()
	tip_at = in_view(Vector2(r.get_center().x, r.position.y - 62 * UI.scale))


func paint() -> void:
	for n in marks():
		if cam.is_position_behind(n.global_position):
			continue
		var p := cam.unproject_position(n.global_position)
		overlay.draw_circle(
			p, 17 * UI.scale, UI.ACCENT if n == sel else Color(UI.PANEL, .85), true, -1, true
		)
		var t := UI.icon(
			"camera" if n is Camera3D else "sun" if n is DirectionalLight3D else "lamp", 20
		)
		overlay.draw_texture(t, p - t.get_size() / 2, UI.ON if n == sel else UI.INK)
	Outlines.paint(self)
	if is_instance_valid(guest) and "own_handles" in guest:
		return
	if not has_sel() or not sel is Node3D:
		return
	if not (sel is Light3D or sel is Camera3D):
		var b := bounds(sel)
		for i in 8:
			for bit in [1, 2, 4]:
				if i & bit:
					continue
				var a := b.get_endpoint(i)
				var c := b.get_endpoint(i | bit)
				if cam.is_position_behind(a) or cam.is_position_behind(c):
					continue
				overlay.draw_line(
					cam.unproject_position(a),
					cam.unproject_position(c),
					UI.ACCENT,
					2 * UI.scale,
					true
				)
	if not one.is_empty() and one.kind == "edit":
		if ed.mode == "lift":
			var b2 := bounds(sel)
			var base := Vector3(b2.get_center().x, 0, b2.get_center().z)
			var foot := Vector3(base.x, b2.position.y, base.z)
			var t2 := top_at(base.x, base.z)
			base.y = t2 if t2 > -INF else 0.0
			if not cam.is_position_behind(base) and not cam.is_position_behind(foot):
				overlay.draw_dashed_line(
					cam.unproject_position(foot),
					cam.unproject_position(base),
					UI.INK,
					2 * UI.scale,
					6 * UI.scale
				)
		if ed.mode == "slide":
			var c2 := bounds(sel).get_center()
			var e1: Vector3 = c2 - ed.axis * 4
			var e2: Vector3 = c2 + ed.axis * 4
			if not cam.is_position_behind(e1) and not cam.is_position_behind(e2):
				overlay.draw_dashed_line(
					cam.unproject_position(e1),
					cam.unproject_position(e2),
					UI.INK,
					2 * UI.scale,
					6 * UI.scale
				)
		draw_tip()
		return
	var hs := handles()
	for h in hs:
		draw_handle(hs[h], h)
