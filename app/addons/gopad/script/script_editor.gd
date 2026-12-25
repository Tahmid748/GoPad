@tool
extends Control
## Script editor. Blocks and Code are two views of the same text; the [CodeEdit] always holds it,
## along with its undo history.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
signal closed
signal play_wanted
signal saved(path: String, text: String)
signal stops_changed(path: String, lines: Array)


class Watcher:
	extends Logger
	var first := []

	func _log_error(
		_fn: String,
		_file: String,
		line: int,
		what: String,
		why: String,
		_n: bool,
		type: int,
		_b: Array[ScriptBacktrace]
	) -> void:
		if type == 2 and first.is_empty():
			first = [line, why if why != "" else what]


var path := ""
var typing := false
var code: CodeEdit
var bar: PanelContainer
var keys: PanelContainer
var foot: PanelContainer
var title: Label
var status: Label
var jumps: HBoxContainer
var rows: VBoxContainer
var column: VBoxContainer
var bad := -1
var dirty := false
var wait: Timer
var blocks: Control
var in_blocks := false
var tabs: HBoxContainer
var predict: Control
var pause: PanelContainer  # Shows while the game waits at a line.
var split := BoxContainer.new()  # The code with that beside or below it.
var grip: Control  # Pull it to share the room between the two.
var side_w := 340.0  # How wide the panel is beside the code, in points.
var low_h := .42  # How tall below it, as a part of the page.
var held := -1  # The line it waits at.


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UI.PANEL
	bg.set_anchors_preset(PRESET_FULL_RECT)
	add_child(bg)
	var v := VBoxContainer.new()
	v.set_anchors_preset(PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 0)
	add_child(v)
	column = v
	title = UI.label("", 18, UI.INK, true)
	status = UI.label("", 15, UI.SUB)
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	tabs = UI.row(
		[
			UI.button("Blocks", "", show_blocks.bind(true)),
			UI.button("Code", "", show_blocks.bind(false))
		]
	)
	bar = card(
		UI.row(
			[
				UI.button("Done", "back", leave),
				tabs,
				title,
				status,
				UI.button("", "undo", step.bind(false)),
				UI.button("", "redo", step.bind(true)),
				UI.button("Play", "play", play_now, "main")
			]
		)
	)
	v.add_child(bar)
	code = CodeEdit.new()
	code.size_flags_vertical = SIZE_EXPAND_FILL
	code.gutters_draw_line_numbers = true
	code.indent_automatic = true
	code.auto_brace_completion_enabled = true
	code.draw_tabs = false
	code.caret_blink = true
	code.scroll_smooth = true
	code.scroll_past_end_of_file = true
	code.highlight_current_line = true
	var box := UI.box(UI.PANEL, 0, 20, 14)
	for s in ["normal", "focus", "read_only"]:
		code.add_theme_stylebox_override(s, box)
	code.add_theme_font_override(
		"font", EditorInterface.get_base_control().get_theme_font("source", "EditorFonts")
	)
	code.add_theme_font_size_override("font_size", int(19 * UI.scale))
	code.add_theme_constant_override("line_spacing", int(9 * UI.scale))
	code.add_theme_color_override("font_color", UI.INK)
	code.add_theme_color_override("caret_color", UI.ACCENT)
	code.add_theme_color_override("line_number_color", UI.SUB)
	code.add_theme_color_override("current_line_color", Color(1, 1, 1, .04))
	code.add_theme_color_override("background_color", UI.PANEL)
	code.add_theme_color_override("selection_color", UI.TINT.lightened(.15))
	code.syntax_highlighter = colors()
	code.gui_input.connect(on_code_input)
	code.focus_exited.connect(
		func():
			save()
			set_typing(false)
	)
	code.caret_changed.connect(shade)
	code.text_changed.connect(
		func():
			straighten()
			dirty = true
			wait.start()
	)
	code.gutters_draw_breakpoints_gutter = true
	code.gutters_draw_executing_lines = true
	code.add_theme_color_override("breakpoint_color", UI.BAD)
	code.add_theme_color_override("executing_line_color", HERE)
	code.add_theme_icon_override("breakpoint", dot())
	code.size_flags_horizontal = SIZE_EXPAND_FILL
	split.size_flags_vertical = SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 0)
	v.add_child(split)
	split.add_child(code)
	grip = preload("res://addons/gopad/gui/split_handle.gd").new()
	split.add_child(grip)
	grip.hide()
	grip.pulled.connect(pull_pause)
	grip.let_go.connect(keep_pause)
	pause = preload("res://addons/gopad/debugger/pause_panel.gd").new()
	split.add_child(pause)
	pause.visibility_changed.connect(fit_pause)
	blocks = preload("res://addons/gopad/script/blocks/block_editor.gd").new()
	blocks.changed.connect(from_blocks)
	v.add_child(blocks)
	blocks.hide()
	jumps = HBoxContainer.new()
	var slide := ScrollContainer.new()
	slide.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	slide.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	slide.size_flags_horizontal = SIZE_EXPAND_FILL
	slide.add_child(jumps)
	foot = card(UI.row([UI.label("Jump to", 15, UI.SUB), slide]))
	v.add_child(foot)
	predict = preload("res://addons/gopad/script/completion_bar.gd").new(code)
	rows = VBoxContainer.new()
	keys = PanelContainer.new()
	keys.add_theme_stylebox_override("panel", UI.box(UI.BACK, 0, 10, 10))
	keys.add_child(rows)
	v.add_child(keys)
	wait = Timer.new()
	wait.one_shot = true
	wait.wait_time = .5
	wait.timeout.connect(
		func():
			check()
			if in_blocks:
				save()
	)
	add_child(wait)
	var was: Array = EditorInterface.get_editor_settings().get_project_metadata(
		"gopad", "pause_size", [side_w, low_h]
	)
	side_w = was[0]
	low_h = was[1]
	split.resized.connect(
		func():
			if pause.visible:
				size_pause.call_deferred()
	)
	draw_keys()
	set_typing(false)
	resized.connect(fit_bar)


