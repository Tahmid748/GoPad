@tool
extends RefCounted
## Touch widgets for Settings: one for each kind of row in property_catalog.gd. build(panel, node,
## row) makes one. The panel does the changing: panel.change(row, value, how), and panel.drop() when
## a finger lifts.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Props := preload("res://addons/gopad/inspector/property_catalog.gd")
const Start := preload("res://addons/gopad/scene/node_presets.gd")
const ColorBox := preload("res://addons/gopad/gui/color_field.gd")
const Page := preload("res://addons/gopad/gui/page.gd")
const Pick := preload("res://addons/gopad/file_system/file_picker.gd")
const Ops := preload("res://addons/gopad/file_system/file_operations.gd")
## How a change arrives: one step, a finger still moving, or letter by letter.
enum { ONCE, DRAG, TYPE }
const FILES_OF := {
	"material": "Material",
	"environment": "Environment",
	"curve": "Curve",
	"gradient": "Gradient",
	"mesh": "Mesh",
	"shape3": "Shape3D",
	"shape2": "Shape2D",
	"physics": "PhysicsMaterial"
}


## Shared by the widgets below.
class Kit:
	static func name_of(v: Variant) -> String:
		if not v is Resource:
			return str(v)
		if v.resource_path != "" and not "::" in v.resource_path:
			return Ops.title(v.resource_path)
		return (
			v.resource_name
			if v.resource_name != ""
			else Props.words(
				(
					(
						v
						. get_class()
						. trim_suffix("3D")
						. trim_suffix("2D")
						. replace("Standard", "")
						. replace("Gradient", "Made ")
					)
					if v is Texture2D or v is Material
					else (
						v
						. get_class()
						. trim_suffix("3D")
						. trim_suffix("2D")
						. trim_suffix("Mesh")
						. trim_suffix("Shape")
					)
				)
			)
		)

	# A wide button with a name on the left and what is chosen on the right.
	static func line(label: String, cb: Callable) -> Button:
		var b := UI.button(label, "", cb, "fill")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 48 * UI.scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		var l := UI.label("", 15, UI.ACCENT)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.anchor_left = .48
		l.offset_right = -12 * UI.scale
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(l)
		b.set_meta("value", l)
		return b

	static func sheet(shell: Control, title: String, content: Control) -> void:
		var p := Page.new()
		p.shell = shell
		shell.show_sheet(p)
		p.page(title, Callable(), [], UI.scroll(content))

	static func open_list(
		shell: Control, title: String, list: Array, now: Variant, cb: Callable
	) -> void:
		var v := VBoxContainer.new()
		for c in list:
			var it: bool = now != null and str(c[1]) == str(now)
			var on_check := func():
				shell.sheet.hide()
				cb.call(c[1])
			var b := UI.button(c[0], "check" if it else "", on_check, "on" if it else "fill")
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size.y = 50 * UI.scale
			if c.size() > 2:
				b.icon = c[2]
			v.add_child(b)
		if list.is_empty():
			v.add_child(UI.label("  Nothing here fits yet", 16, UI.SUB))
		sheet(shell, title, v)


