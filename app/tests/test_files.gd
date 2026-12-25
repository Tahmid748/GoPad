@tool
extends "res://tests/test_gopad.gd"
## New nodes, new scenes and organising files.
## Run with --gopad-ipad --files.

const Ops := preload("res://addons/gopad/file_system/file_operations.gd")


func txt(p: String) -> String:
	return FileAccess.get_file_as_string(p)


func b_in(text: String) -> void:
	var b := find(text, g.sheet)
	if b == null:
		ok(
			"button " + text,
			false,
			g.sheet.find_children("*", "Button", true, false).map(func(x): return x.text)
		)
		return
	for s in g.sheet.find_children("*", "ScrollContainer", true, false):
		if s.is_ancestor_of(b):
			s.ensure_control_visible(b)
	await wait(3)
	await tap(b)
	await wait(4)


func file(p: String) -> Button:
	for b in g.sheet.find_children("*", "Button", true, false):
		if b.get_meta("path", "") == p:
			return b
	return null


func hit_file(p: String, more := false) -> void:
	var b := file(p)
	if b == null:
		ok("tile " + p, false)
		return
	g.files_ui.body.ensure_control_visible(b)
	await wait(3)
	await tap(b.find_children("*", "Button", true, false)[0] if more else b)
	await wait(4)


func name_it(text: String, button: String) -> void:
	var box: LineEdit = g.sheet.find_children("*", "LineEdit", true, false)[0]
	box.text = text
	await b_in(button)
	await wait(10)


# Ends on process_frame, not inside the timer's own signal: saving a scene there runs the main loop again, which frees the timer twice and crashes Godot.
func settle() -> void:
	for i in 40:
		await wait(4)
		if not EditorInterface.get_resource_filesystem().is_scanning():
			await g.get_tree().create_timer(.3).timeout
			await wait(1)
			return


