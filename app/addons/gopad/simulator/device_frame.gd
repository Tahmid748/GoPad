@tool
extends Control
# iPad Mode and iPhone Mode: shows GoPad inside a window shaped like the device and turns the mouse into fingers.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Keyboard := preload("res://addons/gopad/run/onscreen_keyboard.gd")
const Game := preload("res://addons/gopad/run/game_helper.gd")

const IPAD_DPI := 132.0  # points per inch on an iPad (mini is a little denser)
const SIZES := [
	["Real size", 1.0], ["125%", 1.25], ["150%", 1.5], ["200%", 2.0], ["Fill screen", 0.0]
]

var shell: Control
var phones := false  # iPhone Mode
var word := "iPad"
var key := "ipad"  # where the choices for this kind of device are kept
var list: Array
var index := 1
var upright := false
var k := 1.0
var device: SubViewport
var holder: SubViewportContainer
var mask: Panel
var glass: Control
var top: PanelContainer
var pick: OptionButton
var keyboard: PanelContainer
var body := Rect2()
var fingers := {}
var sliding := false  # Shift alone: two fingers side by side, once the mouse moves
var held_at: Variant = null
var began := Vector2.ZERO
var third := false
var last := Vector2.ZERO
var center := Vector2.ZERO
var total := Vector2.ZERO
var screen := 0
var moved_at := 0
var seen := Vector2.ZERO
var scale_pick := 0


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	z_index = 60
	var matches := func(a): return a.begins_with("--gopad-iphone")
	phones = Array(OS.get_cmdline_user_args()).any(matches)
	if phones:
		word = "iPhone"
		key = "iphone"
	list = JSON.parse_string(FileAccess.get_file_as_string("res://addons/gopad/simulator/devices.json"))[
		"phones" if phones else "devices"
	]


func setting(what: String, v: Variant = null, fallback: Variant = null) -> Variant:
	var es := EditorInterface.get_editor_settings()
	if v == null:
		return es.get_project_metadata("gopad", what, fallback)
	es.set_project_metadata("gopad", what, v)
	return v


func host(s: Control) -> void:
	shell = s
	shell.frame = self
	# coming from another project: keep the same iPad
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gopad-setup="):
			var n := a.get_slice("=", 1).split(",")
			setting(key, int(n[0]))
			setting(key + "_size", int(n[1]))
			setting(upright_key(), n[2] == "1")
	index = clampi(int(setting(key, null, 1)), 0, list.size() - 1)
	upright = setting(upright_key(), null, phones)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gopad-%s=" % key):
			for i in list.size():
				if list[i].name.to_lower() == a.get_slice("=", 1).to_lower():
					index = i
	add_child(shell.game_box)  # behind the iPad screen: only the game window itself shows in front
	mask = Panel.new()
	mask.clip_children = CLIP_CHILDREN_AND_DRAW
	mask.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(mask)
	# must take the mouse itself: Godot only focuses what it knows the pointer is over
	holder = SubViewportContainer.new()
	holder.focus_mode = FOCUS_NONE
	holder.stretch = true
	holder.gui_input.connect(on_glass)
	holder.set_anchors_preset(PRESET_FULL_RECT)
	mask.add_child(holder)
	device = SubViewport.new()
	device.size_2d_override_stretch = true
	device.gui_embed_subwindows = true
	device.handle_input_locally = true
	holder.add_child(device)
	var themed := Control.new()
	themed.set_anchors_preset(PRESET_FULL_RECT)
	themed.theme = EditorInterface.get_editor_theme()
	themed.mouse_filter = MOUSE_FILTER_IGNORE
	device.add_child(themed)
	themed.add_child(shell)
	keyboard = Keyboard.new()
	keyboard.phone = phones
	keyboard.z_index = 100
	themed.add_child(keyboard)
	glass = Control.new()
	glass.mouse_filter = MOUSE_FILTER_IGNORE
	glass.draw.connect(draw_fingers)
	add_child(glass)
	build_top()


func upright_key() -> String:
	return "iphone_upright" if phones else "upright"


