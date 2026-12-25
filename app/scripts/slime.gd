extends Area3D
# Walks back and forth. Touching it sends you back to the start.

@export var speed = 1.5
@export var distance = 1.5

var time = 0.0
var start = Vector3.ZERO


func _ready():
	start = position
	body_entered.connect(_on_body_entered)


func _process(delta):
	time += delta
	position.x = start.x + sin(time * speed) * distance


func _on_body_entered(body):
	if body.has_method("respawn"):
		body.respawn()
