@tool
extends "res://addons/gopad/scene/editors/node_editor.gd"
# Shared by the editors that sit in a panel at the bottom: the panel, and a few small pieces to fill it with.

const Num := preload("res://addons/gopad/inspector/inspector_panel.gd").Num
const Files := preload("res://addons/gopad/file_system/file_browser.gd")
var panel := PanelContainer.new()
var keys := 0.0  # keyboard height the panel was placed for
var tall := 0.0


func open_panel() -> void:
	add_child(panel)
	panel.minimum_size_changed.connect(place.call_deferred)
	resized.connect(place.call_deferred)


func fill(rows: Array) -> void:
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()
	var all := UI.row(rows, true)
	# short of height too: the rows scroll once they fill half the screen
	if UI.phone:
		for b in all.find_children("*", "BaseButton", true, false):
			b.mouse_filter = MOUSE_FILTER_PASS
		var s := ScrollContainer.new()
		s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		all.size_flags_horizontal = SIZE_EXPAND_FILL
		s.add_child(all)
		UI.steady(s)
		panel.add_child(s)
		for r in all.get_children():
			UI.squeeze(r, size.x - 44 * UI.S)
		s.custom_minimum_size.y = minf(
			all.get_combined_minimum_size().y, size.y * (.56 if UI.wide else .46)
		)
		all.minimum_size_changed.connect(
			func():
				s.custom_minimum_size.y = minf(
					all.get_combined_minimum_size().y, size.y * (.56 if UI.wide else .46)
				)
		)
	else:
		panel.add_child(all)
	place.call_deferred()


func place() -> void:
	if not is_inside_tree():
		return
	keys = UI.keyboard_height(self)
	panel.size = Vector2(minf(size.x - 24 * UI.S, 1120 * UI.S), 0)
	panel.position = Vector2(
		(size.x - panel.size.x) / 2,
		(
			size.y
			- maxf(maxf(12 * UI.S, UI.safe_bottom(self)), keys + 8 * UI.S if keys > 0 else 0.0)
			- panel.size.y
		)
	)
	if panel.size.y == tall:
		return
	var grew := panel.size.y > tall
	tall = panel.size.y
	if shell.editor == self:
		shell.arrange()
		if grew:
			bring_in()


func dock() -> float:
	return tall / UI.S + 12


func _process(_dt: float) -> void:
	if keys != UI.keyboard_height(self):
		place()


# Slide the view if the panel, or the edge of the screen, hides what is being edited.
func bring_in() -> void:
	for i in 3:
		await get_tree().process_frame
	if (
		not is_inside_tree()
		or shell.editor != self
		or not is_instance_valid(node)
		or not node.is_inside_tree()
	):
		return
	var v: Control = shell.view()
	var room := Rect2(
		Vector2(20, 76) * UI.S, Vector2(size.x - 40 * UI.S, panel.position.y - 96 * UI.S)
	)
	var p: Vector2
	if node is CanvasItem and v == shell.v2:
		p = v.rect_of(node).get_center()
	elif node is Node3D and v == shell.v3:
		p = v.cam.unproject_position(node.global_position)
	else:
		return
	if not room.grow(-30 * UI.S).has_point(p):
		v.pan(room.get_center() - p)


func flow(kids: Array) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", int(6 * UI.S))
	f.add_theme_constant_override("v_separation", int(6 * UI.S))
	for k in kids:
		f.add_child(k)
	return f


func title(text: String) -> Label:
	return short(UI.label("  " + text + "  ", 18, UI.INK, true), 24, 220)


# cut off only when it is really long
func short(l: Label, letters: int, width: float) -> Label:
	if l.text.length() > letters:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size.x = width * UI.S
	return l


func done_button() -> Button:
	return UI.button("Done", "check", shell.close_editor, "main")


func toggle(text: String, on: bool, cb: Callable) -> Button:
	return UI.button(text, "check" if on else "", cb.bind(not on), "on" if on else "fill")


func number(text: String, v: float, low: float, step: float, cb: Callable) -> Control:
	var n := Num.new()
	n.step = step
	n.low = low
	n.setup(text)
	n.show_value(v)
	n.changed.connect(cb)
	n.custom_minimum_size = Vector2(92, 46) * UI.S
	n.size_flags_horizontal = SIZE_FILL
	return n


# A big button that says what it does.
func choice(text: String, note: String, ic: String, cb: Callable) -> Button:
	var b := UI.button("", "", cb, "fill")
	b.custom_minimum_size = Vector2(0, 84) * UI.S
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.tooltip_text = text
	var pic := TextureRect.new()
	pic.texture = UI.icon(ic, 30)
	pic.modulate = UI.ACCENT
	pic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	pic.custom_minimum_size.x = 60 * UI.S
	var sub := UI.label(note, 14, UI.SUB)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var words := UI.row([UI.label(text, 18, UI.INK, true), sub], true)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	var r := UI.row([pic, words])
	r.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	r.offset_right = -10 * UI.S
	b.add_child(r)
	for c in [r, pic, words, sub, words.get_child(0)]:
		c.mouse_filter = MOUSE_FILTER_IGNORE
	return b


# A pop-up page made like the ones in Files.
func pop() -> Files:
	var p := Files.new()
	p.shell = shell
	shell.show_sheet(p)
	return p


func own_file(r: Resource) -> String:
	return r.resource_path if r and r.resource_path != "" and not "::" in r.resource_path else ""


# When what we edit is a file of its own, others may use it too, so a change makes a copy for this one.
func file_note(r: Resource) -> Array:
	if own_file(r) == "":
		return []
	var l := UI.label(
		(
			"From the file %s. If you change it here, this scene gets its own copy."
			% r.resource_path.get_file()
		),
		14,
		UI.SUB
	)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	return [l]
