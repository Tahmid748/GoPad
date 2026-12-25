extends CharacterBody3D
# The alligator you play.
# The stick, the Jump button and the keyboard all press the same actions:
# left, right, forward, back and jump.

@export var speed = 5.5
@export var jump_power = 9.0

var start = Vector3.ZERO
var dancing = false


func _ready():
	start = position


func _physics_process(delta):
	# Gravity pulls the alligator down.
	velocity.y -= 22.0 * delta

	# Jump, but only from the ground.
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_power
		$Jump.play()

	# Walk the way the stick points, as seen by the camera.
	var stick = Input.get_vector("left", "right", "forward", "back")
	var walk = $View.basis * Vector3(stick.x, 0, stick.y)
	velocity.x = walk.x * speed
	velocity.z = walk.z * speed
	if stick != Vector2.ZERO:
		$Body.rotation.y = lerp_angle($Body.rotation.y, atan2(walk.x, walk.z), 0.2)

	move_and_slide()
	push_boxes()
	pick_animation(stick)

	# Fell into the sea.
	if position.y < -8.0:
		respawn()


func pick_animation(stick):
	if not is_on_floor():
		$Body/Model/AnimationPlayer.play("Jump")
	elif stick != Vector2.ZERO:
		$Body/Model/AnimationPlayer.play("Run")
	elif dancing:
		$Body/Model/AnimationPlayer.play("Dance")
	else:
		$Body/Model/AnimationPlayer.play("Idle")


# Pushes everything loose that the alligator walks into.
func push_boxes():
	for i in get_slide_collision_count():
		var hit = get_slide_collision(i)
		if hit.get_collider() is RigidBody3D:
			hit.get_collider().apply_central_impulse(-hit.get_normal() * 0.5)


# Back to the start. Slimes use this too.
func respawn():
	position = start
	velocity = Vector3.ZERO
	$Oops.play()


# Drag on the screen to look around.
func _unhandled_input(event):
	if event is InputEventScreenDrag:
		$View.rotate_y(-event.relative.x * 0.006)
	elif event is InputEventMouseMotion and event.button_mask != 0:
		$View.rotate_y(-event.relative.x * 0.006)
