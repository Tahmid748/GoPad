@tool
extends "res://tests/test_touch.gd"
## What people hit on a phone: scrolling code, quotation marks, sliding the suggestions, events
## that connect themselves, picking many faces.
## Run with --coding.

const ProjectStore := preload("res://addons/gopad/project_manager/project_store.gd")
var c: Control
var was_at := {}


func touch2(i: int, p: Vector2, down: bool) -> void:
	was_at[i] = p
	super(i, p, down)


# real ones say how far they went
func slide2(i: int, p: Vector2) -> void:
	var x := InputEventScreenDrag.new()
	x.index = i
	x.position = p
	x.relative = p - was_at.get(i, p)
	was_at[i] = p
	g.frame.device.push_input(x, true)


func finger_tap(p: Vector2) -> void:
	touch2(0, p, true)
	await wait(2)
	touch2(0, p, false)
	await wait(4)


func b_of(t: String, under: Node) -> Button:
	for b in under.find_children("*", "Button", true, false):
		if (b.text == t or b.tooltip_text == t) and b.is_visible_in_tree():
			return b
	return null


func write(t: String, l: int, col: int) -> void:
	c.code.text = t
	c.code.set_caret_line(l)
	c.code.set_caret_column(col)


func at_block(raw: String) -> Vector2:
	for h in v.pic.hits:
		if h.what == "block" and h.b.raw.begins_with(raw):
			return v.board.global_position + h.r.position - v.at + Vector2(8, 8)
	return Vector2(-1, -1)


