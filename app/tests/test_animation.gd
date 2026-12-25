@tool
extends "res://tests/test_files.gd"
## Animating things.
## Run with --gopad-ipad --animation.


func ed() -> Control:
	return g.editor


# where a moment is on the timeline
func on_line(t: float, row := -1) -> Vector2:
	var l: Control = ed().line
	return l.global_position + Vector2(l.x(t), l.row_y(row) + 23 if row >= 0 else 18)


func scrub(a: float, b: float) -> void:
	await drag(px(on_line(a)), px(on_line(b)))
	await wait(3)


func b_ed(text: String) -> void:
	var b := find(text, ed())
	if b == null:
		var convert := func(x): return x.text + "/" + x.tooltip_text
		ok(
			"editor button " + text,
			false,
			ed().find_children("*", "Button", true, false).map(convert)
		)
		return
	await tap(b)
	await wait(4)


func tip_b(text: String) -> void:
	for b in ed().find_children("*", "Button", true, false):
		if b.tooltip_text == text and b.is_visible_in_tree():
			await tap(b)
			await wait(4)
			return
	ok("editor button " + text, false)


func an() -> Animation:
	return ed().anim()


func move_it(c: Node, d: Vector2) -> void:
	var p: Vector2 = at(c) if c is Node3D else g.viewport_2d.rect_of(c).get_center()
	await drag(px(p), px(p + d))
	await wait(5)


func open_it(p: Node) -> void:
	ok("closed before opening", ed() == null)
	g.select(p)
	await wait(4)
	await tap(find("Animate", g.bar))
	await wait(8)


