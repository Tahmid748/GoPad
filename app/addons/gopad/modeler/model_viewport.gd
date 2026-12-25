@tool
extends "res://addons/gopad/scene/scene_viewport_3d.gd"
## Viewport of the modeler. Shows one part of an object in front of the dimmed scene. Tap to select
## faces, edges or points and drag the arrows to change them; dragging elsewhere orbits.

const Shape := preload("res://addons/gopad/modeler/editable_mesh.gd")
const Ops := preload("res://addons/gopad/modeler/mesh_operations.gd")
const Knife := preload("res://addons/gopad/modeler/knife_tool.gd")
const Share := preload("res://addons/gopad/modeler/mesh_export.gd")
const FRONT := 1 << 20  # a layer only this view's front camera sees
signal changed
signal refused(why: String)
signal snapped(on: bool)
signal other_wanted(part: Node)
signal paint_wanted

var object: Node3D  # The whole object, which may have several parts.
var parts: Array[MeshInstance3D] = []
var collider: CollisionShape3D  # Follows the shape, if the object has just one.
var solids := []  # The parts it stands for.
var shape: Shape  # Null while you still have to choose a part.
var kind := "face"  # What a tap picks: face, edge or point.
var kinds: PanelContainer  # The switch for it.
var picks := []  # Face numbers, edges as Vector2i with the smaller point first, or point numbers.
var tool := "pull"
var cutting := false  # A swipe across the shape cuts it.
var sweeping := false  # Picking many: a finger that slides over the shape picks all it touches.
var sweep := {}  # One such slide: add or take away, how far the finger is and how far we looked.
var slash := {}  # The swipe so far: from, to, what it would cut.
var drawing := false  # Cutting along a line you draw, not with a swipe.
var trail := []  # Its spots so far.
## A freehand line under the finger: its places on screen, and the triangles to find them with.
var stroke := {}
var shade: ColorRect
var coloring := false  # The color row is open.
var wheel := false  # And so is the full picker.
var wheel_box: PanelContainer
var trying := {}  # A color being tried out: becomes one undo step once the finger rests.
var rest := Timer.new()
var shown: Mesh  # The mesh our shape belongs to.
var front: SubViewport
var front_cam: Camera3D
var lines := MeshInstance3D.new()
var tapped := Vector2.ZERO
var glide: Tween  # Moves the camera back when arrows would leave the screen.
var finger: Variant = null  # Where the dragging finger is, until the shape has caught up.


func _init() -> void:
	super()
	shade = ColorRect.new()
	shade.color = Color(.07, .07, .09, .62)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(PRESET_FULL_RECT)
	add_child(shade)
	var c := SubViewportContainer.new()
	c.stretch = true
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.set_anchors_preset(PRESET_FULL_RECT)
	add_child(c)
	front = SubViewport.new()  # its own world, so the level's sun or night can't hide a side
	front.gui_disable_input = true
	front.msaa_3d = Viewport.MSAA_4X
	front.transparent_bg = true
	front.own_world_3d = true
	c.add_child(front)
	for l in studio():
		front.add_child(l)
		l.layers = FRONT
		l.set_meta("stay", true)
	front_cam = Camera3D.new()
	front_cam.fov = cam.fov
	front_cam.cull_mask = FRONT
	front_cam.environment = studio_air(Color.BLACK)
	front_cam.environment.background_mode = Environment.BG_CLEAR_COLOR
	front.add_child(front_cam)
	lines.layers = FRONT
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	front.add_child(lines)
	move_child(overlay, -1)
	picked.connect(func(_n): tap(tapped))
	rest.one_shot = true
	rest.wait_time = .3
	rest.timeout.connect(keep_color)
	add_child(rest)
	changed.connect(show_wheel_box)


## Returns why it can't, or "".
func start(n: Node, from: Control) -> String:
	parts.clear()
	var why := "There is no shape here to change"
	if not n is Node3D:
		return why
	var list: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		list.push_front(n)
	for m: MeshInstance3D in list:
		if not m.is_visible_in_tree():
			continue
		if m != from.root and m.owner != from.root:
			why = "%s can't be reshaped inside a level yet" % n.name
			continue
		var no := "Animated shapes can't be reshaped" if m.skin else Shape.why_not(m.mesh)
		if no == "":
			parts.append(m)
		else:
			why = no
	if parts.is_empty():
		return why
	root = from.root
	yaw = from.yaw
	tilt = from.tilt
	snap = from.snap
	sel = null
	shape = null
	kind = "face"
	tool = "pull"
	coloring = false
	cutting = false
	sweeping = false
	sweep = {}
	slash = {}
	var w := root.get_viewport().find_world_3d()
	port.world_3d = w
	cam.environment = from.cam.environment
	cam.current = true
	front_cam.current = true
	shade.visible = not making or root.find_children("*", "MeshInstance3D", true, false).size() > 1
	object = n
	collider = Share.only_collider(n, root)
	var is_editable := func(m): return m.is_visible_in_tree() and m.mesh
	solids = Share.solid_parts(collider, list.filter(is_editable))
	if parts.size() == 1:
		open(parts[0])
	else:
		stand_in(parts)
	look_at_it(n)
	show_kinds()
	return ""


func show_kinds() -> void:
	if kinds == null:
		kinds = PanelContainer.new()
		kinds.set_anchors_preset(PRESET_CENTER_TOP)
		kinds.grow_horizontal = GROW_DIRECTION_BOTH
		kinds.offset_top = 12 * UI.scale
		resized.connect(
			func():
				kinds.offset_top = (
					(12 if UI.wide or not (making or UI.phone) else 76) * UI.scale
					+ UI.safe_edges(self)[1]
				)
		)
		add_child(kinds)
		kinds.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 18, 6, 6))
	for c in kinds.get_children():
		kinds.remove_child(c)
		c.queue_free()
	kinds.visible = shape != null  # Below the drop-down, which stays while making.
	kinds.offset_top = (
		(12 if UI.wide or not (making or UI.phone) else 76) * UI.scale + UI.safe_edges(self)[1]
	)
	var e := UI.safe_edges(self)  # It shares the top row there.
	var short: bool = UI.wide and making and size.x - e[0] - e[2] < 705 * UI.scale
	var kind_button := func(t):
		var b := UI.button(
			"" if short else t[0], t[1], use_kind.bind(t[1]), "on" if kind == t[1] else ""
		)
		b.tooltip_text = t[0]
		return b
	kinds.add_child(
		UI.row([["Faces", "face"], ["Edges", "edge"], ["Points", "point"]].map(kind_button))
	)
	kinds.reset_size()


