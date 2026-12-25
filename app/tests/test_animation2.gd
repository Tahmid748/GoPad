@tool
extends "res://tests/test_animation.gd"
# Animate, part two: animations made in desktop Godot, 2D and UI, functions, sounds, small and upright iPads, and the game. Run with --gopad-ipad --animation2.


func run_ipad() -> void:
	g.frame.index = 5
	g.frame.arrange()
	await wait(6)
	var r: Node = g.root()
	var c: Node3D = r.get_node("Crate 3")
	var was := c.transform
	var l: Label = r.get_node("Screen/Coin counter")
	var l_was := [l.offset_left, l.offset_top, l.offset_right, l.offset_bottom]
	# As desktop Godot makes them: 3D tracks, a curve, something missing, a second library in a file of its own
	var a := Animation.new()
	a.length = 2
	var t := a.add_track(Animation.TYPE_ROTATION_3D)
	a.track_set_path(t, "Crate 3")
	a.rotation_track_insert_key(t, 0, Quaternion.IDENTITY)
	a.rotation_track_insert_key(t, 1, Quaternion(Vector3.UP, 1))
	t = a.add_track(Animation.TYPE_BEZIER)
	a.track_set_path(t, "Slime:position:y")
	a.bezier_track_insert_key(t, 0, 0)
	a.bezier_track_insert_key(t, 1, 2)
	t = a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t, "Gone:position")
	a.track_insert_key(t, 0, Vector3.ZERO)
	t = a.add_track(Animation.TYPE_ANIMATION)
	a.track_set_path(t, "AnimationPlayer")
	var lib := AnimationLibrary.new()
	lib.add_animation("old", a)
	lib.add_animation("RESET", Animation.new())
	var p := AnimationPlayer.new()
	p.name = "AnimationPlayer"
	p.add_animation_library("", lib)
	var far := AnimationLibrary.new()
	far.add_animation("wave", Animation.new())
	ResourceSaver.save(far, "res://far.tres")
	p.add_animation_library("far", load("res://far.tres"))
	g.insert("Add player", p, r, [])
	await open_it(p)
	ok("opens an old one", ed().names() == ["far/wave", "old"], ed().names())
	ed().choose("old")
	await wait(4)
	ok(
		"rows in plain words",
		(
			ed().rows().map(func(x): return x.title)
			== [
				"Crate 3: Turn",
				"Slime: Position Y",
				"Gone: Position",
				"AnimationPlayer: Other animations"
			]
		),
		ed().rows().map(func(x): return x.title)
	)
	await shot("b_old")
	var slime: Node3D = r.get_node("Slime")
	var sy := slime.position.y
	await scrub(0, 1.0)
	ok("curves are shown", is_equal_approx(slime.position.y, 2), slime.position.y)
	ok("3D tracks are shown", c.quaternion.is_equal_approx(Quaternion(Vector3.UP, 1)))
	g.set_prop("Turn", c, {"rotation": Vector3(0, 2, 0)})
	await wait(4)
	ok(
		"changes a 3D track",
		(
			ed().anim().track_get_key_count(0) == 2
			and ed().anim().rotation_track_interpolate(0, 1).is_equal_approx(
				Quaternion(Vector3.UP, 2)
			)
		)
	)
	ok(
		"the old one is untouched for undo",
		a.rotation_track_interpolate(0, 1).is_equal_approx(Quaternion(Vector3.UP, 1))
	)
	await click(px(on_line(0, 1)))
	await wait(3)
	ok("curve row is locked", find("Smooth", ed()) == null and ed().the_row().lock)
	await shot("b_locked")
	var kept: Variant = ed().anim().track_get_key_value(1, 1)
	ed().line.reveal_row(2)
	await click(px(ed().line.global_position + Vector2(60, ed().line.row_y(2) + 23)))
	g.select(r.get_node("Rock"))
	await wait(3)
	await shot("b_missing")
	await b_ed("Use for Rock")
	ok(
		"missing one goes to Rock",
		str(ed().anim().track_get_path(2)) == "Rock:position",
		ed().anim().track_get_path(2)
	)
	g.undo()
	await wait(3)
	ed().choose("far/wave")
	await wait(3)
	g.select(r.get_node("Rock"))
	await scrub(0, .5)
	ed().add_key(r.get_node("Rock"), "position")
	await wait(3)
	ok(
		"library in a file: this scene gets its own",
		(
			p.get_animation_library("far").resource_path == ""
			and load("res://far.tres").get_animation("wave").get_track_count() == 0
			and ed().anim().get_track_count() == 1
		)
	)
	ed().scrub(.2)
	ed().pick_row(ed().rows()[0])
	await wait(4)
	await b_ed("Add key here")
	ok("add key here", ed().anim().track_get_key_count(0) == 3, ed().anim().track_get_key_count(0))
	ed().choose("old")
	await wait(3)
	# Undo of an older move, while a preview shows
	ed().choose("old")
	await wait(4)
	await b_ed("Done")
	c.position += Vector3(1, 0, 0)
	g.commit("Move", c, {"transform": was})
	await wait(3)
	await open_it(p)
	ed().choose("old")
	await wait(2)
	await scrub(0, 1)
	g.undo()
	await wait(3)
	await b_ed("Done")
	ok(
		"undo under a preview",
		c.transform.is_equal_approx(was) and is_equal_approx(slime.position.y, sy),
		[c.transform, slime.position.y]
	)
	# UI, in the 2D view
	await open_it(p)
	ed().new_anim("show_coins")
	await wait(3)
	await tap(g.pill)
	await wait(3)
	await tap(find("2D", g.tray))
	await wait(8)
	ok("stays open in 2D", ed() != null and g.flat)
	g.tray.hide()
	await scrub(0, .5)
	var x0 := l.position.x
	await move_it(l, Vector2(100, 60))
	var b: Animation = ed().anim()
	ok(
		"moving UI adds a position key",
		(
			b.get_track_count() == 1
			and str(b.track_get_path(0)) == "Screen/Coin counter:position"
			and l.position.x > x0
		),
		b.track_get_path(0) if b.get_track_count() else ""
	)
	await shot("b_2d")
	g.set_prop("Change text", l, {"text": "Hello"}, true)
	await wait(2)
	g.set_prop("Change text", l, {"text": "Hello!"}, true)
	await wait(4)
	b = ed().anim()
	ok(
		"text is a key",
		b.get_track_count() == 2 and b.track_get_key_value(1, 1) == "Hello!",
		b.get_track_count()
	)
	g.undo()
	await wait(3)
	ok("typing is one undo step", ed().anim().get_track_count() == 1, ed().anim().get_track_count())
	# Functions and sounds
	ed().add_call(r.get_node("Slime"), "hide")
	await wait(3)
	b = ed().anim()
	ok(
		"function key",
		b.track_get_type(1) == Animation.TYPE_METHOD and b.method_track_get_name(1, 0) == "hide"
	)
	var w := AudioStreamWAV.new()
	w.data = PackedByteArray([0, 0, 0, 0])
	ResourceSaver.save(w, "res://beep.tres")
	ed().add_sound("res://beep.tres")
	await wait(3)
	b = ed().anim()
	ok(
		"sound key brings a player",
		(
			r.has_node("Sounds")
			and b.track_get_type(2) == Animation.TYPE_AUDIO
			and b.audio_track_get_key_stream(2, 0) != null
			and ed().rows()[2].node == r.get_node("Sounds")
		)
	)
	g.undo()
	await wait(3)
	ok("undo sound", not r.has_node("Sounds") and ed().anim().get_track_count() == 2)
	# Pinch, and an upright iPad
	var lp: Vector2 = ed().line.global_position
	var pps: float = ed().line.pps
	for s in [[-40, -80], [-80, -160]]:
		for i in 2:
			if s[0] == -40:
				g.frame.finger(i, lp + Vector2(600 + (s[i] if i else 40), 90), true)
	g.frame.slide(0, lp + Vector2(700, 90))
	await wait(2)
	for i in [1, 0]:
		g.frame.finger(i, lp + Vector2(650, 90), false)
	await wait(2)
	ok(
		"pinch zooms time",
		ed().line.pps > pps * 1.2 and ed().line.pts.is_empty(),
		[pps, ed().line.pps]
	)
	g.frame.upright = true
	g.frame.arrange()
	await wait(8)
	await click(px(on_line(.5, 0)))
	await wait(4)
	await shot("b_upright")
	ok(
		"fits upright",
		(
			ed().dock_p.size.x <= g.size.x + 1
			and ed().dock_p.get_combined_minimum_size().x <= g.size.x
		),
		[ed().dock_p.get_combined_minimum_size(), g.size]
	)
	g.frame.upright = false
	g.frame.arrange()
	await wait(6)
	# Play: the game shows the animation, the file keeps the level
	await tap(g.pill)
	await tap(find("3D level", g.tray))
	await wait(5)
	g.tray.hide()
	ed().new_anim("go")
	await wait(3)
	await scrub(0, 1)
	await move_it(c, Vector2(120, 30))
	ed().set_auto(true)
	await wait(3)
	var goal := c.position
	ok("moved on mini", not goal.is_equal_approx(was.origin))
	await shot("b_mini")
	await tap(g.play_button)
	var s := {}
	for i in 14:
		if g.live.linked:
			s = await game()
		else:
			await g.get_tree().create_timer(.4).timeout
		if s and s.crate and near(s.crate, goal):
			break
	ok("the game plays it", not s.is_empty() and near(s.crate, goal), [s.get("crate"), goal])
	ok(
		"Play closed it and put things back",
		(
			ed() == null
			and c.transform.is_equal_approx(was)
			and [l.offset_left, l.offset_top, l.offset_right, l.offset_bottom] == l_was
		)
	)
	var f: Node = load_fresh(r.scene_file_path)
	var fl: Label = f.get_node("Screen/Coin counter")
	ok(
		"file keeps the level",
		f.get_node("Crate 3").transform.is_equal_approx(was) and fl.offset_left == l_was[0]
	)
	var fa: Animation = f.get_node("AnimationPlayer").get_animation("old")
	ok(
		"old tracks survive saving",
		(
			fa.get_track_count() == 4
			and fa.track_get_key_value(1, 1) == kept
			and f.get_node("AnimationPlayer").has_animation("RESET")
		)
	)
	f.free()
	await tap(g.play_button)
	await wait(20)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
