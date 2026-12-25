extends AnimatableBody3D
# Moves back and forth and carries you along.

@export var speed = 1.0
@export var distance = 1.5

var time = 0.0
var start = Vector3.ZERO


func _ready():
	start = position


func _physics_process(delta):
	time += delta
	position.x = start.x + sin(time * speed) * distance
