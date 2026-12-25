extends Control
# Keeps the stick and the Jump button a good size for your thumbs.
# In 2D you can move them, resize them or add more next to them.


func _ready():
	get_viewport().size_changed.connect(fit)
	fit()


func fit():
	# Small on this screen? Then make everything bigger, up to 2.4 times.
	var zoom = get_viewport().get_screen_transform().get_scale().x
	var bigger = clampf(0.8 * DisplayServer.screen_get_scale() / zoom, 1.0, 2.4)
	for thing in get_children():
		# Grow away from the corner it sticks to.
		thing.pivot_offset = thing.size * Vector2(thing.anchor_left, thing.anchor_top)
		thing.scale = Vector2.ONE * bigger
	# On a phone, stay clear of the camera and the round corners.
	if bigger > 1.0:
		offset_left = 36.0 * bigger
		offset_right = -36.0 * bigger
