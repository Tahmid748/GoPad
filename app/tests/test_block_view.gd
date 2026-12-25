@tool
extends "res://tests/test_gopad.gd"
## Building a script with blocks: dragging, filling in, undo.
## Run with --gopad-window=... --blocks, or --gopad-ipad --blocks.

const B := preload("res://addons/gopad/script/blocks/block_parser.gd")
const List := preload("res://addons/gopad/script/blocks/block_library.gd")
var v: Control


func src() -> String:
	return g.code.code.text


func pt(p: Vector2) -> Vector2:
	return px(p) if g.frame else p


func on_board(p: Vector2) -> Vector2:
	return pt(v.board.global_position + p - v.at)


func ok(what: String, good: bool, info = "") -> void:
	super(what, good, "" if good else info)


# scroll it into view, as a person would
func see(r: Rect2) -> void:
	if r.position.y < v.at.y or r.end.y > v.at.y + v.board.size.y - 20:
		v.at.y = r.get_center().y - v.board.size.y * .4
		v.keep_in()


# the script closes up when a block leaves it, so look for the place after lifting
func carry(raw: String, to: Callable) -> void:
	await pull(block_at(raw), to)


func pull(a: Vector2, to: Callable) -> void:
	mouse(a, true)
	await wait(1)
	for i in range(1, 5):
		slide(a + Vector2(6 * i, 0))
		await wait(1)
	var b: Vector2 = to.call()
	for i in range(1, 9):
		slide((a + Vector2(24, 0)).lerp(b, i / 8.0))
		await wait(1)
	b = to.call()
	slide(b)
	await wait(1)
	mouse(b, false)
	await wait(3)


