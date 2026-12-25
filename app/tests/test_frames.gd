@tool
extends "res://tests/test_files.gd"
## Animated sprites: adding pictures, cutting a sheet, animations.
## Run with --gopad-ipad --frames.

const Pick := preload("res://addons/gopad/file_system/file_picker.gd")
const LEVEL := "res://my_level.tscn"


func e() -> Control:
	return g.editor


func in_panel(text: String) -> void:
	var b := find(text, e())
	if b == null:
		ok(
			"button " + text,
			false,
			e().find_children("*", "Button", true, false).map(func(x): return x.text)
		)
		return
	await tap(b)
	await wait(4)


func tip(text: String, under: Node) -> Button:
	for b in under.find_children("*", "Button", true, false):
		if b.tooltip_text == text and b.is_visible_in_tree():
			return b
	ok("button with tip " + text, false)
	return null


func hit(text: String, under: Node) -> void:
	var b := tip(text, under)
	if b:
		await tap(b)
		await wait(4)


# nothing sticks out of the screen or is too small to touch
func fits(what: String) -> void:
	await wait(6)
	var r: Rect2 = e().panel.get_global_rect()
	ok(
		what + " fits",
		(
			r.position.x >= 0
			and r.end.x <= g.size.x
			and r.end.y <= g.size.y - 12
			and e().panel.get_combined_minimum_size().x <= r.size.x + 1
		),
		[r, e().panel.get_combined_minimum_size(), g.size]
	)
	var keep := func(b):
		return (
			b.is_visible_in_tree()
			and (b.size.x < 44 or b.size.y < 44 or not r.grow(1).encloses(b.get_global_rect()))
		)
	var convert := func(b): return [b.text, b.tooltip_text, b.get_global_rect()]
	var bad := e().find_children("*", "Button", true, false).filter(keep).map(convert)
	ok(what + " can be touched", bad.is_empty(), bad)


func ball(im: Image, at_px: Vector2i, r: int, c: Color) -> void:
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			if x * x + y * y <= r * r:
				im.set_pixel(at_px.x + x, at_px.y + y, c)


func pictures() -> void:
	DirAccess.make_dir_recursive_absolute("res://pictures")
	var made := []
	for i in 4:
		var im := Image.create(48, 48, false, Image.FORMAT_RGBA8)
		ball(im, Vector2i(24, 34 - i * 6), 10, Color.from_hsv(i * .2, .7, 1))
		im.save_png("res://pictures/walk_%d.png" % (i + 1))
		made.append("res://pictures/walk_%d.png" % (i + 1))
	var s := Image.create(192, 64, false, Image.FORMAT_RGBA8)
	for y in 2:
		for x in 6:
			if y == 0 or x < 4:
				ball(
					s,
					Vector2i(x * 32 + 16, y * 32 + 12 + x),
					9,
					Color.from_hsv(x / 6.0, .8, 1 - y * .4)
				)
				ball(s, Vector2i(x * 32 + 13, y * 32 + 10 + x), 2, Color.BLACK)
	s.save_png("res://pictures/hero.png")
	made.append("res://pictures/hero.png")
	await Pick.import(made)


func level(kind: String, type: String) -> Node:
	Ops.new_scene(kind, LEVEL, "Level")
	EditorInterface.open_scene_from_path(LEVEL)
	await wait(12)
	g.add_node(type, g.root())
	await wait(4)
	return g.sel


func pick(files: Array, several := true) -> void:
	await wait(10)
	for f in files:
		var b := file(f)
		if b == null:
			ok("picture " + f, false)
			return
		g.sheet.get_child(0).get_child(0).body.ensure_control_visible(b)
		await wait(3)
		await tap(b)
		await wait(4)
	if several:
		await b_in("Use these")
	await wait(4)


