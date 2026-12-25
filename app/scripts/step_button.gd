extends Area3D
# Step on it and the gate opens.
# "gate" is the AnimationPlayer that has an animation called "open".

@export var gate: AnimationPlayer

var used = false


func _ready():
	body_entered.connect(_on_body_entered)


func _on_body_entered(_body):
	if not used:
		used = true
		$Click.play()
		$Main.position.y = 0.05
		gate.play("open")
