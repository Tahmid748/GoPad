@tool
extends PanelContainer
# The simple settings for the selected object, with Godot's full inspector one tap away.

const UI := preload("res://addons/gopad/ui.gd")
const ColorBox := preload("res://addons/gopad/color_box.gd")
signal closed
var shell: Control
var node: Node
var body: VBoxContainer
var full := false
var insp: Control
var insp_home: Node
var insp_at := 0
var fields := {}

func show_node(n: Node) -> void:
	node = n
	if not visible or not is_instance_valid(n): return
	for c in get_children():
		if c != insp: remove_child(c); c.queue_free()
	fields = {}
	body = VBoxContainer.new()
	var name_box := LineEdit.new(); name_box.text = n.name; name_box.size_flags_horizontal = SIZE_EXPAND_FILL
	name_box.text_submitted.connect(func(t): shell.set_prop("Rename", n, {"name": t}); name_box.release_focus())
	var head := UI.row([name_box, UI.button("", "x", func(): closed.emit())])
	var v := UI.row([head], true)
	if full:
		take_inspector(v)
	else:
		give_back()
		simple(n); v.add_child(UI.scroll(body))
	v.add_child(UI.button("Simple settings" if full else "All settings", "sliders", func(): full = not full; show_node(node), "fill"))
	add_child(v)

func take_inspector(v: Control) -> void:
	var i := EditorInterface.get_inspector()
	if insp == null: insp = i; insp_home = i.get_parent(); insp_at = i.get_index()
	EditorInterface.inspect_object(node)
	i.reparent(v, false); i.size_flags_vertical = SIZE_EXPAND_FILL; i.show()

func give_back() -> void:
	if insp and is_instance_valid(insp_home):
		if insp.get_parent(): insp.get_parent().remove_child(insp)
		insp_home.add_child(insp); insp_home.move_child(insp, insp_at)
	insp = null

func head(t: String) -> void: body.add_child(UI.label(t, 14, UI.SUB, true))

# A number you drag sideways to change, or tap to type.
class Num extends PanelContainer:
	signal changed(v: float)
	var value := 0.0
	var step := .1
	var low := -5000.0
	var edit := LineEdit.new()
	var from := 0.0
	var x0 := 0.0
	var held := false
	var moved := false
	func setup(label: String) -> void:
		add_theme_stylebox_override("panel", UI.box(UI.FIELD, 12, 10, 6)); size_flags_horizontal = SIZE_EXPAND_FILL; custom_minimum_size = Vector2(56, 56) * UI.S
		mouse_default_cursor_shape = CURSOR_HSIZE
		edit.mouse_filter = MOUSE_FILTER_IGNORE; edit.custom_minimum_size.x = 20; edit.add_theme_constant_override("minimum_character_width", 1)
		for s in ["normal", "focus", "read_only"]: edit.add_theme_stylebox_override(s, StyleBoxEmpty.new())
		var l := UI.label(label, 13, UI.SUB); l.clip_text = true
		var r := UI.row([l, edit], true); r.add_theme_constant_override("separation", 0); r.mouse_filter = MOUSE_FILTER_IGNORE; add_child(r)
		edit.text_submitted.connect(func(_t): edit.release_focus())
		edit.focus_exited.connect(func(): if edit.text.is_valid_float(): change(edit.text.to_float()); show_value(value))
	func show_value(v: float) -> void:
		value = v
		if not edit.has_focus(): edit.text = str(snappedf(v, .01))
	func change(v: float) -> void:
		v = maxf(v, low)
		if not is_equal_approx(v, value): value = v; changed.emit(v); show_value(v)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed: held = true; moved = false; from = value; x0 = e.global_position.x
			elif held:
				held = false
				if not moved: edit.grab_focus(); edit.edit(); edit.select_all()
			accept_event()
		elif e is InputEventMouseMotion and held:
			var d: float = e.global_position.x - x0
			if absf(d) > 5 * UI.S: moved = true
			if moved: change(snappedf(from + roundf(d / (4 * UI.S)) * step, step))
			accept_event()

func num(label: String, get_v: Callable, set_v: Callable, step := .1, low := -5000.0) -> Control:
	var n := Num.new(); n.step = step; n.low = low; n.setup(label); n.show_value(get_v.call()); n.changed.connect(set_v)
	fields[n] = get_v
	return n

func refresh() -> void:
	if not visible or full or not is_instance_valid(node): return
	for f in fields: if is_instance_valid(f): f.show_value(fields[f].call())

func vec(prop: String, names: Array, step: float, low := -5000.0) -> void:
	var kids := []
	for i in names.size():
		kids.append(num(names[i], func(): return node.get(prop)[i], func(x): var v = node.get(prop); v[i] = x; shell.set_prop("Change " + prop, node, {prop: v}, true), step, low))
	body.add_child(UI.row(kids))