const HERE := Color("d2ba82")


static func dot() -> Texture2D:
	var i := Image.new()
	(
		i
		. load_svg_from_string(
			'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24"><circle cx="12" cy="12" r="8" fill="#fff"/></svg>',
			UI.scale
		)
	)
	return ImageTexture.create_from_image(i)


func fit_pause() -> void:
	split.vertical = stacked()
	grip.visible = pause.visible
	grip.set_flat(split.vertical)
	size_pause()
	check()
	if held >= 0:
		await get_tree().process_frame
		await get_tree().process_frame
		code.center_viewport_to_caret()


func stacked() -> bool:
	return size.x < 760 * UI.scale or size.x < 900 * UI.scale and size.y > size.x


## The code always keeps room for a few lines.
func size_pause() -> void:
	var h := maxf(split.size.y, 1.0)
	var tall := column.size.y
	pause.custom_minimum_size = (
		Vector2(
			0, clampf(tall * low_h, minf(150 * UI.scale, h * .5), maxf(h - 170 * UI.scale, h * .5))
		)
		if split.vertical
		else Vector2(
			clampf(
				side_w * UI.scale,
				270 * UI.scale,
				maxf(split.size.x - 330 * UI.scale, 270 * UI.scale)
			),
			0
		)
	)


func pull_pause(by: Vector2) -> void:
	if split.vertical:
		low_h = (pause.custom_minimum_size.y - by.y) / maxf(column.size.y, 1)
	else:
		side_w = (pause.custom_minimum_size.x - by.x) / UI.scale
	size_pause()


func keep_pause() -> void:
	EditorInterface.get_editor_settings().set_project_metadata(
		"gopad", "pause_size", [side_w, low_h]
	)


## The game waits here.
func mark(file: String, line: int) -> void:
	unmark(false)
	if path != file or not visible:
		save()
		show()
		open(file)
	if typing:
		close_keyboard()
	show_line(line)
	held = code.get_caret_line()
	code.set_line_as_executing(held, true)
	code.set_line_background_color(held, Color(HERE, .16))


