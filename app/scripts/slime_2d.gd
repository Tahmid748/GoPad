extends Area2D
# Walks back and forth. Jump on it to squash it.

@export var speed = 1.2
@export var distance = 110.0

var time = 0.0
var start = 0.0


func _ready():
	start = position.x
	body_entered.connect(_on_body_entered)


func _process(delta):
	time += delta
	position.x = start + sin(time * speed) * distance


func _on_body_entered(body):
	if body is CharacterBody2D:
		if body.velocity.y > 100.0:
			# It landed on top: bounce up, and the slime is gone.
			body.velocity.y = -620.0
			queue_free()
		else:
			body.respawn()
