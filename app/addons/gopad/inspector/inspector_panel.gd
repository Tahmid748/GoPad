@tool
extends PanelContainer
## Touch inspector for the selected node. Rows come from property_catalog.gd and widgets from
## property_row.gd; transform, color and anchors are built here. Godot's full property list is one
## tap away.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const ColorBox := preload("res://addons/gopad/gui/color_field.gd")
const Props := preload("res://addons/gopad/inspector/property_catalog.gd")
const Rows := preload("res://addons/gopad/inspector/property_row.gd")
const NumberField := Rows.NumberField
const DEEP := ["Wide", "Tall", "Deep"]
signal closed
var shell: Control
var node: Node
var body: VBoxContainer
var full := false
var more := false  # Is More folded open?
var insp: Control
var insp_home: Node
var insp_at := 0
var fields := {}  # widget -> what it should show
var held := {}  # a drag that hasn't ended: {what, node, before}
var shape := ""  # Which rows are on the page, to notice when they change.
var ear: Button  # Listens to the sound.
var player := AudioStreamPlayer.new()


func _init() -> void:
	player.finished.connect(quiet)
	add_child(player, false, INTERNAL_MODE_FRONT)
	visibility_changed.connect(
		func():
			if not is_visible_in_tree():
				drop()
				quiet()
	)
	resized.connect(func(): show_typed.call_deferred())


func show_node(n: Node) -> void:
	drop()
	if n != node:
		quiet()
	node = n
	if not visible or not is_instance_valid(n):
		return
	for c in get_children():
		if c != insp:
			remove_child(c)
			c.queue_free()
	fields = {}
	ear = null
	body = VBoxContainer.new()
	var name_box := LineEdit.new()
	name_box.text = n.name
	name_box.size_flags_horizontal = SIZE_EXPAND_FILL
	name_box.text_submitted.connect(
		func(t):
			shell.set_prop("Rename", n, {"name": t})
			name_box.release_focus()
	)
	var top := UI.row([name_box, UI.button("", "x", func(): closed.emit())])
	var v := UI.row([top], true)
	if full:
		take_inspector(v)
	else:
		give_back()
		simple(n)
		var s := UI.scroll(body)
		s.follow_focus = true
		v.add_child(s)
		soften(body)
	var on_sliders := func():
		full = not full
		show_node(node)
	var swap := UI.button(
		"Simple settings" if full else "All settings", "sliders", on_sliders, "fill"
	)
	# Below the rest, because a phone has little height.
	if UI.phone and not full:
		body.add_child(swap)
		swap.mouse_filter = MOUSE_FILTER_PASS
	else:
		v.add_child(swap)
	add_child(v)


## Fingers that start on a button may still scroll the page.
static func soften(c: Node) -> void:
	for b in c.find_children("*", "BaseButton", true, false):
		b.mouse_filter = MOUSE_FILTER_PASS


## The page itself changed: make it anew, in the same place.
func again() -> void:
	if not visible or full or not is_instance_valid(node):
		return
	var y := scroll().scroll_vertical if scroll() else 0
	show_node(node)
	await get_tree().process_frame
	if scroll():
		scroll().scroll_vertical = y


func scroll() -> ScrollContainer:
	return body.get_parent() as ScrollContainer if is_instance_valid(body) else null


## Keep what you type in above the keyboard.
func show_typed() -> void:
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if f and scroll() and scroll().is_ancestor_of(f):
		scroll().ensure_control_visible(f)


func take_inspector(v: Control) -> void:
	var i := EditorInterface.get_inspector()
	if insp == null:
		insp = i
		insp_home = i.get_parent()
		insp_at = i.get_index()
	EditorInterface.inspect_object(node)
	i.reparent(v, false)
	i.size_flags_vertical = SIZE_EXPAND_FILL
	i.show()


func give_back() -> void:
	if insp and is_instance_valid(insp_home):
		if insp.get_parent():
			insp.get_parent().remove_child(insp)
		insp_home.add_child(insp)
		insp_home.move_child(insp, insp_at)
	insp = null


func head(t: String) -> void:
	body.add_child(UI.label(t, 14, UI.SUB, true))


func refresh() -> void:
	# It asks again when the finger is up.
	if not visible or full or not is_instance_valid(node) or body == null or shell.pressing():
		return
	if held.is_empty() and shape != shape_of(Props.page(node)):
		again.call_deferred()
		return
	for f in fields:
		if is_instance_valid(f):
			f.show_value(fields[f].call())


func title_of(r: Array) -> String:
	return "Change %s of %s" % [String(r[1]).to_lower(), node.name]


func change(r: Array, v: Variant, how := Rows.ONCE) -> void:
	if (
		r[0] is String
		and r[0].begins_with("surface_material_override/")
		and node is MeshInstance3D
		and (node.mesh == null or node.mesh.get_surface_count() == 0)
	):
		shell.toast("Give it a shape first")
		return
	var vals: Dictionary = Props.write(node, Props.stored(node, r, v))
	if how != Rows.DRAG:
		whole(title_of(r), vals, how == Rows.TYPE)
		return
	# While a finger drags, only show it. The whole drag becomes one step when it lifts.
	if not held.is_empty() and (held.what != title_of(r) or held.node != node):
		drop()
	if held.is_empty():
		held = {"what": title_of(r), "node": node, "before": {}}
	for k in vals:
		if not held.before.has(k):
			held.before[k] = node.get(k)
		node.set(k, vals[k])
	shell.edited.emit(node, vals.keys())
	shell.viewport_3d.overlay.queue_redraw()
	shell.viewport_2d.overlay.queue_redraw()