func use_kind(k: String) -> void:
	if k == kind:
		return
	keep_color()
	kind = k
	picks = []
	tool = "pull" if k == "face" else "move"
	coloring = false
	cutting = false
	trail = []
	show_kinds()
	redraw()
	changed.emit()


func open(m: MeshInstance3D, fresh := true) -> void:
	sel = m
	picks = []
	trail = []
	shape = Shape.from_node(m)
	shown = m.mesh
	if fresh and shape and shape.faces.size() > Shape.MANY:
		refused.emit.call_deferred("%d faces. Reshaping may feel slow" % shape.faces.size())
	stand_in([m])
	redraw()


func stop() -> void:
	keep_color()
	wheel = false
	cutting = false
	sweeping = false
	sweep = {}
	slash = {}
	trail = []
	stroke = {}
	if wheel_box:
		wheel_box.hide()
	stop_one(true)
	pts.clear()
	multi = {}
	sel = null
	shape = null
	shown = null
	picks = []
	parts.clear()
	object = null
	collider = null
	solids = []
	stand_in([])
	lines.mesh = null


## After undo or redo: the object may have another shape now, or be gone. False if it is gone.
func reload() -> bool:
	if shape == null:
		return parts.all(func(m): return is_instance_valid(m) and m.is_inside_tree())
	if not has_sel() or sel.mesh == null:
		return false
	if sel.mesh == shown:
		return true
	var was := picks
	var old := shape
	open(sel, false)
	if shape == null:
		return false
	# The same points still have the same numbers.
	if kind == "face":
		picks = was.filter(func(f): return f < shape.faces.size())
	elif old.faces == shape.faces:
		picks = was
	redraw()
	changed.emit()
	return true


## Copies of the parts, drawn in front of the dimmed level.
func stand_in(list: Array) -> void:
	for c in front.get_children():
		if c != front_cam and c != lines and not c.has_meta("stay"):
			front.remove_child(c)
			c.queue_free()
	for m: MeshInstance3D in list:
		var c := MeshInstance3D.new()
		c.name = "Copy"
		c.layers = FRONT
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		front.add_child(c)
		dress(c, m)


func dress(c: MeshInstance3D, m: MeshInstance3D) -> void:
	c.mesh = m.mesh
	c.global_transform = m.global_transform
	c.material_override = m.material_override
	for i in m.mesh.get_surface_count():
		c.set_surface_override_material(i, m.get_surface_override_material(i))


func redraw() -> void:
	if has_sel() and shape:
		var c := front.get_node_or_null("Copy")
		if c:
			dress(c, sel)
		lines.global_transform = sel.global_transform
		lines.mesh = line_mesh()
	overlay.queue_redraw()


## Face outlines and the tint on picked faces, nudged towards the camera so they sit on the surface.
func line_mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	var v := PackedVector3Array()
	var t := PackedVector3Array()
	var look: Material = shape.materials[shape.mats[0]]  # Seen on light and dark shapes.
	var ink: Color = (
		Color("26262b")
		if look is BaseMaterial3D and look.albedo_color.get_luminance() > .5
		else UI.INK
	)
	for e in shape.edges():
		v.append(shape.points[e.x])
		v.append(shape.points[e.y])
	if kind == "face":
		for f: int in picks:
			for k in shape.triangles(f):
				t.append(shape.points[shape.faces[f][k]])
	for x in [
		[v, Mesh.PRIMITIVE_LINES, Color(ink, .5 if kind == "face" else .85)],
		[t, Mesh.PRIMITIVE_TRIANGLES, Color(UI.ACCENT, .55)]
	]:
		if x[0].is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = x[0]
		m.add_surface_from_arrays(x[1], a)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = x[2]
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.use_z_clip_scale = true
		mat.z_clip_scale = .9998
		m.surface_set_material(m.get_surface_count() - 1, mat)
	return m


func aim() -> void:
	super()  # Keeps the nudge on the outlines small, or hidden ones show through.
	front_cam.global_transform = cam.global_transform
	front_cam.near = maxf(dist * .05, .001)


func zoom(f: float, _at: Vector2) -> void:
	dist = clampf(dist / f, .3, farthest())
	aim()


func what() -> Node:
	return sel if has_sel() else object


func find() -> void:
	look_at_it()


func look_at_it(n: Node = null) -> void:
	var b := bounds(n if n else sel if sel else parts[0])
	if UI.phone:
		fill_gap(b)
		return
	target = b.get_center()
	dist = clampf(b.size.length() * 2.4, .4, 60)
	aim()


## If an arrow has no room on screen, step back until it does.
func make_room() -> void:
	if arrows().is_empty() or fits():
		return
	var was := [target, dist]
	var b := bounds(sel)
	target = b.get_center()
	aim()
	if UI.phone:
		into_gap(b)
	# A phone has little room: rather a shorter arrow than a tiny object.
	for i in 4 if UI.phone else 20:
		if fits():
			break
		dist *= 1.1
		aim()
		if UI.phone:
			into_gap(b)
	var to := [target, dist]
	target = was[0]
	dist = was[1]
	aim()
	if glide:
		glide.kill()
	glide = create_tween()
	var move_camera := func(t: float):
		target = was[0].lerp(to[0], t)
		dist = lerpf(was[1], to[1], t)
		aim()
	glide.tween_method(move_camera, 0.0, 1.0, .2).set_ease(Tween.EASE_OUT).set_trans(
		Tween.TRANS_CUBIC
	)


## Arrows stay clear of a phone's buttons.
func in_view(p: Vector2) -> Vector2:
	if not UI.phone:
		return super(p)
	var r := gap().grow(-20 * UI.scale)
	return p.clamp(r.position, r.end)


func fits() -> bool:
	var a := arrows()
	return a.values().all(func(x): return x.at.is_equal_approx(x.free))


func down(id: int, p: Vector2, alt: bool) -> void:
	if glide:
		glide.kill()
	super(id, p, alt)
	if (
		sweeping
		and pts.size() == 1
		and not alt
		and one.get("kind") == ""
		and (by_shape(p) or kind != "face" and near_at(p) != null)
	):
		one.sweep = true
	if (
		cutting
		and pts.size() == 1
		and not alt
		and one.get("kind") == ""
		and (place(p) != null if drawing else by_shape(p))
	):
		one.cut = true