func build_top() -> void:
	top = PanelContainer.new()
	top.theme = UI.theme()
	top.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 14, 8, 4))
	add_child(top)
	pick = OptionButton.new()
	pick.focus_mode = FOCUS_NONE
	pick.custom_minimum_size = Vector2(210, 40) * EditorInterface.get_editor_scale()
	for s in ["normal", "hover", "pressed"]:
		pick.add_theme_stylebox_override(s, UI.box(UI.FIELD))
	for d in list:
		pick.add_item("%s   %d x %d" % [d.name, d.size[1], d.size[0]])
	pick.select(index)
	pick.item_selected.connect(
		func(i):
			index = i
			setting(key, i)
			arrange()
	)
	scale_pick = clampi(int(setting(key + "_size", null, 3 if phones else 0)), 0, SIZES.size() - 1)
	var zoom := OptionButton.new()
	zoom.focus_mode = FOCUS_NONE
	zoom.custom_minimum_size = Vector2(110, 40) * EditorInterface.get_editor_scale()
	for s in ["normal", "hover", "pressed"]:
		zoom.add_theme_stylebox_override(s, UI.box(UI.FIELD))
	for z in SIZES:
		zoom.add_item(z[0])
	zoom.tooltip_text = (
		"How big the %s looks on your monitor. It never grows past the screen." % word
	)
	zoom.select(scale_pick)
	zoom.item_selected.connect(
		func(i):
			scale_pick = i
			setting(key + "_size", i)
			arrange()
	)
	var hw := CheckButton.new()
	hw.text = "PC keyboard"
	hw.focus_mode = FOCUS_NONE
	hw.tooltip_text = (
		"On: type with your PC keyboard, like an %s with a keyboard attached.\nOff: use the on-screen keyboard."
		% word
	)
	hw.toggled.connect(func(on): keyboard.enabled = not on)
	var help := UI.button("?", "", func(): pass)
	help.tooltip_text = (
		"Click: tap\nDrag: one finger\nHold still: touch and hold\nAlt + drag: pinch with two fingers\nShift + drag: slide two fingers, to move the view\nAlt + click: two-finger tap (undo)\nAlt + Shift + click: three-finger tap (redo)\nDrag the %s's edge to move it"
		% word
	)
	var on_turn := func():
		upright = not upright
		setting(upright_key(), upright)
		arrange()
	top.add_child(
		UI.row([pick, zoom, UI.button("", "turn", on_turn), hw, help, UI.button("", "x", quit)])
	)


func quit() -> void:
	# it may not be saved
	if shell.made != "":
		shell.leave_making(quit)
		return
	shell.save()
	EditorInterface.stop_playing_scene()
	get_tree().quit()


func points() -> Vector2:
	var s := Vector2(list[index].size[0], list[index].size[1])
	return s if upright else Vector2(s.y, s.x)


func first_screen(args: PackedStringArray) -> int:
	for a in args:
		if a.begins_with("--gopad-screen="):
			return clampi(int(a.get_slice("=", 1)), 0, DisplayServer.get_screen_count() - 1)
	return DisplayServer.get_primary_screen()


func start() -> void:
	var w := get_window()
	center = (
		DisplayServer.screen_get_usable_rect(first_screen(OS.get_cmdline_user_args())).get_center()
	)
	w.mode = Window.MODE_WINDOWED
	w.borderless = true
	w.unresizable = true
	w.min_size = Vector2i(200, 200)
	Input.emulate_touch_from_mouse = true
	setting("was_ipad", true)
	arrange()


func arrange() -> void:
	if center == Vector2.ZERO:
		return
	var w := get_window()
	screen = DisplayServer.get_primary_screen()
	for i in DisplayServer.get_screen_count():
		if Rect2(DisplayServer.screen_get_position(i), DisplayServer.screen_get_size(i)).has_point(
			center
		):
			screen = i
	var room := Rect2(DisplayServer.screen_get_usable_rect(screen))
	var d: Dictionary = list[index]
	var p := points()
	var bz := Vector2(d.bezel, d.bezel) * 2.0
	if d.get("home_button", false):
		bz += Vector2(0, 150) if upright else Vector2(150, 0)
	var bar := 56 * EditorInterface.get_editor_scale()
	var fit := minf((room.size.x - 24) / (p.x + bz.x), (room.size.y - 20 - bar) / (p.y + bz.y))
	var zoom: float = SIZES[scale_pick][1]
	k = (
		fit
		if zoom == 0.0
		else minf(fit, zoom * DisplayServer.screen_get_dpi(screen) / d.get("dpi", IPAD_DPI))
	)
	var full := ((p + bz) * k).round()
	total = Vector2(maxf(full.x, top.get_combined_minimum_size().x), full.y + bar).round()
	w.size = Vector2i(total)
	w.position = Vector2i(
		(center - total / 2).clamp(room.position, (room.end - total).max(room.position))
	)
	body = Rect2(Vector2((total.x - full.x) / 2, bar).round(), full)
	var scr := Rect2(body.position + ((full - p * k) / 2).round(), (p * k).round())
	mask.position = scr.position
	mask.size = scr.size
	mask.add_theme_stylebox_override("panel", UI.round_box(Color.BLACK, d.corner * k / UI.S, 0, 0))
	glass.position = scr.position
	glass.size = scr.size
	shell.game_box.position = scr.position
	shell.game_box.size = scr.size
	UI.home_bar = 0.0 if d.get("home_button", false) else 20.0
	var free: float = d.get("safe", 0)
	UI.edges = [0.0, free, 0.0] if upright else [free, 0.0, free] if free > 20 else [0.0, 0.0, 0.0]
	if phones and UI.home_bar > 0 and upright:
		UI.home_bar = 34.0
	keyboard.side = 0.0 if upright else free
	device.size_2d_override = Vector2i(p)
	shell.arrange.call_deferred()
	top.reset_size()
	top.position = Vector2((total.x - top.size.x) / 2, 0)
	var out := outline()
	DisplayServer.window_set_mouse_passthrough(out)
	queue_redraw()
	glass.queue_redraw()


