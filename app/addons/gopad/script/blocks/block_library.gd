@tool
extends RefCounted
## Every ready-made block. To add one, add a line: the same line puts it in the tray and recognises it in code.
##   [group, what the block says, the code it writes, which nodes it is for ("" = any)]
## In the code, {n=1.0} is a value to fill in and what it starts as. {a:axis=x} also says what kind of value:
##   val (default), axis, action, text, name, type, bool. In the wording, {n} is where that value shows.

const GROUPS := [
	["Events", "856a3c"],
	["Motion", "4d6a99"],
	["Looks", "73639c"],
	["Control", "935f42"],
	["Game", "8b5468"],
	["Sensing", "42737f"],
	["Math", "4e7553"],
	["Variables", "98574b"],
	["Objects", "56687f"],
	["Functions", "7a5c87"],
	["Code", "55555f"]
]

## [what it says, code, for which nodes, signal to connect]. Those with a signal come from SIGNALS
## below.
const EVENTS := [
	["when the game starts", "func _ready():", "", ""],
	["every frame", "func _process(delta):", "", ""],
	["every physics step", "func _physics_process(delta):", "", ""],
	["when a key or touch happens", "func _unhandled_input(event):", "", ""],
]

## What can happen to a node: [which nodes, signal, what it hands over, how it is said]. {n} is the
## node, or "this".
const SIGNALS := [
	["Area3D|Area2D", "body_entered", ["body"], "something touches {n}"],
	["Area3D|Area2D", "body_exited", ["body"], "something leaves {n}"],
	["Area3D|Area2D", "area_entered", ["area"], "another area touches {n}"],
	["BaseButton", "pressed", [], "{n} is pressed"],
	["BaseButton", "button_up", [], "{n} is let go"],
	["CheckBox|CheckButton", "toggled", ["on"], "{n} is switched"],
	["OptionButton", "item_selected", ["index"], "a choice is made in {n}"],
	["LineEdit", "text_submitted", ["text"], "Enter is pressed in {n}"],
	["LineEdit", "text_changed", ["text"], "you type in {n}"],
	["Slider|SpinBox", "value_changed", ["value"], "{n} changes"],
	["Timer", "timeout", [], "{n} runs out"],
	["AnimationPlayer", "animation_finished", ["animation"], "{n} finishes an animation"],
	["AnimatedSprite2D|AnimatedSprite3D", "animation_finished", [], "{n} finishes its animation"],
	[
		"AudioStreamPlayer|AudioStreamPlayer2D|AudioStreamPlayer3D",
		"finished",
		[],
		"{n} stops playing"
	],
	[
		"VisibleOnScreenNotifier3D|VisibleOnScreenNotifier2D",
		"screen_entered",
		[],
		"{n} comes into view"
	],
	[
		"VisibleOnScreenNotifier3D|VisibleOnScreenNotifier2D",
		"screen_exited",
		[],
		"{n} goes out of view"
	],
]


static func said(kind: String, sig: String, name: String) -> String:
	for s in SIGNALS:
		if s[1] == sig and (kind == "" or fits(s[0], kind)):
			return "when " + s[3].replace("{n}", name)
	return "when %s says %s" % [name, sig.replace("_", " ")]


## Everything that can happen to one node, as events: [what it says, code, "", signal to connect]
static func events_of(path: String, kind: String, extra: Array) -> Array:
	var name := (
		path.trim_prefix("$").trim_prefix("%").replace('"', "").get_file() if path != "" else "this"
	)
	var out := []
	for s in (
		SIGNALS.filter(func(x): return fits(x[0], kind)).map(func(x): return [x[1], x[2]]) + extra
	):
		var fn: String = (
			"_on_%s%s"
			% [
				(
					""
					if path == ""
					else name.validate_node_name().to_snake_case().replace(" ", "_") + "_"
				),
				s[0]
			]
		)
		if fn.is_valid_ascii_identifier():
			out.append(
				[
					said(kind, s[0], name),
					"func %s(%s):" % [fn, ", ".join(s[1])],
					"",
					(path + "." if path != "" else "") + s[0]
				]
			)
	return out