func moved(id: int, p: Vector2) -> void:
	if one.get("cut", false) and one.id == id and multi.is_empty():
		if one.kind == "" and p.distance_to(one.at) >= 7 * UI.scale:
			one.kind = "draw" if drawing else "cut"
			begin_cut(one.at)
	if (
		one.get("sweep", false)
		and one.id == id
		and multi.is_empty()
		and one.kind == ""
		and p.distance_to(one.at) >= 7 * UI.scale
	):
		one.kind = "sweep"
		begin_sweep(one.at)
	super(id, p)
	if one.get("kind") == "sweep":
		sweep.to = p
	if one.get("kind") == "cut":
		slash.to = p
		slash.moved = true
	if one.get("kind") == "draw" and stroke.line[-1].distance_to(p) > 3 * UI.scale:
		stroke.line.append(p)
		overlay.queue_redraw()


func pick(p: Vector2) -> Node:
	tapped = p
	return null


## No hold gesture here, but keep up with the finger, once per frame.
func _process(_dt: float) -> void:
	if finger != null:
		var p: Vector2 = finger
		finger = null
		follow(p)
	if sweep:
		go_on()
	if slash.get("moved", false):
		slash.moved = false
		plan_cut()
		overlay.queue_redraw()


func tap(p: Vector2) -> void:
	keep_color()
	if shape == null:
		var best: MeshInstance3D
		var near := INF
		for m in parts:
			var d := ray(p, m, m.mesh.get_faces())
			if d.y < near:
				near = d.y
				best = m
		if best:
			open(best)
			look_at_it()
			show_kinds()
	elif cutting and drawing:
		add_spot(p)
		return
	else:
		var x: Variant = face_at(p) if kind == "face" else near_at(p)
		# Another part of the object? work on that one.
		if x == null and making:
			var h := hit(p)
			if h and h.node != sel and h.node is MeshInstance3D:
				other_wanted.emit(h.node)
				return
		if kind != "face":
			cutting = false
		# A miss lets go, but not while picking many.
		if x == null:
			picks = picks if sweeping else []
		elif x in picks:
			picks.erase(x)
		else:
			picks.append(x)
		# One point can't turn or grow.
		if kind == "point" and picks.size() < 2:
			tool = "move"
		redraw()
		make_room()
	changed.emit()


func face_at(p: Vector2) -> Variant:
	var v := PackedVector3Array()
	var of := PackedInt32Array()
	for f in shape.faces.size():
		for k in shape.triangles(f):
			v.append(shape.points[shape.faces[f][k]])
			of.append(f)
	var h := ray(p, sel, v)
	return of[int(h.x) * 3] if h.x >= 0 else null


## The edge or point closest to the finger that isn't hidden behind the shape, or null.
func near_at(p: Vector2) -> Variant:
	var x: Transform3D = sel.global_transform
	var found := []
	var reach := 26 * UI.scale
	var from := cam.project_ray_origin(p)
	var to := from + cam.project_ray_normal(p) * 500
	for e: Variant in shape.edges() if kind == "edge" else range(shape.points.size()):
		var spot: Vector3
		if kind == "edge":
			var a := x * shape.points[e.x]
			var b := x * shape.points[e.y]
			if cam.is_position_behind(a) or cam.is_position_behind(b):
				continue
			spot = Geometry3D.get_closest_points_between_segments(from, to, a, b)[1]
		else:
			spot = x * shape.points[e]
			if cam.is_position_behind(spot):
				continue
		var far := cam.unproject_position(spot).distance_to(p)
		if far <= reach:
			found.append([far, e, spot])
	found.sort_custom(func(a, b): return a[0] < b[0])
	var v := PackedVector3Array()
	if found:
		for f in shape.faces.size():
			for k in shape.triangles(f):
				v.append(shape.points[shape.faces[f][k]])
	for f: Array in found.slice(0, 12):
		var spot: Vector3 = f[2]
		var hit := ray(cam.unproject_position(spot), sel, v)
		if hit.y >= spot.distance_to(from) * .995:
			return f[1]
	return null


## The nearest triangle facing you, as (its number, distance). (-1, INF) if there is none.
func ray(p: Vector2, m: Node3D, v: PackedVector3Array) -> Vector2:
	var out := Vector2(-1, INF)
	var x := m.global_transform
	var inv := x.affine_inverse()
	var from := cam.project_ray_origin(p)
	var a := inv * from
	var d := inv.basis * cam.project_ray_normal(p)
	for i in range(0, v.size(), 3):
		if (v[i + 2] - v[i]).cross(v[i + 1] - v[i]).dot(d) >= 0:
			continue
		var h: Variant = Geometry3D.ray_intersects_triangle(a, d, v[i], v[i + 1], v[i + 2])
		if h != null and (x * h).distance_to(from) < out.y:
			out = Vector2(i / 3, (x * h).distance_to(from))
	return out


func use_tool(t: String) -> void:
	tool = t
	make_room()
	overlay.queue_redraw()
	changed.emit()


## name -> {at: on screen, free: where it would be on an endless screen, axis: direction in the
## shape, pull: screen distance for one metre}
func arrows() -> Dictionary:
	if not has_sel() or shape == null or picks.is_empty() or cutting or sweeping:
		return {}
	var n := Ops.way(shape, moving() if kind == "face" else touching())
	if n == Vector3.ZERO:
		if tool == "pull" and kind == "face":
			return {}
		n = Vector3.UP
	var mid := heart()
	if cam.is_position_behind(mid):
		return {}
	var at := cam.unproject_position(mid)
	var out := {}
	match tool:
		"turn", "size":
			var free := at + (Vector2(100, 0) if tool == "turn" else Vector2(72, 72)) * UI.scale
			return {tool: {"at": in_view(free), "free": free, "axis": n, "pull": Vector2.RIGHT}}
		# On the edge that is easiest to push, nearest the bottom of the screen.
		"shrink":
			var best := -INF
			for e: Array in Ops.rim(shape, moving()):
				var axis := Ops.inwards(shape, e)
				var pull := on_screen(axis, mid)
				var spot := cam.unproject_position(
					sel.global_transform * ((shape.points[e[0]] + shape.points[e[1]]) / 2)
				)
				if pull.length() < 1:
					continue
				var score := pull.length() / px_per_metre(mid) - pull.normalized().y * .2
				if score > best:
					best = score
					var free := spot - pull.normalized() * 34 * UI.scale
					out = {"in": {"at": in_view(free), "free": free, "axis": axis, "pull": pull}}
			return out
	var dirs := {"out": n}
	if kind != "face":
		dirs = {"up": Vector3.UP, "side": Vector3.RIGHT, "depth": Vector3.BACK}
		# No face can grow that way.
		if kind == "edge" and tool == "pull":
			for k: String in dirs.keys():
				if picks.all(func(e): return Ops.along(shape, e, dirs[k])):
					dirs.erase(k)
	elif tool == "move":
		dirs.across = n.cross(Vector3.UP if absf(n.y) < .9 else Vector3.BACK).normalized()
		dirs.along = n.cross(dirs.across).normalized()
	var scale := px_per_metre(mid)
	var reach := 60 if UI.wide else 88
	for k: String in dirs:
		var axis: Vector3 = dirs[k]
		var pull := on_screen(axis, mid)
		# It points at you or away: use a slanted arrow instead.
		if pull.length() < scale * .3:
			pull = (
				Vector2(-.7, .7)
				* scale
				* (1.0 if (sel.global_basis * axis).dot(cam.global_basis.z) >= 0 else -1.0)
			)
		elif not k in ["out", "up"] and (pull.x < -.01 or (absf(pull.x) <= .01 and pull.y > 0)):
			pull = -pull
			axis = -axis
		var free := at + pull.normalized() * reach * UI.scale
		for o in out:
			if out[o].free.distance_to(free) < 50 * UI.scale:
				free = at + pull.normalized() * (reach + 60) * UI.scale
		out[k] = {"at": in_view(free), "free": free, "axis": axis, "pull": pull}
	return out