func unmark(done := true) -> void:
	if held >= 0 and held < code.get_line_count():
		code.set_line_as_executing(held, false)
		code.set_line_background_color(held, Color(0, 0, 0, 0))
	held = -1
	if done:
		pause.hide()


func toggle_stop(line: int) -> void:
	if preload("res://addons/gopad/file_system/file_operations.gd").play_inside:
		pause.shell.toast("Pausing at a line works only on a computer for now")
		return
	stop_at(line)


## Only a line that does something can be paused at, so take the next one that does.
func stop_at(line: int) -> void:
	if not code.is_line_breakpointed(line):
		while (
			line < code.get_line_count() - 1
			and (
				code.get_line(line).strip_edges() == ""
				or code.get_line(line).strip_edges()[0] in ["#", "@"]
				or ["func ", "static func ", "class ", "class_name ", "extends ", "signal "].any(
					func(k): return code.get_line(line).strip_edges().begins_with(k)
				)
			)
		):
			line += 1
		if code.get_line(line).strip_edges() == "":
			return
	code.set_line_as_breakpoint(line, not code.is_line_breakpointed(line))
	keep_stops()


func keep_stops() -> void:
	stops_changed.emit(path, Array(code.get_breakpointed_lines()))


var number_done := false
var on_number := false  # The finger came down on the line numbers.


func tap_number(e: InputEvent) -> bool:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			on_number = e.position.x < code.get_total_gutter_width() + 20 * UI.scale
			number_done = false
			landed = e.position
			return on_number
		if on_number and number_done:
			return true
		if on_number:
			number_done = true
			if e.position.distance_to(landed) < 10 * UI.scale:
				toggle_stop(code.get_line_column_at_pos(Vector2i(e.position)).y)
			if not typing:
				code.release_focus()
			return true
	# Godot answers the touch as well as the pointer, and would undo it.
	if e is InputEventScreenTouch and not e.pressed and on_number:
		return e.position.distance_to(landed) < 10 * UI.scale
	return on_number and not number_done and e is InputEventMouseMotion


var kind := ""  # Which screen the keys were laid out for.


func shell_kind() -> String:
	return "wide" if UI.wide else "tall" if UI.phone else ""


## Long lines carry on below, lined up with where they start; nobody likes to slide code sideways
## with a finger.
func wrap_lines() -> void:
	code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	code.indent_wrapped_lines = true
	code.scroll_horizontal = 0


## Phones have no room for every word.
func fit_bar() -> void:
	if code:
		wrap_lines()
	if pause and split.vertical != stacked() or pause and pause.visible:
		fit_pause()
	var kids := bar.get_child(0).get_children()
	var w := size.x / UI.scale
	if (UI.phone and code) and kind != shell_kind():
		kind = shell_kind()
		code.add_theme_font_size_override("font_size", int((19 if kind == "" else 15) * UI.scale))
		code.add_theme_constant_override("line_spacing", int((9 if kind == "" else 6) * UI.scale))
		draw_keys()
	var up := shell_kind() == "tall"  # Upright, what is wrong gets a line of its own.
	var home: Control = column if up else bar.get_child(0)
	if code and status.get_parent() != home:
		status.get_parent().remove_child(status)
		home.add_child(status)
		home.move_child(status, 1 if up else 3)
		if up:
			var pad := StyleBoxEmpty.new()
			pad.content_margin_left = 20 * UI.scale
			pad.content_margin_right = 20 * UI.scale
			pad.content_margin_bottom = 6 * UI.scale
			status.add_theme_stylebox_override("normal", pad)
			var room := UI.gap()
			room.name = "Room"
			bar.get_child(0).add_child(room)
			bar.get_child(0).move_child(room, 3)
		else:
			status.remove_theme_stylebox_override("normal")
			var room := bar.get_child(0).get_node_or_null("Room")
			if room:
				bar.get_child(0).remove_child(room)
				room.queue_free()
		bar.get_theme_stylebox("panel").content_margin_left = (8 if up else 14) * UI.scale
		bar.get_theme_stylebox("panel").content_margin_right = (8 if up else 14) * UI.scale
		kids = bar.get_child(0).get_children()
	status.visible = not (up and typing)
	kids[0].text = "Done" if w > 480 else ""
	kids[-1].text = "Play" if w > 600 else ""
	title.visible = w > 640