## A number you drag sideways to change, or tap to type. With both a lowest and a highest it is also
## a bar that fills up.
class NumberField:
	extends PanelContainer
	signal changed(v: float)
	signal dropped
	var value := 0.0
	var step := .1
	var low := -INF
	var high := INF
	var bar := false
	var edit := LineEdit.new()
	var from := 0.0
	var x0 := 0.0
	var y0 := 0.0
	var held := false
	var moved := false

	func setup(label: String) -> void:
		var back := UI.box(UI.FIELD, 12, 10, 4 if not bar else 2)
		add_theme_stylebox_override("panel", back)
		if bar:
			back.content_margin_left = 12 * UI.scale
		size_flags_horizontal = SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(56, 50 if bar else 56) * UI.scale
		mouse_default_cursor_shape = CURSOR_HSIZE  # So a finger moving up or down scrolls the page.
		mouse_filter = MOUSE_FILTER_PASS
		edit.mouse_filter = MOUSE_FILTER_IGNORE
		edit.custom_minimum_size.x = (74 if bar else 20) * UI.scale
		edit.add_theme_constant_override("minimum_character_width", 1)
		if bar:
			edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for s in ["normal", "focus", "read_only"]:
			edit.add_theme_stylebox_override(s, StyleBoxEmpty.new())
		var l := UI.label(label, 16 if bar else 13, UI.INK if bar else UI.SUB)
		l.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		l.clip_text = true
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var r := UI.row([l, edit], not bar)
		r.add_theme_constant_override("separation", 0)
		r.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(r)
		edit.text_submitted.connect(func(_t): edit.release_focus())
		edit.focus_exited.connect(
			func():
				edit.mouse_filter = MOUSE_FILTER_IGNORE
				if edit.text.is_valid_float():
					change(edit.text.to_float())
				show_value(value)
				dropped.emit()
		)

	func _draw() -> void:
		if bar and high > low:
			var w := size.x * clampf((value - low) / (high - low), 0, 1)
			if w > 2:
				draw_style_box(UI.box(UI.TINT, 12), Rect2(0, 0, w, size.y))

	func show_value(v: Variant) -> void:
		if v == null:
			return
		value = float(v)
		queue_redraw()
		if not edit.has_focus():
			edit.text = String.num(snappedf(value, .001 if step < .01 else .01), 3).trim_suffix(
				".0"
			)

	func change(v: float) -> void:
		v = clampf(v, low, high)
		if not is_equal_approx(v, value):
			value = v
			changed.emit(v)
			show_value(v)

	func let_go() -> void:
		if held and moved:
			dropped.emit()
		held = false

	func _notification(what: int) -> void:
		if what == NOTIFICATION_SCROLL_BEGIN and not moved:
			held = false
		elif what == NOTIFICATION_EXIT_TREE:
			let_go()

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				held = true
				moved = false
				from = value
				x0 = e.global_position.x
				y0 = e.global_position.y
			elif held:
				if moved:
					let_go()
				else:
					held = false
					edit.grab_focus()
					edit.edit()
					edit.select_all()
		elif e is InputEventMouseMotion and held:
			var d: float = e.global_position.x - x0
			# Sliding along the page is no tap, also when it has nothing to scroll.
			if not moved and absf(e.global_position.y - y0) > 18 * UI.scale:
				held = false
				return
			if absf(d) > 6 * UI.scale:
				moved = true
			if moved:
				accept_event()  # Sideways is ours: the page must not scroll.
				change(
					snappedf(
						(
							from
							+ (
								d / size.x * (high - low)
								if bar
								else roundf(d / (4 * UI.scale)) * step
							)
						),
						step
					)
				)


class Switch:
	extends Button
	signal changed(v: bool)
	var on := false

	func setup(label: String) -> void:
		text = label
		focus_mode = FOCUS_NONE
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		clip_text = true
		custom_minimum_size.y = 48 * UI.scale
		size_flags_horizontal = SIZE_EXPAND_FILL
		var s := UI.box(UI.FIELD)
		s.content_margin_right = 68 * UI.scale
		for k in ["normal", "hover", "pressed"]:
			add_theme_stylebox_override(k, s)
		pressed.connect(
			func():
				show_value(not on)
				changed.emit(on)
		)

	func show_value(v: Variant) -> void:
		on = bool(v)
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(
			size.x - 58 * UI.scale, size.y / 2 - 13 * UI.scale, 46 * UI.scale, 26 * UI.scale
		)
		draw_texture(UI.switch(on), r.position)


