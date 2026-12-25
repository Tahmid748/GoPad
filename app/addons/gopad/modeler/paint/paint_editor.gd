@tool
extends "res://addons/gopad/scene/editors/node_editor.gd"
# Paint: drag a finger over an object and color appears under it. Drag beside it to look around.
# paint_doc.gd lays out each part and puts the paint on; here are the fingers, the bar and the history.

const Doc := preload("res://addons/gopad/modeler/paint/paint_document.gd")
const Sheet := preload("res://addons/gopad/modeler/paint/paint_texture.gd")
const Tips := preload("res://addons/gopad/modeler/paint/paint_brush.gd")
const Bar := preload("res://addons/gopad/modeler/paint/paint_toolbar.gd")
const ALONE := 1 << 21  # a layer only for looking at the object from below, without the ground
static var last_color := Color(Bar.COLORS[3])
static var last_big := .4
static var last_soft := false

var docs: Array[Doc] = []
var tip := Tips.new()
var tool := "paint"  # paint, erase, fill, pick or picture
var brush := "color"  # what Paint and Fill use: color or pattern
var open := ""  # what is open above the bar: patterns or more
var whole := false  # Fill does everything
var sharp := false
var wheel := false
var wheel_box: PanelContainer
var big := .4
var panel := PanelContainer.new()
var picture: Image
var picture_tex: Texture2D
var room := AABB()
var was_at := []  # the level's camera, to put back
var alone := false

var mode := ""  # what the finger does: look, paint, fill or picture
var began := 0
var at := Vector2.ZERO
var todo := []  # spots on screen the brush still has to reach
var last := {}  # the last hit
var used := {}  # doc -> what its part had when this stroke began, {} if that didn't change
var wet := {}  # docs with paint the screen hasn't got yet
var peek := 0  # show the brush size until then
var slowest := 0  # microseconds, for the tests


# is there anything to paint? Quick, so it doesn't look inside the shapes
static func can(n: Node, root: Node) -> bool:
	var list := n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		list.append(n)
	var matches := func(m):
		return (
			m.is_visible_in_tree()
			and m.mesh
			and (m == root or m.owner == root)
			and not m.skin
			and not m.get_active_material(0) is ShaderMaterial
		)
	return list.any(matches)


