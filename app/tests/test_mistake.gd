@tool
extends "res://tests/test_files.gd"
## A game that hits a mistake: while starting, while running, and playing on.
## Run with --mistake, for iPad or iPhone Mode.


func run_ipad() -> void:
	await wait(20)
	var good := txt("res://scripts/coin.gd")
	for up in [true, false] if g.frame.phones else [false]:
		g.frame.upright = up
		g.frame.arrange()
		await wait(6)
		put(
			"res://scripts/coin.gd",
			"extends Area3D\n\nfunc _ready():\n\tvar a = null\n\tprint(a.nothing_like_this)\n"
		)
		g.play()
		await until(func(): return "hit a mistake" in words())
		ok(
			"a mistake while starting is told",
			(
				"hit a mistake" in words()
				and "line 5" in words()
				and "nothing_like_this" in words()
				and not g.in_game
			),
			words()
		)
		await shot("mistake_%s" % up)
		var c: Node3D = g.root().get_node("Crate 3")
		g.set_prop("Move", c, {"position": Vector3(2.75, 0, 1)})
		await b_in("Show me the line")
		await wait(10)
		ok(
			"leads to the line",
			(
				g.code.visible
				and g.code.code.get_caret_line() == 4
				and g.code.pause.visible
				and EditorInterface.is_playing_scene()
			),
			[g.code.visible, g.code.code.get_caret_line()]
		)
		await shot("mistake_line_%s" % up)
		g.code.leave()
		g.save()
		await settle()
		ok("the level can be saved", "2.75" in txt("res://island.tscn"))
		g.open_script("res://scripts/coin.gd")
		await wait(4)
		g.code.code.set_caret_line(4)
		g.code.code.select(4, 0, 4, g.code.code.get_line(4).length())
		g.code.code.insert_text_at_caret('\tprint("fixed")')
		await wait(3)
		g.code.play_now()
		await until(func(): return g.live.linked or words() != "")
		ok(
			"a fix made here is what plays",
			"fixed" in txt("res://scripts/coin.gd") and words() == "" and g.live.linked,
			[txt("res://scripts/coin.gd"), words()]
		)
		EditorInterface.stop_playing_scene()
		await pause(.6)
		put(
			"res://scripts/coin.gd",
			'extends Area3D\n\nfunc _ready():\n\tif name.ends_with("3"):\n\t\tvar a = null\n\t\ta.go()\n'
		)
		g.play()
		await until(func(): return "hit a mistake" in words())
		await b_in("Keep playing")
		await until(func(): return g.live.linked or "hit a mistake" in words())
		await pause(1.0)
		ok(
			"playing goes on",
			(
				EditorInterface.is_playing_scene()
				and g.in_game
				and g.live.linked
				and not g.sheet.visible
			),
			[g.in_game, g.live.linked, words()]
		)
		g.show_game(false)
		EditorInterface.stop_playing_scene()
		await pause(.6)
		put("res://scripts/coin.gd", "extends Area3D\n\nfunc _ready(:\n")
		g.play()
		await until(func(): return "hit a mistake" in words())
		ok("a script that can't be read is told too", "hit a mistake" in words(), words())
		await shot("mistake_read_%s" % up)
		await b_in("Stop the game")
		await pause(.5)
		ok("and the game stops", not EditorInterface.is_playing_scene())
		put("res://scripts/coin.gd", good)
		g.play()
		await until(func(): return g.live.linked)
		ok("a good game plays as before", g.in_game and g.live.linked and not g.sheet.visible)
		EditorInterface.stop_playing_scene()
		await pause(.6)
	# a mesh taken away comes back with its colors
	var keep := func(x): return x.get_surface_override_material(0) != null
	var m: MeshInstance3D = (
		g.root().find_children("*", "MeshInstance3D", true, false).filter(keep)[0]
	)
	var was := m.get_surface_override_material(0)
	g.set_prop("Shape", m, {"mesh": null})
	g.undo()
	await wait(3)
	ok(
		"undo brings its color back",
		m.get_surface_override_material(0) == was,
		m.get_surface_override_material_count()
	)
	g.set_prop("Shape", m, {"mesh": null})
	g.select(m)
	await wait(3)
	g.settings.node = m
	g.settings.change(["surface_material_override/0", "Made of", "res", "material"], null)
	ok("no color without a shape", m.get_surface_override_material(0) == was)
	g.undo()
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func put(f: String, t: String) -> void:
	var s := FileAccess.open(f, FileAccess.WRITE)
	s.store_string(t)
	s.close()
	var r: GDScript = load(f)
	r.source_code = t


func words() -> String:
	return (
		" / ".join(g.sheet.find_children("*", "Label", true, false).map(func(l): return l.text))
		if g.sheet.visible
		else ""
	)


func until(what: Callable) -> void:
	for i in 60:
		if what.call():
			return
		await pause(.2)


func pause(s: float) -> void:
	await g.get_tree().create_timer(s).timeout