func px_per_metre(p: Vector3) -> float:
	return (
		size.y
		/ (
			2
			* tan(deg_to_rad(cam.fov) / 2)
			* maxf((p - cam.global_position).dot(-cam.global_basis.z), .05)
		)
	)


## How far one metre along an axis goes on screen at this spot, leaving out perspective.
func on_screen(axis: Vector3, p: Vector3) -> Vector2:
	var world: Vector3 = (sel.global_basis * axis).normalized()
	return Vector2(world.dot(cam.global_basis.x), -world.dot(cam.global_basis.y)) * px_per_metre(p)


## Pull and Shrink treat separate groups of faces on their own; the arrow belongs to the first.
func moving() -> Array:
	# Face numbers stay the same during a drag.
	if ed.has("group"):
		return ed.group
	return Ops.groups(shape, picks)[0] if kind == "face" and tool in ["pull", "shrink"] else picks


func heart() -> Vector3:
	return sel.global_transform * core(shape)


func core(s: Shape) -> Vector3:
	return Ops.middle(s, moving()) if kind == "face" else Ops.mean(s, corners())


## The points that move when what you picked moves.
func corners() -> Array:
	if kind == "face":
		return Ops.points_of(shape, picks)
	if kind == "point":
		return picks
	var out := {}
	for e: Vector2i in picks:
		out[e.x] = true
		out[e.y] = true
	return out.keys()


## The faces around picked edges or points.
func touching() -> Array:
	var who := corners()
	var touches_selection := func(f): return who.any(func(p): return p in shape.faces[f])
	return range(shape.faces.size()).filter(touches_selection)


func handles() -> Dictionary:
	var a := arrows()
	var out := {}
	for k in a:
		out[k] = a[k].at
	return out


func state(n: Node) -> Dictionary:
	# The mesh must come first: it decides how many materials there are.
	var out := {"mesh": n.mesh}
	for i in n.mesh.get_surface_count():
		out["surface_material_override/%d" % i] = n.get_surface_override_material(i)
	return out


func start_edit(p: Vector2, mode: String) -> void:
	ed = arrows().get(mode, {})
	ed.at = p
	ed.mode = mode
	ed.base = shape
	ed.tip = ""
	ed.room = Ops.room(shape, picks) if kind == "face" else INF
	ed.group = moving()
	ed.picks = picks
	ed.who = corners()
	ed.mid = core(shape)
	ed.amount = 0.0
	# Metres in the level for one unit in the shape.
	ed.long = (sel.global_basis * ed.axis).length()
	one.word = {"size": "Resize"}.get(tool, tool.capitalize())


func edit(p: Vector2) -> void:
	finger = p


func follow(p: Vector2) -> void:
	if one.get("kind") != "edit" or ed.is_empty():
		return
	var d: Vector2 = p - ed.at
	var next: Shape
	var amount := 0.0
	var grown: Array = ed.picks
	match ed.mode:
		"turn":
			amount = d.x * .012 / UI.scale
			if snap:
				amount = snappedf(amount, PI / 12)
			tip = "%d°" % roundi(rad_to_deg(amount))
		"size":
			amount = clampf((d.x + d.y) * .005 / UI.scale, -.95, 9)
			if snap:
				amount = maxf(snappedf(amount, .1), -.9)
			tip = "%d%%" % roundi((1 + amount) * 100)
		_:
			var by: float = d.dot(ed.pull) / ed.pull.length_squared()
			if snap:
				by = snappedf(by, step() * (.5 if tool == "shrink" else 1.0))
			amount = by / ed.long
			if ed.mode == "out" and amount < 0:
				amount = maxf(amount, -maxf(ed.room - .02 / ed.long, 0))
			if ed.mode == "in":
				amount = maxf(amount, 0)
			tip = "%s m" % snappedf(amount * ed.long, .01)
	if not is_equal_approx(amount, ed.amount):
		if is_zero_approx(amount):
			put_back()
			ed.amount = 0.0
		else:
			match tool:
				"pull" when kind == "edge":
					var got := Ops.pull_edges(ed.base, ed.picks, ed.axis * amount)
					next = got[0]
					grown = got[1]
				"pull":
					next = Ops.pull(ed.base, picks, amount)
				"shrink":
					next = Ops.shrink(ed.base, picks, amount)
				"turn":
					next = Ops.turn(ed.base, ed.who, ed.mid, ed.axis, amount)
				"size":
					next = Ops.resize(ed.base, ed.who, ed.mid, 1 + amount)
				_:
					next = Ops.shift(ed.base, ed.who, ed.axis * amount)
			# No room: stay at the last good shape.
			if next == null or not next.problems().is_empty():
				tip = ed.tip
			else:
				ed.amount = amount
				shape = next
				picks = grown
				put(next.bake())
				redraw()
	ed.tip = tip
	tip_at = in_view(arrows().get(ed.mode, {"at": p}).at - Vector2(0, 34) * UI.scale)
	overlay.queue_redraw()


## Small things need smaller steps.
func step() -> float:
	return .1 if bounds(sel).get_longest_axis_size() >= .5 else .02


## A change made with one tap.
func begin(mode: String) -> void:
	keep_color()
	super(mode)


