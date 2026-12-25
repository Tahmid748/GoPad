@tool
extends RefCounted
## Colors, icons and widget builders shared by the whole interface.

## The look comes from the logo: an alligator in white lines that turns into solid cubes. So what
## waits is a line, and what you pick or press is solid. Corners are cut like a block's, never
## round. The colors are calm, so what you make is the brightest thing on the screen.
const BACK := Color("151d2e")  # Behind panels: the start and loading screens.
const PANEL := Color("1b2437")
const LINE := Color("67728a")  # Around panels.
const INK := Color("e4e4ea")
const SUB := Color("9ba4b7")
const FIELD := Color("232d42")
const FIELD2 := Color("3e4960")
const ACCENT := Color("b4adcb")  # The front of a cube.
const SIDE := Color("7b7598")  # And its side, in the shade.
const ON := Color("1a1d2d")
const TINT := Color("343a54")
const BAD := Color("d99a8e")  # Mistakes and warnings, and nothing else.

static var scale := 1.0
static var cache := {}
static var on_device := OS.has_feature("ios") or OS.has_feature("android")
static var soft_keyboard := 0.0  # height of iPad Mode's keyboard, in points

static var home_bar := 0.0  # space iPad Mode's home bar needs, in points
## A screen the size of an iPhone. The shell works it out from the space there is.
static var phone := false
static var wide := false  # A phone held sideways.
## Left, top, right: what iPhone Mode's Dynamic Island needs, in points.
static var edges := [0.0, 0.0, 0.0]


## Left, top and right edges that a phone's island and round corners take.
static func safe_edges(c: Control) -> Array:
	if not phone or not on_device:
		return edges
	var k := c.get_viewport().get_final_transform().get_scale()
	var r := DisplayServer.get_display_safe_area()
	return [
		r.position.x / k.x, r.position.y / k.y, (DisplayServer.screen_get_size().x - r.end.x) / k.x
	]


static func tile_size() -> Vector2:
	return Vector2(100, 112) if phone else Vector2(120, 122)


static func columns(room: float, least := 2, most := 99) -> int:
	return clampi(int((room + 6 * scale) / ((tile_size().x + 6) * scale)), least, most)


static func safe_bottom(c: Control) -> float:
	if home_bar > 0.0 or not on_device:
		return home_bar
	var s := DisplayServer.screen_get_size()
	return (
		(s.y - DisplayServer.get_display_safe_area().end.y)
		/ c.get_viewport().get_final_transform().get_scale().y
	)


static func keyboard_height(c: Control) -> float:
	if soft_keyboard > 0.0 or not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		return soft_keyboard
	return (
		DisplayServer.virtual_keyboard_get_height()
		/ c.get_viewport().get_final_transform().get_scale().y
	)