const DO := [
	["Motion", "move {a} by {n}", "position.{a:axis=x} += {n=1.0}", "Node3D|Node2D|Control"],
	["Motion", "set position {a} to {n}", "position.{a:axis=y} = {n=0.0}", "Node3D|Node2D|Control"],
	["Motion", "go to {p}", "global_position = {p=Vector3(0, 0, 0)}", "Node3D"],
	["Motion", "go to {p}", "global_position = {p=Vector2(0, 0)}", "Node2D|Control"],
	["Motion", "turn {a} by {n} degrees", "rotation_degrees.{a:axis=y} += {n=5.0}", "Node3D"],
	["Motion", "turn by {n} degrees", "rotation_degrees += {n=5.0}", "Node2D|Control"],
	["Motion", "spin around by {n}", "rotate_y({n=0.05})", "Node3D"],
	["Motion", "look at {p}", "look_at({p=Vector3(0, 0, 0)})", "Node3D"],
	["Motion", "look at {p}", "look_at({p=Vector2(0, 0)})", "Node2D"],
	[
		"Motion",
		"set speed {a} to {n}",
		"velocity.{a:axis=x} = {n=5.0}",
		"CharacterBody3D|CharacterBody2D"
	],
	[
		"Motion",
		"change speed {a} by {n}",
		"velocity.{a:axis=y} += {n=5.0}",
		"CharacterBody3D|CharacterBody2D"
	],
	[
		"Motion",
		"move with speed, stop at walls",
		"move_and_slide()",
		"CharacterBody3D|CharacterBody2D"
	],
	["Motion", "push by {v}", "apply_central_impulse({v=Vector3(0, 5, 0)})", "RigidBody3D"],
	["Motion", "push by {v}", "apply_central_impulse({v=Vector2(0, -300)})", "RigidBody2D"],
	["Looks", "show", "show()", "Node3D|CanvasItem|CanvasLayer"],
	["Looks", "hide", "hide()", "Node3D|CanvasItem|CanvasLayer"],
	["Looks", "set size to {n}", "scale = Vector3.ONE * {n=1.5}", "Node3D"],
	["Looks", "set size to {n}", "scale = Vector2.ONE * {n=1.5}", "Node2D|Control"],
	["Looks", "tint with {c}", "modulate = {c=Color.RED}", "CanvasItem|Label3D"],
	["Looks", "set text to {t}", 'text = {t="Hello"}', "Label|Button|Label3D|LineEdit"],
	[
		"Looks",
		"play animation {t}",
		'play({t:text="run"})',
		"AnimationPlayer|AnimatedSprite2D|AnimatedSprite3D"
	],
	["Looks", "play sound", "play()", "AudioStreamPlayer|AudioStreamPlayer2D|AudioStreamPlayer3D"],
	[
		"Looks",
		"stop",
		"stop()",
		"AudioStreamPlayer|AudioStreamPlayer2D|AudioStreamPlayer3D|AnimationPlayer|Timer"
	],
	["Looks", "print {t}", 'print({t="Hello"})', ""],
	["Control", "wait {n} seconds", "await get_tree().create_timer({n=1.0}).timeout", ""],
	["Control", "leave the loop", "break", ""],
	["Control", "skip to the next round", "continue", ""],
	["Control", "stop here", "return", ""],
	["Control", "give back {v}", "return {v=0}", ""],
	["Game", "delete this object", "queue_free()", ""],
	["Game", "delete {b}", "{b=self}.queue_free()", ""],
	[
		"Game",
		"tell group {g} to {f}",
		'get_tree().call_group({g:text="coins"}, {f:text="add_coin"})',
		""
	],
	["Game", "join group {g}", 'add_to_group({g:text="enemies"})', ""],
	["Game", "pause the game: {b}", "get_tree().paused = {b:bool=true}", ""],
	["Game", "restart the level", "get_tree().reload_current_scene()", ""],
	[
		"Game",
		"open level {f}",
		'get_tree().change_scene_to_file({f:scene="res://island.tscn"})',
		""
	],
	["Game", "quit the game", "get_tree().quit()", ""],
	["Game", "start the timer", "start()", "Timer"],
	["Events", "when {s} happens, run {f}", "{s}.connect({f:name})", "-"],  # "-" = recognised, but not in the tray
]