func apply(word: String, next: Shape) -> void:
	keep_color()
	if next == null or not next.problems().is_empty():
		refused.emit("That would break the shape")
		return
	var before := state(sel)
	shape = next
	put(next.bake())
	redraw()
	committed.emit("%s %s" % [word, sel.name], sel, before)
	changed.emit()


func delete() -> void:
	var next := Ops.remove(shape, picks) if kind == "face" else Ops.dissolve(shape, picks)
	if next == null:
		refused.emit(
			"Keep at least one face" if kind == "face" else "This one holds the shape together"
		)
		return
	var was := picks
	picks = []
	apply("Delete", next)
	if shape != next:
		picks = was
		redraw()
		changed.emit()


func mirror() -> void:
	var next := Ops.mirror(shape, picks[0])
	if next == null:
		refused.emit("Something sticks out past this face")
		return
	picks = []
	apply("Mirror", next)
	look_at_it()


func set_snap(on: bool) -> void:
	snap = on
	snapped.emit(on)
	changed.emit()


func save_object() -> void:
	var f := Share.save_object(object)
	refused.emit(
		(
			"Couldn't save it"
			if f == ""
			else "%s is now in the Add menu" % f.get_file().get_basename().capitalize()
		)
	)


func export() -> void:
	var f := Share.export_glb(object)
	refused.emit("Couldn't export it" if f == "" else "Exported to " + f.trim_prefix("res://"))


## The collision for the shape as it is now, or null to leave it alone.
func new_solid() -> Shape3D:
	return Share.solid(collider, solids) if is_instance_valid(collider) and sel in solids else null


func show_colors() -> void:
	coloring = not coloring
	changed.emit()


func show_wheel() -> void:
	wheel = not wheel
	changed.emit()


func show_wheel_box() -> void:
	var on: bool = (
		wheel
		and coloring
		and has_sel()
		and shape != null
		and kind == "face"
		and not picks.is_empty()
	)
	if wheel_box:
		wheel_box.visible = on
	if not on:
		return
	var m: Material = shape.materials[shape.mats[picks[0]]]
	var c: Color = m.albedo_color if m is StandardMaterial3D else Color.WHITE
	if wheel_box == null:
		wheel_box = PanelContainer.new()
		wheel_box.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 18, 12, 12))
		wheel_box.set_anchors_preset(PRESET_TOP_RIGHT)
		wheel_box.grow_horizontal = GROW_DIRECTION_BEGIN
		wheel_box.offset_right = -12 * UI.scale
		wheel_box.offset_top = 76 * UI.scale
		add_child(wheel_box)
		var box := preload("res://addons/gopad/gui/color_field.gd").new()
		box.setup(c)
		box.bar.hide()
		box.picker.show()
		box.changed.connect(try_color)
		var s := ScrollContainer.new()
		s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		s.add_child(box)
		wheel_box.add_child(s)
		box.minimum_size_changed.connect(fit_wheel)
		resized.connect(fit_wheel)
	elif trying.is_empty():
		wheel_box.get_child(0).get_child(0).show_value(c)
	fit_wheel()


## It scrolls when the screen is short.
func fit_wheel() -> void:
	var s: Control = wheel_box.get_child(0)
	s.custom_minimum_size.y = minf(
		s.get_child(0).get_combined_minimum_size().y,
		size.y - (230 if not UI.wide else 190) * UI.scale
	)
	wheel_box.offset_right = -12 * UI.scale - UI.safe_edges(self)[2]
	wheel_box.offset_top = (12 if UI.wide else 76) * UI.scale + UI.safe_edges(self)[1]
	wheel_box.reset_size()


## Shows at once, while the finger is still moving.
func try_color(c: Color) -> void:
	if shape == null or picks.is_empty():
		return
	if trying.is_empty():
		trying = {"before": state(sel), "base": shape}
	shape = Ops.color(trying.base, picks, c)
	put(shape.bake())
	redraw()
	rest.start()


func keep_color() -> void:
	rest.stop()
	if trying.is_empty():
		return
	var before: Dictionary = trying.before
	trying = {}
	if has_sel():
		committed.emit("Color %s" % sel.name, sel, before)
		changed.emit()


func paint_faces(c: Color) -> void:
	keep_color()
	apply("Color", Ops.color(shape, picks, c))


## The new mesh carries its own materials.
func put(m: ArrayMesh) -> void:
	sel.mesh = m
	shown = m
	for i in m.get_surface_count():
		sel.set_surface_override_material(i, null)


func put_back() -> void:
	for k in one.before:
		sel.set(k, one.before[k])
	shape = ed.base
	picks = ed.picks
	shown = sel.mesh
	redraw()


func stop_one(cancel: bool) -> void:
	var editing: bool = one.get("kind") == "edit" and has_sel()
	var swipe: bool = one.get("kind") == "cut" and has_sel()
	var drew: bool = one.get("kind") == "draw" and has_sel()
	if editing and finger != null and not cancel:
		follow(finger)
	finger = null
	if one.get("kind") == "sweep":
		end_sweep(cancel)
	if editing and cancel:
		put_back()
	super(cancel)
	ed = {}
	if swipe:
		end_cut(cancel)
	if drew:
		end_stroke(cancel)
	if editing:
		make_room()


func set_sweeping(on: bool) -> void:
	keep_color()
	sweeping = on
	sweep = {}
	cutting = false
	coloring = false
	if kind == "point" and picks.size() < 2:
		tool = "move"
	redraw()
	make_room()
	changed.emit()


## Starting on something picked takes away instead.
func begin_sweep(p: Vector2) -> void:
	sweep = {"before": picks.duplicate(), "at": p, "to": p, "first": true, "add": true}
	var v := PackedVector3Array()
	var of := PackedInt32Array()
	if kind == "face":
		for f in shape.faces.size():
			for k in shape.triangles(f):
				v.append(shape.points[shape.faces[f][k]])
				of.append(f)
		var net := TriangleMesh.new()
		if net.create_from_faces(v):
			sweep.net = net
			sweep.of = of


## Look under the whole way the finger went, a bit each frame.
func go_on() -> void:
	if not has_sel() or shape == null or (sweep.at == sweep.to and not sweep.first):
		return
	var n := 0
	var most := 40 if kind == "face" else 4
	var changes := false
	while n < most and (sweep.first or sweep.at != sweep.to):
		if not sweep.first:
			sweep.at = sweep.at.move_toward(sweep.to, (7 if kind == "face" else 14) * UI.scale)
		n += 1
		var x: Variant = under(sweep.at)
		if x != null:
			if not sweep.has("touched"):
				sweep.touched = true
				sweep.add = not x in picks
			if sweep.add != (x in picks):
				changes = true
				if sweep.add:
					picks.append(x)
				else:
					picks.erase(x)
		sweep.first = false
	if changes:
		redraw()
		changed.emit()