func card(c: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 0, 14, 10))
	p.add_child(c)
	return p


func colors() -> CodeHighlighter:
	var h := CodeHighlighter.new()
	h.number_color = Color("cfa78e")
	h.symbol_color = UI.SUB
	h.function_color = Color("97abc6")
	h.member_variable_color = UI.INK
	for k in (
		"extends func var const if elif else for while in return not and or signal true false pass class_name match break continue null self await static enum class is as super"
		. split(" ")
	):
		h.add_keyword_color(k, UI.ACCENT)
	h.add_color_region('"', '"', Color("a5b498"))
	h.add_color_region("#", "", UI.SUB, true)
	return h


var stops_of := func(_p): return []


func open(p: String) -> void:
	path = p
	dirty = false
	wrap_lines()
	title.text = p.get_file().get_basename().capitalize()
	code.text = FileAccess.get_file_as_string(p)
	code.clear_undo_history()
	held = -1
	for l in stops_of.call(p):
		if l < code.get_line_count():
			code.set_line_as_breakpoint(l, true)
	code.release_focus()
	set_typing(false)
	show_blocks(
		EditorInterface.get_editor_settings().get_project_metadata("gopad", "blocks", false)
	)


func show_blocks(on: bool) -> void:
	in_blocks = on
	EditorInterface.get_editor_settings().set_project_metadata("gopad", "blocks", on)
	UI.style(tabs.get_child(0), "on" if on else "fill")
	UI.style(tabs.get_child(1), "fill" if on else "on")
	code.release_focus()
	split.visible = not on
	blocks.visible = on
	if on:
		var s := ResourceLoader.load(path) as GDScript
		var base := String(s.get_instance_base_type()) if s else ""
		var f := facts()
		blocks.kinds = {}
		blocks.wired = f.wired
		for n in f.nodes:
			blocks.kinds[n.path] = n
		blocks.open(code.text, base if base != "" else "Node", nodes_inside())
	else:
		blocks.close_card()
	check()


## What predictions need to know about this script.
func facts() -> Dictionary:
	var s := ResourceLoader.load(path) as GDScript
	var base := String(s.get_instance_base_type()) if s else ""
	var nodes := []
	var r := EditorInterface.get_edited_scene_root()
	var me: Node
	if r:
		for n in [r] + r.find_children("*", "", true, false):
			if n.get_script() and n.get_script().resource_path == path:
				me = n
				break
	for p: String in nodes_inside():
		var n: Node = (
			me.get_node_or_null(p.trim_prefix("$").trim_prefix('"').trim_suffix('"'))
			if me
			else null
		)
		if n == null:
			continue
		var own := []
		var g: Script = n.get_script()
		if g:
			for m in g.get_script_method_list():
				if not m.name[0] in ["_", "@"] and not m.name + "()" in own:
					own.append(m.name + "()")
			for v in g.get_script_property_list():
				if v.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
					own.append(v.name)
		nodes.append(
			{
				"path": p,
				"kind": n.get_class(),
				"own": own,
				"signals": own_signals(n),
				"anims":
				(
					Array(n.get_animation_list()).filter(func(a): return a != "RESET")
					if n is AnimationPlayer
					else []
				)
			}
		)
	var actions := []
	for p in ProjectSettings.get_property_list():
		if p.name.begins_with("input/") and not p.name.begins_with("input/ui_"):
			actions.append(p.name.substr(6))
	var wired := {}  # Functions here that the scene runs by itself: {path, signal}
	if me:
		for n in [me] + me.find_children("*", "", true, false):
			for g in n.get_signal_list():
				for c in n.get_signal_connection_list(g.name):
					if c.flags & CONNECT_PERSIST and c.callable.get_object() == me:
						wired[String(c.callable.get_method())] = {
							"path": "" if n == me else "$" + str(me.get_path_to(n)),
							"signal": g.name
						}
	return {
		"path": path,
		"base": base if base != "" else "Node",
		"nodes": nodes,
		"actions": actions,
		"wired": wired
	}