# Runs the level and returns what the game itself reports.
func in_game(code: String) -> Dictionary:
	DirAccess.remove_absolute(OUT + "two.json")
	var f := FileAccess.open("res://spy.gd", FileAccess.WRITE)
	(
		f
		. store_string(
			(
				'extends Node\nvar t := 0.0\nvar out := {}\nfunc _process(d):\n\tt += d\n%s\n\tif t > 1.0:\n\t\tt = 0.0; var f := FileAccess.open("user://shots/two.json", FileAccess.WRITE); f.store_string(JSON.stringify(out)); f.close()\n'
				% code
			)
		)
	)
	f.close()
	EditorInterface.get_resource_filesystem().update_file("res://spy.gd")
	g.set_prop("Spy", g.root(), {"script": load("res://spy.gd")})
	await wait(2)
	g.play()
	return await spied()


func spied() -> Dictionary:
	DirAccess.remove_absolute(OUT + "two.json")
	for i in 50:
		await g.get_tree().create_timer(.25).timeout
		await wait(1)
		if FileAccess.file_exists(OUT + "two.json"):
			var d = JSON.parse_string(FileAccess.get_file_as_string(OUT + "two.json"))
			if d is Dictionary:
				return d
	return {}


func run_ipad() -> void:
	g.frame.index = 1
	g.frame.upright = false
	g.frame.arrange()
	await wait(6)
	await pictures()
	var n: AnimatedSprite2D = await level("2D scene", "AnimatedSprite2D")
	g.close_side()
	ok("Frames button", find("Frames", g.bar) != null)
	await tap(find("Frames", g.bar))
	await wait(8)
	ok("opens", e() != null)
	await shot("fr_empty")
	await fits("empty")
	# Pictures
	await hit("Pictures", e())
	await pick(
		[
			"res://pictures/walk_1.png",
			"res://pictures/walk_2.png",
			"res://pictures/walk_3.png",
			"res://pictures/walk_4.png"
		]
	)
	await fits("frames")
	await shot("fr_pictures")
	ok(
		"frames made",
		(
			n.sprite_frames != null
			and n.sprite_frames.get_frame_count("default") == 4
			and n.autoplay == "default"
			and n.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		)
	)
	var seen := {}
	for i in 50:
		await wait(1)
		await g.get_tree().create_timer(.02).timeout
		seen[e().twin.frame] = true
	ok(
		"plays in the level",
		seen.size() == 4 and n.frame == 0 and not n.is_playing(),
		[seen, n.frame]
	)
	g.undo()
	await wait(4)
	ok(
		"one undo empties it",
		(
			n.sprite_frames == null
			and n.autoplay == ""
			and n.texture_filter == CanvasItem.TEXTURE_FILTER_PARENT_NODE
			and tip("Pictures", e()) != null
		)
	)
	g.redo()
	await wait(4)
	ok("redo", e().count() == 4 and n.autoplay == "default")
	# Strip
	var spot := func(i: int) -> Vector2: return px(e().strip.global_position + e().strip.middle(i))
	var pic := func(i: int) -> String:
		return n.sprite_frames.get_frame_texture(e().anim, i).resource_path.get_file()
	await click(spot.call(2))
	await wait(4)
	ok("tap picks a frame", e().at == 2 and not e().playing and e().twin.frame == 2)
	await drag(spot.call(2), spot.call(0))
	await wait(4)
	ok(
		"drag moves it",
		(
			[pic.call(0), pic.call(1), pic.call(2)] == ["walk_3.png", "walk_1.png", "walk_2.png"]
			and e().at == 0
		),
		pic.call(0)
	)
	g.undo()
	await wait(3)
	ok("undo puts it back", pic.call(0) == "walk_1.png")
	await click(spot.call(1))
	await in_panel("Copy")
	ok("copy", e().count() == 5 and pic.call(2) == "walk_2.png" and e().at == 2)
	await hit("Hold this frame longer", e())
	await hit("Hold this frame longer", e())
	ok("hold longer", n.sprite_frames.get_frame_duration("default", 2) == 2.0)
	await shot("fr_strip")
	await in_panel("Delete")
	ok("delete", e().count() == 4)
	await in_panel("Repeat")
	ok("repeat off", not n.sprite_frames.get_animation_loop("default"))
	g.undo()
	await wait(3)
	var keep := func(x): return x.has_signal("changed") and "step" in x
	var sp: Control = e().find_children("*", "PanelContainer", true, false).filter(keep)[0]
	var c: Vector2 = sp.get_global_rect().get_center()
	await drag(px(c), px(c + Vector2(24, 0)))
	ok(
		"speed",
		n.sprite_frames.get_animation_speed("default") == 14,
		n.sprite_frames.get_animation_speed("default")
	)
	g.undo()
	await wait(3)
	ok(
		"one undo for speed",
		n.sprite_frames.get_animation_speed("default") == 8,
		n.sprite_frames.get_animation_speed("default")
	)
	# A second animation from a sheet
	await in_panel("New")
	await name_it("run", "Make animation")
	ok("new animation", e().anim == &"run" and n.animation == &"default" and e().count() == 0)
	await fits("empty animation")
	await shot("fr_new")
	await hit("Sprite sheet", e())
	await pick(["res://pictures/hero.png"], false)
	var cut: Control = g.sheet.get_child(0).get_child(0)
	ok("guesses the grid", cut.grid == Vector2i(6, 2), cut.grid)
	await drag(
		px(cut.view.global_position + cut.view.rect(Vector2i(0, 0)).get_center()),
		px(cut.view.global_position + cut.view.rect(Vector2i(3, 0)).get_center())
	)
	await click(px(cut.view.global_position + cut.view.rect(Vector2i(5, 0)).get_center()))
	await click(px(cut.view.global_position + cut.view.rect(Vector2i(1, 0)).get_center()))
	await wait(3)
	ok(
		"tap and drag choose in order",
		str(cut.chosen) == str([Vector2i(0, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(5, 0)]),
		cut.chosen
	)
	await shot("fr_cut")
	await b_in("Use these")
	var a: AtlasTexture = n.sprite_frames.get_frame_texture("run", 1)
	ok(
		"cut",
		(
			e().count() == 4
			and a.region == Rect2(64, 0, 32, 32)
			and a.atlas.resource_path == "res://pictures/hero.png"
		),
		a.region
	)
	await shot("fr_run")
	# Animations
	await hit("Animations", e())
	await shot("fr_anims")
	await hit("Rename run", g.sheet)
	await name_it("dash", "Rename")
	ok("rename", n.sprite_frames.has_animation("dash") and e().anim == &"dash")
	await hit("Copy dash", g.sheet)
	ok("copy animation", n.sprite_frames.has_animation("dash 2"))
	await hit("Delete dash 2", g.sheet)
	ok("delete animation", not n.sprite_frames.has_animation("dash 2"))
	g.sheet.hide()
	await in_panel("Starts by itself")
	ok("starts by itself", n.autoplay == "dash" and n.animation == &"dash")
	ok("says how to play it", e().play_code() == '$AnimatedSprite2D.play("dash")', e().play_code())
	await hit("Animations", e())
	await hit("Rename default", g.sheet)
	await name_it("walk", "Rename")
	g.sheet.hide()
	await wait(3)
	g.undo()
	await wait(3)
	ok(
		"undo a rename",
		n.sprite_frames.has_animation("default") and n.autoplay == "dash" and n.animation == &"dash"
	)
	# Other iPads
	g.frame.index = 5
	g.frame.arrange()
	await wait(6)
	await fits("mini")
	await shot("fr_mini")
	g.frame.upright = true
	g.frame.arrange()
	await wait(6)
	await fits("upright")
	await shot("fr_upright")
	await hit("Add frames", e())
	await hit("Sprite sheet", g.sheet)
	await pick(["res://pictures/hero.png"], false)
	await shot("fr_cut_up")
	cut = g.sheet.get_child(0).get_child(0)
	ok(
		"cutting fits",
		(
			cut.get_global_rect().size.x <= g.size.x
			and cut.get_global_rect().end.y <= g.size.y
			and cut.get_global_rect().position.y >= 0
		),
		cut.get_global_rect()
	)
	g.sheet.hide()
	g.frame.upright = false
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	# Saved without the preview
	if not e().playing:
		e().play_or_stop()
	await g.get_tree().create_timer(.4).timeout
	await wait(1)
	EditorInterface.save_scene()
	await wait(4)
	var t := txt(LEVEL)
	ok(
		"no preview in the file",
		(
			not "frame = " in t
			and not "frame_progress = " in t
			and t.count('type="AnimatedSprite2D"') == 1
			and 'autoplay = "dash"' in t
			and not "self_modulate" in t
		)
	)
	var again: Node = load(LEVEL).instantiate()
	ok(
		"saved scene works",
		(
			again.get_node("AnimatedSprite2D").sprite_frames.get_frame_count("dash") == 4
			and again.get_node("AnimatedSprite2D").get_child_count(true) == 0
		)
	)
	again.free()
	await in_panel("Done")
	await wait(4)
	ok("closes clean", e() == null and n.get_child_count(true) == 0)
	await shot("fr_done")
	g.select(null)
	await click(px(g.viewport_2d.rect_of(n).get_center()))
	ok(
		"tap selects the sprite",
		g.sel == n and is_equal_approx(g.viewport_2d.rect_of(n).size.x, 32 * g.viewport_2d.scl),
		g.viewport_2d.rect_of(n)
	)
	# A file others use is left alone
	var shared: SpriteFrames = n.sprite_frames.duplicate()
	ResourceSaver.save(shared, "res://hero.tres")
	await wait(2)
	g.set_prop("Use file", n, {"sprite_frames": load("res://hero.tres")})
	await wait(6)
	await tap(find("Frames", g.bar))
	await wait(8)
	await shot("fr_file")
	await click(spot.call(0))
	await in_panel("Delete")
	ok(
		"a shared file is not changed",
		(
			load("res://hero.tres").get_frame_count("dash") == 4
			and n.sprite_frames.get_frame_count("dash") == 3
			and n.sprite_frames.resource_path == ""
		)
	)
	# In the game
	await in_panel("Done")
	var d := await in_game(
		"\tvar n = $AnimatedSprite2D; out.anim = n.animation; out.playing = n.is_playing(); out.count = n.sprite_frames.get_frame_count(n.animation)"
	)
	ok(
		"plays by itself in the game",
		d.get("anim") == "dash" and d.get("playing") and d.get("count") == 3,
		d
	)
	g.show_game(false)
	await wait(6)
	await tap(find("Frames", g.bar))
	await wait(6)
	await click(spot.call(0))
	await in_panel("Copy")
	await in_panel("Done")
	g.show_game(true)
	d = await spied()
	d = await spied()
	ok("changes reach the running game", d.get("count") == 4 and d.get("playing"), d)
	EditorInterface.stop_playing_scene()
	await wait(20)
	# 3D
	g.set_flat(false)
	g.add_node("AnimatedSprite3D", g.root())
	await wait(4)
	var n3: Node = g.sel
	await tap(find("Frames", g.bar))
	await wait(6)
	await hit("Pictures", e())
	await pick(["res://pictures/walk_1.png", "res://pictures/walk_2.png"])
	ok(
		"3D sprite",
		(
			n3.sprite_frames.get_frame_count("default") == 2
			and n3.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST
		)
	)
	await shot("fr_3d")
	g.close_editor()
	ok("3D closes clean", n3.get_child_count(true) == 0)
	n3.pixel_size = .05
	n3.position = Vector3(0, 1, 0)
	g.viewport_3d.focus_on(n3)
	g.select(null)
	await wait(6)
	ok(
		"3D sprite can be tapped",
		g.viewport_3d.pick(g.viewport_3d.cam.unproject_position(n3.global_position)) == n3
	)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