func under(p: Vector2) -> Variant:
	if kind != "face":
		return near_at(p)
	if not sweep.has("net"):
		return face_at(p)
	var inv: Transform3D = sel.global_transform.affine_inverse()
	var way: Vector3 = (inv.basis * cam.project_ray_normal(p)).normalized()
	var h: Dictionary = sweep.net.intersect_ray(inv * cam.project_ray_origin(p), way)
	if h.is_empty():
		return null
	var f: int = sweep.of[int(h.face_index) * 3]
	return f if shape.normal(f).dot(way) < 0 else null


func end_sweep(cancel: bool) -> void:
	if sweep.is_empty():
		return
	if cancel:
		picks = sweep.before
	else:
		while sweep.at != sweep.to or sweep.first:
			go_on()
	sweep = {}
	redraw()
	changed.emit()


func pick_more(how: String) -> void:
	var got := picks
	match how:
		"All":
			got = Ops.every(shape, kind)
		"None":
			got = []
		"Swap":
			got = Ops.every(shape, kind).filter(func(x): return not x in picks)
		"Grow":
			got = Ops.grow(shape, kind, picks)
		"Same side":
			got = Ops.same_side(shape, picks)
		"Loop":
			got = Ops.loop(shape, kind, picks)
			if got.size() == picks.size():
				refused.emit(
					{
						"face": "Pick two faces next to each other first",
						"edge": "No loop goes on from here",
						"point": "Pick two points on one line first"
					}[kind]
				)
	picks = got
	redraw()
	changed.emit()


func set_cutting(on: bool) -> void:
	keep_color()
	cutting = on
	sweeping = false
	coloring = false
	slash = {}
	trail = []
	if on and drawing:
		picks = []
		redraw()
	make_room()
	overlay.queue_redraw()
	changed.emit()


## Picked points are joined; picked edges are cut through their middles, and the new points are
## picked so they can be moved right away.
func cut_picked() -> void:
	if kind == "point":
		var next := Ops.connect_points(shape, picks)
		if next == null:
			refused.emit("Pick two points on the same face, not next to each other")
			return
		apply("Cut", next)
		return
	new_points(Ops.cut_edges(shape, picks), "Cut")


func connect_faces() -> void:
	var got: Array = Ops.connect_faces(shape, picks)
	if got[0] == null:
		refused.emit(got[1])
		return
	var was := picks
	picks = []
	apply("Connect", got[0])
	if shape != got[0]:
		picks = was
		redraw()
		changed.emit()


func add_points() -> void:
	new_points(Ops.add_points(shape, picks), "Add points to")


## got: the shape, its new points
func new_points(got: Array, word: String) -> void:
	apply(word, got[0])
	if shape == got[0]:
		kind = "point"
		tool = "move"
		picks = got[1]
		show_kinds()
		redraw()
		make_room()
		changed.emit()


## Starting on the shape or right beside it cuts; starting further away still looks around.
func by_shape(p: Vector2) -> bool:
	if shape == null:
		return false
	var flat := PackedVector2Array()
	var x: Transform3D = sel.global_transform
	for q in shape.points:
		if cam.is_position_behind(x * q):
			return true
		flat.append(cam.unproject_position(x * q))
	var hull := Geometry2D.convex_hull(flat)
	if Geometry2D.is_point_in_polygon(p, hull):
		return true
	for i in hull.size() - 1:
		if (
			Geometry2D.get_closest_point_to_segment(p, hull[i], hull[i + 1]).distance_to(p)
			< 70 * UI.scale
		):
			return true
	return false


func begin_cut(p: Vector2) -> void:
	if drawing:
		keep_color()
		stroke = {"line": PackedVector2Array([p])}
		return
	keep_color()
	slash = {"from": p, "to": p, "tris": PackedVector3Array(), "of": PackedInt32Array(), "got": {}}
	for f in shape.faces.size():
		for k in shape.triangles(f):
			slash.tris.append(shape.points[shape.faces[f][k]])
			slash.of.append(f)


func plan_cut() -> void:
	var plane: Variant = cut_plane()
	slash.got = {}
	if plane != null:
		slash.got = Ops.slice(shape, plane, picks)
	if slash.got.is_empty():
		tip = ""
	tip_at = in_view(slash.to - Vector2(0, 34) * UI.scale)


## Straight into the face the swipe crosses most. Corners near its ends catch it; with Snap on it
## lines up with the shape and the grid.
func cut_plane() -> Variant:
	tip = ""
	var seen := {}
	var x: Transform3D = sel.global_transform
	var inv := x.affine_inverse()
	for i in 41:
		var p: Vector2 = slash.from.lerp(slash.to, i / 40.0)
		var h := ray(p, sel, slash.tris)
		if h.x < 0:
			continue
		var f: int = slash.of[int(h.x) * 3]
		if picks and not f in picks:
			continue
		if not seen.has(f):
			seen[f] = []
		seen[f].append(inv * (cam.project_ray_origin(p) + cam.project_ray_normal(p) * h.y))
	var face := -1
	for f: int in seen:
		if face < 0 or seen[f].size() > seen[face].size():
			face = f
	if face < 0 or seen[face].size() < 2:
		return null
	var a: Vector3 = seen[face][0]
	var b: Vector3 = seen[face][-1]
	var c := shape.faces[face]
	var n := shape.normal(face)
	var i := catch(a, c)
	var j := catch(b, c)
	if i >= 0 and j >= 0 and not absi(i - j) in [0, 1, c.size() - 1]:
		a = shape.points[c[i]]
		b = shape.points[c[j]]
		tip = "Corner to corner"
		var across := (b - a).cross(n).normalized()
		return Plane(across, across.dot(a))
	var away := (b - a).cross(n).normalized()
	var off := away.dot((a + b) / 2)
	if away == Vector3.ZERO:
		return null
	if snap:
		for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			if absf(axis.dot(away)) < .95:
				continue
			var mid := shape.size_box().get_center().dot(axis)
			var one_step: float = step() / (sel.global_basis * axis).length()
			away = axis
			off = mid + snappedf(axis.dot((a + b) / 2) - mid, one_step)
			tip = "Middle" if is_equal_approx(off, mid) else ""
			break
	return Plane(away, off)