## Those its script adds: [name, arguments]
static func own_signals(n: Object) -> Array:
	var s: Script = n.get_script()
	var to_signal := func(x): return [String(x.name), x.args.map(func(a): return String(a.name))]
	return s.get_script_signal_list().map(to_signal) if s else []


## The nodes under the one this script is on, written the way code names them.
func nodes_inside() -> Array:
	var r := EditorInterface.get_edited_scene_root()
	if r == null:
		return []
	for n in [r] + r.find_children("*", "", true, false):
		if n.get_script() == null or n.get_script().resource_path != path:
			continue
		var to_code := func(c):
			var p := str(n.get_path_to(c))
			return (
				"$" + p
				if RegEx.create_from_string("^[A-Za-z_]\\w*(/[A-Za-z_]\\w*)*$").search(p)
				else '$"%s"' % p
			)
		return (
			n
			. find_children("*", "", true, false)
			. filter(func(c): return c.owner != null)
			. slice(0, 30)
			. map(to_code)
		)
	return []


func step(forward: bool) -> void:
	if in_blocks:
		blocks.close_card()
	if forward:
		code.redo()
	else:
		code.undo()
	dirty = true
	wait.start()
	if in_blocks:
		blocks.load_text(code.text)


## Blocks changed the script: replace only the part that differs, as one step of undo.
func from_blocks(t: String) -> void:
	var a := code.text
	var n := mini(a.length(), t.length())
	var i := 0
	var j := 0
	while i < n and a[i] == t[i]:
		i += 1
	while j < n - i and a[-1 - j] == t[-1 - j]:
		j += 1
	if a != t:
		var from := a.left(i)
		var to := a.left(a.length() - j)
		var line := from.count("\n")
		var col := i - from.rfind("\n") - 1
		code.begin_complex_operation()
		if to.length() > i:
			code.remove_text(line, col, to.count("\n"), to.length() - to.rfind("\n") - 1)
		if t.length() - j > i:
			code.insert_text(t.substr(i, t.length() - j - i), line, col)
		code.end_complex_operation()
		dirty = true
		wait.start()
	blocks.load_text(code.text)


func set_typing(on: bool) -> void:
	typing = on
	if not on:
		code.focus_mode = FOCUS_NONE
	elif not code.has_focus():
		take_cursor()
	bar.visible = not on
	foot.visible = not on and not (UI.phone and pause.visible)
	status.visible = not (on and UI.phone and not UI.wide)
	keys.visible = on
	if on and not predict.on:
		predict.start(facts())
	elif not on:
		predict.stop()
	if not on and code:
		check()


## Wait until the finger lifts, so the page does not move under it.
var landed := Vector2.ZERO  # Where the finger came down.
var sliding := false


func on_code_input(e: InputEvent) -> void:
	if tap_number(e):
		code.accept_event()
		return
	# No finger holds perfectly still. Godot takes the smallest move for a scroll and then doesn't
	# put the cursor there.
	if e is InputEventScreenTouch and e.index == 0 and e.pressed:
		landed = e.position
		sliding = false
	elif e is InputEventScreenDrag and e.index == 0 and not sliding:
		sliding = e.position.distance_to(landed) > 10 * UI.scale
		if not sliding:
			code.accept_event()
			return
	# Tab takes the gray guess, Escape waves it away.
	if e is InputEventKey and e.pressed and predict.best:
		if e.keycode == KEY_TAB and not e.shift_pressed:
			predict.take(predict.best)
			code.accept_event()
			return
		if e.keycode == KEY_ESCAPE:
			predict.clear()
			code.accept_event()
			return
	if typing:
		return
	# Until you tap, the code takes no cursor, so a finger can scroll through it without the
	# keyboard coming up.
	if (
		e is InputEventMouseButton
		and e.device != InputEvent.DEVICE_ID_EMULATION
		and e.button_index == MOUSE_BUTTON_LEFT
	):
		if e.pressed:
			take_cursor()
		else:
			set_typing.call_deferred(true)
	elif (
		e is InputEventScreenTouch
		and e.index == 0
		and not e.pressed
		and not e.canceled
		and not sliding
	):
		take_cursor()
		set_typing.call_deferred(true)
	elif e is InputEventKey and e.pressed and code.has_focus():
		set_typing.call_deferred(true)


