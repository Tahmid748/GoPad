@tool
extends "res://tests/test_gopad.gd"
## Playing the game inside GoPad's own program, as on an iPad. Needs GoPad's build of Godot.
## Run with --gopad-window=... --gopad-inside --inside.

const SPY := 'extends Node3D\n\nstatic var starts := 0\nvar seen := 0.0\n\nfunc _ready():\n\tstarts += 1\n\tprint("hello ", starts, " ", Engine.is_editor_hint(), " ", get_tree().current_scene.name, " ", Boss.lives)\n\tprint("coins ", get_tree().get_nodes_in_group("spied").size())\n\t$"../Crate 3/Main".get_active_material(0).albedo_color = Color.BLACK\n\tpush_warning("careful")\n\tget_tree().paused = false\n\tEngine.time_scale = 1.0\n\nfunc _process(d):\n\tseen += d\n\nfunc oops():\n\tvar n = null\n\tn.hide()\n'


func pause(s: float) -> void:
	await g.get_tree().create_timer(s).timeout


func until(what: Callable, s := 8.0) -> void:
	var end := Time.get_ticks_msec() + s * 1000
	while not what.call() and Time.get_ticks_msec() < end:
		await wait(1)


func said() -> Array:
	return g.console.said.map(func(x): return x.text)


