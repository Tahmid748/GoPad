extends Area3D
# The end of the level.


func _ready():
	body_entered.connect(_on_body_entered)


func _on_body_entered(body):
	if body is CharacterBody3D:
		# Shows everything in the group "win". That is the big text on the screen.
		get_tree().call_group("win", "show")