func slide(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	m.button_mask = MOUSE_BUTTON_MASK_LEFT
	w.push_input(m, true)


func group(n: String) -> void:
	for i in List.GROUPS.size():
		if List.GROUPS[i][0] == n and v.group != i:
			await click(pt(v.global_position + v.strip_rect(i).get_center()))
	await wait(3)


func from_tray(raw: String) -> Vector2:
	for h in v.tray_pic.hits:
		if h.get("raw", "") == raw or (h.has("b") and h.b.raw == raw):
			v.tray_at = maxf(0, h.r.position.y - 200)
			v.keep_in()
			return pt(
				v.tray.global_position + h.r.position + Vector2(8, 12) - Vector2(0, v.tray_at)
			)
	var convert := func(h): return h.get("raw", h.b.raw if h.has("b") else "")
	ok("in tray: " + raw, false, v.tray_pic.hits.map(convert))
	return Vector2.ZERO


# where a block dropped under this one goes
func gap_after(raw: String, inside := false) -> Vector2:
	for h in v.pic.hits:
		if h.what == "block" and h.b.raw == raw:
			for d in v.pic.drops:
				if (
					inside and is_same(d.list, h.b.kids)
					or not inside and is_same(d.list, h.list) and d.i == h.i + 1
				):
					see(Rect2(d.p, Vector2(9, 40)))
					return on_board(d.p + Vector2(8, 12))
	ok("place for " + raw, false)
	return Vector2.ZERO


func value_of(raw: String, t: String) -> Vector2:
	var at := Vector2.ZERO
	for h in v.pic.hits:
		if h.what == "slot" and h.b.raw == raw and h.slot.text == t:
			see(h.r)
			at = on_board(h.r.get_center())
	ok("value %s in %s" % [t, raw], at != Vector2.ZERO)
	return at


func block_at(raw: String) -> Vector2:
	for h in v.pic.hits:
		if h.what == "block" and h.b.raw == raw:
			see(h.r)
			return on_board(h.r.position + Vector2(8, 12))
	ok("block " + raw, false)
	return Vector2.ZERO


func push(t: String) -> void:
	var b := find(t, v.card)
	ok("button " + t, b != null)
	if b:
		await click(pt(b.get_global_rect().get_center()))
	await wait(3)


func run(shell: Control) -> void:
	g = shell
	w = g.get_window()
	DirAccess.make_dir_recursive_absolute(OUT)
	FileAccess.open(OUT + "log.txt", FileAccess.WRITE).close()
	say("start")
	g.get_tree().create_timer(58).timeout.connect(
		func():
			say("TIMED OUT")
			g.get_tree().quit()
	)
	await wait(60)
	w.gui_embed_subwindows = true
	v = g.code.blocks
	for i in DisplayServer.get_screen_count():
		say("monitor %d %s" % [i, DisplayServer.screen_get_usable_rect(i)])
	say(
		(
			"screen %d of %d, window %s"
			% [w.current_screen, DisplayServer.get_screen_count(), Rect2i(w.position, w.size)]
		)
	)
	g.open_script("res://scripts/player.gd")
	await wait(8)
	var player := src()
	await click(pt(find("Blocks", g.code.bar).get_global_rect().get_center()))
	await g.get_tree().create_timer(.3).timeout
	ok("blocks open", v.visible and not g.code.code.is_visible_in_tree())
	await shot("blocks_player")
	v.go_to("place_camera")
	await shot("blocks_camera")
	await click(pt(find("Code", g.code.bar).get_global_rect().get_center()))
	ok("looking changes nothing", src() == player and g.code.code.is_visible_in_tree())
	g.code.leave()

	var path := "res://scripts/block_test.gd"
	var start := "extends Area3D\n\n@export var speed = 2.0 # how fast\n\nfunc _process(delta):\n\tpass\n"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(start)
	f.close()
	EditorInterface.get_resource_filesystem().update_file(path)
	g.open_script(path)
	await wait(5)
	g.code.show_blocks(true)
	await wait(5)
	await group("Motion")
	await shot("blocks_tray")
	var move := "position.x += 1.0"
	await drag(from_tray(move), gap_after("func _process(delta):", true))
	await wait(3)
	ok("block dropped into event", src() == start.replace("\tpass", "\t" + move), src())
	await shot("blocks_dropped")
	await group("Variables")
	await drag(from_tray("speed"), value_of(move, "1.0"))
	await wait(3)
	ok("value dropped into slot", "position.x += speed\n" in src(), src())
	await group("Math")
	await drag(from_tray("0 * 0"), value_of("position.x += speed", "speed"))
	await wait(3)
	ok("sum dropped into slot", "position.x += 0 * 0\n" in src(), src())
	await group("Variables")
	await drag(from_tray("speed"), value_of("position.x += 0 * 0", "0"))
	await wait(3)
	var hat := Vector2.ZERO
	for h in v.pic.hits:
		if h.what == "give":
			see(h.r)
			hat = on_board(h.r.get_center())
	await drag(hat, value_of("position.x += 0 * speed", "0"))
	await wait(3)
	ok("value dragged from event", "position.x += delta * speed\n" in src(), src())
	await click(value_of("position.x += delta * speed", "*"))
	await wait(5)
	await shot("blocks_choose")
	await push("+  plus")
	ok("sign changed", "position.x += delta + speed\n" in src(), src())
	await click(value_of("position.x += delta + speed", "x"))
	await push("y  up and down")
	ok("direction changed", "position.y += delta + speed\n" in src())
	await group("Control")
	await shot("blocks_control")
	await drag(from_tray("if true:"), gap_after("position.y += delta + speed"))
	await wait(3)
	ok("if added", "\tif true:\n\t\tpass\n" in src(), src())
	await carry("position.y += delta + speed", gap_after.bind("if true:", true))
	await wait(3)
	ok(
		"block moved into if",
		"(delta):\n\tif true:\n\t\tposition.y += delta + speed\n" in src(),
		src()
	)
	await click(block_at("if true:"))
	await wait(4)
	await shot("blocks_menu")
	await push("Else")
	ok("else added", "\telse:\n\t\tpass\n" in src(), src())
	await group("Sensing")
	await drag(from_tray('Input.is_action_pressed("jump")'), value_of("if true:", "true"))
	await wait(3)
	ok("check dropped into if", '\tif Input.is_action_pressed("jump"):\n' in src(), src())
	await click(value_of("position.y += delta + speed", "delta"))
	await wait(5)
	await shot("blocks_value")
	for l in v.card.find_children("*", "LineEdit", true, false):
		l.text = "delta * (2"
	await push("Done")
	ok("broken value refused", "delta + speed" in src() and v.card.visible)
	for l in v.card.find_children("*", "LineEdit", true, false):
		l.text = "1 if speed else 2"
	await push("Done")
	ok("value gets brackets", "+= (1 if speed else 2) + speed\n" in src(), src())
	var was := src()
	await group("Events")
	await click(from_tray("func _on_body_entered(body):"))
	await wait(4)
	ok(
		"event is connected",
		(
			src()
			. ends_with(
				"\nfunc _ready():\n\tbody_entered.connect(_on_body_entered)\n\nfunc _on_body_entered(body):\n\tpass\n"
			)
		),
		src()
	)
	await shot("blocks_event")
	await click(
		pt(g.code.bar.find_children("*", "Button", true, false)[3].get_global_rect().get_center())
	)
	await wait(3)
	ok("one undo removes the event", src() == was, src())
	g.code.step(true)
	await wait(3)
	ok("redo", "_on_body_entered(body)" in src())
	await click(block_at("func _on_body_entered(body):"))
	await push("Delete")
	ok("deleting an event disconnects it", not "connect" in src(), src())
	await group("Control")
	await drag(from_tray("for i in 10:"), gap_after("func _ready():", true))
	await drag(from_tray("for i in 10:"), gap_after("for i in 10:", true))
	await wait(3)
	ok(
		"inner loop counts with another name",
		"\tfor i in 10:\n\t\tfor j in 10:\n\t\t\tpass\n" in src(),
		src()
	)
	await drag(block_at("for j in 10:"), pt(v.global_position + Vector2(200, 300)))
	await wait(3)
	ok("dropping on the tray deletes", not "for j" in src(), src())
	was = src()
	await drag(block_at("for i in 10:"), on_board(v.at + Vector2(v.board.size.x - 30, 20)))
	await wait(3)
	ok("dropping nowhere puts it back", src() == was)
	await click(value_of("@export var speed = 2.0 # how fast", "speed"))
	await wait(3)
	for l in v.card.find_children("*", "LineEdit", true, false):
		l.text = "climb speed"
	await push("Done")
	ok(
		"rename everywhere",
		(
			"@export var climb_speed = 2.0 # how fast" in src()
			and "+ climb_speed\n" in src()
			and "if climb_speed else" in src()
		),
		src()
	)
	await group("Variables")
	await click(pt(v.tray.global_position + v.tray_pic.hits[0].r.get_center()))
	await wait(4)
	for l in v.card.find_children("*", "LineEdit", true, false):
		l.text = "lives"
	if g.frame:
		await g.get_tree().create_timer(.4).timeout
	await shot("blocks_name")
	await push("Make")
	ok("variable made", "# how fast\nvar lives = 0\n\nfunc" in src(), src())
	await g.get_tree().create_timer(.8).timeout
	ok(
		"no mistakes, and saved",
		g.code.bad < 0 and FileAccess.get_file_as_string(path) == src(),
		g.code.status.text
	)
	await shot("blocks_end")
	await click(value_of("var lives = 0", "0"))
	await wait(3)
	for l in v.card.find_children("*", "LineEdit", true, false):
		l.text = "nothing_here"
	await push("Done")
	await g.get_tree().create_timer(.8).timeout
	ok(
		"mistake is found",
		g.code.bad == 3 and "nothing_here" in g.code.status.text,
		[g.code.bad, g.code.status.text]
	)
	await shot("blocks_mistake")
	g.code.leave()
	await wait(3)
	# blocks and code look right on a phone-sized window too
	if not g.frame:
		w.size = Vector2i(560, 690)
		g.open_script("res://scripts/coin.gd")
		await wait(10)
		await shot("blocks_narrow")
		ok("bar fits", g.code.bar.size.x <= g.size.x, g.code.bar.size.x)
		v.group = 0
		await group("Motion")
		ok("tray slides over", v.tray_open)
		await shot("blocks_narrow_tray")
		await pull(from_tray("position.x += 1.0"), gap_after.bind("rotate_y(speed * delta)"))
		await wait(3)
		ok(
			"drag on a narrow screen",
			"delta)\n\tposition.x += 1.0\n" in src() and not v.tray_open,
			src()
		)
		g.code.leave()
	say("DONE fails=%d" % fails)
	await wait(5)
	g.get_tree().quit()