func run_ipad() -> void:
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	var r: Node = g.root()
	await g.get_tree().create_timer(.5).timeout
	await tap(g.pill)
	var names: Array = g.tray.find_children("*", "Button", true, false).map(func(b): return b.text)
	await shot("f_menu")
	ok(
		"menu",
		(
			"2D" in names
			and "New scene" in names
			and not "Settings" in names
			and not "2D and UI" in names
		),
		names
	)
	await tap(g.pill)
	# Colors
	var crate: Node3D = r.get_node("Crate 3")
	var main: MeshInstance3D = crate.get_node("Main")
	var old: Color = main.get_active_material(0).albedo_color
	g.select(crate)
	await wait(3)
	await tap(find("Settings", g.bar))
	await wait(6)
	var cb: Control = g.settings.find_children("*", "ColorPicker", true, false)[0].get_parent()
	ok(
		"color starts as the object's",
		cb.value.is_equal_approx(old) and not cb.picker.visible,
		[cb.value, old]
	)
	await shot("f_color_shut")
	var sc: ScrollContainer = g.settings.find_children("*", "ScrollContainer", true, false)[0]
	sc.ensure_control_visible(cb.bar)
	await wait(4)
	await tap(cb.bar)
	await wait(8)
	ok(
		"tapping opens the picker",
		(
			cb.picker.visible
			and g.settings.get_global_rect().end.x <= g.size.x
			and g.settings.get_combined_minimum_size().x <= g.settings.size.x
		),
		[g.settings.get_global_rect(), g.settings.get_combined_minimum_size()]
	)
	sc.scroll_vertical = 10000
	await wait(4)
	await shot("f_color_end")
	sc.ensure_control_visible(cb.bar)
	await wait(4)
	await shot("f_color")
	var sq: Rect2 = Rect2()
	for x in cb.picker.find_children("*", "Control", true, false):
		if x.is_visible_in_tree() and x.size.x > 150 and x.size.y > 150 and not x is Container:
			sq = x.get_global_rect()
			say("area %s %s" % [x.get_class(), sq])
	await drag(
		px(sq.position + sq.size * Vector2(.3, .3)), px(sq.position + sq.size * Vector2(.8, .2))
	)
	await wait(4)
	var mid: Color = main.get_active_material(0).albedo_color
	ok(
		"dragging in it colors the object",
		not mid.is_equal_approx(old) and cb.value.is_equal_approx(mid),
		mid
	)
	cb.picker.color_changed.emit(Color("12ab9f"))
	await wait(3)
	ok("any color works", main.get_active_material(0).albedo_color.is_equal_approx(Color("12ab9f")))
	await shot("f_color_set")
	await tap(g.undo_button)
	await wait(4)
	ok(
		"one undo takes it all back",
		(
			main.get_active_material(0).albedo_color.is_equal_approx(old)
			and cb.value.is_equal_approx(old)
		),
		[main.get_active_material(0).albedo_color, cb.value]
	)
	await tap(cb.bar)
	g.settings.closed.emit()
	g.select(null)
	await wait(3)
	# Script button beside each node
	await tap(g.side_tab)
	await g.get_tree().create_timer(.4).timeout
	await shot("f_nodes")
	var it: TreeItem = g.tree.get_root().get_first_child()
	while it.get_text(0) != "Player":
		it = it.get_next()
	ok(
		"script button on nodes with scripts",
		it.get_button_count(1) == 2 and it.get_button_by_id(1, 1) >= 0
	)
	var a: Rect2 = g.tree.get_item_area_rect(it, 1, it.get_button_by_id(1, 1))
	await click(px(g.tree.global_position + a.get_center()))
	await wait(6)
	ok("it opens the script", g.code.visible and g.code.path.ends_with("player.gd"), g.code.path)
	g.code.leave()
	await g.get_tree().create_timer(.4).timeout
	await tap(g.side_tab)
	await g.get_tree().create_timer(.4).timeout
	it = g.tree.get_root().get_first_child()
	var top: Node = it.get_metadata(0)
	a = g.tree.get_item_area_rect(it, 1, it.get_button_by_id(1, 0))
	await click(px(g.tree.global_position + a.get_center()))
	await wait(4)
	ok("eye hides it", not top.visible)
	g.undo()
	ok("undo shows it", top.visible)
	await tap(find("Scripts", g.side))
	await wait(4)
	ok("scripts tab", g.side_kind == "scripts" and find("Player", g.side) != null)
	await shot("f_scripts")
	await tap(find("Nodes", g.side))
	await wait(4)
	# Add a node inside another
	var slime: Node = r.get_node("Slime")
	g.select(slime)
	await wait(3)
	await tap(find("Add node", g.side))
	await wait(6)
	await shot("f_addnode")
	await b_in("OmniLight3D")
	ok(
		"node goes inside the picked one",
		g.sel is OmniLight3D and g.sel.get_parent() == slime and g.sel.owner == r,
		g.sel
	)
	var li: TreeItem = g.tree.get_selected()
	ok(
		"list shows it",
		li != null and li.get_metadata(0) == g.sel and not li.get_parent().collapsed
	)
	g.undo()
	ok("undo removes it", slime.find_children("OmniLight3D*", "", false, false).is_empty())
	await tap(g.side_tab)
	g.select(null)
	await g.get_tree().create_timer(.4).timeout
	await tap(g.add_button)
	await wait(6)
	await b_in("Ready-made")
	ok("ready-made objects", find_tile("Crate") != null and find_tile("Island") == null)
	await shot("f_ready")
	await b_in("Nodes")
	var box: LineEdit = g.sheet.find_children("*", "LineEdit", true, false)[0]
	await tap(box)
	await g.get_tree().create_timer(.4).timeout
	for k in ["p", "a", "t", "h"]:
		await tap(find(k, g.frame.keyboard))
	await wait(4)
	var p: Control = g.sheet.get_child(0).get_child(0)
	ok(
		"search with keyboard",
		(
			find("Path3D", g.sheet) != null
			and p.get_global_rect().end.y <= g.size.y - UI_height() + 1
			and p.get_global_rect().position.y >= 0
		),
		p.get_global_rect()
	)
	await shot("f_search")
	await b_in("Path3D")
	ok("found node added", g.sel is Path3D and g.sel.get_parent() == r)
	g.undo()
	# Folders
	await tap(g.pill)
	await tap(find("Files", g.tray))
	await wait(20)
	await shot("f_files")
	ok(
		"files show folders",
		(
			file("res://objects") != null
			and file("res://scripts") != null
			and file("res://addons") == null
			and file("res://island.tscn") != null
		)
	)
	await b_in("New")
	await shot("f_new")
	await b_in("Folder")
	await g.get_tree().create_timer(.4).timeout
	await shot("f_name")
	await name_it("My levels", "Make folder")
	await settle()
	ok(
		"new folder",
		DirAccess.dir_exists_absolute("res://my_levels") and g.files_ui.dir == "res://my_levels"
	)
	await shot("f_empty")
	await tap(g.files_ui.get_child(0).get_child(0).get_child(0))
	await wait(4)
	# Move the open level there; everything must still work
	await hit_file("res://island.tscn", true)
	await shot("f_filemenu")
	await b_in("Move to a folder")
	await shot("f_move")
	await b_in("My Levels")
	await settle()
	ok(
		"level moved and still open",
		(
			FileAccess.file_exists("res://my_levels/island.tscn")
			and not FileAccess.file_exists("res://island.tscn")
			and g.root()
			and g.root().scene_file_path == "res://my_levels/island.tscn"
		),
		g.root().scene_file_path if g.root() else "none"
	)
	ok(
		"starting scene follows",
		Ops.main_scene() == "res://my_levels/island.tscn",
		Ops.main_scene()
	)
	await b_in("Select")
	await hit_file("res://scripts")
	await hit_file("res://objects")
	await shot("f_select")
	await b_in("Move")
	await b_in("New folder")
	await name_it("Parts", "Make it and move")
	await settle()
	r = g.root()
	ok(
		"folders grouped",
		(
			FileAccess.file_exists("res://parts/objects/crate.tscn")
			and FileAccess.file_exists("res://parts/scripts/player.gd")
			and not DirAccess.dir_exists_absolute("res://objects")
		)
	)
	ok(
		"level keeps its parts",
		(
			r != null
			and r.get_node("Player").get_script().resource_path == "res://parts/scripts/player.gd"
			and r.get_node("Player").scene_file_path == "res://parts/objects/player.tscn"
		),
		(
			[r.get_node("Player").get_script().resource_path, r.get_node("Player").scene_file_path]
			if r
			else []
		)
	)
	EditorInterface.save_scene()
	await wait(4)
	var bad := []
	for f in Ops.all_files():
		if f.get_extension() in ["tscn", "gd"]:
			for q in ['"res://objects', '"res://scripts', '"res://island']:
				if q in txt(f):
					bad.append([f, q])
	for f in Ops.all_files():
		for d in Ops.needs(f):
			if not FileAccess.file_exists(d):
				bad.append([f, d])
	ok("no old paths left", bad.is_empty(), bad.slice(0, 4))
	await hit_file("res://parts")
	await hit_file("res://parts/objects")
	await wait(20)
	await shot("f_objects")
	await hit_file("res://parts/objects/crate.tscn", true)
	await b_in("Rename")
	await name_it("Wooden box", "Rename")
	await settle()
	ok("rename", FileAccess.file_exists("res://parts/objects/wooden_box.tscn"))
	await hit_file("res://parts/objects/wooden_box.tscn", true)
	await b_in("Make a copy")
	await settle()
	ok(
		"copy",
		(
			FileAccess.file_exists("res://parts/objects/wooden_box_copy.tscn")
			and load("res://parts/objects/wooden_box_copy.tscn") != null
		)
	)
	await hit_file("res://parts/objects/wooden_box_copy.tscn", true)
	await b_in("Put in this scene")
	ok(
		"placed, still linked",
		g.sel and g.sel.scene_file_path == "res://parts/objects/wooden_box_copy.tscn",
		g.sel
	)
	g.undo()
	g.files_ui.dir = "res://parts/objects"
	g.open_files()
	await wait(6)
	await hit_file("res://parts/objects/slime.tscn", true)
	await b_in("Delete")
	await shot("f_delete")
	await b_in("Keep")
	ok("keep keeps it", FileAccess.file_exists("res://parts/objects/slime.tscn"))
	ok(
		"knows who uses it",
		(
			Ops.users(["res://parts/objects/slime.tscn"])
			== [
				"res://my_levels/island.tscn",
				"res://templates/island.tscn",
				"res://templates/platformer_3d.tscn"
			]
		),
		Ops.users(["res://parts/objects/slime.tscn"])
	)
	g.files_ui.go("res://parts/objects")
	await wait(3)
	await hit_file("res://parts/objects/wooden_box_copy.tscn", true)
	await b_in("Delete")
	await b_in("Delete")
	await settle()
	ok("delete", not FileAccess.file_exists("res://parts/objects/wooden_box_copy.tscn"))
	# New scenes of each kind
	g.sheet.hide()
	for k in Ops.SCENES:
		await tap(g.pill)
		await tap(find("New scene", g.tray))
		await wait(3)
		g.files_ui.dir = "res://my_levels"
		g.files_ui.new_page()
		await wait(3)
		await b_in(k[0])
		await name_it("My " + k[0], "Make scene")
		await wait(10)
		ok(
			"new " + k[0],
			(
				g.root()
				and g.root().scene_file_path == "res://my_levels/my_%s.tscn" % k[0].to_snake_case()
				and g.flat == (k[0] in ["2D scene", "UI screen"])
				and not g.sheet.visible
			),
			g.root().scene_file_path if g.root() else ""
		)
		await shot("f_scene_" + k[0].left(2) + str(Ops.SCENES.find(k)))
	g.open_nodes()
	await wait(4)
	await b_in("Button")
	ok("UI node in a UI screen", g.sel is Button and g.sel.get_parent() == g.root(), g.sel)
	await shot("f_ui")
	EditorInterface.open_scene_from_path("res://my_levels/my_3d_object.tscn")
	await wait(8)
	g.open_nodes()
	await wait(4)
	await b_in("MeshInstance3D")
	await shot("f_object")
	ok("shape is visible", g.sel is MeshInstance3D and g.sel.mesh != null)
	# The moved game still runs
	EditorInterface.open_scene_from_path("res://my_levels/island.tscn")
	await wait(10)
	DirAccess.remove_absolute(OUT + "game.json")
	await tap(g.play_button)
	for i in 24:
		if g.live.linked:
			break
		await g.get_tree().create_timer(.5).timeout
	var s := await game()
	ok(
		"moved game runs",
		s.get("speed", 0) == 5.0 and "Player" in s.get("names", []),
		s.get("names", [])
	)
	EditorInterface.stop_playing_scene()
	await wait(20)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