func run(shell: Control) -> void:
	g = shell
	w = g.get_window()
	DirAccess.make_dir_recursive_absolute(OUT)
	FileAccess.open(OUT + "log.txt", FileAccess.WRITE).close()
	say("start")
	g.get_tree().create_timer(55).timeout.connect(
		func():
			say("TIMED OUT")
			g.get_tree().quit()
	)
	await wait(40)
	var root := g.get_tree().root
	var i: Node = g.inside
	var r: Node = g.root()
	ok("engine can do it", i.can())
	put("res://boss.gd", 'extends Node\nvar lives := 7\nfunc _ready(): print("boss here")\n')
	put("res://spy.gd", SPY)
	ProjectSettings.set_setting("autoload/Boss", "*res://boss.gd")
	EditorInterface.get_resource_filesystem().scan()
	await pause(1.5)
	var s := Node3D.new()
	s.name = "Spy"
	r.add_child(s)
	s.owner = r
	s.add_to_group("spied", true)
	s.set_script(load("res://spy.gd"))
	r.get_node("Crate 3").set_script(null)
	await wait(3)
	var crate: Node3D = r.get_node("Crate 3")
	var col: Color = crate.get_node("Main").get_active_material(0).albedo_color
	var acts := InputMap.get_actions().size()
	var nodes := root.get_child_count()
	var tree := r.find_children("*", "", true, false).size()
	var was := r.scene_file_path
	var ch: int = g.hist().get_history_count()
	# stopped while still starting
	for early in ["at once", "just before it opens"]:
		if early == "at once":
			g.play()
			i.stop()
		else:
			var hit := func(n: Node):
				if n.name == "Helper":
					i.stop()
			g.get_tree().node_added.connect(hit)
			g.play()
			await until(func(): return i.ending)
			g.get_tree().node_added.disconnect(hit)
		await until(func(): return not i.on)
		await wait(10)
		ok(
			"stopped " + early,
			(
				not i.on
				and not i.visible
				and g.root() == r
				and r.is_inside_tree()
				and root.get_child_count() == nodes
				and g.is_visible_in_tree()
			),
			root.get_children()
		)
	for turn in 3:
		var t := "%d: " % turn
		g.play()
		await until(func(): return i.visible and g.get_tree().current_scene != null)
		ok(
			t + "starts",
			(
				i.visible
				and root.get_node_or_null(NodePath(r.name)) != null
				and not r.is_inside_tree()
			),
			root.get_children()
		)
		await pause(.6)
		var game: Node = g.get_tree().current_scene
		ok(t + "says hello, fresh each time", "hello 1 false %s 7" % r.name in said(), said())
		ok(t + "only its own nodes", "coins 1" in said())
		var matches := func(x): return x.kind == "warn" and x.file == "res://spy.gd"
		ok(t + "warning found", g.console.said.any(matches), g.console.said)
		await shot("in_%d" % turn)
		var p: Node3D = game.get_node("Player")
		ok(t + "runs", game.get_node("Spy").seen > .2)
		ok(t + "falls and stands", p.is_on_floor(), p.position)
		var x0 := p.global_position
		Input.action_press("forward")
		await pause(.5)
		Input.action_release("forward")
		ok(t + "walks", p.global_position.distance_to(x0) > .5, [x0, p.global_position])
		game.get_node("Spy").oops()
		await wait(4)
		var matches_2 := func(x):
			return x.kind == "bad" and x.file == "res://spy.gd" and x.line == 20
		ok(
			t + "a mistake leads to its line",
			g.console.said.any(matches_2),
			g.console.said.slice(-2)
		)
		g.console.ask.text = "Player.speed"
		g.open_console()
		g.console.send()
		await wait(8)
		ok(t + "looks things up", said()[-1].begins_with("Player.speed = "), said()[-1])
		ok(
			t + "console fits",
			Rect2(Vector2.ZERO, i.host.size).encloses(g.console.get_global_rect()),
			[i.host.size, g.console.get_global_rect()]
		)
		await shot("in_con_%d" % turn)
		if turn == 0:
			g.get_tree().reload_current_scene()
			await pause(.5)
			ok(
				"reloads",
				(
					g.get_tree().current_scene != null
					and g.get_tree().current_scene.name == r.name
					and "hello 2 false %s 7" % r.name in said()
				),
				said()
			)
		# the game may be scaled
		if turn < 2:
			await click(
				(
					root.get_final_transform().affine_inverse()
					* i.stop_b.get_global_rect().get_center()
				)
			)
		else:
			g.get_tree().quit()
		await until(func(): return not i.on)
		await wait(10)
		ok(
			t + "stops and tidies up",
			(
				root.get_child_count() == nodes
				and g.is_visible_in_tree()
				and not i.visible
				and Engine.is_editor_hint()
			),
			root.get_children()
		)
		ok(
			t + "level is back",
			(
				g.root() == r
				and r.is_inside_tree()
				and r.find_children("*", "", true, false).size() == tree
				and r.scene_file_path == was
			)
		)
		ok(
			t + "level untouched",
			g.root().get_node("Crate 3/Main").get_active_material(0).albedo_color.is_equal_approx(
				col
			),
			g.root().get_node("Crate 3/Main").get_active_material(0).albedo_color
		)
		ok(
			t + "controls back",
			InputMap.get_actions().size() == acts and InputMap.has_action("ui_text_submit")
		)
		ok(t + "undo history kept", g.hist().get_history_count() >= ch)
		await pause(.3)
		await shot("in_after_%d" % turn)
	var c := crate
	var from := c.position
	g.select(c)
	await wait(4)
	await drag(at(c), at(c) + Vector2(120, 40))
	ok("editing goes on", c.position != from)
	g.undo()
	await wait(3)
	ok("undo too", c.position.is_equal_approx(from))
	var flat := Node2D.new()
	flat.name = "Flat"
	var cam := Camera2D.new()
	cam.name = "Cam"
	cam.position = Vector2(300, 0)
	var pic := Sprite2D.new()
	pic.name = "Pic"
	pic.position = Vector2(300, 0)
	var tex := PlaceholderTexture2D.new()
	tex.size = Vector2(120, 120)
	pic.texture = tex
	var top := CanvasLayer.new()
	top.name = "Top"
	var push := Button.new()
	push.name = "Push"
	push.text = "A plain button"
	push.position = Vector2(60, 60)
	flat.add_child(cam)
	flat.add_child(pic)
	flat.add_child(top)
	top.add_child(push)
	for n in [cam, pic, top, push]:
		n.owner = flat
	var pk := PackedScene.new()
	pk.pack(flat)
	ResourceSaver.save(pk, "res://flat.tscn")
	flat.free()
	g.open_scene("res://flat.tscn")
	await wait(8)
	await shot("in_flat_edit")
	g.play()
	await until(func(): return i.visible and g.get_tree().current_scene != null)
	await pause(.4)
	ok(
		"a 2D level plays",
		(
			g.get_tree().current_scene.name == "Flat"
			and root.get_camera_2d() == g.get_tree().current_scene.get_node("Cam")
		)
	)
	await shot("in_flat")
	g.console.add("bad", "a mistake", "res://spy.gd", 5)
	g.go_to_line("res://spy.gd", 5)
	await until(func(): return not i.on)
	await wait(10)
	ok(
		"a line in the console stops the game and opens it",
		g.code.visible and g.code.path == "res://spy.gd" and g.code.code.get_caret_line() == 4
	)
	ok(
		"the screen is as it was",
		(
			root.canvas_transform == Transform2D()
			and root.content_scale_mode == Window.CONTENT_SCALE_MODE_DISABLED
		)
	)
	await shot("in_flat_after")
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func put(f: String, t: String) -> void:
	var x := FileAccess.open(f, FileAccess.WRITE)
	x.store_string(t)
	x.close()
