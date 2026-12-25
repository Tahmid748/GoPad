@tool
extends "res://tests/test_inside.gd"
## The game's own stick and Jump button, with real fingers while it plays.
## Run with --gopad-window=... --gopad-inside --gopad-touch --stick on GoPad's build of Godot.


func real(i: int, p: Vector2, down: bool) -> void:
	var x := InputEventScreenTouch.new()
	x.index = i
	x.position = p
	x.pressed = down
	g.get_tree().root.push_input(x)


func pull_real(i: int, a: Vector2, b: Vector2) -> void:
	var x := InputEventScreenDrag.new()
	x.index = i
	x.position = b
	x.relative = b - a
	g.get_tree().root.push_input(x)


func run(shell: Control) -> void:
	g = shell
	w = g.get_window()
	DirAccess.make_dir_recursive_absolute(OUT)
	FileAccess.open(OUT + "log.txt", FileAccess.WRITE).close()
	say("start")
	g.get_tree().create_timer(50).timeout.connect(
		func():
			say("TIMED OUT")
			g.get_tree().quit()
	)
	await wait(40)
	var i: Node = g.inside
	var root := g.get_tree().root
	g.play()
	await until(func(): return i.visible and g.get_tree().current_scene != null)
	await pause(1.0)
	var game: Node = g.get_tree().current_scene
	var area: Control = game.get_node("Screen/Touch controls")
	area.show()
	await wait(3)
	var st: Control = area.get_node("Stick")
	var j: Control = area.get_node("Jump")
	var p: Node3D = game.get_node("Player")
	var full := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	ok(
		"both on the screen",
		full.encloses(st.get_global_rect()) and full.encloses(j.get_global_rect()),
		[full, st.get_global_rect(), j.get_global_rect()]
	)
	await shot("st_rest")
	var x: Transform2D = root.get_final_transform()
	var a: Vector2 = x * st.get_global_rect().get_center()
	var b := a + Vector2(0, -90)
	var turn: float = p.get_node("View").rotation.y
	var from := p.global_position
	real(0, a, true)
	await wait(1)
	pull_real(0, a, b)
	await pause(.6)
	ok(
		"the stick walks",
		Input.get_action_strength("forward") > .5 and p.global_position.distance_to(from) > 1,
		[Input.get_action_strength("forward"), from, p.global_position]
	)
	ok(
		"without turning the camera",
		is_equal_approx(p.get_node("View").rotation.y, turn),
		[turn, p.get_node("View").rotation.y]
	)
	var y := p.global_position.y
	var q: Vector2 = x * j.get_global_rect().get_center()
	real(1, q, true)
	await pause(.2)
	ok(
		"jumping while walking",
		p.global_position.y > y + .4 and Input.get_action_strength("forward") > .5,
		[y, p.global_position.y]
	)
	await shot("st_both")
	real(1, q, false)
	real(0, b, false)
	await wait(3)
	ok(
		"both let go",
		not Input.is_action_pressed("forward") and not Input.is_action_pressed("jump")
	)
	var c: Vector2 = x * (full.size / 2)
	real(0, c, true)
	pull_real(0, c, c + Vector2(80, 0))
	await wait(3)
	ok(
		"a finger elsewhere looks around",
		p.get_node("View").rotation.y != turn or not DisplayServer.is_touchscreen_available(),
		[turn, p.get_node("View").rotation.y]
	)
	real(0, c, false)
	await i.stop()
	await wait(8)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