func start() -> String:
	if not node is Node3D:
		return "Only 3D objects can be painted"
	var why := "There is no shape here to paint"
	var list: Array = node.find_children("*", "MeshInstance3D", true, false)
	var root: Node = shell.root()
	if node is MeshInstance3D:
		list.push_front(node)
	for m: MeshInstance3D in list:
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		if m != root and m.owner != root:
			why = "%s can't be painted inside a level yet" % node.name
			continue
		var no: String = Doc.why_not(m)
		var d: Doc = Doc.open(m) if no == "" else null
		if d:
			docs.append(d)
		elif no != "":
			why = no
	if docs.is_empty():
		return why
	Sheet.watch(shell.plugin)
	shell.plugin.scene_saved.connect(on_saved)
	sharp = docs[0].sharp
	tip.color = last_color
	tip.soft = last_soft
	big = last_big
	var v: Control = shell.v3
	was_at = [v.target, v.dist, v.yaw, v.tilt]
	v.sel = null
	room = v.bounds(node)
	v.target = room.get_center()
	v.dist = clampf(room.size.length() * 2.6, .5, 80)
	v.aim()
	panel.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 20, 8, 8))
	panel.set_anchors_preset(PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = GROW_DIRECTION_BOTH
	panel.grow_vertical = GROW_DIRECTION_BEGIN
	add_child(panel)
	look()
	resized.connect(look)
	return ""


func stop() -> void:
	if mode != "":
		view_up(shell.v3, at, false)
	if shell.plugin.scene_saved.is_connected(on_saved):
		shell.plugin.scene_saved.disconnect(on_saved)
	last_color = tip.color
	last_big = big
	last_soft = tip.soft
	var v: Control = shell.v3
	set_alone(false)
	if was_at:
		v.target = was_at[0]
		v.dist = was_at[1]
		v.yaw = was_at[2]
		v.tilt = was_at[3]
		v.aim()
	v.sel = shell.sel if is_instance_valid(shell.sel) else null


func dock() -> float:
	return panel.size.y / UI.S + 8 if UI.phone else 118.0


# what is saved stays as it is; go on in a new picture
func on_saved(_f: String) -> void:
	for d in docs:
		d.frozen = d.mesh != null


# undo may have changed what is on the object
func refresh() -> void:
	if mode != "":
		return
	for i in docs.size():
		if not is_instance_valid(docs[i].part) or docs[i].fits():
			continue
		var d: Doc = Doc.open(docs[i].part)
		if d:
			docs[i] = d
	if sharp != docs[0].sharp:
		sharp = docs[0].sharp
		look()
	send_all()


# ---- The bar ----
func look() -> void:
	if not is_inside_tree():
		return
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()
	panel.add_child(Bar.build(self))
	panel.reset_size()
	var low := -maxf(12 * UI.S, UI.safe_bottom(shell))
	panel.offset_bottom = low
	panel.offset_top = low
	look_wheel()
	if UI.phone and shell.editor == self:
		shell.arrange.call_deferred()


func toggle(what: String) -> void:
	open = "" if open == what else what
	look()


func use_tool(t: String) -> void:
	tool = t
	tip.kind = "erase" if t == "erase" else brush
	look()


func use_color(c: Color) -> void:
	tip.color = c
	if tool in ["erase", "pick", "picture"]:
		tool = "paint"
	# wood stays wood; a color means plain paint
	if brush == "pattern" and not tip.pattern in Tips.TINTED:
		brush = "color"
	tip.kind = brush
	look()


func use_pattern(w: String) -> void:
	# tap again for plain paint
	if brush == "pattern" and tip.pattern == w:
		brush = "color"
	else:
		brush = "pattern"
		tip.pattern = w
	if tool != "fill":
		tool = "paint"
	tip.kind = brush
	look()


func swatch(w: String) -> Texture2D:
	var i: Image = Image.create_empty(Tips.SIZE, Tips.SIZE, false, Image.FORMAT_RGBA8)
	i.fill(UI.INK if tip.color.get_luminance() < .5 else UI.FIELD2)
	i.blend_rect(Tips.tile(w, tip.color), Rect2i(0, 0, Tips.SIZE, Tips.SIZE), Vector2i.ZERO)
	return ImageTexture.create_from_image(i)


func set_soft(on: bool) -> void:
	tip.soft = on
	look()


func set_whole(on: bool) -> void:
	whole = on
	look()


func set_big(v: float) -> void:
	big = v
	peek = Time.get_ticks_msec() + 900
	shell.v3.overlay.queue_redraw()


# in the level
func radius() -> float:
	return room.get_longest_axis_size() * lerpf(.012, .32, big * big)


func set_sharp(on: bool) -> void:
	sharp = on
	used.clear()
	for i in docs.size():
		var old := docs[i]
		var d: Doc = Doc.open(old.part, 1 if on else 0)
		if d == null:
			continue
		docs[i] = d
		if d.looks.any(func(l): return not l.meta.is_empty()):
			touch(d)
	commit("Sharp pixels" if on else "Smooth paint")
	look()


func clear() -> void:
	var t := Tips.new()
	t.kind = "erase"
	for d in docs:
		if d.looks.any(func(l): return not l.meta.is_empty()) or d.mesh:
			touch(d)
			d.fill(range(d.patches.size()), t)
	open = ""
	commit("Remove paint")
	look()


func show_wheel() -> void:
	wheel = not wheel
	look()


# the same picker as everywhere else
func look_wheel() -> void:
	if wheel_box:
		wheel_box.visible = wheel
	if not wheel:
		return
	if wheel_box == null:
		wheel_box = PanelContainer.new()
		wheel_box.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 18, 12, 12))
		wheel_box.set_anchors_preset(PRESET_TOP_RIGHT)
		wheel_box.grow_horizontal = GROW_DIRECTION_BEGIN
		wheel_box.offset_right = -12 * UI.S
		wheel_box.offset_top = 76 * UI.S
		add_child(wheel_box)
		var box := preload("res://addons/gopad/gui/color_field.gd").new()
		box.setup(tip.color)
		box.bar.hide()
		box.picker.show()
		box.changed.connect(func(c): try_color(c))
		box.minimum_size_changed.connect(fit_wheel)
		var s := ScrollContainer.new()
		s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		s.add_child(box)
		wheel_box.add_child(s)
	wheel_box.get_child(0).get_child(0).show_value(tip.color)
	fit_wheel()


func try_color(c: Color) -> void:
	use_color(c)