const VALUES := [
	["Sensing", "{a} is held", 'Input.is_action_pressed({a:action="ui_accept"})', ""],
	["Sensing", "{a} just pressed", 'Input.is_action_just_pressed({a:action="ui_accept"})', ""],
	[
		"Sensing",
		"from {l} to {r}",
		'Input.get_axis({l:action="ui_left"}, {r:action="ui_right"})',
		""
	],
	[
		"Sensing",
		"stick {l} {r} {u} {d}",
		'Input.get_vector({l:action="ui_left"}, {r:action="ui_right"}, {u:action="ui_up"}, {d:action="ui_down"})',
		""
	],
	["Sensing", "standing on something", "is_on_floor()", "CharacterBody3D|CharacterBody2D"],
	["Sensing", "touching a wall", "is_on_wall()", "CharacterBody3D|CharacterBody2D"],
	["Sensing", "distance to {p}", "global_position.distance_to({p=Vector3(0, 0, 0)})", "Node3D"],
	[
		"Sensing",
		"distance to {p}",
		"global_position.distance_to({p=Vector2(0, 0)})",
		"Node2D|Control"
	],
	["Sensing", "{b} is in group {g}", '{b=self}.is_in_group({g:text="enemies"})', ""],
	["Sensing", "{b} can {m}", '{b=self}.has_method({m:text="respawn"})', ""],
	["Sensing", "my position {a}", "position.{a:axis=x}", "Node3D|Node2D|Control"],
	["Sensing", "my speed {a}", "velocity.{a:axis=x}", "CharacterBody3D|CharacterBody2D"],
	["Sensing", "mouse position", "get_global_mouse_position()", "CanvasItem"],
	["Math", "", "0 + 0", ""],
	["Math", "", "0 - 0", ""],
	["Math", "", "0 * 0", ""],
	["Math", "", "0 / 1.0", ""],
	["Math", "", "0 == 0", ""],
	["Math", "", "0 > 0", ""],
	["Math", "", "0 < 0", ""],
	["Math", "", "true and true", ""],
	["Math", "", "true or true", ""],
	["Math", "", "not true", ""],
	["Math", "random {a} to {b}", "randf_range({a=0.0}, {b=1.0})", ""],
	["Math", "random whole number {a} to {b}", "randi_range({a=1}, {b=6})", ""],
	["Math", "round {n}", "round({n=0.5})", ""],
	["Math", "{n} without minus", "abs({n=-1})", ""],
	["Math", "smaller of {a} and {b}", "minf({a=0.0}, {b=1.0})", ""],
	["Math", "bigger of {a} and {b}", "maxf({a=0.0}, {b=1.0})", ""],
	["Math", "keep {n} between {a} and {b}", "clampf({n=0.5}, {a=0.0}, {b=1.0})", ""],
	["Math", "wave of {n}", "sin({n=0.0})", ""],
	["Math", "x {x} y {y} z {z}", "Vector3({x=0}, {y=0}, {z=0})", "Node3D"],
	["Math", "x {x} y {y}", "Vector2({x=0}, {y=0})", "Node2D|Control"],
	["Math", "{t} as text", "str({t=0})", ""],
]

## Blocks that hold other blocks: [group, code of the first line, extra arms]
const HOLD := [
	["Control", "if true:", []],
	["Control", "if true:", ["else:"]],
	["Control", "for i in 10:", []],
	["Control", "while true:", []]
]


static func fits(need: String, base: String) -> bool:
	if need == "":
		return true
	for n in need.split("|"):
		if n == base or ClassDB.is_parent_class(base, n):
			return true
	return false


static func color(group: String) -> Color:
	for g in GROUPS:
		if g[0] == group:
			return Color(g[1])
	return Color("55555f")


## "position.{a:axis=x} += {n=1.0}" -> ["position.", {id, type, start}, " += ", {...}]
static var made := {}


static func pattern(code: String) -> Array:
	if made.has(code):
		return made[code]
	var out := []
	var i := 0
	while i < code.length():
		var o := code.find("{", i)
		if o < 0:
			out.append(code.substr(i))
			break
		if o > i:
			out.append(code.substr(i, o - i))
		var e := code.find("}", o)
		var h := code.substr(o + 1, e - o - 1)
		var id := h.get_slice("=", 0)
		out.append(
			{
				"id": id.get_slice(":", 0),
				"type": id.get_slice(":", 1) if ":" in id else "val",
				"start": h.substr(h.find("=") + 1) if "=" in h else "null"
			}
		)
		i = e + 1
	made[code] = out
	return out


## The code a block starts with when it leaves the tray.
static func fresh(code: String) -> String:
	var s := ""
	for p in pattern(code):
		s += p if p is String else p.start
	return s