# The Dynamic Island or notch, in points. Turned, it sits on the left.
func island() -> Rect2:
	var i: Array = list[index].get("island", [])
	var p := points()
	if i.is_empty():
		return Rect2()
	return (
		Rect2((p.x - i[0]) / 2, i[2], i[0], i[1])
		if upright
		else Rect2(i[2], (p.y - i[0]) / 2, i[1], i[0])
	)


func outer_corner() -> float:
	return (float(list[index].corner) + list[index].bezel * .75) * k


func outline() -> PackedVector2Array:
	# The toolbar and the iPad, joined by a hair-thin line so they form one shape.
	var a := Game.rounded(Rect2(top.position, top.size), 13)
	var b := Game.rounded(body, outer_corner())
	var mid := body.get_center().x
	var out := PackedVector2Array()
	# toolbar, from its bottom-left corner clockwise
	for n in 52:
		out.append(a[(39 + n) % 52])
	out.append(Vector2(mid, top.position.y + top.size.y))
	out.append(Vector2(mid, body.position.y))
	# iPad, from its top-right corner clockwise
	for n in 52:
		out.append(b[(13 + n) % 52])
	out.append(Vector2(mid, body.position.y))
	out.append(Vector2(mid, top.position.y + top.size.y))
	return out


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("111113"))
	if body.size.x == 0:
		return
	var d: Dictionary = list[index]
	var r := outer_corner()
	draw_style_box(UI.round_box(Color("8d8f94"), r / UI.S, 0, 0), body)
	draw_style_box(UI.round_box(Color("0a0a0b"), (r - 3) / UI.S, 0, 0), body.grow(-maxf(2, 4 * k)))
	if d.get("home_button", false):
		var gap := (
			(glass.position.x - body.position.x) / 2
			if not upright
			else (glass.position.y - body.position.y) / 2
		)
		var c := (
			Vector2(body.end.x - gap, body.get_center().y)
			if not upright
			else Vector2(body.get_center().x, body.end.y - gap)
		)
		draw_circle(c, 26 * k, Color("4a4a4d"), false, 2.5 * k, true)
		draw_circle(
			(
				Vector2(body.position.x + gap, c.y)
				if not upright
				else Vector2(c.x, body.position.y + gap)
			),
			5 * k,
			Color("26262a"),
			true,
			-1,
			true
		)
	elif not phones:
		draw_circle(
			Vector2(body.get_center().x, (body.position.y + glass.position.y) / 2),
			5 * k,
			Color("26262a"),
			true,
			-1,
			true
		)


func draw_fingers() -> void:
	if not list[index].get("home_button", false):
		var w := glass.size.x * (.36 if phones and upright else .22)
		glass.draw_line(
			Vector2((glass.size.x - w) / 2, glass.size.y - 6 * k),
			Vector2((glass.size.x + w) / 2, glass.size.y - 6 * k),
			Color(1, 1, 1, .55),
			4 * k,
			true
		)
	var i := island()
	if i.size.x > 0:
		var r := Rect2(i.position * k, i.size * k)
		var b := UI.round_box(Color.BLACK, minf(r.size.x, r.size.y) / 2 / UI.S, 0, 0)
		# a notch grows out of the edge
		if list[index].island[2] == 0:
			b.corner_radius_top_left = 0
			if upright:
				b.corner_radius_top_right = 0
			else:
				b.corner_radius_bottom_left = 0
		glass.draw_style_box(b, r)
	for f in fingers:
		glass.draw_circle(fingers[f] * k, 20 * k, Color(1, 1, 1, .4), true, -1, true)
		glass.draw_circle(fingers[f] * k, 20 * k, Color(0, 0, 0, .35), false, 1.5, true)