## A few choices side by side, or many behind one button.
class Choice:
	extends VBoxContainer
	signal changed(v: Variant)
	var list := []
	var now: Variant
	var one: Button
	var parts := []

	func setup(p: Control, label: String, all: Array) -> void:
		list = all
		var letters := 0
		for c in list:
			letters += String(c[0]).length() + 2
		if list.size() > 4 or list.size() < 2 or letters > 36:
			var open_choices := func():
				Kit.open_list(p.shell, label, list, now, func(v): changed.emit(v))
			one = Kit.line(label, open_choices)
			add_child(one)
			return
		add_child(UI.label(label, 14, UI.SUB))
		var r := UI.row([])
		r.add_theme_constant_override("separation", int(4 * UI.scale))
		add_child(r)
		for c in list:
			var b := UI.button(c[0], "", func(): changed.emit(c[1]), "fill")
			narrow(b)
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", int(15 * UI.scale))
			b.clip_text = true
			b.size_flags_stretch_ratio = String(c[0]).length() + 4
			parts.append(b)
			r.add_child(b)

	func narrow(b: Button) -> void:
		for s in ["normal", "hover", "pressed"]:
			var x := b.get_theme_stylebox(s)
			x.content_margin_left = 4 * UI.scale
			x.content_margin_right = 4 * UI.scale

	func show_value(v: Variant) -> void:
		if typeof(now) == typeof(v) and now == v and now != null:
			return
		now = v
		var name := "Other" if v != null else ""
		for i in list.size():
			var it: bool = v != null and str(list[i][1]) == str(v)
			if it:
				name = list[i][0]
			if parts:
				UI.style(parts[i], "on" if it else "fill")
				narrow(parts[i])
		if one:
			one.get_meta("value").text = name


class Layers:
	extends VBoxContainer
	signal changed(v: int)
	var value := 0
	var all := false
	var where := "3d_physics"
	var g := GridContainer.new()

	func setup(label: String, names: String) -> void:
		where = names
		g.columns = 4
		add_child(UI.label(label, 14, UI.SUB))
		add_child(g)
		fill()

	func fill() -> void:
		for c in g.get_children():
			g.remove_child(c)
			c.queue_free()
		for i in 32 if all else 8:
			var title: String = (
				ProjectSettings.get_setting("layer_names/%s/layer_%d" % [where, i + 1], "")
				if i < 32
				else ""
			)
			var toggle := func():
				value ^= 1 << i
				UI.style(g.get_child(i), look(i))
				changed.emit(value)
			var b := UI.button(title if title else str(i + 1), "", toggle, look(i))
			b.clip_text = true
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.mouse_filter = MOUSE_FILTER_PASS
			b.set_meta("layer", i + 1)
			g.add_child(b)
		if not all:
			var on_more_layers := func():
				all = true
				get_child(2).hide()
				fill()
			var m := UI.button("More layers", "", on_more_layers)
			m.add_theme_color_override("font_color", UI.SUB)
			m.mouse_filter = MOUSE_FILTER_PASS
			add_child(m)

	func look(i: int) -> String:
		return "on" if value & 1 << i else "fill"

	func show_value(v: Variant) -> void:
		if v == null or value == int(v):
			return
		value = int(v)
		if value > 255:
			all = true
		if all and g.get_child_count() < 32:
			if get_child_count() > 2:
				get_child(2).hide()
		if all:
			fill()
		else:
			for i in g.get_child_count():
				UI.style(g.get_child(i), look(i))


class Flags:
	extends VBoxContainer
	signal changed(v: int)
	var value := 0
	var parts := []

	func setup(label: String, list: Array) -> void:
		add_child(UI.label(label, 14, UI.SUB))
		var g := GridContainer.new()
		g.columns = 2
		add_child(g)
		for c in list:
			var b := UI.button(c[0], "", func(): changed.emit(value ^ int(c[1])), "fill")
			b.clip_text = true
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			g.add_child(b)
			parts.append([b, c[1]])

	func show_value(v: Variant) -> void:
		value = int(v) if v != null else 0
		for x in parts:
			UI.style(x[0], "on" if value & int(x[1]) else "fill")


