extends Area2D
# Sends you back to the start.


func _ready():
	body_entered.connect(_on_body_entered)


func _on_body_entered(body):
	if body is CharacterBody2D:
		body.respawn()
