@tool
extends PanelContainer
# Next to the code while the game waits at a line: where it is, what every value is, and how to go on.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Ops := preload("res://addons/gopad/file_system/file_operations.gd")
var shell: Control
var steps := []  # how the game got here, newest first
var at := {}  # the step you are looking at
var mistake := ""
var values := VBoxContainer.new()
var rows := {}  # name -> the label with its value
var answers := VBoxContainer.new()
var top := VBoxContainer.new()
var ask := LineEdit.new()


func _init() -> void:
	add_theme_stylebox_override("panel", UI.box(UI.BACK, 0, 14, 10))
	hide()
	ask.placeholder_text = "Look up a value, like speed * 2"
	ask.custom_minimum_size.y = 46 * UI.S
	ask.size_flags_horizontal = SIZE_EXPAND_FILL
	ask.text_submitted.connect(func(_t): send())
	add_child(
		UI.row(
			[
				top,
				UI.scroll(UI.row([answers, values], true)),
				UI.row([ask, UI.button("", "right", send, "fill")])
			],
			true
		)
	)


func show_steps(all: Array, why: String) -> void:
	steps = all
	mistake = why
	for c in answers.get_children():
		c.queue_free()
	show()
	look_at_step(steps[0])


func look_at_step(s: Dictionary) -> void:
	at = s
	draw_top()
	fresh()
	shell.code.mark(s.file, int(s.line) - 1)
	shell.live.values_of(s.frame)


func draw_top() -> void:
	for c in top.get_children():
		top.remove_child(c)
		c.queue_free()
	var l := UI.label(
		mistake if mistake != "" else "Paused at line %d" % at.line,
		16,
		UI.BAD if mistake != "" else UI.ACCENT,
		true
	)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(l)
	var go := [UI.button("Continue", "play", shell.go_on, "main")]
	if mistake == "":
		for t in [
			["Next line", "next", "over"], ["Go inside", "step", "into"], ["Go out", "out", "out"]
		]:
			go.append(UI.button(t[0], t[2], shell.live.step.bind(t[1]), "fill"))
	var on_stop := func(): EditorInterface.stop_playing_scene()
	go.append(UI.button("Stop", "stop", on_stop, "fill"))
	if UI.phone:
		for b in go:
			UI.small(b).custom_minimum_size.x = 58 * UI.S
	var all: Control = UI.slide(UI.row(go)) if UI.phone else HFlowContainer.new()
	top.add_child(all)
	if not UI.phone:
		all.add_theme_constant_override("h_separation", int(6 * UI.S))
		all.add_theme_constant_override("v_separation", int(6 * UI.S))
		for b in go:
			all.add_child(b)
	if steps.size() < 2:
		return
	var way := []  # tap one to see the code that called this, and its values
	for s in steps:
		way.append(
			UI.button(
				"%s, line %d" % [s.function, s.line],
				"",
				look_at_step.bind(s),
				"on" if s == at else "fill"
			)
		)
	top.add_child(UI.slide(UI.row(way)))


# ---- Values ----
func fresh() -> void:
	rows.clear()
	for c in values.get_children():
		values.remove_child(c)
		c.queue_free()


func value(name: String, v: Variant) -> void:
	if name == "self" or rows.has(name):
		return
	rows[name] = line(values, name, words(v))
	if v is EncodedObjectAsID and rows.size() < 40:
		shell.live.name_thing(name, at.frame)


func answer(what: String, text: String) -> void:
	line(answers, what, text, Color("97abc6"))


func line(into: Control, name: String, text: String, ink := UI.INK) -> Label:
	var a := UI.label(name, 15, UI.SUB)
	a.custom_minimum_size.x = 104 * UI.S
	a.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	a.clip_text = true
	a.size_flags_vertical = SIZE_SHRINK_BEGIN
	a.size_flags_horizontal = SIZE_EXPAND_FILL
	a.size_flags_stretch_ratio = .6
	var b := UI.label(text, 15, ink)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	into.add_child(UI.row([a, b]))
	return b


static func words(v: Variant) -> String:
	if v == null:
		return "null (nothing)"
	if v is String or v is StringName:
		return '"%s"' % String(v).left(400)
	if v is EncodedObjectAsID:
		return "..."
	return str(v).left(400)


func send() -> void:
	var t := ask.text.strip_edges()
	if t != "" and shell.live.ask(t):
		ask.clear()
