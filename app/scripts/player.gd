extends CharacterBody3D
# The player.
# The stick, the Jump button and the keyboard all press the same actions:
# left, right, forward, back and jump.

@export var speed = 5.0
@export var jump_power = 9.0

var start = Vector3.ZERO


func _ready():
	start = position


func _physics_process(delta):
	# Gravity pulls the player down.
	velocity.y -= 22.0 * delta

	# Jump, but only from the ground.
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_power

	# Walk the way the stick points, as seen by the camera.
	var stick = Input.get_vector("left", "right", "forward", "back")
	var walk = $View.basis * Vector3(stick.x, 0, stick.y)
	velocity.x = walk.x * speed
	velocity.z = walk.z * speed
	if stick != Vector2.ZERO:
		$Body.rotation.y = lerp_angle($Body.rotation.y, atan2(walk.x, walk.z), 0.2)

	move_and_slide()

	# Fell into the sea.
	if position.y < -9.0:
		respawn()


# Back to the start. Slimes use this too.
func respawn():
	position = start
	velocity = Vector3.ZERO


# Drag on the screen to look around.
func _unhandled_input(event):
	if event is InputEventScreenDrag:
		$View.rotate_y(-event.relative.x * 0.006)
	elif event is InputEventMouseMotion and event.button_mask != 0:
		$View.rotate_y(-event.relative.x * 0.006)