func fit_wheel() -> void:
	var s: Control = wheel_box.get_child(0)
	s.custom_minimum_size.y = minf(
		s.get_child(0).get_combined_minimum_size().y, size.y - (250 if not UI.wide else 190) * UI.S
	)
	wheel_box.offset_top = (12 if UI.wide else 76) * UI.S
	wheel_box.reset_size()


func choose_picture() -> void:
	var on_picture := func(paths: Array): use_picture(paths[0])
	load("res://addons/gopad/file_system/file_picker.gd").pick(shell, "Picture", on_picture)


func use_picture(f: String) -> void:
	var i: Image = Sheet.pixels(load(f) as Texture2D)
	if i == null:
		shell.toast("Couldn't open that picture")
		return
	var most := maxi(i.get_width(), i.get_height())
	if most > 512:
		i.resize(
			maxi(i.get_width() * 512 / most, 1),
			maxi(i.get_height() * 512 / most, 1),
			Image.INTERPOLATE_LANCZOS
		)
	picture = i
	picture_tex = ImageTexture.create_from_image(i)
	tool = "picture"
	open = ""
	look()
	shell.toast("Tap the object to stamp it")


# ---- Fingers ----
# level -> doc
func inside(d: Doc, p: Vector3) -> Vector3:
	return (d.part.global_transform.affine_inverse() * p) * d.aspect


func outside(d: Doc, p: Vector3) -> Vector3:
	return d.part.global_transform * (p / d.aspect)


# level size of one unit
func bigness(d: Doc) -> float:
	var s := d.part.global_basis.get_scale().abs()
	return maxf(maxf(s.x, s.y), maxf(s.z, .00001))


# the nearest painted part under a spot on screen
func find(p: Vector2) -> Dictionary:
	var cam: Camera3D = shell.v3.cam
	var from := cam.project_ray_origin(p)
	var to := from + cam.project_ray_normal(p) * 500.0
	var best := {}
	var near := INF
	for d in docs:
		if not is_instance_valid(d.part) or not d.part.is_visible_in_tree():
			continue
		var h := d.hit(inside(d, from), inside(d, to))
		if h.is_empty():
			continue
		var w := outside(d, h.at)
		var far := w.distance_to(from)
		if far < near:
			near = far
			best = h
			h.doc = d
			h.spot = w
			h.far = far
	return best


# something else in the level is in front
func covered(p: Vector2, h: Dictionary) -> bool:
	if alone:
		return false
	var x: Dictionary = shell.v3.hit(p)
	return (
		not x.is_empty()
		and not (x.node is Light3D or x.node is Camera3D)
		and not docs.any(func(d): return d.part == x.node)
		and x.point.distance_to(shell.v3.cam.project_ray_origin(p)) < h.far - .001
	)


func view_down(v: Control, p: Vector2) -> bool:
	if v != shell.v3:
		return false
	at = p
	began = Time.get_ticks_msec()
	last = {}
	todo.clear()
	used.clear()
	var h := find(p)
	if h.is_empty() or covered(p, h):
		mode = "look"
		return true
	match tool:
		"pick":
			mode = "pick"
			pick(h)
		"picture":
			mode = "picture"
			last = h
		"fill":
			mode = "fill"
			fill_at(h)
		_:
			mode = "paint"
			ready_tip()
			paint_at(p)
	return true


func view_move(v: Control, p: Vector2) -> void:
	var t := Time.get_ticks_usec()
	var d := p - at
	match mode:
		"look":
			v.yaw -= d.x * .007 / UI.S
			v.tilt = clampf(v.tilt + d.y * .006 / UI.S, -1.5, 1.5)
			v.aim()
			set_alone(v.tilt < .03)
		"pick":
			var h := find(p)
			if h:
				pick(h)
		"picture":
			last = find(p)
		"fill":
			var h := find(p)
			if h:
				fill_at(h)
		"paint":
			var step := (
				gap()
				* v.size.y
				/ (2 * tan(deg_to_rad(v.cam.fov) / 2) * maxf(last.get("far", v.dist), .05))
			)
			var n := ceili(d.length() / maxf(step, 1.5))
			for i in range(1, n + 1):
				todo.append(at + d * i / n)
			run(4000)
	at = p
	slowest = maxi(slowest, Time.get_ticks_usec() - t)