class Words:
	extends VBoxContainer
	signal changed(v: String)
	var edit: Control

	func setup(label: String, long: bool) -> void:
		add_child(UI.label(label, 14, UI.SUB))
		edit = TextEdit.new() if long else LineEdit.new()
		edit.custom_minimum_size.y = (100 if long else 48) * UI.scale
		add_child(edit)
		if long:
			edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			for s in ["normal", "focus"]:
				edit.add_theme_stylebox_override(s, UI.box(UI.FIELD, 12, 12, 8))
			edit.add_theme_color_override("font_color", UI.INK)
			edit.add_theme_color_override("caret_color", UI.ACCENT)
			edit.text_changed.connect(func(): changed.emit(edit.text))
		else:
			edit.text_changed.connect(func(t): changed.emit(t))
			edit.text_submitted.connect(func(_t): edit.release_focus())

	func show_value(v: Variant) -> void:
		var t: String = (
			""
			if v == null
			else (
				"\n".join(PackedStringArray(v))
				if v is PackedStringArray or v is Array
				else String(v)
			)
		)
		if edit.text != t:
			edit.text = t


## A color; the picker is only made when opened, as it is slow to make.
class Tint:
	extends VBoxContainer
	signal changed(v: Color)
	var value := Color.WHITE
	var b: Button
	var box: Control

	func setup(label: String) -> void:
		b = UI.button(label, "", toggle, "fill")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 48 * UI.scale
		add_child(b)
		b.draw.connect(
			func():
				var r := Rect2(
					b.size.x - 74 * UI.scale, 8 * UI.scale, 62 * UI.scale, b.size.y - 16 * UI.scale
				)
				b.draw_style_box(UI.box(UI.FIELD2, 9), r)
				b.draw_style_box(UI.box(Color(value, maxf(value.a, .15)), 7), r.grow(-2 * UI.scale))
		)

	func toggle() -> void:
		if box:
			remove_child(box)
			box.queue_free()
			box = null
			return
		box = ColorBox.new()
		add_child(box)
		box.setup(value, true)
		box.bar.hide()
		box.picker.show()
		box.changed.connect(
			func(c):
				value = c
				b.queue_redraw()
				changed.emit(c)
		)

	func show_value(v: Variant) -> void:
		if v is Color:
			value = v
			b.queue_redraw()
			if box:
				box.show_value(v)


## A picture, sound, font, material and so on: what is there now, and a cross to take it away.
class Thing:
	extends HBoxContainer
	var b: Button
	var x: Button
	var look: TextureRect
	var label := ""

	func setup(title: String, open: Callable, clear: Callable, ic := "") -> void:
		label = title
		b = Kit.line(title, open)
		b.custom_minimum_size.y = 56 * UI.scale
		add_child(b)
		look = TextureRect.new()
		look.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		look.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		look.mouse_filter = MOUSE_FILTER_IGNORE
		look.position = Vector2(8, 8) * UI.scale
		look.size = Vector2(40, 40) * UI.scale
		b.add_child(look)
		if ic != "":
			look.set_meta("icon", ic)
		x = UI.button("", "x", clear)
		x.tooltip_text = "Take it away"
		add_child(x)

	func show_value(v: Variant) -> void:
		var none := Props.empty(v)
		x.visible = not none
		var l: Label = b.get_meta("value")
		l.text = "None" if none else Kit.name_of(v)
		look.texture = (
			v
			if v is Texture2D and not none
			else UI.icon(look.get_meta("icon"), 26) if look.has_meta("icon") else null
		)
		for k in ["normal", "hover", "pressed"]:
			b.get_theme_stylebox(k).content_margin_left = (58 if look.texture else 12) * UI.scale


class Who:
	extends VBoxContainer
	var n: Node
	var b: Button

	func show_value(x: Variant) -> void:
		var t: Node = (
			x
			if x is Node
			else (
				n.get_node_or_null(x)
				if x is NodePath and not x.is_empty() and n.is_inside_tree()
				else null
			)
		)
		b.get_meta("value").text = String(t.name) if t else "None"


## list: [text, picture, what to do]
static func tiles(shell: Control, title: String, list: Array, extra: Array = []) -> void:
	var g := GridContainer.new()
	g.columns = maxi(
		2,
		int((minf(shell.size.x - 40 * UI.scale, 690 * UI.scale) - 32 * UI.scale) / (126 * UI.scale))
	)
	for t in list:
		g.add_child(shell.tile(t[0], t[1], t[2]))
	Kit.sheet(shell, title, UI.row([g] + extra, true) if extra else g)


