@tool
extends RefCounted
## Predicts the next line of code from common game patterns and from the project's own scripts.
## Independent of the interface and the editor, so it can be tested alone. Nothing leaves the
## device.

const START := {
	"max_health": "100",
	"health": "3",
	"lives": "3",
	"hp": "3",
	"score": "0",
	"coins": "0",
	"points": "0",
	"count": "0",
	"level": "1",
	"damage": "1",
	"direction": "$V.ZERO",
	"start": "$V.ZERO",
	"time": "0.0",
	"timer": "0.0",
	"cooldown": "0.5",
	"target": "null",
	"color": "Color.WHITE",
	"items": "[]",
	"enemies": "[]",
	"inventory": "{}",
	"title": '""',
	"message": '""',
	"text": '""',
	"alive": "true",
	"open": "false",
	"active": "true"
}

const PLAIN := "var for in if elif else not and or is as while match return await null true false self super pass print str int float bool abs absf min max minf maxf mini maxi clamp clampf clampi lerp lerpf lerp_angle move_toward sin cos tan atan2 sqrt pow floor ceil round roundi floori ceili snapped randf randi randf_range randi_range range len load preload deg_to_rad rad_to_deg sign signf PI TAU INF String Array Dictionary Vector2 Vector3 Vector2i Vector3i Color Basis Transform2D Transform3D Rect2 Plane Quaternion Callable Signal NodePath StringName delta"

var plain := {}
var strings := RegEx.create_from_string("\"[^\"]*\"|'[^']*'|\\$[\\w/]+")
var free_word := RegEx.create_from_string("(?<![.\\w])[A-Za-z_]\\w*")
var follows := {}  # line -> {the line after it: how often}
var known := {}  # line -> how often
var words := {}  # name -> how often
var after_dot := {}  # name -> {what followed its dot: how often}
var word := RegEx.create_from_string("[A-Za-z_]\\w*")
var pair := RegEx.create_from_string("(\\w+)\\.([A-Za-z_]\\w*)")


func _init() -> void:
	for w in PLAIN.split(" "):
		plain[w] = true


func learn(text: String) -> void:
	var last := ""
	for l in text.split("\n"):
		var s := l.strip_edges()
		if s == "" or s.begins_with("#"):
			continue
		# Only what is inside functions.
		if l[0] in [" ", "\t"] and s != "pass":
			if last != "":
				if not follows.has(last):
					follows[last] = {}
				follows[last][s] = follows[last].get(s, 0) + 1
			known[s] = known.get(s, 0) + 1
		last = s
		for m in word.search_all(s):
			words[m.get_string()] = words.get(m.get_string(), 0) + 1
		for m in pair.search_all(s):
			var a := m.get_string(1)
			if not after_dot.has(a):
				after_dot[a] = {}
			after_dot[a][m.get_string(2)] = after_dot[a].get(m.get_string(2), 0) + 1


## facts: base (the kind of node), actions (input names), nodes ([{path, kind, anims}]). Gives back
## whole lines with their indent, best first.
func lines(text: String, at: int, typed_line: String, facts: Dictionary) -> Array:
	var all := text.split("\n")
	var typed := typed_line.strip_edges(true, false)
	var deep := typed_line.length() - typed.length()
	var c := look(all, at, facts)  # [score, line]
	var out := []
	if deep == 0 and typed_line == typed and c.fn == "":
		top_level(out, typed, c)
	elif deep > 0:
		inside(out, typed, deep, c)
	var seen := {}
	var best := []
	out.sort_custom(func(a, b): return a[0] > b[0])
	for x in out:
		var s: String = x[1]
		var body := s.strip_edges(true, false)
		if (
			seen.has(body)
			or not body.begins_with(typed)
			or body == typed
			or (typed == "" and x[0] < 50)
		):
			continue
		# It is in this function already.
		if deep > 0 and body in c.body:
			continue
		seen[body] = true
		best.append(s)
	return best


