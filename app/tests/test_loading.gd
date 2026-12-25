@tool
extends "res://tests/test_gopad.gd"
## Loading screens, and changing project the way an iPad has to.
## Run with --gopad-ipad --loading.


func pause(s: float) -> void:
	await g.get_tree().create_timer(s).timeout


func bars() -> Array:
	var keep := func(c): return c.get_script() == g.Loading and not c.is_queued_for_deletion()
	return g.get_children().filter(keep)


var seen := []


# note every loading screen on the way
func watch(what: Callable, s := 20.0) -> void:
	seen = []
	var end := Time.get_ticks_msec() + s * 1000
	while not what.call() and Time.get_ticks_msec() < end:
		for b in bars():
			seen.append([b.title.text, b.part])
			if seen.size() == 3:
				await shot("lo_%s" % b.title.text.left(4).to_lower())
		await wait(1)


func run_ipad() -> void:
	await wait(20)
	var big := "res://big.tscn"
	var rs := RandomNumberGenerator.new()
	var s := Node2D.new()
	s.name = "Big"
	DirAccess.make_dir_absolute("res://big")
	for i in 14:
		var im := Image.create_empty(2048, 2048, true, Image.FORMAT_RGBA8)
		im.fill(Color(i / 14.0, .5, .3))
		var f := "res://big/%d.res" % i
		var t := ImageTexture.create_from_image(im)
		ResourceSaver.save(t, f)
		var n := Sprite2D.new()
		n.name = "S%d" % i
		n.texture = load(f)
		n.texture.take_over_path(f)
		s.add_child(n)
		n.owner = s
	var p := PackedScene.new()
	p.pack(s)
	ResourceSaver.save(p, big)
	s.free()
	p = null
	await wait(4)
	var had: String = g.root().scene_file_path
	g.open_scene(big)
	await watch(func(): return g.root() and g.root().scene_file_path == big)
	await wait(6)
	var matches := func(x): return x[0] == "Opening Big" and x[1] > 0 and x[1] < 1
	ok(
		"a big level shows a bar on the way",
		seen.size() > 0 and seen.any(matches),
		seen.slice(0, 6)
	)
	ok(
		"it opens, and the screen goes",
		g.root().get_child_count() == 14 and bars().is_empty(),
		bars()
	)
	g.open_scene(had)
	await watch(func(): return g.root() and g.root().scene_file_path == had)
	await wait(6)
	var matches_2 := func(x): return x[0].begins_with("Opening")
	ok("a known one needs none", not seen.any(matches_2) and bars().is_empty(), seen)
	for i in 30:
		var im := Image.create_empty(1500, 1500, false, Image.FORMAT_RGBA8)
		im.fill(Color(i / 30.0, .2, .8))
		im.save_png("res://big/pic%d.png" % i)
	EditorInterface.get_resource_filesystem().scan()
	var callback := func():
		return ResourceLoader.exists("res://big/pic29.png") and not g.godot_bar.visible
	await watch(callback)
	await wait(4)
	var matches_3 := func(x): return x[0] == "Getting files ready" and x[1] > 0
	ok("importing shows how far it is", seen.any(matches_3), seen.slice(0, 6))
	ok("and goes away", bars().is_empty())
	# changing project on an iPad
	g.Ops.on_device = true
	var kit: String = g.ProjectStore.master()
	OS.set_environment("GOPAD_NEW", "")
	var to: String = kit
	g.next_page(to)
	await wait(6)
	var box: Control = g.sheet.get_child(0).get_child(0)
	ok(
		"says that it closes",
		on_screen(box) and find("Close GoPad", box) != null,
		box.get_global_rect()
	)
	await shot("lo_next")
	g.sheet.hide()
	g.Ops.on_device = false
	ok("GoPad says it is ready", OS.get_environment("GOPAD_READY") == "1")
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func on_screen(c: Control) -> bool:
	return Rect2(Vector2.ZERO, g.size).encloses(c.get_global_rect())
