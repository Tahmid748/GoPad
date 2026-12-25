extends CharacterBody2D
# The alligator you play.
# The stick, the Jump button and the keyboard all press the same actions: left, right and jump.

@export var speed = 330.0
@export var jump_power = 830.0

var start = Vector2.ZERO
var dancing = false


func _ready():
	start = position


func _physics_process(delta):
	# Gravity pulls the alligator down. In 2D, down is plus.
	velocity.y += 1900.0 * delta

	# Jump, but only from the ground.
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = -jump_power
		$Jump.play()

	# Run left or right, and look that way.
	var direction = Input.get_axis("left", "right")
	velocity.x = direction * speed
	if direction != 0:
		$Picture.flip_h = direction < 0

	move_and_slide()
	pick_animation(direction)

	# Fell into a gap.
	if position.y > 1100.0:
		respawn()


func pick_animation(direction):
	$Dust.emitting = is_on_floor() and direction != 0
	if not is_on_floor():
		$Picture.play("jump")
	elif direction != 0:
		$Picture.play("run")
	elif dancing:
		$Picture.play("dance")
	else:
		$Picture.play("idle")


# Back to the start. Slimes and spikes use this too.
func respawn():
	position = start
	velocity = Vector2.ZERO
	$Oops.play()