func look(all: PackedStringArray, at: int, facts: Dictionary) -> Dictionary:
	var c := {
		"fn": "",
		"head": "",
		"args": [],
		"body": [],
		"above": "",
		"above_deep": 0,
		"vars": [],
		"funcs": [],
		"base": String(facts.get("base", "Node")),
		"actions": facts.get("actions", []),
		"nodes": facts.get("nodes", []),
		"all": all
	}
	var start := -1
	for i in range(mini(at, all.size()) - 1, -1, -1):
		var l := all[i]
		if l.strip_edges() == "" or l.strip_edges().begins_with("#"):
			continue
		if c.above == "":
			c.above = l.strip_edges()
			c.above_deep = l.length() - l.strip_edges(true, false).length()
		if not l[0] in [" ", "\t"]:
			if l.begins_with("func ") or l.begins_with("static func "):
				start = i
				c.head = l.strip_edges()
				c.fn = l.get_slice("func ", 1).get_slice("(", 0).strip_edges()
				var argument_name := func(a):
					return a.get_slice(":", 0).get_slice("=", 0).strip_edges()
				c.args = Array(l.get_slice("(", 1).get_slice(")", 0).split(",")).map(argument_name)
			break
	for i in all.size():
		var l := all[i]
		if i == at:
			continue
		if l.begins_with("func "):
			c.funcs.append(l.substr(5).get_slice("(", 0))
		var bare := l.trim_prefix("@export ").trim_prefix("@onready ")
		if bare.begins_with("var "):
			c.vars.append(
				word.search(bare.substr(4)).get_string() if word.search(bare.substr(4)) else ""
			)
	if start >= 0:
		for i in range(start + 1, all.size()):
			if all[i] != "" and not all[i][0] in [" ", "\t", "#"]:
				break
			if i != at:
				c.body.append(all[i].strip_edges())
	c.d3 = ClassDB.is_parent_class(c.base, "Node3D")
	c.d2 = ClassDB.is_parent_class(c.base, "Node2D")
	c.walks = c.base in ["CharacterBody3D", "CharacterBody2D"]
	c.V = "Vector2" if c.d2 else "Vector3"
	return c


## The person's own variable for it, or a plain number.
func have(c: Dictionary, names: Array, else_: String) -> String:
	for n in names:
		if n in c.vars:
			return n
	for v: String in c.vars:
		for n in names:
			if n in v:
				return v
	return else_


func action(c: Dictionary, names: Array, else_: String) -> String:
	for n in names:
		for a: String in c.actions:
			if n in a.to_lower():
				return a
	return else_


func stick(c: Dictionary) -> String:
	return (
		'Input.get_vector("%s", "%s", "%s", "%s")'
		% [
			action(c, ["left"], "ui_left"),
			action(c, ["right"], "ui_right"),
			action(c, ["forward", "up"], "ui_up"),
			action(c, ["back", "down"], "ui_down")
		]
	)


func start_value(name: String, c: Dictionary) -> String:
	if "speed" in name:
		return "300.0" if c.d2 else "5.0"
	if "jump" in name:
		return "-400.0" if c.d2 else "9.0"
	if "gravity" in name:
		return "980.0" if c.d2 else "22.0"
	for p in ["is_", "has_", "was_"]:
		if name.begins_with(p):
			return "false"
	if name.begins_with("can_"):
		return "true"
	for k: String in START:
		if name == k or name.ends_with("_" + k):
			return START[k].replace("$V", c.V)
	return ""


func top_level(out: Array, typed: String, c: Dictionary) -> void:
	for how in ["@export var ", "var "]:
		if typed.begins_with(how):
			var name := typed.substr(how.length()).strip_edges()
			if name.is_valid_identifier() and start_value(name, c) != "":
				out.append([95, how + name + " = " + start_value(name, c)])
	if c.walks:
		if have(c, ["speed"], "") == "":
			out.append(
				[
					70 if c.above.begins_with("extends") else 40,
					"@export var speed = " + start_value("speed", c)
				]
			)
		elif have(c, ["jump"], "") == "":
			out.append(
				[
					65 if "speed" in c.above else 40,
					"@export var jump_power = " + start_value("jump_power", c)
				]
			)
	var want := (
		["_physics_process(delta)", "_ready()"] if c.walks else ["_ready()", "_process(delta)"]
	)
	if c.base in ["Area3D", "Area2D"]:
		want.push_front("_on_body_entered(body)")
	if "BaseButton" in [c.base, ClassDB.get_parent_class(c.base)]:
		want.push_front("_on_pressed()")
	if "Timer" == c.base:
		want.push_front("_on_timeout()")
	if "health" in " ".join(c.vars):
		want.append("take_damage(amount)")
	want.append_array(["_input(event)", "_process(delta)"])
	# Nothing left to set up: on to what it does.
	var ready: bool = c.above.begins_with("var ") or c.above.begins_with("@") or c.above_deep > 0
	var first := true
	for i in want.size():
		if want[i].get_slice("(", 0) in c.funcs:
			continue
		out.append(
			[58 if ready and first and c.funcs.is_empty() else 45 - i, "func " + want[i] + ":"]
		)
		first = false