## Every node in the scene that fits.
static func nodes_for(shell: Control, n: Node, types: String) -> Array:
	var out := []
	var r: Node = shell.root()
	var want := Array(types.split(",", false))
	for c in [r] + r.find_children("*", "", true, false):
		if c == n or (c != r and c.owner != r):
			continue
		var is_type := func(t):
			return c.is_class(t) or c.get_script() and is_script(c.get_script(), t)
		if want.is_empty() or want.any(is_type):
			out.append(
				[
					(
						"%s%s"
						% [
							c.name,
							"" if c == r or c.get_parent() == r else "  in " + c.get_parent().name
						]
					),
					c,
					shell.node_icon(c.get_class())
				]
			)
	return out


static func is_script(s: Script, type: String) -> bool:
	while s:
		if s.get_global_name() == type:
			return true
		s = s.get_base_script()
	return false


## Materials, skies, shapes, curves, or any resource by its class.
static func open_thing(p: Control, _n: Node, r: Array) -> void:
	var shell: Control = p.shell
	var set_name: String = r[3]
	var put := func(v): p.change(r, v)
	var files := []
	var want: String = FILES_OF.get(set_name, set_name)
	for f in Ops.all_files():
		if want == "" or not f.get_extension() in ["tres", "res", "material", "ogv"]:
			continue
		var t := String(EditorInterface.get_resource_filesystem().get_file_type(f))
		var fits := func(w): return t == w or ClassDB.is_parent_class(t, w)
		if Array(want.split(",")).any(fits):
			var on_panel := func():
				shell.sheet.hide()
				put.call(load(f))
			files.append(UI.button(Ops.title(f), "panel", on_panel, "fill"))
	if set_name == "mesh":
		var on_folder := func():
			var use_model := func(got):
				var m := first_mesh(got[0])
				if m:
					put.call(m)
				else:
					shell.toast("No shape in that file")
			Pick.pick(shell, "3D model", use_model)
		files.push_front(UI.button("From a 3D model", "folder", on_folder, "fill"))
	if Start.SETS.has(set_name):
		var to_tile := func(s):
			var use_preset := func():
				var v := Start.start(set_name, s)
				v.resource_name = s
				put.call(v)
			return [s, picture(shell, set_name, s), use_preset]
		tiles(shell, r[1], Start.SETS[set_name].map(to_tile), files)
		return
	var v := VBoxContainer.new()
	for t in set_name.split(",", false):
		if t.begins_with("-") or not ClassDB.class_exists(t):
			continue
		var can_create := func(c): return ClassDB.can_instantiate(c)
		for k in (
			[t]
			if ClassDB.can_instantiate(t)
			else Array(ClassDB.get_inheriters_from_class(t)).filter(can_create).slice(0, 12)
		):
			if k in ["VideoStreamPlayback", "VideoStreamTheora"]:
				continue
			var on_plus := func():
				shell.sheet.hide()
				put.call(ClassDB.instantiate(k))
			v.add_child(UI.button("New " + Props.words(k).to_lower(), "plus", on_plus, "fill"))
	for f in files:
		v.add_child(f)
	for b in v.get_children():
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 50 * UI.scale
	if v.get_child_count() == 0:
		v.add_child(UI.label("  Nothing in this project fits yet", 16, UI.SUB))
	Kit.sheet(shell, r[1], v)


static func first_mesh(f: String) -> Mesh:
	var s: Node = load(f).instantiate()
	var all: Array = (
		([s] if s is MeshInstance3D else []) + s.find_children("*", "MeshInstance3D", true, false)
	)
	var m: Mesh = all[0].mesh if all else null
	s.free()
	return m


