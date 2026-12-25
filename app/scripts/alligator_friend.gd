extends StaticBody3D
# An alligator that waves when you come close. Tap it and it dances.


func _ready():
	$Bubble.hide()
	$Near.body_entered.connect(_on_near)
	$Near.body_exited.connect(_on_left)
	input_event.connect(_on_tapped)


# Someone came close.
func _on_near(body):
	if body is CharacterBody3D:
		$Bubble.show()
		$Hello.play()
		$Body/Model/AnimationPlayer.play("Wave")
		$Body/Model/AnimationPlayer.queue("Idle")


# They walked away again.
func _on_left(body):
	if body is CharacterBody3D:
		$Bubble.hide()
		$Body/Model/AnimationPlayer.play("Idle")


func _on_tapped(_camera, event, _where, _normal, _shape):
	if event is InputEventMouseButton and event.pressed:
		$Body/Model/AnimationPlayer.play("Dance")