func inside(out: Array, typed: String, deep: int, c: Dictionary) -> void:
	var up: String = c.above
	var opens := up.ends_with(":")
	var here := "\t".repeat(deep)
	var base := "\t".repeat(maxi(1, deep))
	var body := "\n".join(c.body)
	var speed := have(c, ["speed"], "300.0" if c.d2 else "5.0")
	var jump := have(c, ["jump"], "-400.0" if c.d2 else "9.0")
	var pull := have(c, ["gravity"], "980.0" if c.d2 else "22.0")
	var health := have(c, ["health", "lives", "hp"], "")
	var space := action(c, ["jump"], "ui_accept")
	var physics: bool = c.walks and c.fn == "_physics_process"
	var add := func(score: int, s: String, back := 0) -> void:
		out.append([score, "\t".repeat(maxi(1, deep - back)) + s])
	# What you wrote yourself after the same line.
	for s: String in follows.get(up, {}):
		if fits(s, c):
			add.call(75 + mini(follows[up][s], 5), s)
	if typed.length() > 1:
		for s: String in known:
			if s.begins_with(typed) and fits(s, c):
				add.call(55 + mini(known[s], 10), s)
	# What games do.
	if physics:
		if up == c.head:
			add.call(90, "if not is_on_floor():")
		var fall := "velocity.y %s %s * delta" % ["+=" if c.d2 else "-=", pull]
		var push := "velocity.y = " + jump
		var press := 'if Input.is_action_just_pressed("%s") and is_on_floor():' % space
		if opens and "not is_on_floor()" in up:
			add.call(96, fall)
		if (
			up.begins_with("velocity.y ")
			and not up.begins_with("velocity.y = ")
			and not "is_action_just_pressed" in body
		):
			add.call(90, press, 1 if deep > 1 else 0)
		if opens and "is_action_just_pressed" in up and ("jump" in up or space in up):
			add.call(96, push)
		if up.begins_with("velocity.y = ") and not "get_vector" in body:
			add.call(90, "var stick = " + stick(c), 1 if deep > 1 else 0)
		add.call(40, "var stick = " + stick(c))
		add.call(42, press)
		add.call(41, "if not is_on_floor():")
		if "Input.get_vector" in up and up.begins_with("var "):
			var n := up.substr(4).get_slice(" ", 0).get_slice(":", 0)
			if c.d3:
				add.call(94, "var move = Vector3(%s.x, 0, %s.y)" % [n, n])
			else:
				add.call(94, "velocity.x = %s.x * %s" % [n, speed])
		if up.begins_with("var ") and "= Vector3(" in up:
			var n := up.substr(4).get_slice(" ", 0)
			add.call(94, "velocity.x = %s.x * %s" % [n, speed])
		if c.d3 and up.begins_with("velocity.x = ") and ".x" in up.substr(12):
			add.call(97, "velocity.z = " + up.substr(13).replace(".x", ".z"))
		if (
			(up.begins_with("velocity.z =") or (c.d2 and up.begins_with("velocity.x =")))
			and not "move_and_slide" in body
		):
			add.call(95, "move_and_slide()", 1 if deep > 1 else 0)
		if "velocity" in body and not "move_and_slide" in body:
			add.call(48, "move_and_slide()")
	if c.fn == "_process" or (c.fn == "_physics_process" and not c.walks):
		if c.d3:
			add.call(
				60 if up == c.head else 30,
				"rotate_y(%s * delta)" % have(c, ["turn", "spin", "speed"], "1.0")
			)
			add.call(35, "position.y += %s * delta" % have(c, ["speed"], "1.0"))
		if c.d2:
			add.call(
				60 if up == c.head else 30, "position.x += %s * delta" % have(c, ["speed"], "100.0")
			)
			add.call(35, "rotation += delta")
	if c.fn == "_ready":
		for f: String in c.funcs:
			if f.begins_with("_on_") and ClassDB.class_has_signal(c.base, f.substr(4)):
				add.call(88, "%s.connect(%s)" % [f.substr(4), f])
		for n in c.nodes:
			if n.get("anims", []):
				add.call(62, '%s.play("%s")' % [n.path, n.anims[0]])
	for who in ["body", "area"]:
		if who in c.args:
			var kind := "CharacterBody2D" if c.d2 else "CharacterBody3D"
			if who == "body":
				add.call(85 if up == c.head else 40, "if body is %s:" % kind)
			add.call(39, 'if %s.is_in_group("player"):' % who)
			if opens and (who + " is " in up or who + ".is_in_group" in up):
				add.call(85, "queue_free()")
	if "amount" in c.args and health != "" and up == c.head:
		add.call(90, health + " -= amount")
	if health != "" and up.begins_with(health + " -= "):
		add.call(94, "if %s <= 0:" % health)
	if opens and health != "" and health + " <= 0" in up:
		add.call(92, "queue_free()")
	if "event" in c.args:
		add.call(70 if up == c.head else 38, 'if event.is_action_pressed("%s"):' % space)
		add.call(36, "if event is InputEventScreenTouch and event.pressed:")
	if up.begins_with("var ") and "create_tween()" in up:
		add.call(
			92,
			(
				up.substr(4).get_slice(" ", 0)
				+ (
					'.tween_property(self, "%s", %s, 0.5)'
					% [
						"position" if c.d3 or c.d2 else "modulate",
						(
							"position + " + c.V + (".UP" if c.d3 else "(0, -50)")
							if c.d3 or c.d2
							else "Color.WHITE"
						)
					]
				)
			)
		)
	# Good to have once you start typing.
	add.call(20, "var tween = create_tween()")
	add.call(21, "await get_tree().create_timer(1.0).timeout")
	add.call(22, "for i in 10:")
	add.call(21, "for child in get_children():")
	add.call(15, "queue_free()")
	add.call(10, "get_tree().reload_current_scene()")
	add.call(24, 'if Input.is_action_just_pressed("%s"):' % space)
	add.call(23, 'if Input.is_action_pressed("%s"):' % space)
	if typed.begins_with("var "):
		var name := typed.substr(4).strip_edges()
		if name.is_valid_identifier() and start_value(name, c) != "":
			add.call(50, "var " + name + " = " + start_value(name, c))
	if typed.begins_with("print"):
		var l := RegEx.create_from_string("^(?:var )?([a-z_]\\w*)(?:\\.\\w+)* [-+*/]?=").search(up)
		if l:
			add.call(52, "print(%s)" % l.get_string(1))


## A line from another script is only any good if its names exist here too. The real check comes
## later; this one is quick.
func fits(s: String, c: Dictionary) -> bool:
	if not c.has("names"):
		c.names = {}
		for l: String in c.all:
			for m in free_word.search_all(strings.sub(l, "", true)):
				c.names[m.get_string()] = true
	var mine := RegEx.create_from_string("^(?:var|for) (\\w+)").search(s)
	for m in free_word.search_all(strings.sub(s, "", true)):
		var w := m.get_string()
		if not (
			plain.has(w)
			or c.names.has(w)
			or (mine and mine.get_string(1) == w)
			or ClassDB.class_exists(w)
			or ClassDB.class_has_method(c.base, w)
			or ClassDB.class_has_signal(c.base, w)
			or w in ClassDB.class_get_property_list(c.base).map(func(p): return p.name)
		):
			return false
	var is_declared := func(b): return b.begins_with(s.get_slice("=", 0))
	return (
		not s.ends_with(",")
		and not s.ends_with("\\")
		and not s in ["else:", "return", "break", "continue", "pass"]
		and s.length() < 90
		and (not s.begins_with("var ") or not c.body.any(is_declared))
	)