const ICONS := {
	"over": "M4 14a8 8 0 0 1 15-2M20 6v6h-6M12 18.500v.500",
	"into": "M12 3v11M7 9l5 5 5-5M12 19.500v.500",
	"out": "M12 14V3M7 8l5-5 5 5M12 19.500v.500",
	"console": "M3 5h18v14H3zM7 9.500l3 2.500-3 2.500M12.500 15h4.500",
	"play": "M8 5v14l11-7z",
	"stop": "M6 6h12v12H6z",
	"plus": "M12 5v14M5 12h14",
	"x": "M6 6l12 12M18 6L6 18",
	"down": "M6 9l6 6 6-6",
	"up": "M6 15l6-6 6 6",
	"right": "M9 6l6 6-6 6",
	"undo": "M9 14l-4-4 4-4M5 10h9a5 5 0 0 1 0 10h-3",
	"redo": "M15 14l4-4-4-4M19 10h-9a5 5 0 0 0 0 10h3",
	"nodes": "M5 5h6M8 5v13h4M8 12h4M14 12h6M14 18h6",
	"folder": "M4 6h5l2 3h9v10H4z",
	"code": "M8 7l-5 5 5 5M16 7l5 5-5 5M14 4l-4 16",
	"save": "M5 4h11l3 3v13H5zM9 4v5h6V4M9 20v-6h6v6",
	"sliders": "M4 7h9M17 7h3M4 17h3M11 17h9M15 5v4M9 15v4",
	"copy": "M9 9h11v11H9zM5 15H4V4h11v1",
	"trash": "M5 7h14M10 7V4h4v3M7 7l1 13h8l1-13M10 11v5M14 11v5",
	"lock": "M6 11h12v9H6zM9 11V8a3 3 0 0 1 6 0v3",
	"unlock": "M6 11h12v9H6zM9 11V8a3 3 0 0 1 5.8-1",
	"eye": "M3 12c4-7 14-7 18 0-4 7-14 7-18 0zM12 9.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5z",
	"eye_off": "M4 4l16 16M9 6.5C14 5 18.500 7.500 21 12l-2 2.700M6 8.500L3 12c3 5 8 6.500 12 5",
	"lift": "M12 3v18M7 8l5-5 5 5M7 16l5 5 5-5",
	"slide": "M3 12h18M8 7l-5 5 5 5M16 7l5 5-5 5",
	"turn": "M19 8a8 8 0 1 0 1 5M20 4v5h-5",
	"size": "M13 5h6v6M19 5L5 19M11 19H5v-6",
	"sun":
	"M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.500 1.500M17.500 17.500L19 19M5 19l1.500-1.500M17.500 6.500L19 5",
	"camera": "M4 7h11v10H4zM15 11l5-3v8l-5-3",
	"lamp": "M9 17h6M10 20h4M8 13a5 5 0 1 1 8 0c-1 1-1 2-1 3H9c0-1 0-2-1-3z",
	"cube": "M12 3l8 4.500v9L12 21l-8-4.500v-9zM12 12l8-4.500M12 12v9M12 12L4 7.500",
	"screen": "M3 5h18v12H3zM8 21h8M12 17v4",
	"scene": "M4 8h16v11H4zM4 8l2-3h15l-1 3M9 5L7 8M14 5l-2 3M19 5l-2 3",
	"check": "M5 12l5 5L20 7",
	"warn": "M12 4l9 16H3zM12 10v4M12 17v.500",
	"forward": "M9 6l6 6-6 6",
	"keyboard_down": "M3 5h18v10H3zM7 9h.500M12 9h.500M17 9h.500M8 12h8M9 19l3 2 3-2",
	"text": "M5 6h14M12 6v13",
	"button": "M3 8h18v8H3zM9 12h6",
	"panel": "M4 4h16v16H4z",
	"image": "M4 5h16v14H4zM4 16l5-5 4 4 2-2 5 5M15 9h.500",
	"bar": "M3 9h18v6H3zM3 12h10",
	"input": "M3 8h18v8H3zM6 10v4",
	"back": "M15 6l-6 6 6 6",
	"link": "M4 5h5v14H4zM15 5h5v14h-5zM9 9h6M9 15h6",
	"all": "M4 4h16v16H4zM8 12l3 3 5-6",
	"grow": "M9 9h6v6H9zM12 6V2M12 22v-4M6 12H2M22 12h-4",
	"side": "M5 4h6v16H5zM15 8h5M15 12h5M15 16h5",
	"swap": "M4 8h15l-4-4M20 16H5l4 4",
	"sweep": "M4 4h6v6H4zM4 14h6v6H4zM14 4h6v6h-6zM13 13l3 8 1.500-3.500L21 16z",
	"cut":
	"M6 4.500a2.500 2.500 0 1 0 0 5 2.500 2.500 0 0 0 0-5zM6 14.500a2.500 2.500 0 1 0 0 5 2.500 2.500 0 0 0 0-5zM8 8.500l12 8.500M8 15.500l12-8.500",
	"shape": "M12 7L6 17h12zM10.500 3.500h3v3h-3zM3.500 16.500h3v3h-3zM17.500 16.500h3v3h-3z",
	"pull": "M5 20h14M12 16V4M7 9l5-5 5 5",
	"snap": "M5 4v8a7 7 0 0 0 14 0V4h-4v8a3 3 0 0 1-6 0V4zM5 8h4M15 8h4",
	"mirror": "M12 3v18M9 7L3 17h6zM15 7l6 10h-6z",
	"export": "M12 15V3M7 8l5-5 5 5M5 13v7h14v-7",
	"keep":
	"M12 3l8 4.500v5M12 3L4 7.500v9l8 4.500M12 12l8-4.500M12 12v9M12 12L4 7.500M18 15v6M15 18h6",
	"face": "M5 7l8-3 6 5v8l-8 3-6-5zM5 7l6 5 8-3M11 12v8",
	"edge": "M5 19L19 5M3.500 17.500h3v3h-3zM17.500 3.500h3v3h-3z",
	"point": "M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM12 3v2M12 19v2M3 12h2M19 12h2",
	"shrink": "M4 4h16v16H4zM9 9h6v6H9zM4 4l5 5M20 4l-5 5M4 20l5-5M20 20l-5-5",
	"color": "M12 3c4 5 6 7.500 6 11a6 6 0 0 1-12 0c0-3.500 2-6 6-11z",
	"move": "M12 3v18M3 12h18M9 6l3-3 3 3M9 18l3 3 3-3M6 9l-3 3 3 3M18 9l3 3-3 3",
	"film": "M4 5h16v14H4zM8 5v14M16 5v14M4 9.700h4M4 14.300h4M16 9.700h4M16 14.300h4",
	"grid": "M4 4h16v16H4zM4 9.300h16M4 14.700h16M9.300 4v16M14.700 4v16",
	"brush":
	"M20 4c-5 1-9 5-11 9l2 2c4-2 8-6 9-11zM8.500 14c-3 0-3.500 2-3.500 3.500S4 20 3 20c4 1 8 0 8-3.500",
	"more":
	"M5 11.200a.8.8 0 1 0 0 1.600.8.8 0 0 0 0-1.600zM12 11.200a.8.8 0 1 0 0 1.600.8.8 0 0 0 0-1.600zM19 11.200a.8.8 0 1 0 0 1.600.8.8 0 0 0 0-1.600z",
	"sound": "M4 10v4h4l5 4V6L8 10zM16 9a4 4 0 0 1 0 6",
	"shape3": "M12 4l7 14H5zM12 4v14",
	"sparkle": "M11 4l2 6 6 2-6 2-2 6-2-6-6-2 6-2zM19 3v4M17 5h4",
	"path":
	"M5 19c10 0 4-14 14-14M5 17a2 2 0 1 0 0 4 2 2 0 0 0 0-4zM19 3a2 2 0 1 0 0 4 2 2 0 0 0 0-4z",
	"ray": "M4 20L19 5M12 5h7v7",
	"walk": "M4 6l9-2 7 6-3 9H6zM9 12h5M12 9.500l2.500 2.500-2.500 2.500",
	"zone": "M4 8V4h4M16 4h4v4M20 16v4h-4M8 20H4v-4M11 4h2M11 20h2M4 11v2M20 11v2",
	"tri": "M12 5l8 14H4z",
	"square": "M5 5h14v14H5z",
	"circle": "M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16z",
	"ball": "M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16zM4 12c3 3.500 13 3.500 16 0",
	"capsule": "M12 3a5 5 0 0 0-5 5v8a5 5 0 0 0 10 0V8a5 5 0 0 0-5-5z",
	"cylinder": "M6 6c0-3 12-3 12 0v12c0 3-12 3-12 0zM6 6c0 3 12 3 12 0",
	"line": "M5 18L19 6M4 17h2v2H4zM18 5h2v2h-2z",
	"wall": "M3 16h18M6 16l-3 4M12 16l-3 4M18 16l-3 4M12 12V4M9 7l3-3 3 3",
	"wrap2": "M12 4l8 6-3 9H7l-3-9z",
	"pieces": "M8 3l4 2.500v5L8 13l-4-2.500v-5zM16 11l4 2.500v5L16 21l-4-2.500v-5z",
	"wrap": "M12 3l8 5v8l-8 5-8-5V8z",
	"exact": "M4 20V9l4-5 3 5h3V4h3l3 6v10h-6v-5h-4v5z",
	"smooth": "M3 17c5 0 5-10 9-10s4 10 9 10M6 4h12M12 4v3",
	"sharp": "M3 18l9-12 9 12",
	"follow":
	"M4 19c9 0 3-10 10-12M11 4l5 2-2 5M17 15a2.500 2.500 0 1 0 0 5 2.500 2.500 0 0 0 0-5z",
	"fit": "M9 9h6v6H9zM4 8V4h4M16 4h4v4M20 16v4h-4M8 20H4v-4",
	"start": "M6 5v14M19 5L9 12l10 7z",
	"loop": "M17 3l3 3-3 3M4 11V9a3 3 0 0 1 3-3h13M7 21l-3-3 3-3M20 13v2a3 3 0 0 1-3 3H4",
	"record": "M12 5a7 7 0 1 0 0 14 7 7 0 0 0 0-14z",
	"key": "M12 4l8 8-8 8-8-8z",
	"minus": "M5 12h14",
	"eraser": "M9 19l-5-5L14 4l6 6-9 9zM8 10l6 6M7 20h13",
	"bucket": "M11 3l8 8-8 8-7-7zM4 12h14M20 14c1.500 2 2 3 2 4a2 2 0 0 1-4 0c0-1 .5-2 2-4z",
	"dropper": "M14 6l4 4M12 8l4 4M15 5l1-1a2 2 0 0 1 4 4l-1 1M13 9l-8 8-1 3 3-1 8-8",
	"pattern":
	"M4 5h16v14H4zM4 9.700h16M4 14.300h16M10 5v4.700M15 9.700v4.600M9 9.700v4.600M12 14.300V19",
	"soft":
	"M12 9.500a2.500 2.500 0 1 0 0 5 2.500 2.500 0 0 0 0-5zM12 3v1.500M12 19.500V21M3 12h1.500M19.500 12H21M5.600 5.600l1 1M17.400 17.400l1 1M5.600 18.400l1-1M17.400 6.600l1-1",
	"round": "M12 5a7 7 0 1 0 0 14 7 7 0 0 0 0-14z"
}