static func picture(shell: Control, kind: String, name: String) -> Texture2D:
	var key := "start %s %s" % [kind, name]
	if UI.cache.has(key):
		return UI.cache[key]
	if kind in ["mesh", "material", "shape3"]:
		var m := MeshInstance3D.new()
		m.mesh = Start.mesh(
			"Ball" if kind == "material" else "Flat square" if name == "Endless floor" else name
		)
		m.material_override = Start.matter(name if kind == "material" else "Plain")
		m.material_override.metallic *= .4  # There is nothing around it to mirror here.
		return shell.picture_of(m, key)
	if kind == "shape2":
		return UI.icon(
			{"Box": "panel", "Line": "edge", "Endless floor": "bar"}.get(name, "point"), 44
		)
	if kind in ["physics", "look2"]:
		return UI.icon(
			(
				{
					"Bouncy": "lift",
					"Icy": "slide",
					"Sticky": "snap",
					"Glowing": "sun",
					"Ignores lights": "eye"
				}
				. get(name, "panel")
			),
			44
		)
	UI.cache[key] = Start.swatch(kind, name)
	return UI.cache[key]


static func parts_of(v: Variant) -> Array:
	if v is Rect2 or v is Rect2i:
		return [v.position.x, v.position.y, v.size.x, v.size.y]
	if v is AABB:
		return [v.position.x, v.position.y, v.position.z, v.size.x, v.size.y, v.size.z]
	return range(4 if v is Vector4 else 3 if v is Vector3 or v is Vector3i else 2).map(
		func(i): return v[i]
	)


static func with_part(v: Variant, i: int, x: float) -> Variant:
	if v is Rect2 or v is Rect2i:
		if i < 2:
			v.position[i] = x
		else:
			v.size[i - 2] = x
	elif v is AABB:
		if i < 3:
			v.position[i] = x
		else:
			v.size[i - 3] = x
	else:
		v[i] = x
	return v


static func num(
	p: Control, label: String, r: Array, get_v: Callable, set_v: Callable
) -> NumberField:
	var n := NumberField.new()
	var o: Array = r[3] if r[3] is Array else [1]
	var at := func(i: int) -> Variant: return o[i] if o.size() > i else null
	match r[2]:
		"slide":
			var u: Variant = at.call(3)
			var k: float = u if u is int or u is float else 1.0
			n.bar = true
			n.low = o[0] * k
			n.high = o[1] * k
			n.step = o[2] * k
			if u is String and u == "inv":
				n.low = 0
				n.high = 100
				n.step = 1
		"vec":
			n.step = at.call(1) if at.call(1) != null else .1
			if at.call(2) != null:
				n.low = at.call(2)
		_:
			n.step = o[0]
			if at.call(1) != null:
				n.low = at.call(1)
			if at.call(2) != null:
				n.high = at.call(2)
	n.setup(label)
	n.show_value(get_v.call())
	n.changed.connect(set_v)
	n.dropped.connect(p.drop)
	p.fields[n] = get_v
	return n