# ---- Mouse to fingers. Like iPadOS, the first finger also acts as a pointer for buttons. ----
func finger(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	if down:
		fingers[i] = p
	else:
		fingers.erase(i)
	if i == 0:
		pointer(p, Vector2.ZERO, 0 if down else 1)
		var m := InputEventMouseButton.new()
		m.device = InputEvent.DEVICE_ID_EMULATION
		m.button_index = MOUSE_BUTTON_LEFT
		m.pressed = down
		m.button_mask = 1 if down else 0
		m.position = p
		m.global_position = p
		device.push_input(m, true)
	device.push_input(e, true)
	glass.queue_redraw()


func slide(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	e.relative = p - fingers[i]
	if i == 0:
		pointer(p, e.relative, 1)
	fingers[i] = p
	device.push_input(e, true)
	glass.queue_redraw()


func pointer(p: Vector2, rel: Vector2, mask_bits: int) -> void:
	var m := InputEventMouseMotion.new()
	m.device = InputEvent.DEVICE_ID_EMULATION
	m.position = p
	m.global_position = p
	m.relative = rel
	m.button_mask = mask_bits
	device.push_input(m, true)


func on_glass(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var p: Vector2 = e.position / k
		# that finger's release got lost
		if e.button_index == MOUSE_BUTTON_LEFT and e.pressed and not fingers.is_empty():
			lift()
		# an iPad has no right click: hold the left button instead
		# it never moved: a plain tap
		if e.button_index != MOUSE_BUTTON_LEFT:
			pass
		elif e.pressed and fingers.is_empty() and e.shift_pressed and not e.alt_pressed:
			held_at = p
		elif not e.pressed and held_at != null:
			held_at = null
			finger(0, p, true)
			lift()
		elif e.pressed and fingers.is_empty():
			last = p
			began = p
			third = e.alt_pressed and e.shift_pressed
			finger(0, p, true)
			if e.alt_pressed:
				finger(1, twin(p, e.shift_pressed), true)
		elif not e.pressed:
			if third and p.distance_to(began) < 6:
				finger(2, p + Vector2(0, 90 if p.y < points().y / 2 else -90), true)
			lift()
	elif e is InputEventMouseMotion and held_at != null:
		var p: Vector2 = e.position / k
		if p.distance_to(held_at) > 4:
			last = p
			began = p
			third = false
			sliding = true
			held_at = null
			finger(0, p, true)
			finger(1, twin(p, true), true)
	elif e is InputEventMouseMotion and fingers.has(0):
		var p: Vector2 = e.position / k
		slide(0, p)
		if fingers.has(1):
			slide(1, fingers[1] + p - last if e.shift_pressed or sliding else twin(p, false))
		last = p
	holder.accept_event()


func twin(p: Vector2, side: bool) -> Vector2:
	return p + Vector2(90 if p.x < points().x / 2 else -90, 0) if side else points() - p


func lift() -> void:
	sliding = false
	third = false
	var ids := fingers.keys()
	ids.reverse()
	for i in ids:
		finger(i, fingers[i], false)


func _process(_d: float) -> void:
	settle()
	if keyboard and UI.soft_keyboard != keyboard.height:
		UI.soft_keyboard = keyboard.height
		shell.arrange()


func _gui_input(e: InputEvent) -> void:
	if (
		e is InputEventMouseButton
		and e.pressed
		and e.button_index == MOUSE_BUTTON_LEFT
		and body.has_point(e.position)
	):
		DisplayServer.window_start_drag()


# Once the window has stopped moving, fit it to the monitor it is on now.
func settle() -> void:
	if total == Vector2.ZERO:
		return
	var w := get_window()
	var now := Vector2(w.position) + Vector2(w.size) / 2
	if now != seen:
		seen = now
		moved_at = Time.get_ticks_msec()
		return
	if (
		moved_at == 0
		or Time.get_ticks_msec() - moved_at < 200
		or DisplayServer.mouse_get_button_state() & MOUSE_BUTTON_MASK_LEFT
	):
		return
	moved_at = 0
	if now.distance_to(center) < 2 and Vector2(w.size) == total:
		return
	center = now
	arrange()


func _input(e: InputEvent) -> void:
	if e is InputEventKey:
		if not keyboard.enabled:
			device.push_input(e, true)
		get_viewport().set_input_as_handled()
