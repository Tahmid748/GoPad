@tool
extends Control
# The handle between two parts of a page: pull it to give one of them more room.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
signal pulled(by: Vector2)
signal let_go
signal tapped_twice
var flat := false  # lies between an upper and a lower part
var finger := -1
var last := Vector2.ZERO
var moved := 0.0
var tapped := -1000


func _init() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	set_flat(false)


func set_flat(on: bool) -> void:
	flat = on
	custom_minimum_size = Vector2(0, 22) * UI.S if on else Vector2(22, 0) * UI.S
	mouse_default_cursor_shape = CURSOR_VSIZE if on else CURSOR_HSIZE
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		press(e.index, e.position, e.pressed)
	elif e is InputEventScreenDrag:
		pull(e.index, e.position)
	elif e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		pass
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		press(100, e.position, e.pressed)
	elif e is InputEventMouseMotion:
		pull(100, e.position)
	else:
		return
	accept_event()


func press(id: int, p: Vector2, down: bool) -> void:
	if down and finger < 0:
		finger = id
		last = get_global_transform() * p
		moved = 0.0
	elif not down and id == finger:
		finger = -1
		if moved < 8 * UI.S:
			if Time.get_ticks_msec() - tapped < 400:
				tapped_twice.emit()
			tapped = Time.get_ticks_msec()
		let_go.emit()
	queue_redraw()


# it moves along with the finger, so measure on the page
func pull(id: int, p: Vector2) -> void:
	if id != finger:
		return
	var g := get_global_transform() * p
	var by := g - last
	last = g
	moved += by.length()
	pulled.emit(by)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("131a33"))
	mark(self, size / 2, flat, finger >= 0)


static func mark(on: CanvasItem, mid: Vector2, lying: bool, held: bool) -> void:
	var s := (Vector2(52, 6) if lying else Vector2(6, 52)) * UI.S
	on.draw_style_box(
		UI.box(UI.ACCENT if held else UI.FIELD2.lightened(.3), 3), Rect2(mid - s / 2, s)
	)