static func build(p: Control, n: Node, r: Array) -> Control:
	var get_v := func() -> Variant: return Props.shown(n, r)
	var c: Control
	match r[2]:
		"num", "slide":
			return num(p, r[1], r, get_v, func(x): p.change(r, x, DRAG))
		"switch":
			c = Switch.new()
			c.setup(r[1])
		"choice":
			c = Choice.new()
			c.setup(p, r[1], Props.choices(n, r[3]))
		"layers":
			c = Layers.new()
			c.setup(
				r[1],
				(
					("2d_" if n is CanvasItem else "3d_")
					+ (
						"navigation"
						if "navigation" in r[0]
						else (
							"render"
							if n is VisualInstance3D or n is CanvasItem and not "collision" in r[0]
							else "physics"
						)
					)
				)
			)
		"flags":
			c = Flags.new()
			c.setup(r[1], r[3])
		"text", "long", "lines", "items":
			c = Words.new()
			c.setup(r[1], r[2] != "text")
		"color":
			c = Tint.new()
			c.setup(r[1])
		"vec":
			var now: Variant = get_v.call()
			var o: Array = r[3] if r[3] is Array else [null, .1 if not n is CanvasItem else 1]
			var count := parts_of(now).size()
			var names: Array = (
				o[0]
				if o[0]
				else [
					["Across", "Down"],
					["Side", "Height", "Depth"],
					["Across", "Down", "Wide", "Tall"],
					[],
					["Side", "Height", "Depth", "Wide", "Tall", "Deep"]
				][count - 2]
			)
			var v := UI.row([UI.label(r[1], 14, UI.SUB)], true)
			var kids := []
			var w := r.duplicate()
			w[3] = o
			for i in count:
				var get_part := func():
					var x: Variant = get_v.call()
					return parts_of(x)[i] if x != null else null
				var set_part := func(x): p.change(r, with_part(get_v.call(), i, x), DRAG)
				kids.append(num(p, names[i], w, get_part, set_part))
			var per := 2 if count == 4 else mini(count, 3)
			for i in range(0, count, per):
				v.add_child(UI.row(kids.slice(i, i + per)))
			return v
		"node":
			var types: String = (
				r[3]
				if r[3]
				else {"Joint3D": "PhysicsBody3D", "Joint2D": "PhysicsBody2D"}.get(
					"Joint3D" if n is Joint3D else "Joint2D" if n is Joint2D else "",
					{"anim_player": "AnimationPlayer", "path_node": "Path3D"}.get(
						r[0],
						(
							"Node2D"
							if n is RemoteTransform2D
							else "Node3D" if n is RemoteTransform3D else ""
						)
					)
				)
			)
			var choose_node := func():
				var set_node := func(t):
					p.change(r, t if is_object(n, r[0]) else n.get_path_to(t) if t else NodePath())
				Kit.open_list(
					p.shell, r[1], [["None", null]] + nodes_for(p.shell, n, types), null, set_node
				)
			var b := Kit.line(r[1], choose_node)
			c = Who.new()
			c.n = n
			c.b = b
			c.add_child(b)
		"file", "need":
			return file_row(p, n, r, get_v)
		"res":
			c = Thing.new()
			c.setup(r[1], open_thing.bind(p, n, r), func(): p.change(r, null))
		"effect":
			var on_sun := func():
				var to_effect_tile := func(s):
					var use_effect := func():
						p.whole("Make it %s" % s.to_lower(), Start.effect(n, s))
					return [s, picture(p.shell, "effect", s), use_effect]
				tiles(p.shell, r[1], Start.SETS.effect.map(to_effect_tile))
			c = UI.button(r[1], "sun", on_sun, "fill")
			c.alignment = HORIZONTAL_ALIGNMENT_LEFT
			c.custom_minimum_size.y = 52 * UI.scale
			return c
		"do":
			c = UI.button(r[1], "sun", p.bake, "main")
			c.custom_minimum_size.y = 52 * UI.scale
			return c
	if c == null:
		return null
	c.show_value(get_v.call())
	p.fields[c] = get_v
	if c.has_signal("changed"):
		if r[2] == "items":
			c.changed.connect(func(t): p.set_items(r, t))
		else:
			c.changed.connect(
				func(x):
					p.change(
						r,
						PackedStringArray(x.split("\n")) if r[2] == "lines" else x,
						TYPE if r[2] in ["text", "long", "lines", "color"] else ONCE
					)
			)
	return c


static func is_object(n: Node, k: String) -> bool:
	for q in n.get_property_list():
		if q.name == k:
			return q.type == TYPE_OBJECT
	return false


static func file_row(p: Control, _n: Node, r: Array, get_v: Callable) -> Control:
	var kind: String = r[3]
	var pick := func(): Pick.pick(p.shell, kind, func(got): p.change(r, load(got[0])))
	var ic: String = {"Picture": "image", "Sound": "sound", "Font": "text"}.get(kind, "cube")
	# The next step, large, at the top.
	if r[2] == "need" and Props.empty(get_v.call()):
		var big := UI.button("Choose a " + kind.to_lower(), ic, pick, "main")
		big.custom_minimum_size.y = 60 * UI.scale
		big.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		big.set_meta("need", true)
		return big
	var t := Thing.new()
	t.setup(r[1], pick, func(): p.change(r, null), ic)
	t.show_value(get_v.call())
	p.fields[t] = get_v
	if kind == "Sound":
		var b := UI.button("", "play", p.listen, "fill")
		b.tooltip_text = "Listen"
		b.visible = get_v.call() != null
		t.add_child(b)
		t.move_child(b, 1)
		p.ear = b
	return t