func take_cursor() -> void:
	code.focus_mode = FOCUS_ALL
	code.grab_focus()


func close_keyboard() -> void:
	code.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
	save()
	set_typing(false)


func leave() -> void:
	if in_blocks:
		blocks.finish_edit()
	save()
	closed.emit()


func save() -> void:
	if not dirty or path == "":
		return
	var s := ResourceLoader.load(path) as GDScript
	s.source_code = code.text
	if ResourceSaver.save(s, path) == OK:
		dirty = false
		keep_stops()
	if bad < 0:
		s.reload(true)
		saved.emit(path, code.text)
	EditorInterface.get_resource_filesystem().update_file(path)


## The line with a mistake is red, but not while you are still writing it.
var red := -1


func shade() -> void:
	var on := -1 if typing and bad == code.get_caret_line() else bad
	if on < 0 and red < 0:
		return
	# It may have moved up or down since.
	for i in code.get_line_count():
		if i != held and (i == on or code.get_line_background_color(i).a > 0):
			code.set_line_background_color(i, Color(UI.BAD, .28 if i == on else 0.0))
	red = on


func check() -> void:
	if path == "":
		return
	var w := Watcher.new()
	var g := GDScript.new()
	g.source_code = code.text
	OS.add_logger(w)
	var err := g.reload()
	OS.remove_logger(w)
	bad = -1
	if err != OK:
		bad = clampi((w.first[0] if w.first else 1) - 1, 0, code.get_line_count() - 1)
	status.text = (
		"No problems"
		if bad < 0
		else (
			"Line %d: %s"
			% [
				bad + 1,
				str(w.first[1]).trim_prefix("Parse Error: ") if w.first else "Check this line"
			]
		)
	)
	status.add_theme_color_override("font_color", UI.SUB if bad < 0 else UI.BAD)
	shade()
	blocks.set_bad(bad)
	for c in jumps.get_children():
		c.queue_free()
	var n := 0
	for i in code.get_line_count():
		var l := code.get_line(i)
		if l.begins_with("func ") and n < 60 and not (in_blocks and blocks.unseen(l)):
			n += 1
			var fn := l.substr(5).get_slice("(", 0)
			jumps.add_child(
				UI.button(blocks.name_of(l) if in_blocks else fn, "", jump.bind(i, fn), "fill")
			)
	foot.visible = n > 0 and not typing and not (UI.phone and pause.visible)


func show_line(line: int) -> void:
	if in_blocks:
		show_blocks(false)
	code.set_caret_line(clampi(line, 0, code.get_line_count() - 1))
	code.set_caret_column(0)
	code.center_viewport_to_caret.call_deferred()


func jump(line: int, fn: String) -> void:
	if in_blocks:
		blocks.go_to(fn)
	else:
		code.set_caret_line(line)
		code.center_viewport_to_caret()


func play_now() -> void:
	if in_blocks:
		blocks.finish_edit()
	save()
	play_wanted.emit()


## Keys. Brackets and quotes come in pairs with the cursor between them, and typing the closing one
## steps over it.
const PAIRS := {"(": ")", "[": "]", "{": "}", '"': '"', "'": "'"}


