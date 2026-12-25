extends Area2D
# A coin. Touch it to pick it up.


func _ready():
	body_entered.connect(_on_body_entered)


func _on_body_entered(body):
	if body is CharacterBody2D:
		# Tells everything in the group "coins". That is the counter on the screen.
		get_tree().call_group("coins", "add_coin")
		queue_free()