func drop() -> void:
	if held.is_empty():
		return
	var h := held
	held = {}
	if is_instance_valid(h.node):
		shell.commit(h.what, h.node, h.before)


func whole(what: String, vals: Dictionary, merge := false) -> void:
	drop()
	shell.set_prop(what, node, vals, merge)
	if not merge and not vals.is_empty():
		refresh()


## The choices in a list: how many there are must change before their names do, both ways.
func set_items(r: Array, text: String) -> void:
	var n := node
	var key: String = r[3]
	var total := "tab_count" if key.begins_with("tab") else "item_count"
	var old: Array = range(n.get(total)).map(func(i): return n.get(key % i))
	var now := Array(text.split("\n")) if text != "" else []
	var u: EditorUndoRedoManager = shell.ur()
	u.create_action(title_of(r), UndoRedo.MERGE_DISABLE, shell.root())
	u.add_do_property(n, total, now.size())
	u.add_undo_property(n, total, old.size())
	for i in now.size():
		u.add_do_property(n, key % i, now[i])
	for i in old.size():
		u.add_undo_property(n, key % i, old[i])
	u.commit_action()


func listen() -> void:
	if player.playing:
		quiet()
		return
	player.stream = node.stream
	player.volume_db = node.volume_db
	player.pitch_scale = node.pitch_scale
	player.play()
	if ear:
		ear.icon = UI.icon("stop")


func quiet() -> void:
	player.stop()
	player.stream = null
	if is_instance_valid(ear):
		ear.icon = UI.icon("play")


## Find the floor characters can walk on.
func bake() -> void:
	var m: NavigationMesh = (
		node.navigation_mesh.duplicate() if node.navigation_mesh else NavigationMesh.new()
	)
	var from := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(m, from, node)
	NavigationServer3D.bake_from_source_geometry_data(m, from)
	whole("Find where to walk", {"navigation_mesh": m})
	shell.toast(
		(
			"Found %d places to walk" % m.get_polygon_count()
			if m.get_polygon_count()
			else "Nothing to walk on. Put the ground inside this node"
		)
	)


func row(path: String, label: String, kind: String, opt: Variant = null) -> void:
	var c := Rows.build(self, node, [path, label, kind, opt, null])
	if c:
		body.add_child(c)


## Short numbers share a line, two by two.
func add_rows(list: Array) -> void:
	var pair: BoxContainer = null
	for r in list:
		var c := Rows.build(self, node, r)
		if c == null:
			continue
		if r[2] == "num":
			if pair and pair.get_child_count() == 1:
				pair.add_child(c)
				pair = null
			else:
				pair = UI.row([c])
				body.add_child(pair)
		else:
			pair = null
			body.add_child(c)


func shape_of(p: Dictionary) -> String:
	var out := []
	for r in p.need:
		out.append("!" + r[0])
	for s in p.main + (p.late if more else []):
		for r in s[1]:
			out.append(r[0] + r[1])
	for r in p.vars:
		out.append(r[0])
	return ",".join(out)


func simple(n: Node) -> void:
	var p := Props.page(n)
	shape = shape_of(p)
	var after: Array = p.main.filter(func(s): return s[0] in ["Layers", "Surface"])
	add_rows(p.need)
	if p.vars:
		head("Behavior")
		add_rows(p.vars)
	sections(p.main.filter(func(s): return not s in after))
	place(n)
	var c := color_target(n)
	if c:
		head("Color")
		var box := ColorBox.new()
		box.setup(color_now(), n is CanvasItem)
		box.changed.connect(paint.bind(true))
		fields[box] = color_now
		body.add_child(box)
	sections(after)
	if p.late:
		var on_down := func():
			more = not more
			again()
		var b := UI.button("Less" if more else "More", "up" if more else "down", on_down, "fill")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		body.add_child(b)
		if more:
			sections(p.late)


func sections(list: Array) -> void:
	for s in list:
		# No title that only says the first row again.
		if s[0] != s[1][0][1]:
			head(s[0])
		add_rows(s[1])