func put(s: String) -> void:
	var line := code.get_line(code.get_caret_line())
	var col := code.get_caret_column()
	var next := line.substr(col, 1)
	var quote := s == '"' or s == "'"
	if (
		next == s
		and s in PAIRS.values()
		and not code.has_selection()
		and (
			not quote
			or code.is_in_string(code.get_caret_line(), col) != -1
			or line.substr(maxi(col - 1, 0), 1) == s
		)
	):
		code.set_caret_column(col + 1)
		return
	if code.has_selection() and PAIRS.has(s):
		code.insert_text_at_caret(s + code.get_selected_text() + PAIRS[s])
		return
	var before := line.substr(col - 1, 1) if col > 0 else ""
	if (
		PAIRS.has(s)
		and (next == "" or next in " \t)]},:")
		and not (
			quote
			and (
				before.is_valid_ascii_identifier()
				or before.is_valid_int()
				or code.is_in_string(code.get_caret_line(), col) != -1
			)
		)
	):
		code.insert_text_at_caret(s + PAIRS[s])
		code.set_caret_column(code.get_caret_column() - 1)
		return
	code.insert_text_at_caret(s)


func go(by: int) -> void:
	var l := code.get_caret_line()
	var c := code.get_caret_column() + by
	code.deselect()
	if c < 0 and l > 0:
		code.set_caret_line(l - 1)
		code.set_caret_column(code.get_line(l - 1).length())
	elif c > code.get_line(l).length() and l < code.get_line_count() - 1:
		code.set_caret_line(l + 1)
		code.set_caret_column(0)
	else:
		code.set_caret_column(clampi(c, 0, code.get_line(l).length()))


## Phone keyboards like to write curly quotation marks and long dashes, which code can't use.
const CURLY := {
	"\u201c": '"',
	"\u201d": '"',
	"\u201e": '"',
	"\u2018": "'",
	"\u2019": "'",
	"\u2013": "-",
	"\u2014": "-",
	"\u00a0": " ",
	"\u2026": "..."
}
var lines_were := 0


static func deep(s: String) -> int:
	return s.length() - s.lstrip("\t").length()


## After return and the like the block is over, and "else" goes below its "if"
func tidy_indent() -> void:
	var l := code.get_caret_line()
	var t := code.get_line(l)
	var more := code.get_line_count() == lines_were + 1
	lines_were = code.get_line_count()
	var now := deep(t)
	if l == 0 or now == 0:
		return
	if more and t.strip_edges() == "":
		var over := code.get_line(l - 1).strip_edges()
		if (
			deep(code.get_line(l - 1)) == now
			and (
				over in ["return", "pass", "break", "continue"]
				or over.begins_with("return ") and not over.right(1) in ["(", "[", "{", ",", "\\"]
			)
		):
			code.set_line(l, t.substr(1))
			code.set_caret_column(now - 1)
	elif t.strip_edges() == "else:" or t.lstrip("\t") == "elif ":
		for i in range(l - 1, -1, -1):
			var up := code.get_line(i)
			var d := deep(up)
			if up.strip_edges() == "" or d > now:
				continue
			if up.lstrip("\t").begins_with("if ") or up.lstrip("\t").begins_with("elif "):
				if d < deep(t):
					var col := code.get_caret_column() - deep(t) + d
					code.set_line(l, "\t".repeat(d) + t.lstrip("\t"))
					code.set_caret_column(col)
				return
			now = d - 1 if d < now else now
			if now < 0:
				return


func straighten() -> void:
	if not typing:
		lines_were = code.get_line_count()
		return
	tidy_indent()
	var l := code.get_caret_line()
	var t := code.get_line(l)
	var new := t
	var col := code.get_caret_column()
	for c in CURLY:
		new = new.replace(c, CURLY[c])
	# Enter inside a pair leaves the closing bracket below you. Writing it yourself then steps onto
	# that one, instead of making a second.
	var last := new.strip_edges()
	if (
		last in [")", "]", "}"]
		and col == new.length()
		and l + 1 < code.get_line_count()
		and code.get_line(l + 1).strip_edges().begins_with(last)
		and code.text.count(last) > code.text.count({")": "(", "]": "[", "}": "{"}[last])
	):
		code.remove_line_at(l)
		code.set_caret_line(l)
		code.set_caret_column(code.get_line(l).find(last) + 1)
		return
	if new != t:
		code.set_line(l, new)
		code.set_caret_line(l)
		code.set_caret_column(col + new.length() - t.length())


