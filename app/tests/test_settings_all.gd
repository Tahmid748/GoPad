@tool
extends "res://tests/test_settings.gd"
## The settings page of every kind of node, then 2D, UI and script settings.
## Run with --gopad-ipad --settings_all.

const CODE := 'extends Node2D\nenum Mood {CALM, ANGRY}\n@export var title := "Bob"\n@export var mood: Mood\n@export_range(0, 10, 1) var lives := 3\n@export var awake := true\n@export var speed := 4.5\n@export var home: Vector2\n@export var skin := Color.RED\n@export var face: Texture2D\n@export var friend: Node2D\n@export var words: PackedStringArray\n@export_enum("Red", "Blue") var team: String = "Red"\n'


func run_ipad() -> void:
	OS.add_logger(ears)
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	var r: Node = g.root()
	await make_files()
	r = g.root()
	g.select(r.get_node("Player"))
	await wait(3)
	await tap(find("Settings", g.bar))
	await wait(4)
	ok("a script's settings come first", g.settings.body.get_child(0).text == "Behavior")
	await shot("a_player")
	# Every kind
	var worst := [0, ""]
	var sum := 0
	var all := List.kinds()
	var times := []
	var most := [0, ""]
	var wide := []
	for more in [false, true]:
		g.settings.more = more
		for t in all:
			var before := ears.heard.size()
			var n: Node = List.make(t)
			if not n is Window:
				r.add_child(n, true)
				n.owner = r
			# let it be drawn once, as when it is really added
			if not more:
				await wait(1)
			g.sel = n
			var t0 := Time.get_ticks_usec()
			g.settings.show_node(n)
			var took := Time.get_ticks_usec() - t0
			# slow once can be the PC; slow twice is the page
			if took > 60000:
				g.settings.node = null
				t0 = Time.get_ticks_usec()
				g.settings.show_node(n)
				took = Time.get_ticks_usec() - t0
			if not more:
				sum += took
				times.append([took / 1000, t])
			if more and took > most[0]:
				most = [took, t]
			g.settings.refresh()
			if g.settings.get_combined_minimum_size().x > g.settings.size.x + 1:
				wide.append(t)
			if ears.heard.size() > before:
				ears.heard[before] = t + ": " + ears.heard[before]
			g.sel = null
			g.settings.node = null
			if n.get_parent():
				r.remove_child(n)
			n.queue_free()
			if all.find(t) % 12 == 0:
				await wait(1)
	g.settings.more = false
	await wait(2)
	times.sort_custom(func(a, b): return a[0] > b[0])
	say("slowest: %s" % [times.slice(0, 8)])
	worst = [times[0][0] * 1000, times[0][1]]
	say(
		(
			"page: slowest %.1f ms %s, usual %.1f ms; with More open %.1f ms %s"
			% [worst[0] / 1000.0, worst[1], sum / 1000.0 / all.size(), most[0] / 1000.0, most[1]]
		)
	)
	ok("no errors making %d pages" % all.size(), ears.heard.is_empty(), ears.heard.slice(0, 12))
	ok("opens fast", worst[0] < 60000)
	ok("nothing is too wide", wide.is_empty(), wide)
	ears.heard.clear()
	g.select(null)
	# 2D
	var n: Node = await add("Sprite2D")
	ok("next step for a picture", g.settings.body.get_child(0).text == "Choose a picture")
	await shot("a_sprite_new")
	await tap(g.settings.body.get_child(0))
	await wait(10)
	await tap(file("res://pictures/coin.png"))
	await wait(6)
	ok("picture chosen", n.texture and n.texture.resource_path.ends_with("coin.png"))
	await shot("a_sprite")
	await tap_row("Flip sideways")
	ok("flips", n.flip_h)
	g.undo()
	g.undo()
	await wait(6)
	ok("undo brings the next step back", find("Choose a picture", g.settings) != null)
	# UI
	var list: Node = await add("VBoxContainer")
	var b: Button = await add("Button", list)
	await in_row("Across", "Middle")
	ok(
		"shrinks to the middle",
		b.size_flags_horizontal == Control.SIZE_SHRINK_CENTER,
		b.size_flags_horizontal
	)
	await tap_row("Takes spare room down")
	ok(
		"takes room",
		b.size_flags_vertical & Control.SIZE_EXPAND and b.size_flags_vertical & Control.SIZE_FILL,
		b.size_flags_vertical
	)
	await shot("a_button")
	g.jump_to(list)
	await wait(4)
	if not g.settings.visible:
		await tap(find("Settings", g.bar))
		await wait(4)
	await pull("Gap", 60)
	ok("gap", list.get_theme_constant("separation") > 8, list.get_theme_constant("separation"))
	n = await add("OptionButton")
	var w: Control = rows("Choices, one on each line")
	w.edit.text = "Easy\nHard"
	w.edit.text_changed.emit()
	await wait(3)
	ok("choices", n.item_count == 2 and n.get_item_text(1) == "Hard")
	g.undo()
	await wait(3)
	ok("undo choices", n.item_count == 3 and n.get_item_text(2) == "Third", n.item_count)
	n = await add("TouchScreenButton")
	await tap_row("Presses")
	await wait(4)
	await b_in("Left")
	ok("presses an action", n.action == "left", n.action)
	n = await add("Panel")
	await pull("Round corners", 80)
	ok("round corners", n.get_theme_stylebox("panel").corner_radius_bottom_right > 8)
	g.undo()
	await wait(2)
	ok("undo corners", not n.has_theme_stylebox_override("panel"))
	# A script with every common type
	var f := FileAccess.open("res://scripts/kinds.gd", FileAccess.WRITE)
	f.store_string(CODE)
	f.close()
	EditorInterface.get_resource_filesystem().update_file("res://scripts/kinds.gd")
	n = await add("Node2D")
	g.set_prop("Add script", n, {"script": load("res://scripts/kinds.gd")})
	await wait(6)
	g.settings.show_node(n)
	await wait(4)
	await shot("a_script")
	await in_row("Mood", "Angry")
	ok("enum", n.get("mood") == 1, n.get("mood"))
	await tap_row("Awake")
	ok("bool", n.get("awake") == false)
	await pull("Lives", 90)
	ok("range", n.get("lives") is int and n.get("lives") > 3, n.get("lives"))
	await in_row("Team", "Blue")
	ok("text choice", n.get("team") == "Blue")
	await pull("Speed", 40)
	ok("number", n.get("speed") > 4.6, n.get("speed"))
	w = rows("Words")
	w.edit.text = "one\ntwo"
	w.edit.text_changed.emit()
	ok("list of words", n.get("words") == PackedStringArray(["one", "two"]), n.get("words"))
	await tap_row("Friend")
	await wait(4)
	await b_in("Sprite2D")
	await wait(3)
	ok("another node", n.get("friend") is Sprite2D, n.get("friend"))
	await tap_row("Skin")
	await wait(6)
	var keep := func(c): return c.is_visible_in_tree()
	var box: Control = g.settings.find_children("*", "ColorPicker", true, false).filter(keep)[0]
	box.color_changed.emit(Color.BLUE)
	await wait(2)
	ok("color", n.get("skin") == Color.BLUE)
	# Small and upright
	n = await add("Label")
	g.frame.index = 5
	g.frame.arrange()
	await wait(8)
	await tap(rows("Text").edit)
	await g.get_tree().create_timer(.5).timeout
	await shot("a_mini")
	var e: Rect2 = rows("Text").edit.get_global_rect()
	ok(
		"typing stays above the keyboard",
		e.end.y <= g.size.y - UI_height() + 1 and e.size.y > 40,
		[e, g.size, UI_height()]
	)
	await tap(find("hide", g.frame.keyboard))
	await g.get_tree().create_timer(.4).timeout
	g.frame.upright = true
	g.frame.arrange()
	await wait(8)
	await shot("a_upright")
	await tap(g.add_button)
	await wait(8)
	await shot("a_upright_list")
	ok("list fits upright", g.sheet.get_child(0).get_child(0).get_global_rect().size.x <= g.size.x)
	ok("no errors", ears.heard.is_empty(), ears.heard.slice(0, 8))
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