func simple(n: Node) -> void:
	if "text" in n and n is Control:
		var t := LineEdit.new(); t.text = n.text; t.text_changed.connect(func(x): shell.set_prop("Change text", n, {"text": x}, true)); head("Text"); body.add_child(t)
	if n is Node3D:
		head("Position"); vec("position", ["Side", "Height", "Depth"], .1)
		if not (n is Light3D or n is Camera3D): head("Size"); vec("scale", ["Wide", "Tall", "Deep"], .05, .05)
		body.add_child(UI.row([num("Turn °", func(): return rad_to_deg(node.rotation.y), func(x): var r: Vector3 = node.rotation; r.y = deg_to_rad(x); shell.set_prop("Turn", node, {"rotation": r}, true), 1)]))
		if n is Light3D: body.add_child(UI.row([num("Brightness", func(): return node.light_energy, func(x): shell.set_prop("Brightness", node, {"light_energy": x}, true), .1, 0)]))
	elif n is Control and not n.get_parent() is Container:
		head("Position"); vec("position", ["Across", "Down"], 1); head("Size"); vec("size", ["Wide", "Tall"], 1, 4)
		head("Stick to")
		var g := GridContainer.new(); g.columns = 3
		for p in [[0, 0], [1, 0], [2, 0], [0, 1], [1, 1], [2, 1], [0, 2], [1, 2], [2, 2]]:
			var b := UI.button("", "", stick.bind(p), "on" if is_equal_approx(n.anchor_left, p[0] * .5) and is_equal_approx(n.anchor_top, p[1] * .5) else "fill")
			b.size_flags_horizontal = SIZE_EXPAND_FILL; b.custom_minimum_size = Vector2(60, 40) * UI.S; b.tooltip_text = ["Top", "Middle", "Bottom"][p[1]] + " " + ["left", "center", "right"][p[0]]; b.text = "•"
			g.add_child(b)
		body.add_child(g)
	elif n is Node2D: head("Position"); vec("position", ["Across", "Down"], 1)
	if n is Label or n is Button: body.add_child(UI.row([num("Text size", func(): return node.get_theme_font_size("font_size"), func(x): shell.set_prop("Text size", node, {"theme_override_font_sizes/font_size": int(x)}, true), 1, 6)]))
	var c := color_target(n)
	if c:
		head("Color"); var box := ColorBox.new(); box.setup(color_now(), n is CanvasItem)
		box.changed.connect(paint.bind(true)); fields[box] = color_now; body.add_child(box)
	var kids := []
	for p in n.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_EDITOR and p.type in [TYPE_FLOAT, TYPE_INT] and kids.size() < 6:
			var k: String = p.name
			kids.append(num(k.capitalize(), func(): var x = node.get(k); return x if x != null else 0.0, func(x): shell.set_prop("Change " + k, node, {k: x}, true), .1 if p.type == TYPE_FLOAT else 1.0))
	if kids:
		head("Behavior")
		for i in range(0, kids.size(), 2): body.add_child(UI.row(kids.slice(i, i + 2)))

func stick(p: Array) -> void:
	var c: Control = node; var before := {}; var props := ["anchor_left", "anchor_top", "anchor_right", "anchor_bottom", "offset_left", "offset_top", "offset_right", "offset_bottom", "grow_horizontal", "grow_vertical"]
	for k in props: before[k] = c.get(k)
	var s := c.size; var m := 24.0; var x: float = p[0] * .5; var y: float = p[1] * .5
	c.anchor_left = x; c.anchor_right = x; c.anchor_top = y; c.anchor_bottom = y
	c.offset_left = [m, -s.x / 2, -s.x - m][p[0]]; c.offset_right = c.offset_left + s.x
	c.offset_top = [m, -s.y / 2, -s.y - m][p[1]]; c.offset_bottom = c.offset_top + s.y
	shell.commit("Stick " + c.name, c, before); show_node(c)

func color_target(n: Node) -> Array:
	if n is Light3D: return [n, "light_color"]
	if n is Label: return [n, "theme_override_colors/font_color"]
	if n is ColorRect: return [n, "color"]
	if n is CanvasItem: return [n, "self_modulate"]
	var m := n.get_node_or_null("Main") as MeshInstance3D
	if n is MeshInstance3D: m = n
	return [m, "surface_material_override/0"] if m and (m == n or m.owner == shell.root()) else []
func color_now() -> Color:
	var t := color_target(node)
	if t.is_empty(): return Color.WHITE
	if t[0] is MeshInstance3D: var m := t[0].get_active_material(0) as BaseMaterial3D; return m.albedo_color if m else Color.WHITE
	if t[0] is Label: return t[0].get_theme_color("font_color")
	return t[0].get(t[1])
func paint(c: Color, merge := false) -> void: # merge: a drag through the picker is one undo step
	var t := color_target(node); var v: Variant = c
	if t[0] is MeshInstance3D:
		var old: Material = t[0].get_active_material(0)
		var mat: StandardMaterial3D = old.duplicate() if old is StandardMaterial3D else StandardMaterial3D.new()
		mat.albedo_color = c; v = mat
	shell.set_prop("Color", t[0], {t[1]: v}, merge)