static func art(name: String, high: float) -> Texture2D:
	var key := "%s %s %s" % [name, high, scale]
	if not cache.has(key):
		var img := Image.new()
		var svg := FileAccess.get_file_as_string("res://addons/gopad/icons/%s.svg" % name)
		if (
			svg == ""
			or (
				img.load_svg_from_string(
					svg, high * scale / svg.get_slice('height="', 1).to_float()
				)
				!= OK
			)
		):
			return null
		cache[key] = ImageTexture.create_from_image(img)
	return cache[key]


static func logo(px: int) -> Texture2D:
	return art("icon", px)


## One of the logo's cubes: a line drawing at 0, solid at 1.
static func cube(on: CanvasItem, mid: Vector2, r: float, solid := 1.0) -> void:
	var corner := func(i): return mid + Vector2.from_angle(PI / 6 + i * PI / 3) * r
	# Right bottom, bottom, left bottom, left top, top, right top.
	var p: Array = range(6).map(corner)
	if solid > 0:
		for f in [
			[[p[3], p[4], p[5], mid], Color("cfcbde")],
			[[p[3], mid, p[1], p[2]], SIDE],
			[[mid, p[5], p[0], p[1]], Color("9c95b8")]
		]:
			on.draw_colored_polygon(PackedVector2Array(f[0]), Color(f[1], solid))
	if solid < 1:
		var c := Color(FIELD2, 1 - solid)
		on.draw_polyline(PackedVector2Array(p + [p[0]]), c, 1.5 * scale, true)
		for i in [1, 3, 5]:
			on.draw_line(mid, p[i], c, 1.5 * scale, true)


