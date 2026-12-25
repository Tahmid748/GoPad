extends Area2D
# The end of the level: confetti, music and a dance.


func _ready():
	body_entered.connect(_on_body_entered)


func _on_body_entered(body):
	if body is CharacterBody2D:
		body.dancing = true
		$Confetti.emitting = true
		$Music.play()
		# Shows everything in the group "win". That is the big text on the screen.
		get_tree().call_group("win", "show")
