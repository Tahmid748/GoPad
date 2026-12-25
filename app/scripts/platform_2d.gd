extends AnimatableBody2D
# Moves back and forth and carries you along.

@export var speed = 1.0
@export var distance = Vector2(130, 0)

var time = 0.0
var start = Vector2.ZERO


func _ready():
	start = position


func _physics_process(delta):
	time += delta
	position = start + distance * sin(time * speed)