func view_up(_v: Control, _p: Vector2, cancel: bool) -> void:
	var m := mode
	# the first of two fingers
	if cancel and Time.get_ticks_msec() - began < 350:
		mode = ""
		todo.clear()
		for d: Doc in used:
			d.cancel()
			d.sheet.show()
			if used[d]:
				for k in used[d]:
					d.part.set(k, used[d][k])
		used.clear()
		wet.clear()
		last = {}
		return
	if m == "paint":
		run(0)
	if m == "picture" and last and not cancel:
		stamp(last)
	mode = ""
	last = {}
	if used:
		commit(
			{"fill": "Fill", "picture": "Stamp"}.get(m, "Erase" if tip.kind == "erase" else "Paint")
		)


# from below the ground would be in the way, so only the object is drawn
func set_alone(on: bool) -> void:
	if on == alone:
		return
	alone = on
	shell.v3.cam.cull_mask = ALONE if on else (1 << 20) - 1
	for d in docs:
		if is_instance_valid(d.part):
			RenderingServer.instance_set_layer_mask(
				d.part.get_instance(), d.part.layers | (ALONE if on else 0)
			)


# ---- Painting ----
func ready_tip() -> void:
	tip.width = room.get_longest_axis_size() * .5 / bigness(docs[0])


func gap() -> float:
	return radius() * (.25 if tip.soft else .2)


# before the first change: put our picture on the part
func touch(d: Doc) -> void:
	if used.has(d):
		return
	used[d] = {}
	if d.part.mesh != d.mesh or d.frozen:
		if d.mesh == null or d.frozen or d.part.mesh != d.origin or d.props.is_empty():
			d.fork(String(node.name))
		var old := {}
		for k in d.props:
			old[k] = d.part.get(k)
		for i in d.origin.get_surface_count():
			old["surface_material_override/%d" % i] = d.part.get_surface_override_material(i)
		used[d] = old
		for k in d.props:
			d.part.set(k, d.props[k])
	d.begin(inside(d, shell.v3.cam.global_position))


# paints until it is done or the time is up; the rest follows with the next frame
func run(limit: int) -> void:
	var t := Time.get_ticks_usec()
	while todo:
		paint_at(todo.pop_front())
		if limit and Time.get_ticks_usec() - t > limit:
			return


func paint_at(p: Vector2) -> void:
	var h := find(p)
	if h.is_empty():
		last = {}
		return
	var d: Doc = h.doc
	touch(d)
	var r := radius() / bigness(d)
	var space := r * (.25 if tip.soft else .2)
	if last and last.doc == d:
		var far: float = last.at.distance_to(h.at)
		if far < space * .6:
			return
		# fill what lies between, or slanted sides would show separate dabs
		if far < r * 6:
			var n := maxi(roundi(far / space), 1)
			for i in range(1, n):
				d.dab(last.at.lerp(h.at, float(i) / n), r, tip)
	d.dab(h.at, r, tip)
	wet[d] = true
	last = h


func fill_at(h: Dictionary) -> void:
	ready_tip()
	if whole:
		if used.is_empty():
			for d in docs:
				touch(d)
				d.fill(range(d.patches.size()), tip)
				wet[d] = true
		return
	var d: Doc = h.doc
	touch(d)
	if last.get("sides", []).has([d, h.patch]):
		return
	var side := d.side_of(h.patch)
	d.fill(side, tip)
	wet[d] = true
	last.sides = last.get("sides", []) + side.map(func(i): return [d, i])


func pick(h: Dictionary) -> void:
	var c: Color = h.doc.color_at(h)
	tip.color = Color(c, 1)
	brush = "color"
	tip.kind = "color"
	tool = "paint"
	look()


# how a picture lies here: [right, down] in the level, one picture long
func across(h: Dictionary) -> Array:
	var d: Doc = h.doc
	var p: Doc.Patch = d.patches[h.patch]
	var x := p.x
	var y := p.y
	# on top there is no up, so turn it to face you
	if absf(p.n.y) > .9:
		var cam: Basis = shell.v3.cam.global_basis
		var best := -INF
		var x0 := p.x
		var y0 := p.y
		for q in [[x0, y0], [y0, -x0], [-x0, -y0], [-y0, x0]]:
			var s: float = (outside(d, h.at + q[0]) - h.spot).normalized().dot(cam.x)
			if s > best:
				best = s
				x = q[0]
				y = q[1]
	var long := radius() * 2 / bigness(d)
	var w := float(picture.get_width())
	var t := float(picture.get_height())
	return [x * long * minf(w / t, 1), y * long * minf(t / w, 1)]


