extends Node3D
# Lets the clouds drift past.

@export var speed = 0.6


func _process(delta):
	for cloud in get_children():
		cloud.position.x += speed * delta
		# Too far right: start again on the left.
		if cloud.position.x > 45.0:
			cloud.position.x = -45.0
