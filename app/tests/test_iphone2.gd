@tool
extends "res://tests/test_iphone.gd"
## The tools on a phone: Reshape, Paint, Collision, Make and the editors for single kinds of
## nodes.
## Run with --gopad-iphone --iphone2.


func run_ipad() -> void:
	var f: Control = g.frame
	var r: Node = g.root()
	f.scale_pick = 4
	f.index = 1
	var c: Node = r.get_node("Crate 3")
	var made := {}
	for t in ["AnimationPlayer", "AnimatedSprite3D", "Path3D", "CollisionShape3D"]:
		g.add_node(t, r)
		await wait(3)
		made[t] = g.sel
	for up in [true, false]:
		var t := "up_" if up else "side_"
		await turn(up)
		g.select(c)
		await wait(4)
		g.reshape()
		await wait(8)
		g.model_viewport.open(g.model_viewport.parts[0])
		g.model_viewport.show_kinds()
		g.model_viewport.picks = [0]
		g.model_viewport.changed.emit()
		await fits(t + "reshape", g.stage)
		ok(
			t + "reshape: nothing over Faces, Edges, Points",
			not g.model_viewport.kinds.get_global_rect().intersects(
				card_of(g.play_button).get_global_rect()
			)
		)
		await shot("pt_%sreshape" % t)
		g.model_viewport.show_colors()
		await fits(t + "face colors", g.bar)
		await shot("pt_%scolors" % t)
		g.model_viewport.show_wheel()
		await fits(t + "color wheel", g.model_viewport)
		await shot("pt_%swheel" % t)
		g.model_viewport.show_wheel()
		g.model_viewport.show_colors()
		g.end_reshape()
		for e in [
			["paint", g.PAINT, c],
			["collision", "res://addons/gopad/scene/editors/collision_generator.gd", c]
		]:
			g.select(e[2])
			g.open_editor(e[1], e[2])
			await wait(8)
			await fits(t + e[0], g.hud)
			await shot("pt_%s%s" % [t, e[0]])
			await apart(t + e[0])
			g.close_editor()
		for k in made:
			var n: Node = made[k]
			g.select(n)
			var list: Array = g.Editors.for_node(n)
			if list.is_empty():
				say("no editor for " + k)
				continue
			g.open_editor(list[0][2], n)
			await wait(8)
			await fits(t + k, g.hud)
			await shot("pt_%s%s" % [t, k])
			if k == "AnimationPlayer" and up:
				g.editor.new_anim("Open")
			if k == "AnimationPlayer":
				g.select(c)
				await wait(4)
				g.editor.add_key(c, "position")
				await wait(6)
				await fits(t + "keys", g.hud)
				await shot("pt_%skeys" % t)
				g.editor.sheet("home")
				await wait(4)
				await fits(t + "animations page", g.sheet)
				g.sheet.hide()
			g.close_editor()
	# Long lines of code carry on below instead of sliding sideways
	for up in [true, false]:
		var t := "code %s: " % ("upright" if up else "sideways")
		await turn(up)
		g.open_script("res://scripts/player.gd")
		g.code.show_blocks(false)
		await wait(8)
		var e: CodeEdit = g.code.code
		var before := e.text
		var long := 0
		for i in e.get_line_count():
			if e.get_line(i).length() > e.get_line(long).length():
				long = i
		e.set_caret_line(long)
		e.center_viewport_to_caret()
		await wait(6)
		var last := e.get_rect_at_line_column(long, e.get_line(long).length())
		var first := e.get_rect_at_line_column(long, 1)
		ok(
			t + "long line wraps",
			(
				e.is_line_wrapped(long)
				and last.position.y > first.position.y
				and last.end.x <= e.size.x
			),
			[first, last]
		)
		ok(t + "nothing to slide", not e.get_h_scroll_bar().visible and e.scroll_horizontal == 0)
		await shot("pt_code_%s" % up)
		await click(px(e.global_position + Vector2(last.get_center())))
		await g.get_tree().create_timer(.5).timeout
		ok(
			t + "tap on the wrapped part",
			g.code.typing and e.get_caret_line() == long and e.get_caret_wrap_index() > 0,
			[
				e.get_caret_line(),
				long,
				e.get_caret_wrap_index(),
				"column",
				e.get_caret_column(),
				"of",
				e.get_line(long).length(),
				"wraps",
				e.get_line_wrapped_text(long),
				"aimed",
				last,
				e.get_line_column_at_pos(last.get_center()),
				"now",
				e.get_rect_at_line_column(long, e.get_line(long).length())
			]
		)
		g.code.close_keyboard()
		await pause(.5)
		var aim := Array(e.text.split("\n")).find("\tmove_and_slide()")
		e.set_caret_line(aim - 2)
		e.set_caret_column(0)
		e.center_viewport_to_caret()
		await pause(.4)
		var word := px(e.global_position + Vector2(e.get_rect_at_line_column(aim, 6).get_center()))
		mouse(word, true)
		await wait(2)
		move_to(word + Vector2(3, -4))
		await wait(2)
		mouse(word + Vector2(3, -4), false)
		await wait(12)
		ok(
			t + "a shaky tap still puts the cursor there",
			e.get_caret_line() == aim and absi(e.get_caret_column() - 6) < 3,
			[e.get_caret_line(), e.get_caret_column()]
		)
		g.code.close_keyboard()
		await pause(.5)
		var was := e.scroll_vertical
		var from := px(e.global_position + Vector2(200, 100))
		await drag(from, from - Vector2(0, 70))
		await wait(6)
		ok(t + "sliding still scrolls", e.scroll_vertical > was + 1, [was, e.scroll_vertical])
		var at := -1
		for i in e.get_line_count():
			if "velocity.z = walk.z * speed" in e.get_line(i):
				at = i
		ok(t + "line to finish", at >= 0)
		await pause(.8)
		e.grab_focus()
		g.code.set_typing(true)
		await pause(.4)
		e.set_caret_line(at)
		e.set_caret_column(e.get_line(at).length())
		e.center_viewport_to_caret()
		await pause(.4)
		e.insert_text_at_caret(" + sp")
		await g.get_tree().create_timer(1.0).timeout
		await wait(4)
		var p: Control = g.code.predict
		ok(
			t + "guess stays on the screen",
			(
				not p.best.is_empty()
				and p.shown.end.x <= e.size.x
				and (
					absf(
						(
							p.shown.get_center().y
							- e.get_rect_at_line_column(at, e.get_caret_column()).get_center().y
						)
					)
					< 8
				)
			),
			[p.best, p.shown]
		)
		await shot("pt_type_%s" % up)
		e.text = before
		g.code.close_keyboard()
		await wait(4)
		g.code.leave()
		await wait(6)
	await turn(true)
	g.open_make()
	await wait(12)
	await fits("make", g.sheet)
	await shot("pt_make")
	g.start_making("Cube")
	await wait(20)
	for up in [true, false]:
		await turn(up)
		await fits("making", g.stage)
		await apart("making")
		await shot("pt_making_%s" % up)
	# The whole object shows, on every phone, both ways up
	for i in f.list.size():
		f.index = i
		for up in [true, false]:
			var t: String = "%s %s: " % [f.list[i].name, "upright" if up else "sideways"]
			await turn(up)
			if not g.model_viewport.visible:
				g.select(g.root().get_child(0))
				g.reshape()
				await wait(6)
			clear(t + "after turning", g.model_viewport)
			g.model_viewport.find()
			await wait(3)
			clear(t + "reshape", g.model_viewport)
			if i in [1, f.list.size() - 1]:
				await shot("pt_view_%d%s" % [mini(i, 2), "up" if up else "side"])
			g.model_viewport.picks = [face_up()]
			g.model_viewport.changed.emit()
			g.model_viewport.make_room()
			await g.get_tree().create_timer(.3).timeout
			var a: Dictionary = g.model_viewport.arrows()
			var mid: Vector2 = g.model_viewport.cam.unproject_position(g.model_viewport.heart())
			var matches := func(x):
				return g.model_viewport.gap().has_point(x.at) and x.at.distance_to(mid) > 36
			ok(t + "arrow is free", not a.is_empty() and a.values().all(matches), [a, mid])
			await apart(t + "top row")
			var matches_2 := func(c):
				return c.get_global_rect().intersects(g.model_viewport.kinds.get_global_rect())
			ok(
				t + "the switch has its own place",
				not [card_of(g.pill), g.undo_card, card_of(g.play_button)].any(matches_2),
				g.model_viewport.kinds.get_global_rect()
			)
			clear(t + "with an arrow", g.model_viewport)
			if i == 1:
				await shot("pt_arrow_%s" % up)
			g.model_viewport.paint_faces(Color.RED)
			await wait(2)
			g.undo()
			await wait(8)
			var matches_3 := func(c):
				return c.get_global_rect().intersects(g.model_viewport.kinds.get_global_rect())
			ok(
				t + "room for Redo",
				(
					g.redo_button.visible
					and not [card_of(g.pill), g.undo_card, card_of(g.play_button)].any(matches_3)
				),
				[
					g.undo_card.get_global_rect(),
					card_of(g.pill).get_global_rect(),
					g.model_viewport.kinds.get_global_rect()
				]
			)
			await apart(t + "with Redo")
			g.end_reshape()
			await wait(3)
			clear(t + "arrange", g.viewport_3d)
			g.viewport_3d.find()
			clear(t + "found again", g.viewport_3d)
	f.index = 1
	await turn(true)
	# Drawn cuts, pulling edges, the way back and the warning
	for up in [true, false]:
		var t := "up_" if up else "side_"
		await turn(up)
		var v: Control = g.model_viewport
		if not v.visible:
			g.select(g.root().get_child(0))
			g.reshape()
			await wait(8)
		v.use_kind("face")
		v.set_cutting(true)
		v.set_drawing(true)
		await fits(t + "draw", g.stage)
		await shot("pt_%sdraw" % t)
		var top := face_up()
		for p in [Vector3(-.2, 0, -.2), Vector3(.2, 0, -.2), Vector3(.2, 0, .2)]:
			v.trail.append(v.Knife.on_face(top, v.shape.center(top) + p))
		v.changed.emit()
		v.overlay.queue_redraw()
		await fits(t + "drawn points", g.stage)
		await shot("pt_%sdrawn" % t)
		v.set_cutting(false)
		v.use_kind("edge")
		v.picks = [v.shape.edges()[0]]
		v.use_tool("pull")
		await fits(t + "pull an edge", g.stage)
		await shot("pt_%sedge" % t)
		v.use_kind("face")
		v.picks = [0, 1]
		v.changed.emit()
		await fits(t + "connect", g.stage)
		v.picks = []
		v.changed.emit()
		var was: Vector3 = v.target
		v.target = Vector3(0, 60, 0)
		v.aim()
		await g.get_tree().create_timer(.5).timeout
		ok(t + "a way back shows up", g.find_button.visible)
		await fits(t + "way back", g.find_button)
		ok(
			t + "way back is clear of the switch",
			not g.find_button.get_global_rect().intersects(v.kinds.get_global_rect()),
			[g.find_button.get_global_rect(), v.kinds.get_global_rect()]
		)
		await shot("pt_%slost" % t)
		v.target = was
		v.aim()
		await g.get_tree().create_timer(.5).timeout
		f.quit()
		await wait(8)
		ok(t + "closing asks", g.sheet.visible and find("Throw this object away", g.sheet) != null)
		await fits(t + "warning", g.sheet)
		await shot("pt_%swarn" % t)
		await b_in("Keep editing")
		await wait(4)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func face_up() -> int:
	for i in g.model_viewport.shape.faces.size():
		if g.model_viewport.shape.normal(i).y > .9:
			return i
	return 0


# nothing covers the object
func clear(what: String, v: Control) -> void:
	var r: Rect2 = v.on_glass(v.bounds(g.root()))
	var over := (
		[card_of(g.pill), card_of(g.play_button), g.bar]
		+ ([v.kinds] if v == g.model_viewport else [])
	)
	var matches := func(c): return c.is_visible_in_tree() and c.get_global_rect().intersects(r)
	var convert := func(c): return c.get_global_rect()
	ok(
		what,
		(
			Rect2(Vector2.ZERO, g.size).encloses(r)
			and minf(r.size.x, r.size.y) > 90
			and not over.any(matches)
		),
		[r, over.map(convert)]
	)


func move_to(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	m.button_mask = MOUSE_BUTTON_MASK_LEFT
	w.push_input(m, true)


func pause(s: float) -> void:
	await g.get_tree().create_timer(s).timeout