func _process(_d: float) -> void:
	if visible and UI.phone:
		var e := UI.safe_edges(self)
		column.offset_left = e[0]
		column.offset_top = e[1]
		column.offset_right = -e[2]
	if visible and typing and predict.row:
		predict.row.visible = not UI.wide or predict.chips.get_child_count() > 0
	if visible:
		column.offset_bottom = -maxf(
			UI.keyboard_height(self), 0.0 if typing else UI.safe_bottom(self) * .6
		)


func key(text: String, cb: Callable, wide := 1.0, ic := "") -> Button:
	var b := UI.button(text, ic, cb, "fill")
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.size_flags_stretch_ratio = wide
	b.custom_minimum_size = Vector2(20, 50) * UI.scale
	b.clip_text = text.length() < 3
	b.add_theme_font_size_override("font_size", int(19 * UI.scale))
	# Narrow keys on small iPads still show their symbol; Godot leaves room for the widest of these.
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var s := (
			b
			. get_theme_stylebox(st if st in ["normal", "hover", "pressed"] else "normal")
			. duplicate()
		)
		s.content_margin_left = 2
		s.content_margin_right = 2
		b.add_theme_stylebox_override(st, s)
	return b


func draw_keys() -> void:
	if predict.row.get_parent():
		predict.row.get_parent().remove_child(predict.row)
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	predict.row.size_flags_horizontal = SIZE_EXPAND_FILL
	if not UI.wide:
		rows.add_child(predict.row)
	var sym := UI.row([])
	var on_tab := func():
		if predict.best:
			predict.take(predict.best)
		else:
			code.indent_lines()
	sym.add_child(key("Tab", on_tab, 1.3))
	for s in ['"', "(", ")", ":", "=", ".", "_", ",", "+", "-", "*"]:
		sym.add_child(key(s, put.bind(s)))
	for s in ["func", "var", "if", "return"]:
		sym.add_child(key(s, put.bind(s + " "), 1.7))
	for s in ["'", "[", "]", "{", "}", "$", "%", "#", "@", "<", ">", "!", "/", "&", "|"]:
		sym.add_child(key(s, put.bind(s)))
	var before := key("", go.bind(-1), 1.0, "back")
	before.tooltip_text = "Cursor left"
	var after := key("", go.bind(1), 1.0, "forward")
	after.tooltip_text = "Cursor right"
	sym.add_child(before)
	sym.move_child(before, 1)
	sym.add_child(after)
	sym.move_child(after, 2)
	var shut := key("", close_keyboard, 1.3, "keyboard_down")
	# Keys fill the row, and slide sideways where they would get too thin for a finger.
	if not UI.phone:
		for b in sym.get_children():
			b.custom_minimum_size.x = (42 if b.text.length() < 3 else 66) * UI.scale
		shut.custom_minimum_size.x = 56 * UI.scale
		shut.size_flags_horizontal = SIZE_FILL
		sym.size_flags_horizontal = SIZE_EXPAND_FILL
		rows.add_child(UI.row([UI.slide(sym), shut]))
		return
	# Phones: keys as wide as a finger that slide sideways. On its side, everything shares one row
	# to leave room for code.
	for b in sym.get_children():
		b.custom_minimum_size = Vector2(38 if b.text.length() < 3 else 62, 42) * UI.scale
	shut.custom_minimum_size = Vector2(46, 42) * UI.scale
	shut.size_flags_horizontal = SIZE_FILL
	var line := UI.row([UI.slide(sym), shut])
	if UI.wide:
		line.add_child(predict.row)
		line.move_child(predict.row, 0)
	rows.add_child(line)