func place(n: Node) -> void:
	if n is Node3D:
		head("Place")
		row("position", "Position", "vec", [["Side", "Height", "Depth"], .1])
		row("rotation", "Turn (°)", "vec", [["Tip", "Turn", "Roll"], 1, null, "deg"])
		if not (n is Light3D or n is Camera3D):
			row("scale", "Size", "vec", [DEEP, .05, .05])
	elif n is Control and n.get_parent() is Container:
		head("Space inside " + String(n.get_parent().name))
		for k in [["horizontal", "Across"], ["vertical", "Down"]]:
			row("size_flags_" + k[0], k[1], "choice", {"mask": 13, "list": Props.FILL})
			row("size_flags_" + k[0], "Takes spare room " + k[1].to_lower(), "switch", {"bit": 2})
		row("custom_minimum_size", "Smallest size", "vec", [["Wide", "Tall"], 1, 0])
	elif n is Control:
		head("Place")
		row("position", "Position", "vec", [["Across", "Down"], 1])
		row("size", "Size", "vec", [["Wide", "Tall"], 1, 4])
		head("Stick to")
		var g := GridContainer.new()
		g.columns = 3
		for p in [[0, 0], [1, 0], [2, 0], [0, 1], [1, 1], [2, 1], [0, 2], [1, 2], [2, 2]]:
			var b := UI.button(
				"",
				"",
				stick.bind(p),
				(
					"on"
					if (
						is_equal_approx(n.anchor_left, p[0] * .5)
						and is_equal_approx(n.anchor_top, p[1] * .5)
					)
					else "fill"
				)
			)
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(60, 44) * UI.scale
			b.tooltip_text = (
				["Top", "Middle", "Bottom"][p[1]] + " " + ["left", "center", "right"][p[0]]
			)
			b.text = "•"
			g.add_child(b)
		body.add_child(g)
	elif n is Node2D:
		head("Place")
		row("position", "Position", "vec", [["Across", "Down"], 1])
		add_rows([["rotation", "Turn (°)", "num", [1, null, null, "deg"], null]])
		if not (n is Camera2D or n is CollisionObject2D or n is CollisionShape2D):
			row("scale", "Size", "vec", [["Wide", "Tall"], .05])


func stick(p: Array) -> void:
	var c: Control = node
	var before := {}
	var props := [
		"anchor_left",
		"anchor_top",
		"anchor_right",
		"anchor_bottom",
		"offset_left",
		"offset_top",
		"offset_right",
		"offset_bottom",
		"grow_horizontal",
		"grow_vertical"
	]
	for k in props:
		before[k] = c.get(k)
	var s := c.size
	var m := 24.0
	var x: float = p[0] * .5
	var y: float = p[1] * .5
	c.anchor_left = x
	c.anchor_right = x
	c.anchor_top = y
	c.anchor_bottom = y
	c.offset_left = [m, -s.x / 2, -s.x - m][p[0]]
	c.offset_right = c.offset_left + s.x
	c.offset_top = [m, -s.y / 2, -s.y - m][p[1]]
	c.offset_bottom = c.offset_top + s.y
	shell.commit("Stick " + c.name, c, before)
	show_node(c)


func color_target(n: Node) -> Array:
	if n is Light3D:
		return [n, "light_color"]
	if n is Label:
		return [n, "theme_override_colors/font_color"]
	if (
		n is ColorRect
		or n is Light2D
		or n is CanvasModulate
		or n is Polygon2D
		or n is ColorPickerButton
	):
		return [n, "color"]
	if n is Line2D:
		return [n, "default_color"]
	if n is SpriteBase3D or n is Label3D or n is Decal:
		return [n, "modulate"]
	# Nothing to color, or a row of its own.
	if (
		n is Panel
		or n is PanelContainer
		or n is CPUParticles2D
		or n is GPUParticles2D
		or n is Camera2D
		or n is Joint2D
		or n is RayCast2D
		or n is ShapeCast2D
		or n is Marker2D
		or n is CollisionShape2D
		or n is CollisionPolygon2D
		or n is AudioStreamPlayer2D
		or n is AudioListener2D
		or n is LightOccluder2D
		or n is RemoteTransform2D
	):
		return []
	# Groups color everything inside.
	if n is CanvasItem:
		return [
			n,
			(
				"modulate"
				if (
					n is Container
					or (
						n.get_class()
						in [
							"Node2D",
							"Control",
							"CanvasGroup",
							"Path2D",
							"PathFollow2D",
							"Parallax2D"
						]
					)
					or n is CollisionObject2D
				)
				else "self_modulate"
			)
		]
	var m := n.get_node_or_null("Main") as MeshInstance3D
	if n is MeshInstance3D:
		m = n
	return (
		[m, "surface_material_override/0"]
		if m and m.mesh and m.mesh.get_surface_count() and (m == n or m.owner == shell.root())
		else []
	)


func color_now() -> Color:
	var t := color_target(node)
	if t.is_empty():
		return Color.WHITE
	if t[0] is MeshInstance3D:
		var m := t[0].get_active_material(0) as BaseMaterial3D
		return m.albedo_color if m else Color.WHITE
	if t[0] is Label:
		return t[0].get_theme_color("font_color")
	return t[0].get(t[1])


## merge: a drag through the picker is one undo step
func paint(c: Color, merge := false) -> void:
	var t := color_target(node)
	var v: Variant = c
	if t[0] is MeshInstance3D:
		var old: Material = t[0].get_active_material(0)
		var mat: StandardMaterial3D = (
			old.duplicate() if old is StandardMaterial3D else StandardMaterial3D.new()
		)
		mat.albedo_color = c
		v = mat
	shell.set_prop("Color " + t[0].name, t[0], {t[1]: v}, merge)
