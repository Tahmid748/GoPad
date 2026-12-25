@tool
extends "res://tests/test_gopad.gd"
## Real fingers: they shake a little, press for a moment, and rarely land in the middle.
## Run with --fingers, for iPad or iPhone Mode.


func swipe(a: Vector2, b: Vector2, n := 10) -> void:
	g.frame.finger(0, a, true)
	await wait(1)
	for i in range(1, n + 1):
		g.frame.slide(0, a.lerp(b, i / float(n)))
		await wait(1)
	g.frame.finger(0, b, false)
	await wait(2)


## The part of the screen where that button can be seen
func room(b: Control) -> Rect2:
	var out := Rect2(Vector2.ZERO, g.size)
	var p := b.get_parent()
	while p is Control:
		if p is ScrollContainer:
			out = out.intersection(p.get_global_rect())
		p = p.get_parent()
	return out


func buttons(under: Node) -> Array:
	var keep := func(b):
		return b.is_visible_in_tree() and not b.disabled and room(b).encloses(b.get_global_rect())
	return under.find_children("*", "BaseButton", true, false).filter(keep)


# Tap every button there is with a drift, without letting it do anything.
func shaky(under: Node, what: String, drift: Vector2) -> void:
	var bad := []
	var n := 0
	var small := []
	for b: BaseButton in buttons(under):
		var links := b.pressed.get_connections()
		for l in links:
			b.pressed.disconnect(l.callable)
		var hit := [0]
		var count := func(): hit[0] += 1
		b.pressed.connect(count)
		var c := b.get_global_rect().get_center()
		await swipe(c - drift / 2, c + drift / 2, 4)
		n += 1
		var t: String = b.text if b.text != "" else b.tooltip_text
		if is_instance_valid(b):
			b.pressed.disconnect(count)
			for l in links:
				b.pressed.connect(l.callable, l.flags)
		if hit[0] != 1:
			bad.append([t, hit[0]])
		if minf(b.size.x, b.size.y) < 40:
			small.append([t, b.size])
	ok("%s: %d buttons hear a tap that drifts %s" % [what, n, drift], bad.is_empty() and n > 0, bad)
	ok(what + ": big enough", small.is_empty(), small)


func run_ipad() -> void:
	await wait(20)
	var r: Node = g.root()
	for up in [true, false]:
		var t := "up " if up else "side "
		g.frame.upright = up
		g.frame.arrange()
		await wait(10)
		g.select(null)
		for d in [Vector2(6, 5), Vector2(14, 4), Vector2(3, 14)]:
			g.select(r.get_node("Tree"))
			await wait(4)
			await shaky(g.hud, t + "bar", d)
			g.tray.show()
			g.fill_tray()
			await wait(4)
			await shaky(g.tray, t + "drop-down", d)
			g.tray.hide()
		await shot("fi_%s" % t.strip_edges())
		g.select(r.get_node("Sea"))
		g.open_settings()
		await wait(8)
		var s: ScrollContainer = g.settings.scroll()
		var q := s.get_global_rect()
		await shaky(g.settings, t + "settings", Vector2(5, 6))
		await shot("fi_%s_sea" % t.strip_edges())
		var most := int(s.get_v_scroll_bar().max_value - s.get_v_scroll_bar().page)
		var x := 0
		for spot in [.12, .5, .88]:
			for way in ["down", "up"]:
				s = g.settings.scroll()
				s.scroll_vertical = 0 if way == "down" else most
				await wait(3)
				x = s.scroll_vertical
				var from := (
					q.position
					+ Vector2(q.size.x * spot, q.size.y * (.85 if way == "down" else .15))
				)
				var to := from + Vector2(0, q.size.y * .6 * (-1 if way == "down" else 1))
				var over: Control = null
				for c in s.find_children("*", "Control", true, false):
					if (
						c.is_visible_in_tree()
						and c.mouse_filter != 2
						and c.get_global_rect().has_point(from)
					):
						over = c
				await swipe(from, to, 12)
				var mid: int = g.settings.scroll().scroll_vertical
				await g.get_tree().create_timer(1.2).timeout
				var end: int = g.settings.scroll().scroll_vertical
				ok(
					"%ssea scrolls %s at %.2f" % [t, way, spot],
					(
						(end - x) * (1 if way == "down" else -1) >= q.size.y * .4
						or end == (most if way == "down" else 0)
					),
					[x, mid, end, most, over]
				)
		g.settings.closed.emit()
		await wait(4)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func press2(i: int, p: Vector2, long := false) -> void:
	var x := InputEventScreenTouch.new()
	x.index = i
	x.position = p
	x.pressed = true
	x.long_press = long
	g.frame.device.push_input(x, true)


