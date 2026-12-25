extends Control
# On-screen stick and jump button. They only appear on a touchscreen.

var stick_finger = -1
var jump_finger = -1
var knob = Vector2.ZERO


func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = DisplayServer.is_touchscreen_available()


func stick_center():
	return Vector2(120, size.y - 120)


func jump_center():
	return Vector2(size.x - 110, size.y - 110)


func _input(event):
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed and event.position.distance_to(stick_center()) < 110:
			stick_finger = event.index
			move_stick(event.position)
			get_viewport().set_input_as_handled()
		elif event.pressed and event.position.distance_to(jump_center()) < 80:
			jump_finger = event.index
			Input.action_press("jump")
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == stick_finger:
			stick_finger = -1
			move_stick(stick_center())
		elif not event.pressed and event.index == jump_finger:
			jump_finger = -1
			Input.action_release("jump")
	elif event is InputEventScreenDrag and event.index == stick_finger:
		move_stick(event.position)
		get_viewport().set_input_as_handled()


func move_stick(where):
	knob = ((where - stick_center()) / 60.0).limit_length(1.0)
	press("left", -knob.x)
	press("right", knob.x)
	press("forward", -knob.y)
	press("back", knob.y)
	queue_redraw()


func press(action, amount):
	if amount > 0.1:
		Input.action_press(action, amount)
	else:
		Input.action_release(action)


func _draw():
	draw_circle(stick_center(), 70, Color(0, 0, 0, 0.35))
	draw_circle(stick_center() + knob * 40, 30, Color.WHITE)
	draw_circle(jump_center(), 55, Color(0, 0, 0, 0.45))
	var c = jump_center()
	draw_polyline(
		[c + Vector2(-16, 6), c + Vector2(0, -12), c + Vector2(16, 6)], Color.WHITE, 5, true
	)
