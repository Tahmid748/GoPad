@tool
extends "res://tests/test_files.gd"
## Making a 3D object and saving it to Ready-made.
## Run with --gopad-ipad --make.


func shift_drag(a: Vector2, b: Vector2) -> void:
	for i in 12:
		var e: InputEventMouse = (
			InputEventMouseButton.new() if i in [0, 11] else InputEventMouseMotion.new()
		)
		e.position = px(a.lerp(b, clampf((i - 1) / 9.0, 0, 1)))
		e.shift_pressed = true
		if e is InputEventMouseButton:
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = i == 0
		w.push_input(e, true)
		await wait(1)


var bye := false


func run_ipad() -> void:
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	var level: String = g.root().scene_file_path
	await tap(g.add_button)
	await wait(6)
	ok(
		"nodes come first",
		find("Path3D", g.sheet) != null or find("MeshInstance3D", g.sheet) != null
	)
	await shot("m_add")
	g.sheet.hide()
	await tap(g.pill)
	await wait(3)
	await shot("m_tray")
	await tap(find("Make", g.tray))
	await wait(20)
	ok("shapes to start with", find_tile("Cube") != null and find_tile("Donut") != null)
	await shot("m_home")
	await tap(find_tile("Cylinder"))
	await settle()
	await wait(20)
	ok(
		"opens on its own",
		(
			g.made != ""
			and g.root().scene_file_path == g.made
			and g.root() is StaticBody3D
			and g.play_button.text == "Save"
		),
		g.made
	)
	ok("shape is picked", g.sel is MeshInstance3D, g.sel)
	ok(
		"straight into Reshape",
		(
			g.model_viewport.visible
			and g.model_viewport.shape != null
			and g.add_button.is_visible_in_tree()
			and find("Arrange", g.bar) != null
		)
	)
	await shot("m_work")
	var draft: String = g.made
	await tap(g.add_button)
	await wait(10)
	await shot("m_shapes")
	await tap(find_tile("Cone"))
	await wait(6)
	ok(
		"second shape sits on top",
		g.sel.name == "Cone" and is_equal_approx(g.sel.position.y, 1.5),
		g.sel.position
	)
	ok("a new shape can be placed first", not g.model_viewport.visible)
	await tap(find("Reshape", g.bar))
	await settle()
	ok("can be reshaped", g.model_viewport.visible and find("Save as object", g.bar) == null)
	await shot("m_reshape")
	var low: MeshInstance3D = g.root().get_node("Cylinder")
	await click(px(g.model_viewport.cam.unproject_position(low.global_position)))
	ok(
		"tap another shape to work on it",
		g.model_viewport.visible and g.model_viewport.sel == low and g.sel == low,
		g.model_viewport.sel
	)
	await tap(find("Arrange", g.bar))
	await wait(6)
	ok(
		"Arrange shows the whole object",
		not g.model_viewport.visible and g.bar.visible and find("Reshape", g.bar) != null
	)
	await shot("m_arrange")
	await tap(g.play_button)
	await g.get_tree().create_timer(.4).timeout
	await wait(1)
	await shot("m_save")
	await name_it("Rocket", "Save")
	await settle()
	await wait(10)
	ok(
		"the object is closed",
		Array(EditorInterface.get_open_scenes()) == [level],
		EditorInterface.get_open_scenes()
	)
	ok(
		"saved under its name",
		FileAccess.file_exists("res://objects/rocket.tscn") and not FileAccess.file_exists(draft)
	)
	ok(
		"back in the level",
		(
			g.root()
			and g.root().scene_file_path == level
			and g.made == ""
			and g.play_button.text == "Play"
		),
		g.root().scene_file_path if g.root() else "none"
	)
	var n: Node = load("res://objects/rocket.tscn").instantiate()
	ok(
		"solid, with both shapes",
		(
			n.name == "Rocket"
			and n.get_node_or_null("Collision") != null
			and n.get_node("Collision").shape is ConcavePolygonShape3D
			and n.has_node("Cylinder")
			and n.has_node("Cone")
		),
		n.get_children()
	)
	n.free()
	await tap(g.add_button)
	await wait(6)
	await b_in("Ready-made")
	await wait(20)
	await shot("m_ready")
	ok("in Ready-made", find_tile("Rocket") != null)
	await tap(find_tile("Rocket"))
	await wait(6)
	ok(
		"goes in the level",
		g.sel != null and g.sel.name.begins_with("Rocket") and g.root().scene_file_path == level
	)
	# Getting around in Make, and back
	await tap(g.pill)
	await tap(find("Make", g.tray))
	await wait(20)
	await tap(find_tile("Cube"))
	await settle()
	await wait(20)
	g.model_viewport.tilt = .1
	g.model_viewport.yaw = 0
	g.model_viewport.aim()
	await tap(find("Arrange", g.bar))
	await wait(6)
	var v: Control = g.viewport_3d
	var cube: Node3D = g.sel
	ok(
		"Arrange looks from the same side",
		is_equal_approx(v.tilt, .1) and is_equal_approx(v.yaw, 0),
		[v.tilt, v.yaw]
	)
	var at: Vector2 = v.cam.unproject_position(v.bounds(cube).get_center())
	var was := cube.position
	await drag(px(at), px(at + Vector2(60, -120)))
	await wait(3)
	var by := cube.position - was
	ok(
		"drag moves it up and across, never away",
		by.y > .2 and by.x > .1 and absf(by.z) < .001 and by.length() < 3,
		by
	)
	await shot("m_drag")
	g.select(null)
	was = cube.position
	var yaw: float = v.yaw
	at = v.cam.unproject_position(v.bounds(cube).get_center())
	await drag(px(at), px(at + Vector2(80, 0)))
	ok("a shape you didn't tap stays put", cube.position == was and v.yaw != yaw)
	for i in 4:
		await drag(px(Vector2(200, 650)), px(Vector2(200, 350)))
	ok("can look from below", v.tilt < -.6, v.tilt)
	await shot("m_below")
	v.tilt = .1
	v.yaw = 0
	v.aim()
	var from: Vector3 = v.target
	await shift_drag(Vector2(500, 400), Vector2(500, 500))
	ok(
		"Shift and drag moves up and down",
		v.target.y > from.y + .2 and absf(v.target.z - from.z) < .2,
		v.target - from
	)
	from = v.target
	await shift_drag(Vector2(500, 400), Vector2(600, 400))
	ok("and sideways", v.target.x < from.x - .2, v.target - from)
	v.target = Vector3(80, 0, 0)
	v.aim()
	await g.get_tree().create_timer(.5).timeout
	await wait(2)
	ok("a way back shows up", g.find_button.visible)
	await shot("m_lost")
	await tap(find("Back to the object", g.find_button))
	await g.get_tree().create_timer(.5).timeout
	ok(
		"and brings you back",
		not v.lost() and not g.find_button.visible and v.target.length() < 4,
		v.target
	)
	for i in 60:
		v.zoom(.8, Vector2.ZERO)
	ok("can't get endlessly far", v.dist < 20, v.dist)
	v.find()
	g.select(cube)
	g.reshape()
	await wait(6)
	g.model_viewport.target = Vector3(0, 50, 0)
	g.model_viewport.aim()
	await g.get_tree().create_timer(.5).timeout
	ok("also in Reshape", g.find_button.visible)
	await tap(find("Back to the object", g.find_button))
	await wait(4)
	ok("back in Reshape", not g.model_viewport.lost())
	await tap(g.pill)
	await wait(3)
	await tap(find("3D level", g.tray))
	await wait(4)
	await b_in("Throw this object away")
	await settle()
	await wait(20)
	await g.get_tree().create_timer(.5).timeout
	ok(
		"level can be seen",
		not g.viewport_3d.lost() and not g.find_button.visible,
		[
			g.viewport_3d.lost(),
			g.find_button.visible,
			g.viewport_3d.bounds(g.root()),
			g.viewport_3d.target,
			g.viewport_3d.dist,
			g.viewport_3d.size,
			g.made,
			g.root().name
		]
	)
	v.target = Vector3(120, 0, 120)
	v.aim()
	await g.get_tree().create_timer(.5).timeout
	await wait(2)
	ok("lost over the sea", g.find_button.visible)
	await tap(find("Back to the level", g.find_button))
	await g.get_tree().create_timer(.5).timeout
	ok("back to the level", not g.find_button.visible)
	await shot("m_back")
	g.add_at = v.cam.unproject_position(Vector3(4, 0, 3))
	g.add_object("res://objects/cube.tscn")
	await wait(4)
	v.tilt = .06
	v.focus_on(g.sel)
	await wait(3)
	was = g.sel.position
	at = v.cam.unproject_position(v.bounds(g.sel).get_center())
	await drag(px(at), px(at + Vector2(0, -60)))
	ok(
		"a low view doesn't fling things in a level",
		g.sel.position.distance_to(was) < 8,
		g.sel.position - was
	)
	g.undo()
	g.undo()
	v.tilt = .5
	v.aim()
	await wait(4)
	# An object opened as a scene is not a level
	g.open_scene("res://objects/rocket.tscn")
	await settle()
	await wait(10)
	await tap(g.pill)
	await wait(3)
	await tap(find("3D level", g.tray))
	await settle()
	await wait(10)
	ok(
		"3D level leads from an object to the level",
		g.root().scene_file_path == level and g.made == "",
		g.root().scene_file_path
	)
	g.open_scene("res://objects/rocket.tscn")
	await settle()
	await wait(10)
	g.edit_made("res://objects/rocket.tscn")
	await settle()
	await wait(10)
	await tap(g.play_button)
	await wait(4)
	await b_in("Save")
	await settle()
	await wait(10)
	ok("so does saving it", g.root().scene_file_path == level, g.root().scene_file_path)
	# Every way out asks first
	var rocket := "res://objects/rocket.tscn"
	var bytes := FileAccess.get_file_as_bytes(rocket)
	g.edit_made(rocket)
	await settle()
	await wait(10)
	g.end_reshape()
	await wait(4)
	ok(
		"nothing to save yet",
		not g.unsaved(),
		[
			g.saved_at,
			g.hist().get_version(),
			EditorInterface.get_open_scenes(),
			EditorInterface.get_unsaved_scenes()
		]
	)
	await tap(g.pill)
	await wait(3)
	await tap(find("3D level", g.tray))
	await settle()
	await wait(10)
	ok(
		"unchanged: just leaves",
		g.made == "" and g.root().scene_file_path == level and not g.sheet.visible
	)
	g.edit_made(rocket)
	await settle()
	await wait(10)
	g.end_reshape()
	g.add_shape("Ball")
	await wait(6)
	ok(
		"a change counts",
		g.unsaved(),
		[
			g.saved_at,
			g.hist().get_version(),
			EditorInterface.get_open_scenes(),
			EditorInterface.get_unsaved_scenes()
		]
	)
	var close: Button = g.frame.top.get_child(0).get_child(-1)
	await click(close.get_global_rect().get_center())
	await wait(6)
	ok(
		"closing the window asks",
		(
			g.sheet.visible
			and find("Leave without saving", g.sheet) != null
			and find("Save to Ready-made", g.sheet) != null
		)
	)
	await shot("m_warn")
	await b_in("Keep editing")
	ok("keep editing goes on", g.made == rocket and not g.sheet.visible and g.unsaved())
	g.open_scene(level)
	await wait(6)
	ok(
		"opening another scene asks",
		g.sheet.visible and g.made == rocket and find("Leave without saving", g.sheet) != null
	)
	await b_in("Keep editing")
	var other: String = OS.get_user_data_dir().path_join("other")
	DirAccess.make_dir_recursive_absolute(other)
	var cf := FileAccess.open(other + "/project.godot", FileAccess.WRITE)
	cf.store_string("config_version=5\n")
	cf.close()
	g.open_project(other)
	await wait(6)
	ok(
		"so does another project",
		g.sheet.visible and not g.leaving and find("Leave without saving", g.sheet) != null
	)
	ok("nothing was written meanwhile", FileAccess.get_file_as_bytes(rocket) == bytes)
	await b_in("Keep editing")
	DirAccess.remove_absolute(other + "/project.godot")
	DirAccess.remove_absolute(other)
	g.open_scene(level)
	await wait(6)
	await b_in("Leave without saving")
	await settle()
	await wait(10)
	ok(
		"left as it was",
		g.root().scene_file_path == level and FileAccess.get_file_as_bytes(rocket) == bytes
	)
	g.edit_made(rocket)
	await settle()
	await wait(10)
	g.end_reshape()
	ok("the change is gone", not g.root().has_node("Ball"), g.root().get_children())
	g.add_shape("Ball")
	await wait(6)
	await tap(g.pill)
	await wait(3)
	await tap(find("Save", g.tray))
	await settle()
	ok(
		"the menu's Save saves it and stays",
		not g.unsaved() and g.made == rocket and FileAccess.get_file_as_bytes(rocket) != bytes
	)
	g.undo()
	await wait(4)
	g.save_now()
	await settle()
	await tap(g.pill)
	await wait(3)
	await tap(find("3D level", g.tray))
	await settle()
	await wait(10)
	# Throw one away
	await tap(g.pill)
	await tap(find("Make", g.tray))
	await wait(20)
	await tap(find_tile("Ball"))
	await settle()
	draft = g.made
	await tap(g.pill)
	await wait(3)
	await tap(find("3D level", g.tray))
	await wait(4)
	await shot("m_leave")
	await b_in("Throw this object away")
	await settle()
	await wait(10)
	ok(
		"thrown away",
		not FileAccess.file_exists(draft) and g.root().scene_file_path == level and g.made == "",
		[draft, g.root().scene_file_path if g.root() else "none"]
	)
	# Change an old one
	await tap(g.pill)
	await tap(find("Make", g.tray))
	await wait(20)
	var t := find_tile("Rocket")
	g.make_ui.body.ensure_control_visible(t)
	await wait(4)
	await tap(t)
	await settle()
	ok("opens an old one", g.made == "res://objects/rocket.tscn" and not g.made_new)
	await tap(g.play_button)
	await wait(4)
	await b_in("Save")
	await settle()
	await wait(10)
	ok(
		"saves over it",
		(
			g.root().scene_file_path == level
			and not FileAccess.file_exists("res://objects/rocket_2.tscn")
		)
	)
	g.frame.index = 5
	g.frame.upright = true
	g.frame.arrange()
	await wait(8)
	g.start_making("Cube")
	await settle()
	await wait(12)
	var top := -1
	for i in g.model_viewport.shape.faces.size():
		if g.model_viewport.shape.normal(i).y > .9:
			top = i
	g.model_viewport.picks = [top]
	g.model_viewport.redraw()
	g.model_viewport.changed.emit()
	await wait(6)
	var r1: Rect2 = g.bar.get_global_rect()
	var plus: Rect2 = g.add_button.get_global_rect()
	ok(
		"fits upright",
		r1.position.x >= 0 and r1.end.x <= g.size.x and not r1.intersects(plus),
		[r1, plus]
	)
	g.toast("Hello")
	await wait(3)
	ok(
		"messages leave the switch free",
		not g.toast_panel.get_global_rect().intersects(g.model_viewport.kinds.get_global_rect()),
		[g.toast_panel.get_global_rect(), g.model_viewport.kinds.get_global_rect()]
	)
	await shot("m_upright")
	g.tree_exiting.connect(
		func():
			ok("closed, and thrown away", bye and not FileAccess.file_exists(draft), draft)
			say("DONE fails=%d" % fails)
	)
	draft = g.made
	close = g.frame.top.get_child(0).get_child(-1)
	await click(close.get_global_rect().get_center())
	await wait(6)
	ok("a new object asks too", g.sheet.visible)
	await shot("m_warn_new")
	bye = true
	await b_in("Throw this object away")
