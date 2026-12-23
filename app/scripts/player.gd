extends CharacterBody3D

@export var speed = 5.0
@export var jump_power = 9.0

var turn = 0.5
var tilt = 0.42
var start = Vector3.ZERO

func _ready():
	start = global_position
	place_camera(1.0)

func _physics_process(delta):
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_power

	var stick = Input.get_vector("left", "right", "forward", "back")
	var move = Vector3(stick.x, 0, stick.y).rotated(Vector3.UP, turn)
	velocity.x = move.x * speed
	velocity.z = move.z * speed
	if move.length() > 0.1:
		$Body.rotation.y = lerp_angle($Body.rotation.y, atan2(move.x, move.z), 14.0 * delta)
	move_and_slide()

	if global_position.y < -9.0:
		respawn()
	place_camera(8.0 * delta)

func respawn():
	global_position = start
	velocity = Vector3.ZERO

func place_camera(amount):
	var back = Vector3(sin(turn) * cos(tilt), sin(tilt), cos(turn) * cos(tilt))
	var goal = global_position + Vector3.UP
	$Camera.global_position = $Camera.global_position.lerp(goal + back * 9.5, minf(amount, 1.0))
	$Camera.look_at(goal)

func _unhandled_input(event):
	var dragging = event is InputEventScreenDrag
	if not DisplayServer.is_touchscreen_available():
		dragging = event is InputEventMouseMotion and event.button_mask != 0
	if dragging:
		turn -= event.relative.x * 0.006
		tilt = clampf(tilt + event.relative.y * 0.004, 0.1, 1.1)
