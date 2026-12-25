extends Area3D
# Throws you into the air.

@export var power = 15.0


func _ready():
	body_entered.connect(_on_body_entered)


func _on_body_entered(body):
	if body is CharacterBody3D:
		body.velocity.y = power
		$Bounce.play()
		# A tween changes a value over time: squash flat, then back up.
		var tween = create_tween()
		tween.tween_property($Main, "scale:y", 0.4, 0.1)
		tween.tween_property($Main, "scale:y", 1.0, 0.3)