static func icon(name: String, px := 22) -> Texture2D:
	var key := name + str(px)
	if not cache.has(key):
		var svg := (
			'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="%s" stroke="#fff" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="%s"/></svg>'
			% ["#fff" if name in ["play", "stop"] else "none", ICONS.get(name, ICONS.cube)]
		)
		var img := Image.new()
		img.load_svg_from_string(svg, px * scale / 24.0)
		cache[key] = ImageTexture.create_from_image(img)
	return cache[key]


const CORNER := 3.0


static func box(color: Color, radius := 12.0, x := 12.0, y := 6.0) -> StyleBoxFlat:
	var b := round_box(color, minf(radius, CORNER), x, y)
	if radius > 0 and color in [PANEL, FIELD]:
		b.border_color = LINE if color == PANEL else FIELD2
		b.set_border_width_all(maxi(int((2.0 if color == PANEL else 1.0) * scale), 1))
	return b


static func round_box(color: Color, radius := 12.0, x := 12.0, y := 6.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(int(radius * scale))
	b.corner_detail = 10 if radius > CORNER else 2
	b.content_margin_left = x * scale
	b.content_margin_right = x * scale
	b.content_margin_top = y * scale
	b.content_margin_bottom = y * scale
	return b


## A solid cube seen from the front, with its side below. Pressed, it sinks.
static func block(down := false, color := ACCENT) -> StyleBoxFlat:
	var b := box(color)
	var side := (1.0 if down else 5.0) * scale
	b.border_color = SIDE
	b.border_width_bottom = int(side)
	if down:
		b.expand_margin_top = -4 * scale
	b.content_margin_top = (8.0 if down else 4.0) * scale
	b.content_margin_bottom = 12 * scale - b.content_margin_top
	return b


static func font(bold := false) -> Font:
	return EditorInterface.get_base_control().get_theme_font(
		"bold" if bold else "main", "EditorFonts"
	)


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = int(16 * scale)
	var none := StyleBoxEmpty.new()
	for s in [
		["normal", Color(0, 0, 0, 0)],
		["hover", FIELD],
		["pressed", FIELD2],
		["disabled", Color(0, 0, 0, 0)],
		["hover_pressed", FIELD2]
	]:
		t.set_stylebox(s[0], "Button", box(s[1]))
	t.set_stylebox("focus", "Button", none)
	for c in [
		"font_color",
		"font_hover_color",
		"font_pressed_color",
		"font_focus_color",
		"font_hover_pressed_color",
		"icon_normal_color",
		"icon_hover_color",
		"icon_pressed_color",
		"icon_focus_color",
		"icon_hover_pressed_color"
	]:
		t.set_color(c, "Button", INK)
	t.set_constant("h_separation", "Button", int(10 * scale))
	t.set_color("font_color", "Label", INK)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 18, 8, 8))
	for s in ["normal", "focus", "read_only"]:
		t.set_stylebox(s, "LineEdit", box(FIELD, 12, 12, 8))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_stylebox("panel", "ScrollContainer", none)
	t.set_stylebox("panel", "Tree", none)
	t.set_stylebox("focus", "Tree", none)
	for s in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		t.set_stylebox(s, "Tree", box(TINT, 10))
	t.set_stylebox("hovered", "Tree", box(FIELD, 10))
	t.set_color("font_color", "Tree", INK)
	for c in ["font_selected_color", "font_hovered_selected_color"]:
		t.set_color(c, "Tree", ACCENT)
	t.set_constant("v_separation", "Tree", int(12 * scale))
	t.set_constant("item_margin", "Tree", int(20 * scale))
	t.set_constant("icon_max_width", "Tree", int(20 * scale))
	t.set_constant("draw_guides", "Tree", 0)
	for c in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", c, round_box(Color(0, 0, 0, 0), 0, 3, 3))
		t.set_stylebox("scroll_focus", c, none)
		for s in [["grabber", FIELD2], ["grabber_highlight", SUB], ["grabber_pressed", ACCENT]]:
			t.set_stylebox(s[0], c, round_box(s[1], 0, 3, 3))
	for s in ["checked", "checked_disabled", "unchecked", "unchecked_disabled"]:
		t.set_icon(s, "CheckButton", switch(s.begins_with("checked")))
	for c in ["HBoxContainer", "VBoxContainer"]:
		t.set_constant("separation", c, int(6 * scale))
	for c in ["h_separation", "v_separation"]:
		t.set_constant(c, "GridContainer", int(6 * scale))
	return t


