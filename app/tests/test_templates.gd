@tool
extends "res://tests/test_touch.gd"
## The templates in the editor, Project settings, and old sticks becoming real ones.
## Run with --gopad-ipad or --gopad-iphone --templates.

const Page := preload("res://addons/gopad/project_manager/project_settings_page.gd")


func shown(name: String) -> Button:
	for b in g.sheet.find_children("*", "Button", true, false):
		if b.text == name and b.is_visible_in_tree():
			return b
	return null


func go_to(f: String) -> void:
	var from := Time.get_ticks_msec()
	g.open_scene(f)
	for i in 150:
		await g.get_tree().create_timer(.1).timeout
		if g.root() and g.root().scene_file_path == f and g.opening == "":
			break
	say("%s took %d ms" % [f.get_file(), Time.get_ticks_msec() - from])
	await wait(12)


func run_ipad() -> void:
	await wait(20)
	var t := "tp_phone_" if g.UI.phone else "tp_"
	for s in [["platformer_3d", "Alligator", "w"], ["platformer_2d", "Alligator", "r"]]:
		await go_to("res://templates/%s.tscn" % s[0])
		var r: Node = g.root()
		ok(s[0] + " opens", r != null and r.scene_file_path.ends_with(s[0] + ".tscn"), r)
		if s[2] == "w":
			await shot(t + "w3d")
			g.set_flat(true)
			await wait(8)
		var j: Control = r.get_node("Screen/Touch controls/Stick")
		var b: Button = r.get_node("Screen/Touch controls/Jump")
		ok(
			"the stick is there in 2D",
			g.flat and j.is_visible_in_tree() and j.size.x > 100 and b.icon != null,
			[g.flat, j.size]
		)
		await shot(t + s[2] + "2d")
		var n: Node = r.get_node("Alligator")
		g.select(n)
		await wait(5)
		await shot(t + s[2] + "alligator")
		g.open_script(n.get_script().resource_path)
		await wait(12)
		g.code.show_blocks(true)
		await wait(10)
		await shot(t + s[2] + "blocks")
		g.code.show_blocks(false)
		await wait(5)
		await shot(t + s[2] + "code")
		ok("no problems in it", g.code.bad < 0, g.code.status.text)
		g.code.leave()
		await wait(4)
	# Project settings
	await tap(g.pill)
	await wait(3)
	await shot(t + "menu")
	await tap(find("Project settings", g.tray))
	await wait(5)
	await shot(t + "settings")
	ok("Project settings opens", g.sheet.visible and shown("Plays first") != null)
	await tap(shown("Plays first"))
	await wait(5)
	await shot(t + "first")
	var other: Button = null
	for b in g.sheet.find_children("*", "Button", true, false):
		if b.text.to_lower().begins_with("platformer 2d"):
			other = b
	ok("lists the scenes", other != null)
	if other:
		await tap(other)
		await wait(5)
		ok(
			"plays first is set",
			g.Ops.main_scene() == "res://templates/platformer_2d.tscn",
			g.Ops.main_scene()
		)
		ok("and the page is back", g.sheet.visible and shown("Plays first") != null)
	for c in g.sheet.find_children("*", "Button", true, false):
		if c.text == "Upright" and c.is_visible_in_tree():
			await tap(c)
			break
	await g.get_tree().create_timer(.8).timeout
	var saved := FileAccess.get_file_as_string("res://project.godot")
	ok(
		"held upright",
		(
			ProjectSettings.get_setting("display/window/size/viewport_width")
			< ProjectSettings.get_setting("display/window/size/viewport_height")
		)
	)
	ok(
		"saved in the project",
		"platformer_2d" in saved or "uid://" in saved,
		saved.substr(saved.find("[application]"), 200)
	)
	g.turn_game(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	var words: LineEdit = null
	for e in g.sheet.find_children("*", "LineEdit", true, false):
		if e.is_visible_in_tree():
			words = e
			break
	# the log lives in a folder with the name
	var was_name: String = ProjectSettings.get_setting("application/config/name")
	words.text = "New name"
	words.text_changed.emit("New name")
	await g.get_tree().create_timer(.8).timeout
	var named := 'config/name="New name"' in FileAccess.get_file_as_string("res://project.godot")
	ProjectSettings.set_setting("application/config/name", was_name)
	ProjectSettings.save()
	ok("the name is saved", named)
	g.sheet.hide()
	# A level from an older GoPad: its stick was only drawn while playing
	var old := FileAccess.get_file_as_string("res://templates/island.tscn")
	var a := old.find('[node name="Stick"')
	var z := old.find('[node name="Coin counter"')
	old = (old.left(a) + old.substr(z)).replace(
		"res://scripts/touch_area.gd", "res://scripts/touch_controls.gd"
	)
	FileAccess.open("res://old_level.tscn", FileAccess.WRITE).store_string(old)
	EditorInterface.get_resource_filesystem().update_file("res://old_level.tscn")
	await go_to("res://old_level.tscn")
	var c: Node = g.root().get_node("Screen/Touch controls")
	ok(
		"an old stick becomes a real one",
		(
			c.get_child_count() == 2
			and c.get_script().resource_path.ends_with("touch_area.gd")
			and c.get_child(0) is VirtualJoystick
		),
		c.get_children()
	)
	g.set_flat(true)
	await wait(8)
	await shot(t + "old2d")
	g.toast("A long message that needs more than one line on a phone held upright")
	await wait(3)
	ok("a long message stays small", g.toast_panel.size.y < 110 * g.UI.scale, g.toast_panel.size)
	await shot(t + "toast")
	g.undo()
	await wait(6)
	ok(
		"undo puts the old one back",
		c.get_child_count() == 0 and c.get_script().resource_path.ends_with("touch_controls.gd")
	)
	g.redo() if g.has_method("redo") else null
	await wait(6)
	g.save_now()
	await wait(10)
	ok(
		"and it is saved",
		'type="VirtualJoystick"' in FileAccess.get_file_as_string("res://old_level.tscn")
	)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