## The corner within a finger's reach, or -1.
func catch(p: Vector3, c: PackedInt32Array, reach := 26 * UI.scale) -> int:
	var x: Transform3D = sel.global_transform
	var at := cam.unproject_position(x * p)
	var best := -1
	var near := reach
	for i in c.size():
		var d := cam.unproject_position(x * shape.points[c[i]]).distance_to(at)
		if d < near:
			near = d
			best = i
	return best


func end_cut(cancel: bool) -> void:
	if cancel:
		slash = {}
		return
	plan_cut()
	tip = ""
	var got: Dictionary = slash.got
	slash = {}
	if got.is_empty():
		refused.emit("Swipe right across %s" % ("the picked faces" if picks else "the shape"))
		return
	var had := shape.faces.size()
	var was := picks.duplicate()
	apply("Cut", got.shape)
	# Both halves stay picked.
	if shape == got.shape and was:
		picks = was + range(had, shape.faces.size())
		redraw()
		changed.emit()


func set_drawing(on: bool) -> void:
	drawing = on
	trail = []
	# A drawn line may go anywhere.
	if on:
		picks = []
	redraw()
	changed.emit()


func take_back() -> bool:
	if trail.is_empty():
		return false
	trail.pop_back()
	overlay.queue_redraw()
	changed.emit()
	return true


## Where a finger meets the shape: [face, place in the shape], or null.
func place(p: Vector2) -> Variant:
	if not has_sel() or shape == null:
		return null
	var v := PackedVector3Array()
	var of := PackedInt32Array()
	for f in shape.faces.size():
		for k in shape.triangles(f):
			v.append(shape.points[shape.faces[f][k]])
			of.append(f)
	return place_in(p, v, of)


func place_in(p: Vector2, v: PackedVector3Array, of: PackedInt32Array) -> Variant:
	var h := ray(p, sel, v)
	return (
		[
			of[int(h.x) * 3],
			(
				sel.global_transform.affine_inverse()
				* (cam.project_ray_origin(p) + cam.project_ray_normal(p) * h.y)
			)
		]
		if h.x >= 0
		else null
	)


## The same as a spot for the cut. Corners and edges catch it; with Snap on, the grid does too.
func spot_of(got: Array, reach: float, grid: bool) -> Dictionary:
	var f: int = got[0]
	var at: Vector3 = got[1]
	var c := shape.faces[f]
	var i := catch(at, c, reach)
	if i >= 0:
		return Knife.corner(shape, c[i])
	var x: Transform3D = sel.global_transform
	var here := cam.unproject_position(x * at)
	var near := reach * .7
	var e := Vector2i(-1, -1)
	for k in c.size():
		var a := shape.points[c[k]]
		var b := shape.points[c[(k + 1) % c.size()]]
		var d := (
			cam
			. unproject_position(x * Geometry3D.get_closest_point_to_segment(at, a, b))
			. distance_to(here)
		)
		if d < near:
			near = d
			e = Ops.key(c[k], c[(k + 1) % c.size()])
	if e.x >= 0:
		var way := shape.points[e.y] - shape.points[e.x]
		var to := (
			on_grid(at)
			if grid and way.abs()[way.abs().max_axis_index()] > way.length() * .999
			else at
		)
		return Knife.on_edge(
			shape, e, clampf((to - shape.points[e.x]).dot(way) / way.length_squared(), 0, 1)
		)
	var n := shape.normal(f)
	if grid and n.abs()[n.abs().max_axis_index()] > .999:
		var to := on_grid(at)
		to -= n * n.dot(to - at)
		# The grid may put it right on an edge.
		for k in c.size():
			var a := shape.points[c[k]]
			var b := shape.points[c[(k + 1) % c.size()]]
			var q := Geometry3D.get_closest_point_to_segment(to, a, b)
			if q.distance_to(to) < Knife.near_of(shape):
				var key := Ops.key(c[k], c[(k + 1) % c.size()])
				var way := shape.points[key.y] - shape.points[key.x]
				return Knife.on_edge(
					shape, key, (q - shape.points[key.x]).dot(way) / way.length_squared()
				)
		if Geometry2D.is_point_in_polygon(
			Knife.lay_flat(shape, f, [to])[0], Knife.outline(shape, f)
		):
			at = to
	return Knife.on_face(f, at)


## Counted from the middle, like the swipe.
func on_grid(p: Vector3) -> Vector3:
	var mid := shape.size_box().get_center()
	var out := p
	for i in 3:
		var s: float = step() / sel.global_basis[i].length()
		out[i] = mid[i] + snappedf(p[i] - mid[i], s)
	return out


func add_spot(p: Vector2) -> void:
	if closes(p):
		finish_cut(true)
		return
	var got: Variant = place(p)
	# Just beside it still counts.
	for i in 8:
		if got == null:
			got = place(p + Vector2.from_angle(i * PI / 4) * 14 * UI.scale)
	if got == null:
		return
	var spot := spot_of(got, 26 * UI.scale, snap)
	if trail and Knife.same(trail[-1], spot, Knife.near_of(shape)):
		return
	if trail.size() > 2 and Knife.same(trail[0], spot, Knife.near_of(shape)):
		finish_cut(true)
		return
	if trail and Knife.route(shape, [trail[-1], spot]).is_empty():
		refused.emit("Too far round. Tap somewhere closer")
		return
	trail.append(spot)
	overlay.queue_redraw()
	changed.emit()


func closes(p: Vector2) -> bool:
	return trail.size() > 2 and spot_on_screen(trail[0]).distance_to(p) < 26 * UI.scale


func spot_on_screen(s: Dictionary) -> Vector2:
	return cam.unproject_position(sel.global_transform * s.at)


## A freehand line: only the places where it bends are kept. Coming back to where it began closes
## it.
func end_stroke(cancel: bool) -> void:
	var line: PackedVector2Array = stroke.line
	stroke = {}
	overlay.queue_redraw()
	if cancel:
		return
	var long := 0.0
	var was := trail.duplicate()
	var v := PackedVector3Array()
	var of := PackedInt32Array()
	for i in line.size() - 1:
		long += line[i].distance_to(line[i + 1])
	var shut := (
		closes(line[-1])
		if trail
		else long > 90 * UI.scale and line[0].distance_to(line[-1]) < 26 * UI.scale
	)
	for f in shape.faces.size():
		for k in shape.triangles(f):
			v.append(shape.points[shape.faces[f][k]])
			of.append(f)
	var some := bends(line, 5 * UI.scale)
	if shut:
		some.remove_at(some.size() - 1)
	for i in some.size():
		var got: Variant = place_in(some[i], v, of)
		if got == null:
			continue
		var spot := spot_of(got, (20 if i == 0 or i == some.size() - 1 else 8) * UI.scale, false)
		if (
			trail
			and (
				Knife.same(trail[-1], spot, Knife.near_of(shape))
				or Knife.route(shape, [trail[-1], spot]).is_empty()
			)
		):
			continue
		trail.append(spot)
	if shut and trail.size() > 2:
		finish_cut(true, was)
		return
	changed.emit()


