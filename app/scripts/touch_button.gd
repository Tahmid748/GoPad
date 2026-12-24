extends Button
# A button on the screen that works like a key. "action" is what it presses.

@export var action = "jump"

func _ready():
	button_down.connect(hold_down)
	button_up.connect(let_go)

func hold_down():
	Input.action_press(action)

func let_go():
	Input.action_release(action)

func _exit_tree():
	Input.action_release(action)