# The list of nodes stays where you slide it, with the selected node out of sight.
func nodes_list(t: String) -> void:
	for i in 24:
		var m := Marker3D.new()
		m.name = "Filler %d" % i
		g.root().add_child(m)
		m.owner = g.root()
		g.root().move_child(m, 1)
	g.select(g.root().get_node("Sea"))
	g.open_side("nodes")
	await g.get_tree().create_timer(.5).timeout
	var y0: float = g.tree.get_scroll().y
	ok(t + "the list starts at the selected node", y0 > 100, y0)
	var q: Rect2 = g.tree.get_global_rect()
	var a := q.get_center() + Vector2(-40, -q.size.y * .3)
	for i in 3:
		await swipe(a, a + Vector2(0, q.size.y * .6), 8)
		await g.get_tree().create_timer(.5).timeout
	ok(
		t + "the list stays where you slid it",
		g.tree.get_scroll().y < y0 - 150,
		[y0, g.tree.get_scroll().y]
	)
	ok(
		t + "Sea is still the selected one",
		(
			g.sel.name == "Sea"
			and g.tree.get_selected()
			and g.tree.get_selected().get_metadata(0) == g.sel
		)
	)
	await shot("fi_%s_list" % t.strip_edges())
	g.close_side()
	await g.get_tree().create_timer(.4).timeout
	for i in 24:
		g.root().get_node("Filler %d" % i).free()


func others(t: String, r: Node) -> void:
	# a second finger while the first one rests
	g.select(r.get_node("Tree"))
	await wait(4)
	var rest := Vector2(g.size.x * .5, g.size.y * .4)
	var b := find("Copy", g.own)
	ok(
		t + "Copy sits below Play",
		(
			b != null
			and b.global_position.y > g.play_button.global_position.y
			and b.global_position.x > g.size.x * .7
		)
	)
	if b == null:
		return
	var matches := func(c):
		return c.is_visible_in_tree() and c.get_global_rect().intersects(g.own.get_global_rect())
	ok(
		t + "nothing covers it",
		not (
			[
				g.bar,
				g.add_button.get_parent().get_parent(),
				g.pill.get_parent().get_parent(),
				g.play_button.get_parent().get_parent()
			]
			. any(matches)
		),
		[g.own.get_global_rect(), g.add_button.get_global_rect()]
	)
	var mid := find("Settings", g.bar).get_global_rect().get_center().x
	ok(
		t + "Settings is in the middle",
		absf(mid - g.bar.get_global_rect().get_center().x) < 45 if g.UI.phone else true,
		[mid, g.bar.get_global_rect()]
	)
	var n: int = r.get_child_count()
	g.frame.finger(0, rest, true)
	await wait(2)
	var c := b.get_global_rect().get_center()
	g.frame.finger(1, c, true)
	await wait(3)
	g.frame.finger(1, c, false)
	await wait(2)
	g.frame.finger(0, rest, false)
	await wait(4)
	ok(t + "a second finger can press", r.get_child_count() == n + 1, [n, r.get_child_count()])
	g.undo()
	await wait(3)
	# the page wants to change while a finger is on a button
	g.select(r.get_node("Tree"))
	await wait(3)
	b = find("Lock", g.own)
	c = b.get_global_rect().get_center()
	g.frame.finger(0, c, true)
	await wait(2)
	g.refresh()
	g.arrange()
	await wait(2)
	g.frame.finger(0, c, false)
	await wait(4)
	ok(t + "a tap survives a change of the page", g.viewport_3d.locked(r.get_node("Tree")))
	ok(
		t + "only Unlock then",
		g.own.find_children("*", "Button", true, false).map(func(x): return x.text) == ["Unlock"]
	)
	g.undo()
	await wait(3)
	# iOS says after half a second that the finger is down once more
	var o: Node3D = r.get_node("Tree")
	g.viewport_3d.focus_on(o)
	await wait(4)
	var was := o.position
	var from: Vector2 = g.viewport_3d.cam.unproject_position(g.viewport_3d.bounds(o).get_center())
	g.frame.finger(0, from, true)
	await wait(1)
	for i in 6:
		g.frame.slide(0, from + Vector2(i * 5, 0))
		await wait(1)
	var half := o.position
	press2(0, from + Vector2(25, 0), true)
	for i in 6:
		g.frame.slide(0, from + Vector2(30 + i * 5, 0))
		await wait(1)
	g.frame.finger(0, from + Vector2(55, 0), false)
	await wait(3)
	ok(
		t + "a slow drag is one drag",
		o.position.distance_to(was) > half.distance_to(was) and g.viewport_3d.pts.is_empty(),
		[was, half, o.position]
	)
	g.undo()
	await wait(3)
	ok(t + "and one step back", o.position.is_equal_approx(was), [was, o.position])