## A cube that sits left or right on a line.
static func switch(on: bool) -> Texture2D:
	var key := "switch%s %s" % [on, scale]
	if not cache.has(key):
		var x := 22 if on else 2
		var img := Image.new()
		(
			img
			. load_svg_from_string(
				(
					'<svg xmlns="http://www.w3.org/2000/svg" width="44" height="26"><rect x="1" y="5" width="42" height="16" fill="%s" stroke="%s" stroke-width="2"/><rect x="%d" y="1" width="20" height="24" fill="%s"/><rect x="%d" y="20" width="20" height="5" fill="%s"/></svg>'
					% (
						["#343a54", "#b4adcb", x, "#cfcbde", x, "#7b7598"]
						if on
						else ["#151d2e", "#3e4960", x, "#9ba4b7", x, "#5f6980"]
					)
				),
				scale
			)
		)
		cache[key] = ImageTexture.create_from_image(img)
	return cache[key]


static func button(text: String, ic: String, cb: Callable, kind := "") -> Button:
	var b := Button.new()
	b.text = text
	if ic != "":
		b.icon = icon(ic)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(46, 46) * scale
	b.pressed.connect(cb)
	if text == "":
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	style(b, kind)
	return b


static func style(b: Button, kind: String) -> void:
	for s in ["normal", "hover", "pressed"]:
		b.remove_theme_stylebox_override(s)
	for c in [
		"font_color",
		"font_hover_color",
		"font_pressed_color",
		"icon_normal_color",
		"icon_hover_color",
		"icon_pressed_color"
	]:
		b.remove_theme_color_override(c)
	var bg := Color(0, 0, 0, 0)
	var ink := INK
	match kind:
		"main":
			bg = ACCENT
			ink = ON
		"on":
			bg = TINT
			ink = ACCENT
		"fill", "tile":
			bg = FIELD
		_:
			return
	if kind == "main":
		b.add_theme_stylebox_override("normal", block())
		b.add_theme_stylebox_override("hover", block(false, ACCENT.lightened(.25)))
		b.add_theme_stylebox_override("pressed", block(true))
	else:
		for s in ["normal", "hover", "pressed"]:
			var x := box(bg)
			x.bg_color = bg if s == "normal" else bg.lightened(.05) if s == "hover" else FIELD2
			if kind == "on":
				x.border_color = ACCENT
				x.set_border_width_all(maxi(int(2 * scale), 1))
			b.add_theme_stylebox_override(s, x)
	for c in [
		"font_color",
		"font_hover_color",
		"font_pressed_color",
		"icon_normal_color",
		"icon_hover_color",
		"icon_pressed_color"
	]:
		b.add_theme_color_override(c, ink)
	if kind == "tile":
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(84, 76) * scale


