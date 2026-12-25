@tool
extends "res://tools/test_files.gd"
# Smart predictions in the script editor. Run with --gopad-ipad --predict.

var ed: CodeEdit
var p: Control
var slow := 0
var spent := 0
var asked := 0


# Puts text in with the cursor at |, asks, and gives back what the row shows.
func ask(t: String) -> Array:
	var c := t.find("|")
	var head := t.left(c)
	ed.text = t.replace("|", "")
	ed.set_caret_line(head.count("\n"))
	ed.set_caret_column(c - head.rfind("\n") - 1)
	var t0 := Time.get_ticks_usec()
	p.ask()
	t0 = Time.get_ticks_usec() - t0
	slow = maxi(slow, t0)
	spent += t0
	asked += 1
	return p.names.map(func(x): return x.show)


func first(what: String, t: String, want: String) -> void:
	var got := ask(t)
	ok(what, got.size() > 0 and got[0] == want, got.slice(0, 5))


func among(what: String, t: String, want: String, places := 4) -> void:
	var got := ask(t)
	ok(what, want in got.slice(0, places), got.slice(0, 8))


func here() -> String:
	return ed.text.substr(0, ed.text.length())


func run_ipad() -> void:
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	g.open_script("res://scripts/player.gd")
	await wait(10)
	g.code.show_blocks(false)
	await wait(4)
	ed = g.code.code
	p = g.code.predict
	var real := ed.text
	var tabs := EditorInterface.get_script_editor().get_open_scripts().size()
	await click(px(ed.global_position + Vector2(330, 95)))
	await g.get_tree().create_timer(.4).timeout
	ok(
		"ready when the keyboard opens",
		g.code.typing and p.on and is_instance_valid(p.other),
		[g.code.typing, p.on, g.code.sliding, ed.has_focus(), ed.focus_mode]
	)
	var B := "extends CharacterBody3D\n\nvar speed = 5.0\nvar jump_power = 9.0\n\nfunc _physics_process(delta):\n"
	# Names
	first("a method", B + "\tmove_an|", "move_and_slide()")
	first("first letters find it", B + "\tmas|", "move_and_slide()")
	first("your own variable", B + "\tvar a = jum|", "jump_power")
	among("after a dot", B + "\tvelocity.|", "y")
	among("inside a string", B + '\tif Input.is_action_pressed("ju|")', '"jump"', 1)
	among("the input actions", B + "\tif Input.is_action_pressed(|)", '"jump"', 6)
	first("a node", B + "\t$Bo|", "$Body")
	among("what a node can do", B + "\t$View/Camera.look|", "look_at()", 2)
	among("through a variable", B + "\tvar c = $View/Camera\n\tc.fo|", "fov", 2)
	among("types", "extends Node\nvar a: Vec|", "Vector3", 3)
	among("annotations", "extends Node\n@exp|", "export", 2)
	first("functions to fill in", "extends Node\n\nfunc _pro|", "func _process(delta):")
	among(
		"an argument's kind",
		"extends Area3D\n\nfunc _on_body_entered(body):\n\tbody.global_po|",
		"global_position",
		2
	)
	ok("quiet in comments", ask(B + "\t# move_an|").is_empty())
	ok("quiet in plain text", ask(B + '\tprint("move_an|")').is_empty())
	ok("quiet after a number", ask(B + "\tvar a = 12|").is_empty())
	# Whole lines
	first("falling", B + "\tif not is_on_floor():\n\t\t|", "velocity.y -= 22.0 * delta")
	first(
		"then jumping",
		B + "\tif not is_on_floor():\n\t\tvelocity.y -= 22.0 * delta\n\t\t|",
		'if Input.is_action_just_pressed("jump") and is_on_floor():'
	)
	first(
		"the jump",
		B + '\tif Input.is_action_just_pressed("jump") and is_on_floor():\n\t\t|',
		"velocity.y = jump_power"
	)
	first(
		"sideways too",
		B + "\tvar move = Vector3.ZERO\n\tvelocity.x = move.x * speed\n\t|",
		"velocity.z = move.z * speed"
	)
	first(
		"don't forget to move",
		(
			B
			+ "\tvar move = Vector3.ZERO\n\tvelocity.x = move.x * speed\n\tvelocity.z = move.z * speed\n\t|"
		),
		"move_and_slide()"
	)
	first("a starting value", "extends Node\n\nvar health|", "var health = 3")
	first(
		"damage",
		"extends Node\n\nvar health = 3\n\nfunc take_damage(amount):\n\t|",
		"health -= amount"
	)
	first(
		"and dying",
		"extends Node\n\nvar health = 3\n\nfunc take_damage(amount):\n\thealth -= amount\n\t|",
		"if health <= 0:"
	)
	first(
		"a signal",
		"extends Area3D\n\nfunc _ready():\n\t|\n\nfunc _on_body_entered(body):\n\tpass",
		"body_entered.connect(_on_body_entered)"
	)
	first(
		"your own habits",
		"extends Node\n\nvar a = 1\n\nfunc one():\n\ta += 1\n\tprint(a, 5)\n\nfunc two():\n\ta += 1\n\t|",
		"print(a, 5)"
	)
	var broken := ask(
		"extends Node\n\nfunc one():\n\tvar q = 1\n\tprint(q, 5)\n\nfunc two():\n\tpri|"
	)
	var far := ask(B + "\t$|")
	var matches := func(x): return "Bounce" in x or "AnimationPlayer" in x
	ok("no nodes from other scenes", not far.any(matches), far.slice(0, 6))
	ok("never a line that can't work", not "print(q, 5)" in broken, broken)
	ok("works with a class name", "move_and_slide()" in ask("class_name Hero\n" + B + "\tmove_an|"))
	# Write a whole player by only taking guesses
	ed.text = "extends CharacterBody3D\n"
	ed.set_caret_line(1)
	ed.set_caret_column(0)
	var n := 0
	for i in 14:
		p.ask()
		if p.names.is_empty() or not p.names[0].has("line"):
			break
		p.take(p.names[0])
		n += 1
		if not ed.get_line(ed.get_caret_line()).begins_with("\t"):
			ed.insert_text_at_caret("\n")
	say("WROTE\n" + ed.text)
	ok("a player from guesses alone", n >= 8 and "move_and_slide()" in ed.text, n)
	g.code.check()
	ok("and it works", g.code.bad < 0, g.code.status.text)
	# Tapping and Tab
	ed.text = B + "\t"
	ed.set_caret_line(6)
	ed.set_caret_column(1)
	ed.clear_undo_history()
	await wait(2)
	for k in "mov":
		await tap(find(k, g.frame.keyboard))
	await wait(3)
	ok(
		"the row follows typing",
		p.names.size() > 0 and p.names[0].show == "move_and_slide()",
		p.names.map(func(x): return x.show)
	)
	await shot("pr_names")
	await tap(p.chips.get_child(0))
	ok("tap fills it in", ed.get_line(6) == "\tmove_and_slide()", ed.get_line(6))
	ed.undo()
	ok("one undo takes it back", ed.get_line(6) == "\tmov", ed.get_line(6))
	ed.set_caret_line(6)
	ed.set_caret_column(4)
	await wait(3)
	await tap(find("Tab", g.code.keys))
	ok("Tab takes the gray one", ed.get_line(6) == "\tmove_and_slide()", ed.get_line(6))
	ed.text = B + "\t"
	ed.set_caret_line(6)
	ed.set_caret_column(1)
	await wait(3)
	await shot("pr_line")
	ok("a line is offered on an empty line", p.best.has("line"), p.best)
	ed.text = B + "\t$View/Camera.look_"
	ed.set_caret_line(6)
	ed.set_caret_column(19)
	await wait(3)
	p.take(p.names.filter(func(x): return x.show == "look_at()")[0])
	ok(
		"cursor waits inside the brackets",
		ed.get_line(6) == "\t$View/Camera.look_at()" and ed.get_caret_column() == 22,
		[ed.get_line(6), ed.get_caret_column()]
	)
	for k in "speed":
		await tap(find(k, g.frame.keyboard))
	ok("ignoring it is free", "look_at(speed" in ed.get_line(6), ed.get_line(6))
	g.frame.index = 5
	g.frame.upright = true
	g.frame.arrange()
	await wait(8)
	ed.text = B + "\tif is"
	ed.set_caret_line(6)
	ed.set_caret_column(6)
	await wait(4)
	await shot("pr_mini")
	ok(
		"row fits a small iPad",
		p.row.get_global_rect().end.x <= g.size.x + 1 and p.row.get_global_rect().end.y <= g.size.y
	)
	say("slowest guess %.1f ms, usually %.1f" % [slow / 1000.0, spent / 1000.0 / asked])
	ok("fast enough to type", spent / asked < 30000, spent / asked)
	ed.text = real
	g.code.dirty = false
	g.code.close_keyboard()
	await wait(4)
	ok(
		"Godot's own editor is left as it was",
		(
			not p.on
			and EditorInterface.get_script_editor().get_open_scripts().size() == tabs
			and EditorInterface.get_script_editor().get_unsaved_files().is_empty()
		)
	)
	ok("script unchanged", FileAccess.get_file_as_string("res://scripts/player.gd") == real)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
