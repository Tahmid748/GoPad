@tool
extends RefCounted
## Toolbar for painting: colors above, tools below, with patterns and less common options in a
## popup.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Tips := preload("res://addons/gopad/modeler/paint/paint_brush.gd")
const COLORS := [
	"ffffff",
	"26262b",
	"8a5a34",
	"ef5b45",
	"ff9a3c",
	"ffd23f",
	"74b84a",
	"2f8f6b",
	"4fa8d8",
	"3b5bdb",
	"8f6bd8",
	"f08fb4"
]


## How wide the brush is: a wedge with a knob you slide.
class Size:
	extends Control
	signal moved(to: float)
	var value := .4
	var held := false

	func _init() -> void:
		custom_minimum_size = Vector2(130, 46) * UI.scale
		size_flags_horizontal = SIZE_EXPAND_FILL
		tooltip_text = "Brush size"

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			held = e.pressed
		elif not (e is InputEventMouseMotion and held):
			return
		accept_event()
		if held:
			value = clampf((e.position.x - size.y / 2) / (size.x - size.y), 0, 1)
			moved.emit(value)
			queue_redraw()

	func _draw() -> void:
		var a := size.y / 2
		var b := size.x - a
		var m := size.y / 2
		draw_colored_polygon(
			PackedVector2Array(
				[
					Vector2(a, m - 1.5 * UI.scale),
					Vector2(b, m - 8 * UI.scale),
					Vector2(b, m + 8 * UI.scale),
					Vector2(a, m + 1.5 * UI.scale)
				]
			),
			UI.FIELD2
		)
		var at := Vector2(lerpf(a, b, value), m)
		draw_circle(at, lerpf(10, 17, value) * UI.scale, UI.INK, true, -1, true)


static func named(b: Button, text: String) -> Button:
	b.tooltip_text = text
	return b


static func framed(b: Button, tex: Texture2D) -> Button:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(5 * UI.scale)
	)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(t)
	return b


static func build(e: Control) -> Control:
	var wide: float = minf(e.shell.area().x - 24 * UI.scale, 880 * UI.scale)
	var text: bool = wide > 840 * UI.scale
	var rows := []
	if e.open == "patterns":
		var r := []
		for w in Tips.PATTERNS:
			var b := UI.button(
				"",
				"",
				e.use_pattern.bind(w),
				"on" if e.tip.kind == "pattern" and e.tip.pattern == w else "fill"
			)
			b.custom_minimum_size = Vector2(62, 62) * UI.scale
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r.append(framed(named(b, w), e.swatch(w)))
		rows.append(UI.slide(UI.row(r)))
	if e.open == "more":
		var sharp := UI.button(
			"Sharp pixels", "grid", e.set_sharp.bind(not e.sharp), "on" if e.sharp else "fill"
		)
		var pic := UI.button("Picture", "image", e.choose_picture, "fill")
		var clear := UI.button("Remove all paint", "trash", e.clear, "fill")
		for b in [pic, sharp, clear]:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.append(UI.slide(UI.row([pic, sharp, clear])))
	var row := []
	var now: Color = e.tip.color
	var listed := false
	for s in COLORS:
		var c := Color(s)
		var on: bool = c.is_equal_approx(now)
		listed = listed or on
		var b := named(UI.button("", "", e.use_color.bind(c)), "#" + s)
		b.custom_minimum_size.x = (40 if UI.phone else 30) * UI.scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var x := UI.box(c, 12)
		if on:
			x.set_border_width_all(int(3 * UI.scale))
			x.border_color = UI.ACCENT if c.get_luminance() > .7 else UI.INK
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, x)
		row.append(b)
	var any := UI.button("Any color", "color", e.show_wheel, "on" if e.wheel else "fill")
	any.tooltip_text = "Any color"
	if not listed:
		for st in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
			any.add_theme_color_override(st, now)
	row.append(any)
	if UI.phone:
		any.text = ""
	rows.append(UI.slide(UI.row(row)))
	var low := []
	for t in [
		["Paint", "brush", "paint"],
		["Eraser", "eraser", "erase"],
		["Fill", "bucket", "fill"],
		["Pick", "dropper", "pick"]
	]:
		low.append(
			named(
				UI.button(
					t[0] if text else "",
					t[1],
					e.use_tool.bind(t[2]),
					"on" if e.tool == t[2] or (t[2] == "paint" and e.tool == "picture") else ""
				),
				t[0]
			)
		)
	low.append(
		named(
			UI.button(
				"",
				"pattern",
				e.toggle.bind("patterns"),
				"on" if e.open == "patterns" or e.tip.kind == "pattern" else ""
			),
			"Patterns"
		)
	)
	if e.tool == "fill":
		for t in [["One side", false], ["Whole object", true]]:
			var b := UI.button(
				t[0], "", e.set_whole.bind(t[1]), "on" if e.whole == t[1] else "fill"
			)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			low.append(b)
	elif e.tool == "pick":
		var l := UI.label("Tap a color on the object", 15, UI.SUB)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		low.append(l)
	else:
		var s := Size.new()
		s.value = e.big
		s.moved.connect(e.set_big)
		low.append(s)
		if e.tool != "picture":
			low.append(
				named(
					UI.button(
						"Soft" if e.tip.soft else "Hard",
						"soft" if e.tip.soft else "round",
						e.set_soft.bind(not e.tip.soft),
						"fill"
					),
					"Soft or hard edge"
				)
			)
	low.append(
		named(
			UI.button("", "more", e.toggle.bind("more"), "on" if e.open == "more" else ""), "More"
		)
	)
	low.append(
		UI.button("" if UI.phone and not UI.wide else "Done", "check", e.shell.close_editor, "main")
	)
	# Two rows: the choice that changes with the tool goes above the tools.
	if UI.phone and not UI.wide:
		var mine := low.slice(5, -2)
		low = low.slice(0, 5) + low.slice(-2)
		if mine:
			rows.append(UI.row(mine))
		for b in low:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size.x = 40 * UI.scale
	rows.append(UI.row(low))
	var out := UI.row(rows, true)
	out.custom_minimum_size.x = wide - 16 * UI.scale
	return out