static func bends(line: PackedVector2Array, off: float) -> PackedVector2Array:
	if line.size() < 3:
		return line
	var far := 0.0
	var at := 0
	for i in range(1, line.size() - 1):
		var d := line[i].distance_to(
			Geometry2D.get_closest_point_to_segment(line[i], line[0], line[-1])
		)
		if d > far:
			far = d
			at = i
	if far < off:
		return PackedVector2Array([line[0], line[-1]])
	var a := bends(line.slice(0, at + 1), off)
	a.remove_at(a.size() - 1)
	return a + bends(line.slice(at), off)


func finish_cut(closed := false, was: Variant = null) -> void:
	var got: Array = Knife.cut(shape, trail, closed)
	if got[0] == null or not got[0].problems().is_empty():
		refused.emit(got[1] if got[0] == null else "That would break the shape")
		# A freehand line goes as it came.
		if was != null:
			trail = was
		overlay.queue_redraw()
		changed.emit()
		return
	var f: int = trail[0].faces[0]
	var alone := closed and trail.all(func(s): return Knife.inside(s) and s.faces[0] == f)
	trail = []
	picks = []
	if alone:
		cutting = false
		kind = "face"
		tool = "pull"
		show_kinds()
	apply("Cut", got[0])
	# The new face is ready to pull.
	if alone and shape == got[0]:
		picks = [f]
		redraw()
		make_room()
		changed.emit()


func draw_trail() -> void:
	if stroke:
		overlay.draw_polyline(stroke.line, UI.ACCENT, 4 * UI.scale, true)
	if trail.is_empty():
		return
	var way := Knife.route(shape, trail)
	var x: Transform3D = sel.global_transform
	var eye := x.affine_inverse() * cam.global_position
	if way:
		for i in way.faces.size():
			var a: Vector3 = way.nodes[i].at
			var b: Vector3 = way.nodes[i + 1].at
			var f: int = way.faces[i]
			if cam.is_position_behind(x * a) or cam.is_position_behind(x * b):
				continue
			overlay.draw_line(
				cam.unproject_position(x * a),
				cam.unproject_position(x * b),
				UI.ACCENT if f < 0 or shape.normal(f).dot(eye - a) > 0 else Color(UI.ACCENT, .3),
				4 * UI.scale,
				true
			)
	for i in trail.size():
		dot(trail[i].at, 9 if i == 0 and trail.size() > 2 else 6, UI.INK if i == 0 else UI.ACCENT)


func marks() -> Array:
	return []


func paint() -> void:
	if not has_sel() or shape == null:
		return
	# Dots to aim for, on the side facing you.
	if kind == "point" and shape.points.size() < 1500:
		var seen := {}
		var eye: Vector3 = sel.global_transform.affine_inverse() * cam.global_position
		for f in shape.faces.size():
			if shape.normal(f).dot(eye - shape.points[shape.faces[f][0]]) > 0:
				for p in shape.faces[f]:
					seen[p] = true
		for p: int in seen:
			if not p in picks:
				dot(shape.points[p], 4.5, UI.INK)
	if kind == "point":
		for p: int in picks:
			dot(shape.points[p], 8, UI.ACCENT)
	if kind == "edge":
		for e: Vector2i in picks:
			var from: Vector3 = sel.global_transform * shape.points[e.x]
			var to: Vector3 = sel.global_transform * shape.points[e.y]
			if not cam.is_position_behind(from) and not cam.is_position_behind(to):
				overlay.draw_line(
					cam.unproject_position(from),
					cam.unproject_position(to),
					UI.ACCENT,
					5 * UI.scale,
					true
				)
	if cutting and drawing:
		draw_trail()
		return
	if slash:
		var eye2: Vector3 = sel.global_transform.affine_inverse() * cam.global_position
		overlay.draw_line(slash.from, slash.to, Color(UI.INK, .55), 2 * UI.scale, true)
		if slash.got:
			for c: Array in slash.got.cuts:
				var s: Shape = slash.got.shape
				var from: Vector3 = s.points[c[0]]
				var to: Vector3 = s.points[c[1]]
				if s.normal(c[2]).dot(eye2 - from) > 0:
					overlay.draw_line(
						cam.unproject_position(sel.global_transform * from),
						cam.unproject_position(sel.global_transform * to),
						UI.ACCENT,
						5 * UI.scale,
						true
					)
		draw_tip()
	var a := arrows()
	if a.is_empty():
		return
	var mid := cam.unproject_position(heart())
	for k in a:
		if one.get("kind") == "edit" and ed.mode != k:
			continue
		var p: Vector2 = a[k].at
		var d: Vector2 = a[k].pull.normalized()
		var r := 21 * UI.scale
		if k in ["turn", "size"]:
			draw_handle(p, k)
			continue
		if k != "in":
			overlay.draw_line(mid, p, UI.ACCENT, 3 * UI.scale, true)
		overlay.draw_circle(p, r + 2 * UI.scale, Color(0, 0, 0, .35), true, -1, true)
		overlay.draw_circle(
			p, r, UI.ACCENT if k in ["out", "in", "up"] else UI.PANEL, true, -1, true
		)
		var ink := UI.ON if k in ["out", "in", "up"] else UI.INK
		var side := d.orthogonal() * 6 * UI.scale
		overlay.draw_polyline(
			[p + d * 1 * UI.scale + side, p + d * 8 * UI.scale, p + d * 1 * UI.scale - side],
			ink,
			2.500 * UI.scale,
			true
		)
		overlay.draw_line(p - d * 8 * UI.scale, p + d * 8 * UI.scale, ink, 2.500 * UI.scale, true)
	overlay.draw_circle(mid, 5 * UI.scale, UI.ACCENT, true, -1, true)
	draw_tip()


func dot(p: Vector3, r: float, c: Color) -> void:
	var w: Vector3 = sel.global_transform * p
	if cam.is_position_behind(w):
		return
	var at := cam.unproject_position(w)
	overlay.draw_circle(at, (r + 1.5) * UI.scale, Color(0, 0, 0, .5), true, -1, true)
	overlay.draw_circle(at, r * UI.scale, c, true, -1, true)