## A finger is never quite still. A tap on a button in a list counts until it really slides, and
## always when there is nothing to scroll.
static func steady(s: ScrollContainer) -> void:
	var bars := [s.get_v_scroll_bar(), s.get_h_scroll_bar()]
	var look := func():
		s.scroll_deadzone = (
			int(18 * scale)
			if (
				(
					s.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED
					and bars[0].max_value > bars[0].page + 1
				)
				or (
					s.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED
					and bars[1].max_value > bars[1].page + 1
				)
			)
			else 100000
		)
	for b in bars:
		b.changed.connect(look)
	look.call()


## Something wider than the screen slides sideways under a finger.
static func slide(child: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(child)
	steady(s)
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for b in child.find_children("*", "BaseButton", true, false):
		b.mouse_filter = Control.MOUSE_FILTER_PASS
	return s


## On a phone, a row that doesn't fit slides, and its Done or close button stays where it is.
static func squeeze(r: Control, room: float) -> void:
	if not phone or not r is HBoxContainer or r.get_combined_minimum_size().x <= room:
		return
	var kids := r.get_children()
	var last: Control = kids[-1]
	var stays: bool = last is Button and (last.text == "Done" or last.has_meta("stay"))
	var inner := HBoxContainer.new()
	if stays:
		kids.pop_back()
	if stays and last.text == "Done" and last.icon:
		last.text = ""
		last.tooltip_text = "Done"
		last.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for k in kids:
		r.remove_child(k)
		inner.add_child(k)
	var s := slide(inner)
	r.add_child(s)
	r.move_child(s, 0)


## How buttons look in a phone's bar: the picture on top, a small word below.
static func small(b: Button) -> Button:
	if b.text == "":
		b.text = b.tooltip_text
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_font_size_override("font_size", int(10.5 * scale))
	b.add_theme_constant_override("h_separation", 0)
	b.custom_minimum_size = Vector2(44, 50) * scale
	for st in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		var x: StyleBox = (
			(
				b.get_theme_stylebox(st)
				if b.has_theme_stylebox_override(st)
				else box(
					{
						"normal": Color(0, 0, 0, 0),
						"hover": FIELD,
						"pressed": FIELD2,
						"disabled": Color(0, 0, 0, 0),
						"hover_pressed": FIELD2
					}[st]
				)
			)
			. duplicate()
		)
		x.content_margin_left = 1
		x.content_margin_right = 1
		x.content_margin_top = 4 * scale
		x.content_margin_bottom = 3 * scale
		b.add_theme_stylebox_override(st, x)
	return b


static func label(text: String, size := 16, color := INK, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", int(size * scale))
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", font(true))
	return l


static func row(kids: Array, vertical := false) -> BoxContainer:
	var b: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
	for k in kids:
		b.add_child(k)
	return b


static func gap() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func scroll(child: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(child)
	steady(s)
	# So a finger that starts on a button can still scroll.
	for b in child.find_children("*", "BaseButton", true, false):
		b.mouse_filter = Control.MOUSE_FILTER_PASS
	return s
