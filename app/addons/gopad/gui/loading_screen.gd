@tool
extends ColorRect
# What you see while something slow happens. The logo's cubes fill up when it is known how far along it is, and take turns when it isn't.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
var part := -1.0  # 0 to 1; below 0 is not known
var shown := 0.0
var spin := 0.0
var title: Label
var note: Label
var mark: Control


static func over(parent: Node, text: String, small := "") -> ColorRect:
	var l: ColorRect = load("res://addons/gopad/gui/loading_screen.gd").new()
	l.title.text = text
	l.note.text = small
	parent.add_child(l)
	return l


func _init() -> void:
	color = UI.BACK
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	process_mode = PROCESS_MODE_ALWAYS
	z_index = 100
	theme = UI.theme()
	var c := CenterContainer.new()
	c.set_anchors_preset(PRESET_FULL_RECT)
	c.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(c)
	title = UI.label("", 24, UI.INK, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note = UI.label("", 15, UI.SUB)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark = Control.new()
	mark.custom_minimum_size = Vector2(260, 56) * UI.S
	mark.draw.connect(paint)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * UI.S))
	for x in [title, mark, note]:
		v.add_child(x)
	c.add_child(v)


func to(p: float, small := "") -> void:
	part = clampf(p, 0, 1)
	if small != "":
		note.text = small
	mark.queue_redraw()


# wait until it is really on the screen, so what follows may freeze it
func seen() -> void:
	for i in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func done() -> void:
	queue_free()


func _process(d: float) -> void:
	spin += d * 5
	shown = lerpf(shown, maxf(part, 0), minf(d * 12, 1))
	mark.queue_redraw()


# a row of cubes: lines at first, solid as far as it is. Not known: they take turns
func paint() -> void:
	var n := 9
	var r := 12 * UI.S
	var step := (mark.size.x - 2 * r) / (n - 1)
	for i in n:
		UI.cube(
			mark,
			Vector2(r + step * i, mark.size.y / 2),
			r,
			clampf(shown * n - i, 0, 1) if part >= 0 else clampf(1.6 * cos(spin - i * .7), 0, 1)
		)
