@tool
extends PanelContainer
## Base class for everything shown in the shell's sheet: a title bar, scrolling content and an
## optional footer.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Ops := preload("res://addons/gopad/file_system/file_operations.gd")

var shell: Control
var body: ScrollContainer
var footer := false
var laid := ""


func _init() -> void:
	add_theme_stylebox_override("panel", UI.box(UI.PANEL, 24, 16, 14))


func wide() -> float:
	return minf(shell.area().x - (16 if UI.phone else 40) * UI.scale, 690 * UI.scale)


func page(
	title: String, back: Callable, tools: Array, content: Control, foot: Control = null
) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var top := []
	if back.is_valid():
		top.append(UI.button("", "back", back))
	var t := UI.label(title, 22, UI.INK, true)
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	top.append(t)
	top.append_array(tools)
	# Nothing to go back to before a project is picked.
	if not shell.choosing:
		top.append(UI.button("", "x", shell.sheet.hide))
	var kids := [UI.row(top)]
	body = null
	if content is ScrollContainer:
		body = content
	kids.append(content)
	if foot:
		kids.append(foot)
	footer = foot != null
	add_child(UI.row(kids, true))
	custom_minimum_size.x = wide()
	fit()
	reset_size()


## Called again when the keyboard opens or the iPad turns.
func fit() -> void:
	custom_minimum_size.x = wide()
	if is_instance_valid(body):
		body.custom_minimum_size.y = clampf(
			body.get_child(0).get_combined_minimum_size().y + 2,
			130 * UI.scale,
			maxf(130 * UI.scale, shell.room_y(190, 142 if footer else 90))
		)
	# A phone may have turned.
	if UI.phone or shell.layout != laid:
		for g in find_children("*", "GridContainer", true, false):
			if g.has_meta("cell"):
				g.columns = columns()
	laid = shell.layout


func columns() -> int:
	return UI.columns(wide() - 32 * UI.scale)


func keep(y: int) -> void:
	if is_instance_valid(body):
		body.scroll_vertical = y


func line(text: String, ic: String, cb: Callable, kind := "fill") -> Button:
	var b := UI.button(text, ic, cb, kind)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 52 * UI.scale
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	return b


func detail_line(text: String, ic: String, note: String, cb: Callable) -> Button:
	var b := line(text, ic, cb)
	var l := UI.label(note, 14, UI.SUB)
	l.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	l.offset_left = 150 * UI.scale
	l.offset_right = -12 * UI.scale
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(l)
	return b


## Ask for a name. done gets the typed name and returns what is wrong with it, or "".
func ask(
	title: String,
	text: String,
	button: String,
	back: Callable,
	done: Callable,
	extra: Control = null
) -> void:
	var box := LineEdit.new()
	box.text = text
	box.placeholder_text = "Name"
	box.custom_minimum_size.y = 52 * UI.scale
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	var why := UI.label("", 15, UI.BAD)  # A long one must not push the page off a phone.
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size.x = 100 * UI.scale
	why.hide()
	var go_on := func(_t = ""):
		var n := box.text.strip_edges()
		var e: String = "Type a name first" if Ops.clean(n) == "" else done.call(n)
		if e != "" and is_instance_valid(why):
			why.text = e
			why.show()
	box.text_submitted.connect(go_on)
	var v := UI.row([box, why], true)
	if extra:
		v.add_child(extra)
	# A keyboard leaves a phone on its side very little height.
	if UI.wide:
		v.remove_child(box)
		var b := UI.button(button, "check", go_on, "main")
		var r := UI.row([box, b])
		v.add_child(r)
		v.move_child(r, 0)
	else:
		v.add_child(line(button, "check", go_on, "main"))
	page(title, back, [], v)
	box.grab_focus()
	box.select_all()