func scenes_page(t: String) -> void:
	g.tray.show()
	g.fill_tray()
	await wait(4)
	ok(t + "no Full Godot", find("Full Godot", g.tray) == null)
	await tap(find("Scenes", g.tray))
	await wait(20)
	await shot("fi_%s_scenes" % t.strip_edges())
	var tiles: Array = g.files_ui.find_children("*", "Button", true, false).filter(
		func(b): return b.has_meta("path")
	)
	ok(
		t + "scenes to pick from",
		tiles.size() > 3 and tiles[0].get_meta("path") == g.Ops.main_scene(),
		tiles.map(func(b): return b.get_meta("path"))
	)
	await tap(find("New scene", g.files_ui))
	await wait(4)
	await shot("fi_%s_new" % t.strip_edges())
	g.files_ui.list()
	await wait(4)
	var home: String = g.root().scene_file_path
	var keep := func(b): return b.has_meta("path") and "coin" in b.get_meta("path")
	var other: Button = g.files_ui.find_children("*", "Button", true, false).filter(keep)[0]
	other.pressed.emit()
	await wait(20)
	ok(t + "goes to the other scene", "coin" in g.root().scene_file_path, g.root().scene_file_path)
	g.open_scene(home)
	await wait(20)
	ok(t + "and back", g.root().scene_file_path == home)


func blocks(t: String) -> void:
	g.open_script("res://scripts/player.gd")
	await wait(6)
	g.code.show_blocks(true)
	await wait(6)
	var v: Control = g.code.blocks
	v.set_zoom(1.0, Vector2.ZERO)
	var w: float = v.pic.end.x
	var mid: Vector2 = v.global_position + v.board.position + v.board.size / 2
	await shot("fi_%s_blocks" % t.strip_edges())
	g.frame.finger(0, mid - Vector2(0, 110), true)
	g.frame.finger(1, mid + Vector2(0, 110), true)
	await wait(1)
	for i in range(1, 13):
		g.frame.slide(0, mid - Vector2(0, 110 - i * 5))
		g.frame.slide(1, mid + Vector2(0, 110 - i * 5))
		await wait(1)
	g.frame.finger(0, mid, false)
	g.frame.finger(1, mid, false)
	await wait(3)
	ok(
		t + "pinching makes blocks smaller",
		v.zoom < .75 and v.pic.end.x < w * .8,
		[v.zoom, w, v.pic.end.x]
	)
	await shot("fi_%s_small" % t.strip_edges())
	var z: float = v.zoom
	await tap(v.zoomer.find_children("*", "Button", true, false)[1])
	ok(t + "the button makes them bigger", v.zoom > z)
	ok(
		t + "a tap still finds its block",
		(
			(
				(
					v
					. hit(
						(
							v.board.position
							+ v.pic.hits.filter(func(h): return h.what == "slot")[0].r.get_center()
							- v.at
						)
					)
					. get("what")
				)
				== "slot"
			)
			if v.at == Vector2.ZERO
			else true
		)
	)
	v.set_zoom(.8, Vector2.ZERO)
	g.code.leave()
	await wait(6)


func flat(t: String) -> void:
	g.set_flat(true)
	await wait(6)
	for n in ["Stick", "Jump"]:
		var c: Control = g.root().get_node("Screen/Touch controls/" + n)
		g.select(null)
		g.viewport_2d.fit()
		await wait(2)
		await tap_at(g.viewport_2d.rect_of(c).get_center())
		ok(t + n + " can be picked in 2D", g.sel == c, g.sel)
		g.open_settings()
		await wait(8)
		await shot("fi_%s_%s" % [t.strip_edges(), n])
		g.settings.closed.emit()
		await wait(3)
	g.set_flat(false)
	await wait(3)


func tap_at(p: Vector2) -> void:
	g.frame.finger(0, p, true)
	await wait(2)
	g.frame.finger(0, p, false)
	await wait(4)