func run_ipad() -> void:
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	var r: Node = g.root()
	var c: Node3D = r.get_node("Crate 3")
	var was := c.transform
	g.add_node("AnimationPlayer", r)
	await wait(5)
	var p: AnimationPlayer = g.sel
	ok("player added", p is AnimationPlayer)
	await tap(find("Animate", g.bar))
	await wait(8)
	ok("opens empty", ed() != null and find("spin", ed()) != null)
	await shot("a_empty")
	await b_ed("move")
	ok("first animation", p.has_animation("move") and ed().recording and ed().cur == "move")
	await shot("a_first")
	# Record: marker, then move
	await scrub(0, 1.0)
	ok("marker moves", is_equal_approx(ed().time, 1.0), ed().time)
	var n0: int = g.hist().get_history_count()
	await move_it(c, Vector2(150, 50))
	var there := c.position
	ok(
		"moving adds a key",
		(
			an().get_track_count() == 1
			and str(an().track_get_path(0)) == "Crate 3:position"
			and an().track_get_key_count(0) == 2
		),
		[an().get_track_count()]
	)
	ok("one undo step", g.hist().get_history_count() == n0 + 1, [n0, g.hist().get_history_count()])
	ok("starts where it was", an().track_get_key_value(0, 0).is_equal_approx(was.origin))
	ok(
		"ends where it went",
		there != was.origin and an().track_get_key_value(0, 1).is_equal_approx(there),
		there
	)
	await shot("a_recorded")
	await scrub(1.0, .5)
	ok("half way", c.position.distance_to((was.origin + there) / 2) < .05, c.position)
	await shot("a_half")
	# Saving keeps the level's own place
	g.save()
	await wait(4)
	var f := FileAccess.get_file_as_string(r.scene_file_path)
	var s: Node = load_fresh(r.scene_file_path)
	ok(
		"save keeps the level's own place",
		s.get_node("Crate 3").transform.is_equal_approx(was),
		s.get_node("Crate 3").position
	)
	ok("animation is saved", s.get_node("AnimationPlayer").has_animation("move"))
	s.free()
	ok("nothing extra saved", not "anim_watch" in f)
	ok("preview is back after saving", c.position.distance_to((was.origin + there) / 2) < .05)
	g.undo()
	await wait(4)
	ok(
		"undo takes the key back",
		an().get_track_count() == 0 and c.transform.is_equal_approx(was),
		c.position
	)
	g.redo()
	await wait(4)
	ok("redo", an().get_track_count() == 1)
	# Dots
	await click(px(on_line(1.0, 0)))
	await wait(4)
	ok(
		"tap picks a dot",
		(
			is_equal_approx(ed().key.get("t", -1), 1.0)
			and is_equal_approx(ed().time, 1.0)
			and g.sel == c
		),
		ed().key
	)
	await shot("a_key")
	await b_ed("Straight")
	ok("easing", an().track_get_key_transition(0, 1) == 1.0)
	await b_ed("Jump")
	ok("jump", an().track_get_key_transition(0, 1) > 1000)
	await drag(px(on_line(1.0, 0)), px(on_line(.6, 0)))
	await wait(4)
	ok(
		"drag moves a dot",
		is_equal_approx(an().track_get_key_time(0, 1), .6),
		an().track_get_key_time(0, 1)
	)
	g.undo()
	await wait(3)
	ok("undo dot", is_equal_approx(an().track_get_key_time(0, 1), 1.0))
	await b_ed("Recording")
	ok("record off", not ed().recording)
	await click(px(on_line(1.0, 0)))
	await wait(4)
	await move_it(c, Vector2(-60, 20))
	ok(
		"moving a picked dot changes it",
		(
			an().track_get_key_count(0) == 2
			and not an().track_get_key_value(0, 1).is_equal_approx(there)
		),
		an().track_get_key_value(0, 1)
	)
	await tip_b("Copy key")
	await scrub(1.0, .3)
	await b_ed("Paste")
	ok("paste", an().track_get_key_count(0) == 3)
	await tip_b("Delete key")
	ok("delete key", an().track_get_key_count(0) == 2)
	# Turning while only the place is animated changes the level, not the preview
	await scrub(.3, .5)
	g.set_prop("Turn", c, {"rotation": Vector3(0, 1, 0)})
	await wait(4)
	ok(
		"other changes stay in the level",
		an().get_track_count() == 1 and is_equal_approx(c.rotation.y, 1)
	)
	g.undo()
	await wait(3)
	# Add key sheet
	await scrub(.5, 0)
	g.select(c)
	await wait(3)
	await b_ed("Add key")
	await wait(4)
	await shot("a_addkey")
	await b_in("Color")
	await wait(4)
	ok(
		"color key",
		an().get_track_count() == 2 and str(an().track_get_path(1)).ends_with(":albedo_color"),
		an().track_get_path(an().get_track_count() - 1)
	)
	await scrub(0, 1.0)
	await b_ed("Record")
	await tap(find("Settings", ed()))
	await wait(8)
	await shot("a_settings")
	g.settings.paint(Color.BLUE)
	await wait(5)
	var mesh: MeshInstance3D = c.get_node("Main")
	ok(
		"Settings color becomes a key",
		(
			an().track_get_key_count(1) == 2
			and an().track_get_key_value(1, 1).is_equal_approx(Color.BLUE)
		),
		an().track_get_key_count(1)
	)
	ok("shows blue", mesh.get_active_material(0).albedo_color.is_equal_approx(Color.BLUE))
	g.settings.closed.emit()
	await wait(3)
	ok(
		"other crates keep their color",
		not r.get_node("Crate/Main").get_active_material(0).albedo_color.is_equal_approx(Color.BLUE)
	)
	await b_ed("Add key")
	await b_in("Hide")
	ok(
		"hide key",
		(
			an().get_track_count() == 3
			and an().value_track_get_update_mode(2) == Animation.UPDATE_DISCRETE
			and not c.visible
		)
	)
	await shot("a_hidden")
	await scrub(1.0, .5)
	ok("shown before", c.visible)
	await tip_b("Loop")
	ok("loop", an().loop_mode == Animation.LOOP_LINEAR, an().loop_mode)
	await scrub(.5, 0)
	await tip_b("Play")
	await g.get_tree().create_timer(.35).timeout
	await wait(1)
	ok("plays", ed().playing and ed().time > .1, ed().time)
	await tip_b("Stop")
	ok("stops", not ed().playing)
	await tip_b("Back to start")
	ok("back to start", ed().time == 0)
	# The page with animations
	await tap(ed().head.get_child(0))
	await wait(6)
	await shot("a_page")
	var matches := func(l): return l.text == '$AnimationPlayer.play("move")'
	ok("how to play", g.sheet.find_children("*", "Label", true, false).any(matches))
	var auto: CheckButton = g.sheet.find_children("*", "CheckButton", true, false)[0]
	g.sheet.get_child(0).get_child(0).body.ensure_control_visible(auto)
	await wait(3)
	await tap(auto)
	await wait(3)
	ok("play on start", p.autoplay == "move")
	await b_in("Rename")
	await shot("a_rename")
	await name_it("bob", "Rename")
	ok(
		"rename",
		(
			p.has_animation("bob")
			and not p.has_animation("move")
			and p.autoplay == "bob"
			and ed().cur == "bob"
		),
		[p.get_animation_list(), p.autoplay]
	)
	g.undo()
	await wait(3)
	ok(
		"undo rename",
		p.has_animation("move") and p.autoplay == "move" and ed().cur == "move",
		[p.get_animation_list(), p.autoplay]
	)
	g.redo()
	await wait(3)
	g.sheet.hide()
	var path0 := str(an().track_get_path(0))
	g.set_prop("Rename", c, {"name": "Box"})
	await wait(4)
	ok(
		"renaming an object keeps its animation",
		(
			str(an().track_get_path(0)) == "Box:position"
			and ed().pose.rows.all(func(r): return not r.missing)
		),
		an().track_get_path(0)
	)
	g.undo()
	await wait(4)
	ok(
		"undo renaming",
		c.name == "Crate 3" and str(an().track_get_path(0)) == path0,
		[c.name, an().track_get_path(0)]
	)
	await scrub(0, .8)
	await wait(3)
	await b_ed("Done")
	await wait(4)
	ok(
		"closing puts the level back",
		ed() == null and c.transform.is_equal_approx(was) and c.visible,
		c.position
	)
	await wait(4)
	g.save()
	await wait(3)
	s = load_fresh(r.scene_file_path)
	ok(
		"saved for real",
		(
			s.get_node("AnimationPlayer").autoplay == "bob"
			and s.get_node("Crate 3").transform.is_equal_approx(was)
		)
	)
	s.free()
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func load_fresh(f: String) -> Node:
	return ResourceLoader.load(f, "", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
