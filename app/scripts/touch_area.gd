extends Control
# Holds the stick and the buttons you play with on a touchscreen.
# Change them in 2D: move them, resize them, or add your own next to them.

func _ready():
	visible = DisplayServer.is_touchscreen_available()
	get_viewport().size_changed.connect(fit)
	fit()

# Keeps everything big enough for a thumb on a small screen, and clear of a phone's rounded corners and camera.
func fit():
	var pixel = get_viewport().get_screen_transform().get_scale().x
	var bigger = clampf(DisplayServer.screen_get_scale() / pixel * 0.8, 1.0, 2.4)
	var whole = DisplayServer.window_get_size()
	var safe = DisplayServer.get_display_safe_area()
	if OS.has_feature("mobile") and safe.size.x > 0:
		offset_left = maxf(safe.position.x, 0) / pixel
		offset_right = -maxf(whole.x - safe.end.x, 0) / pixel
		offset_bottom = -maxf(whole.y - safe.end.y, 0) / pixel
	for thing in get_children():
		if thing is Control:
			# grow away from the corner it sticks to
			thing.pivot_offset = thing.size * Vector2(thing.anchor_left, thing.anchor_top)
			thing.scale = Vector2.ONE * bigger