func stamp(h: Dictionary) -> void:
	var d: Doc = h.doc
	var a := across(h)
	touch(d)
	d.press(h.at, d.patches[h.patch].n, a[0], a[1], picture)
	wet[d] = true


func _process(_t: float) -> void:
	if mode == "paint" and todo:
		run(6000)
	for d: Doc in wet:
		if d.sheet:
			d.sheet.show()
	if wet:
		wet.clear()
		shell.v3.overlay.queue_redraw()
	if peek and Time.get_ticks_msec() > peek:
		peek = 0
		shell.v3.overlay.queue_redraw()


# One stroke is one step in the history, with only the pixels it changed.
func commit(what: String) -> void:
	var steps := []
	for d: Doc in used:
		var parts := d.finish()
		var old: Dictionary = used[d]
		# nothing came of it
		if parts.is_empty() and old and not what in ["Sharp pixels", "Smooth paint"]:
			for k in old:
				d.part.set(k, old[k])
			continue
		if parts or old:
			steps.append([d, parts, old])
			d.sheet.show()
	used.clear()
	wet.clear()
	if steps.is_empty():
		return
	var u: EditorUndoRedoManager = shell.ur()
	u.create_action("%s %s" % [what, node.name], UndoRedo.MERGE_DISABLE, shell.root())
	u.force_fixed_history()
	for s in steps:
		var d: Doc = s[0]
		if s[2]:
			for k in d.props:
				u.add_do_property(d.part, k, d.props[k])
			for k in s[2]:
				u.add_undo_property(d.part, k, s[2][k])
		if s[1]:
			u.add_do_method(d.sheet, "patch", s[1], 2)
			u.add_undo_method(d.sheet, "patch", s[1], 1)
	u.commit_action(false)
	shell.live.sync.call_deferred()
	send_all()


# The running game gets the whole part again, because it can't see pixels change.
var sent := {}


func send_all() -> void:
	if not shell.live.on():
		return
	for d in docs:
		if not is_instance_valid(d.part) or d.part.mesh != d.mesh or d.sheet == null:
			continue
		var now := [d.sheet, d.img.get_data().size(), hash(d.img.get_data())]
		if sent.get(d.part) != now:
			sent[d.part] = now
			send.call_deferred(d)


func send(d: Doc) -> void:
	var m: ArrayMesh = d.mesh.duplicate()
	var t := ImageTexture.create_from_image(d.img)
	for i in m.get_surface_count():
		var x: BaseMaterial3D = m.surface_get_material(i).duplicate()
		x.albedo_texture = t
		x.remove_meta(Doc.KEY)
		m.surface_set_material(i, x)
	shell.live.send(
		"set",
		[shell.root().get_path_to(d.part), "mesh", {"gopad_file": shell.live.store(m, "res")}]
	)


# ---- Drawing ----
func view_paint(v: Control) -> void:
	if v != shell.v3:
		return
	if mode == "picture" and last:
		var a := across(last)
		var d: Doc = last.doc
		var pts := PackedVector2Array()
		for q in [[-.5, -.5], [.5, -.5], [.5, .5], [-.5, .5]]:
			pts.append(v.cam.unproject_position(outside(d, last.at + a[0] * q[0] + a[1] * q[1])))
		if absf((pts[1] - pts[0]).cross(pts[3] - pts[0])) > 4:
			v.overlay.draw_polygon(
				pts,
				PackedColorArray([Color(1, 1, 1, .85)]),
				PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]),
				picture_tex
			)
	elif mode == "paint" and last:
		ring(
			v,
			last.spot,
			(
				(last.doc.part.global_basis * (last.doc.patches[last.patch].n * last.doc.aspect))
				. normalized()
			)
		)
	elif peek:
		ring(v, room.get_center(), v.cam.global_basis.z)


func ring(v: Control, mid: Vector3, n: Vector3) -> void:
	var x := n.cross(Vector3.UP if absf(n.y) < .9 else Vector3.RIGHT).normalized()
	var y := n.cross(x)
	var pts := PackedVector2Array()
	var r := radius()
	for i in 49:
		var p := mid + (x * cos(i * TAU / 48) + y * sin(i * TAU / 48)) * r
		if v.cam.is_position_behind(p):
			return
		pts.append(v.cam.unproject_position(p))
	v.overlay.draw_polyline(pts, Color(0, 0, 0, .5), 4 * UI.S, true)
	v.overlay.draw_polyline(pts, UI.INK, 2 * UI.S, true)
