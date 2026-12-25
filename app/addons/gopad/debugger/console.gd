@tool
extends PanelContainer
## Output of the running game: prints, warnings and errors. Overlays the game, viewport or script
## editor without pausing.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Ops := preload("res://addons/gopad/file_system/file_operations.gd")
const MOST := 200  # Lines kept.
const WARN := Color("f2c14e")
var shell: Control
var said := []  # {kind: print, warn, bad or answer, text, file, line, times}
var only_bad := false
var trouble := 0
var changed := false
var list := VBoxContainer.new()
var slide: ScrollContainer
var ask: LineEdit
var head: HBoxContainer
var tabs := []
var empty: Label


func setup(s: Control) -> void:
	shell = s
	add_theme_stylebox_override("panel", UI.box(UI.PANEL, 18, 10, 8))
	hide()
	tabs = [
		UI.button("All", "", filter.bind(false), "on"),
		UI.button("Problems", "", filter.bind(true), "fill")
	]
	var clear_b := UI.button("", "trash", clear)
	clear_b.tooltip_text = "Clear"
	var copy_b := UI.button("", "copy", copy_all)
	copy_b.tooltip_text = "Copy it all"
	list.add_theme_constant_override("separation", int(2 * UI.scale))
	slide = UI.scroll(list)
	empty = UI.label("", 15, UI.SUB)
	empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ask = LineEdit.new()
	ask.placeholder_text = "Look up or change a value, like Player.speed"
	ask.custom_minimum_size.y = 46 * UI.scale
	ask.size_flags_horizontal = SIZE_EXPAND_FILL
	ask.text_submitted.connect(func(_t): send())
	head = UI.row(tabs + [UI.gap(), copy_b, clear_b, UI.button("", "x", hide)])
	add_child(UI.row([head, slide, UI.row([ask, UI.button("", "right", send, "fill")])], true))
	visibility_changed.connect(
		func():
			if visible:
				draw_list(true)
				fit()
	)


## At the bottom, or on the right when a phone lies sideways.
func fit() -> void:
	if not visible:
		return
	var m := 8 * UI.scale
	var all: Vector2 = shell.inside.host.size if shell.inside.on else shell.size
	var h: Control = shell.hud
	var kb := UI.keyboard_height(shell)
	var low := kb + m if kb > 0 else maxf(m, UI.safe_bottom(shell))
	var r := Rect2(m, 0, all.x - m * 2, 0)
	var most: float = all.y - low - h.offset_top - 72 * UI.scale
	# A sideways phone has no room left for it over the keyboard.
	head.visible = not (UI.wide and kb > 0)
	if UI.wide:
		r.size = Vector2(minf(400 * UI.scale, all.x * .5), minf(most, all.y))
		r.position.x = all.x + h.offset_right - r.size.x - m
	else:
		r.size.y = minf(most, maxf(240 * UI.scale, all.y * .36))
	if not UI.phone:
		r.size.x = minf(r.size.x, 760 * UI.scale)
		r.position.x = (all.x - r.size.x) / 2
	r.position.y = all.y - low - r.size.y
	position = r.position
	size = r.size
	to_end.call_deferred()


func add(kind: String, text: String, file := "", line := 0) -> void:
	text = text.strip_edges(false, true).left(2000)
	if text == "":
		return
	if kind in ["warn", "bad"]:
		trouble += 1
	var last: Dictionary = said[-1] if said else {}
	if last and last.kind == kind and last.text == text and last.file == file and last.line == line:
		last.times += 1
	else:
		said.append({"kind": kind, "text": text, "file": file, "line": line, "times": 1})
	if said.size() > MOST:
		said = said.slice(-MOST)
	changed = true


func clear() -> void:
	said.clear()
	trouble = 0
	changed = true


func filter(on: bool) -> void:
	only_bad = on
	UI.style(tabs[0], "fill" if on else "on")
	UI.style(tabs[1], "on" if on else "fill")
	draw_list(true)


func copy_all() -> void:
	var to_line := func(s): return s.text + where(s, "  (%s, line %d)")
	DisplayServer.clipboard_set("\n".join(shown().map(to_line)))
	shell.toast("Copied")


func shown() -> Array:
	return said.filter(func(s): return not only_bad or s.kind in ["warn", "bad"])


func where(s: Dictionary, how := "%s, line %d") -> String:
	return how % [Ops.title(s.file), s.line] if s.file != "" else ""


var next := 0


## A game can print on every frame, so draw a few times a second.
func _process(_d: float) -> void:
	if not changed or Time.get_ticks_msec() < next:
		return
	changed = false
	next = Time.get_ticks_msec() + 200
	shell.show_trouble()
	if visible:
		draw_list()


func draw_list(end := false) -> void:
	var bar := slide.get_v_scroll_bar()
	end = end or bar.value + bar.page >= bar.max_value - 30 * UI.scale
	var y := slide.scroll_vertical
	for c in list.get_children():
		list.remove_child(c)
		if c != empty:
			c.queue_free()
	var all := shown()
	tabs[1].text = "Problems" + (" %d" % trouble if trouble else "")
	if all.is_empty():
		empty.text = (
			"No problems."
			if only_bad
			else "What your game prints and any problems show up here while it plays.\n\nTo pause the game at a line of code, tap that line's number."
		)
		list.add_child(empty)
	for s in all:
		list.add_child(row(s))
	if end:
		to_end.call_deferred()
	else:
		(func(): slide.scroll_vertical = y).call_deferred()


func to_end() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	slide.scroll_vertical = int(slide.get_v_scroll_bar().max_value)


func row(s: Dictionary) -> Button:
	var on_right := func():
		if s.file != "":
			shell.go_to_line(s.file, s.line)
	var b := UI.button(
		s.text + ("   x%d" % s.times if s.times > 1 else "") + where(s, "\n%s, line %d"),
		{"warn": "warn", "bad": "warn", "answer": "right"}.get(s.kind, ""),
		on_right
	)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.mouse_filter = MOUSE_FILTER_PASS
	b.custom_minimum_size.y = (46 if s.file != "" else 28) * UI.scale
	b.add_theme_font_size_override("font_size", int(15 * UI.scale))
	b.add_theme_font_override(
		"font", EditorInterface.get_base_control().get_theme_font("source", "EditorFonts")
	)
	var ink: Color = {"warn": WARN, "bad": UI.BAD, "answer": Color("7cc4f0")}.get(s.kind, UI.INK)
	for c in [
		"font_color",
		"font_hover_color",
		"font_pressed_color",
		"icon_normal_color",
		"icon_hover_color",
		"icon_pressed_color"
	]:
		b.add_theme_color_override(c, ink)
	if s.file == "":
		for st in ["hover", "pressed"]:
			b.add_theme_stylebox_override(st, b.get_theme_stylebox("normal"))
	return b


func send() -> void:
	var t := ask.text.strip_edges()
	if t == "":
		return
	if shell.inside.on:
		shell.inside.ask(t)
		ask.clear()
	elif shell.live.ask(t):
		ask.clear()
	else:
		shell.toast("Play your game first")
