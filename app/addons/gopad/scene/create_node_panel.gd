@tool
extends VBoxContainer
## Lists every node type: common ones first, the rest by category or search. Descriptions are in
## node_descriptions.gd.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Notes := preload("res://addons/gopad/scene/node_descriptions.gd")
const Start := preload("res://addons/gopad/scene/node_presets.gd")

var shell: Control
var box: LineEdit
var rows: VBoxContainer
var where: HFlowContainer
var groups: HFlowContainer
var group := "Common"
var parent: Node
var every := []
var page: ScrollContainer


func setup(s: Control, into: Node) -> void:
	shell = s
	parent = into
	size_flags_vertical = SIZE_EXPAND_FILL
	var top := VBoxContainer.new()  # On a phone only the search box stays when you scroll.
	where = HFlowContainer.new()
	(top if UI.phone else self).add_child(where)
	draw_where()
	box = LineEdit.new()
	box.placeholder_text = "Search, for example jump, coin or light"
	box.custom_minimum_size.y = 46 * UI.scale
	box.clear_button_enabled = true
	box.text_changed.connect(func(_t): fill())
	add_child(box)
	groups = HFlowContainer.new()
	(top if UI.phone else self).add_child(groups)
	for f in [where, groups]:
		for k in ["h_separation", "v_separation"]:
			f.add_theme_constant_override(k, int(6 * UI.scale))
	for g in ["Common"] + Notes.ALL.keys().filter(func(k): return k != "For experts"):
		var show_group := func():
			group = g
			box.text = ""
			fill()
		groups.add_child(UI.button(g, "", show_group, "fill"))
	rows = VBoxContainer.new()
	top.add_child(rows)
	page = UI.scroll(top)
	add_child(page)
	fill()


func draw_where() -> void:
	for c in where.get_children():
		where.remove_child(c)
		c.queue_free()
	var l := UI.label("  Goes inside ", 15, UI.SUB)
	l.custom_minimum_size.y = 46 * UI.scale
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	where.add_child(l)
	var spots := [shell.root()]
	if is_instance_valid(shell.sel) and shell.sel != shell.root():
		spots.append(shell.sel)
	for n in spots:
		var choose_parent := func():
			parent = n
			draw_where.call_deferred()
		where.add_child(
			UI.button(String(n.name), "", choose_parent, "on" if n == parent else "fill")
		)


func fill() -> void:
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	if page:
		page.scroll_vertical = 0
	var q := box.text.strip_edges()
	groups.visible = q == ""
	for b in groups.get_children():
		UI.style(b, "on" if b.text == group else "fill")
	if every.is_empty():
		every = kinds()
	if q != "":
		var hits := search(q, shell.flat, every)
		part("", hits)
		if hits.is_empty():
			rows.add_child(UI.label("  Nothing found. Try another word", 16, UI.SUB))
		return
	if group == "Common":
		for k in ["2D", "UI", "3D", "Other"] if shell.flat else ["3D", "UI", "2D", "Other"]:
			part(k, Notes.COMMON[k])
		return
	var mine := every.filter(func(t): return Notes.find(t)[0] == group)
	var order: Array = Notes.ALL[group].map(func(t): return t[0])
	var common_first := func(a, b):
		return order.find(a) < order.find(b) if a in order and b in order else a in order
	mine.sort_custom(common_first)
	var other := "3D" if shell.flat else "2D"
	var here := mine.filter(func(t): return not t.ends_with(other) or group == other)
	var there := mine.filter(func(t): return t.ends_with(other) and group != other)
	part("", here)
	if there:
		part("For " + other, there)
	if group == "Other":
		part(
			"For experts",
			Notes.ALL["For experts"].map(func(t): return t[0]).filter(func(t): return t in every)
		)


static func search(q: String, flat: bool, all: Array) -> Array:
	var hits := []
	for t in all:
		var s := Notes.score(t, q, flat)
		if s > 0:
			hits.append([s, t])
	hits.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	return hits.slice(0, 40).map(func(h): return h[1])


static func kinds() -> Array:
	var is_available := func(c):
		return (
			ClassDB.can_instantiate(c)
			and ClassDB.is_class_enabled(c)
			and ClassDB.class_get_api_type(c) == ClassDB.API_CORE
			and not c in Notes.HIDDEN
		)
	var to_string_name := func(c): return String(c)
	var out := Array(ClassDB.get_inheriters_from_class("Node")).filter(is_available).map(
		to_string_name
	)
	for c in ProjectSettings.get_global_class_list():
		if ClassDB.is_parent_class(c.base, "Node") and not c.path.begins_with("res://addons/"):
			out.append(String(c.class))
	out.append("Node")
	out.sort()
	return out


func part(title: String, list: Array) -> void:
	if title != "":
		rows.add_child(UI.label("  " + title, 14, UI.SUB, true))
	var g := GridContainer.new()
	g.columns = 1 if UI.phone and not UI.wide else 2
	rows.add_child(g)
	for t in list:
		g.add_child(row(t, Notes.note(t) if ClassDB.class_exists(t) else "Yours"))
	if list.is_empty():
		rows.remove_child(g)
		g.queue_free()


func add(type: String) -> void:
	shell.sheet.hide()
	var sky: Array = (
		shell.root().find_children("*", "WorldEnvironment", true, false)
		if type == "WorldEnvironment"
		else []
	)
	# Godot only uses one.
	if sky.is_empty():
		shell.add_node(type, parent)
	else:
		shell.pick_node(sky[0])
		shell.toast("There is already a sky. Change it here")


func row(type: String, note: String) -> Button:
	var b := UI.button(type, "", add.bind(type), "fill")
	b.icon = shell.node_icon(type)
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", int(22 * UI.scale))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(100, 58) * UI.scale
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.clip_text = true
	b.mouse_filter = MOUSE_FILTER_PASS
	b.set_meta("type", type)
	for s in ["normal", "hover", "pressed"]:
		b.get_theme_stylebox(s).content_margin_bottom = 26 * UI.scale
	var l := UI.label(note, 13, UI.SUB)
	l.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	l.offset_left = 34 * UI.scale
	l.offset_top = 30 * UI.scale
	l.offset_right = -8 * UI.scale
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(l)
	return b


## A new node, ready to be seen where Godot's own default would be blank.
static func make(type: String, into: Node = null) -> Node:
	if ClassDB.class_exists(type):
		return Start.make(type, into)
	for c in ProjectSettings.get_global_class_list():
		if c.class == type:
			return load(c.path).new()
	return null