func run_ipad() -> void:
	await wait(20)
	v = g.code.blocks
	c = g.code
	var phone: bool = g.UI.phone
	# A tapped node shows only the bar
	var n: Node = g.root().get_node("Player")
	g.pick_node(n)
	await wait(5)
	ok(
		"tapping a node shows only the bar",
		g.sel == n and not g.settings.visible and g.bar.is_visible_in_tree()
	)
	# Folders are made one by one, and only what is missing
	var d := OS.get_user_data_dir() + "/deep/er/and more"
	ok(
		"folders inside folders",
		(
			ProjectStore.Ops.make_dirs(d)
			and DirAccess.dir_exists_absolute(d)
			and ProjectStore.Ops.make_dirs(d)
		)
	)
	for x in ["/deep/er/and more", "/deep/er", "/deep"]:
		DirAccess.remove_absolute(OS.get_user_data_dir() + x)
	# The code page
	g.open_script("res://scripts/player.gd")
	await wait(8)
	c.show_blocks(false)
	await wait(6)
	c.set_typing(false)
	await wait(4)
	var ed: CodeEdit = c.code
	var real := ed.text
	var line0 := ed.get_caret_line()
	var mid := ed.global_position + ed.size * Vector2(.5, .75)
	await pull_from(mid, mid - Vector2(0, 260))
	await pause(.3)
	ok(
		"sliding only scrolls",
		(
			ed.scroll_vertical > 1
			and not c.typing
			and not ed.has_focus()
			and ed.get_caret_line() == line0
		),
		[ed.scroll_vertical, c.typing, ed.get_caret_line()]
	)
	await shot("co_scrolled")
	await finger_tap(ed.global_position + Vector2(ed.size.x * .4, 90))
	await pause(.5)
	ok("a tap starts typing", c.typing and ed.has_focus(), [c.typing, ed.has_focus()])
	var at_line := ed.get_caret_line()
	await shot("co_typing")
	mid = ed.global_position + ed.size * Vector2(.5, .8)
	await pull_from(mid, mid - Vector2(0, minf(120, ed.size.y * .5)))
	await pause(.3)
	ok(
		"sliding while typing leaves the cursor",
		ed.get_caret_line() == at_line and c.typing,
		[at_line, ed.get_caret_line()]
	)
	# Quotation marks
	write("var a = ", 0, 8)
	ed.insert_text_at_caret("\u201chi\u201d")
	await wait(3)
	ok(
		"curly quotes become straight",
		ed.text == 'var a = "hi"' and ed.get_caret_column() == 12,
		ed.text
	)
	write("var a = ", 0, 8)
	await tap(b_of('"', c.keys))
	ok("a quote key brings both", ed.text == 'var a = ""' and ed.get_caret_column() == 9, ed.text)
	ed.insert_text_at_caret("x")
	await tap(b_of('"', c.keys))
	ok(
		"the second steps out",
		ed.text == 'var a = "x"' and ed.get_caret_column() == 11,
		[ed.text, ed.get_caret_column()]
	)
	write("print", 0, 5)
	c.put("(")
	c.put('"')
	ed.insert_text_at_caret("a")
	c.put('"')
	c.put(")")
	ok(
		"brackets and quotes together",
		ed.text == 'print("a")' and ed.get_caret_column() == 10,
		ed.text
	)
	write("a\nbc", 1, 0)
	c.go(-1)
	ok("cursor left goes up a line", ed.get_caret_line() == 0 and ed.get_caret_column() == 1)
	c.go(1)
	ok(
		"and right comes back",
		ed.get_caret_line() == 1 and ed.get_caret_column() == 0,
		[ed.get_caret_line(), ed.get_caret_column()]
	)
	# Writing code without minding the tabs
	c.lines_were = 0
	write("func a():\n\tif b:\n\t\treturn", 2, 8)
	c.straighten()
	for k in "\n":
		ed.insert_text_at_caret("\n\t\t")
	await wait(3)
	ok(
		"after return you are back out",
		ed.get_line(3) == "\t" and ed.get_caret_column() == 1,
		[ed.text, c.lines_were]
	)
	write("func a():\n\tif b:\n\t\tc()\n\t\telse", 3, 6)
	ed.insert_text_at_caret(":")
	await wait(3)
	ok("else finds its if", ed.get_line(3) == "\telse:" and ed.get_caret_column() == 6, ed.text)
	write("func a():\n\tif b:\n\t\tfor x in 3:\n\t\t\tc()\n\t\t\telif", 4, 7)
	ed.insert_text_at_caret(" ")
	await wait(3)
	ok("also from deeper", ed.get_line(4) == "\telif ", ed.text)
	write("var a = (\n\t1\n)", 1, 2)
	ed.insert_text_at_caret("\n)")
	await wait(3)
	ok(
		"no second bracket",
		ed.text == "var a = (\n\t1\n)" and ed.get_caret_line() == 2 and ed.get_caret_column() == 1,
		ed.text
	)
	# Suggestions slide
	write("extends CharacterBody3D\n\nfunc _physics_process(delta):\n\tmo", 3, 3)
	c.predict.ask()
	await wait(5)
	var row: ScrollContainer = c.predict.row
	var wide: float = c.predict.chips.size.x - row.size.x
	if wide > 30:
		var from := row.global_position + Vector2(row.size.x * .7, row.size.y / 2)
		var was := ed.text
		await pull_from(from, from - Vector2(150, 0))
		await pause(.3)
		ok(
			"suggestions slide",
			row.scroll_horizontal > 20 and ed.text == was,
			[row.scroll_horizontal, wide]
		)
		await shot("co_slid")
	else:
		say("suggestions fit: %s" % wide)
	write(real, 0, 0)
	c.set_typing(false)
	await wait(3)
	await events()
	await many()
	# The way a game is held
	g.leave_making(g.to_level) if g.made != "" else null
	await wait(3)
	g.turn_game(DisplayServer.SCREEN_PORTRAIT)
	ok(
		"upright game",
		(
			ProjectSettings.get_setting("display/window/handheld/orientation") == 1
			and (
				ProjectSettings.get_setting("display/window/size/viewport_width")
				< ProjectSettings.get_setting("display/window/size/viewport_height")
			)
		)
	)
	g.tray.show()
	g.fill_tray()
	await wait(5)
	await shot("co_menu")
	ok(
		"the menu fits",
		g.get_global_rect().encloses(g.tray.get_global_rect()),
		g.tray.get_global_rect()
	)
	g.turn_game(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	ok(
		"sideways again",
		(
			g.game_turn() == DisplayServer.SCREEN_SENSOR_LANDSCAPE
			and (
				ProjectSettings.get_setting("display/window/size/viewport_width")
				> ProjectSettings.get_setting("display/window/size/viewport_height")
			)
		)
	)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func events() -> void:
	var path := "res://scripts/wire.gd"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("extends Area3D\n\nsignal opened(by)\n\nfunc _process(delta):\n\tpass\n")
	f.close()
	EditorInterface.get_resource_filesystem().update_file(path)
	var door := Area3D.new()
	door.name = "Door"
	g.root().add_child(door)
	door.owner = g.root()
	door.set_script(load(path))
	for x in [["Wait", Timer], ["Open me", Button]]:
		var k: Node = x[1].new()
		k.name = x[0]
		door.add_child(k)
		k.owner = g.root()
	g.open_script(path)
	await wait(8)
	c.show_blocks(true)
	await wait(6)
	v.group = 0
	v.tray_open = true
	v.lay()
	await shot("co_events")
	var said := []
	for p in v.events():
		for e in p[1]:
			said.append(e[0])
	ok(
		"events of the nodes inside",
		(
			"when Wait runs out" in said
			and "when Open me is pressed" in said
			and "when something touches this" in said
			and "when this says opened" in said
		),
		said
	)
	var pick := func(t):
		for p in v.events():
			for e in p[1]:
				if e[0] == t:
					return e
	v.add_event(pick.call("when Wait runs out"))
	await wait(4)
	ok(
		"a node inside connects itself",
		(
			c
			. code
			. text
			. ends_with(
				"func _ready():\n\t$Wait.timeout.connect(_on_wait_timeout)\n\nfunc _on_wait_timeout():\n\tpass\n"
			)
		),
		c.code.text
	)
	v.add_event(pick.call("when Open me is pressed"))
	v.add_event(pick.call("when this says opened"))
	v.add_event(pick.call("when something touches this"))
	await wait(4)
	v.tray_open = false
	v.lay()
	await shot("co_wired")
	var matches := func(h):
		return h.what != "block" or (not "connect(" in h.b.raw and not "_ready" in h.b.raw)
	ok(
		"no connecting to be seen",
		v.pic.hits.all(matches) and c.code.text.count(".connect(") == 4,
		c.code.text
	)
	var matches_2 := func(x): return x.k == "text" and x.s == "when Wait runs out"
	ok("the event says it", v.pic.draw.any(matches_2))
	await pause(.9)
	ok("no mistakes in it", c.bad < 0, c.status.text)
	v.add_event(v.List.EVENTS[0])
	await wait(3)
	ok(
		"when the game starts can still be had",
		at_block("func _ready") != Vector2(-1, -1) and c.code.text.count("func _ready") == 1
	)
	var keep := func(t): return t.raw.begins_with("func _on_wait_timeout")
	var b: Dictionary = v.doc.tops.filter(keep)[0]
	v.remove({"b": b, "list": v.doc.tops, "i": v.doc.tops.find(b), "top": true})
	await wait(3)
	ok(
		"removing it disconnects it",
		not "_on_wait_timeout" in c.code.text and c.code.text.count(".connect(") == 3,
		c.code.text
	)
	# Written by hand but never run: adding the event connects it
	v.load_text("extends Area3D\n\nfunc _on_body_entered(body):\n\tpass\n")
	v.add_event(pick.call("when something touches this"))
	await wait(3)
	ok(
		"connects one that was waiting",
		(
			"body_entered.connect(_on_body_entered)" in c.code.text
			and c.code.text.count("func _on_body_entered") == 1
		),
		c.code.text
	)
	c.leave()
	await wait(4)
	g.select(null)
	door.queue_free()
	await wait(3)


func many() -> void:
	var m := MeshInstance3D.new()
	m.name = "Ball"
	var ball := SphereMesh.new()
	ball.radial_segments = 16
	ball.rings = 6
	m.mesh = ball
	g.root().add_child(m)
	m.owner = g.root()
	m.position = Vector3(0, 3, 0)
	g.select(m)
	g.reshape()
	await pause(.5)
	var e: Control = g.model_viewport
	e.tilt = .3
	e.aim()
	await wait(4)
	ok(
		"ball opens",
		e.shape != null and e.shape.faces.size() > 40,
		e.shape.faces.size() if e.shape else ""
	)
	await tap(b_of("Pick many", g.bar))
	await wait(4)
	ok("pick many", e.sweeping and e.arrows().is_empty())
	await shot("co_many")
	ok(
		"its bar fits",
		g.get_global_rect().encloses(g.bar.get_global_rect()),
		g.bar.get_global_rect()
	)
	var o: Vector2 = e.global_position + e.cam.unproject_position(m.position)
	var yaw: float = e.yaw
	var r: float = e.px_per_metre(m.position) * .35
	await pull_from(o - Vector2(r, 0), o + Vector2(r, 0))
	await wait(4)
	var got: int = e.picks.size()
	ok("a slide picks many", got >= 3 and e.yaw == yaw, got)
	await shot("co_swept")
	await pull_from(o + Vector2(r, 0), o)
	ok(
		"sliding back over them takes them away",
		e.picks.size() < got and e.picks.size() > 0,
		[got, e.picks.size()]
	)
	await tap(b_of("All", g.bar))
	ok("all", e.picks.size() == e.shape.faces.size())
	await tap(b_of("Swap", g.bar))
	ok("swap", e.picks.is_empty())
	var side: int = e.face_at(o - e.global_position)
	e.picks = [side]
	e.changed.emit()
	await wait(2)
	await tap(b_of("Grow", g.bar))
	ok("grow", e.picks.size() == 5, e.picks.size())
	await shot("co_grown")
	var s: RefCounted = e.shape
	var keep := func(f): return absf(s.center(f).y - s.center(side).y) < .01
	var next: int = e.Ops.around(s, [side]).filter(keep)[0]
	e.picks = [side, next]
	e.changed.emit()
	await wait(2)
	await tap(b_of("Loop", g.bar))
	ok("loop goes around", e.picks.size() == 16, e.picks.size())
	await shot("co_loop")
	e.use_kind("edge")
	var keep_3 := func(x):
		return absf(s.points[x.x].y - s.points[x.y].y) < .001 and absf(s.points[x.x].y) < .3
	var ring: Vector2i = s.edges().filter(keep_3)[0]
	e.picks = [ring]
	e.pick_more("Loop")
	ok("edge loop", e.picks.size() == 16, e.picks.size())
	e.use_kind("point")
	e.picks = [ring.x, ring.y]
	e.pick_more("Loop")
	ok("point loop", e.picks.size() == 16, e.picks.size())
	e.use_kind("face")
	e.picks = [side, next]
	e.changed.emit()
	await wait(3)
	await tap(b_of("Finish", g.bar))
	await wait(3)
	ok(
		"arrows are back",
		not e.sweeping and not e.arrows().is_empty(),
		[e.sweeping, e.picks, e.tool, e.kind, b_of("Finish", g.bar)]
	)
	g.end_reshape()
	await wait(3)
	g.select(null)
	m.queue_free()
	await wait(3)
