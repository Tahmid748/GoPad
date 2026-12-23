extends Area3D

@export var speed = 2.4

func _ready():
	body_entered.connect(_on_body_entered)

func _process(delta):
	rotate_y(speed * delta)

func _on_body_entered(body):
	if body is CharacterBody3D:
		get_tree().call_group("coins", "add_coin")
		queue_free()
