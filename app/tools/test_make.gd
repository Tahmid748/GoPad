@tool
extends "res://tools/test_files.gd"
# Making a 3D object and saving it to Ready-made. Run with --gopad-ipad --make.

func run_ipad() -> void:
	g.frame.index = 1; g.frame.arrange(); await wait(6); var level: String = g.root().scene_file_path
	await tap(g.add_b); await wait(6); ok("nodes come first", find("Path3D", g.sheet) != null or find("MeshInstance3D", g.sheet) != null); await shot("m_add"); g.sheet.hide()
	await tap(g.pill); await wait(3); await shot("m_tray"); await tap(find("Make", g.tray)); await wait(20); ok("shapes to start with", find_tile("Cube") != null and find_tile("Donut") != null); await shot("m_home")
	await tap(find_tile("Cylinder")); await settle(); await wait(20)
	ok("opens on its own", g.made != "" and g.root().scene_file_path == g.made and g.root() is StaticBody3D and g.play_b.text == "Save", g.made); ok("shape is picked", g.sel is MeshInstance3D, g.sel); ok("straight into Reshape", g.vm.visible and g.vm.shape != null and g.add_b.is_visible_in_tree() and find("Arrange", g.bar) != null); await shot("m_work"); var draft: String = g.made
	await tap(g.add_b); await wait(10); await shot("m_shapes"); await tap(find_tile("Cone")); await wait(6); ok("second shape sits on top", g.sel.name == "Cone" and is_equal_approx(g.sel.position.y, 1.5), g.sel.position); ok("a new shape can be placed first", not g.vm.visible)
	await tap(find("Reshape", g.bar)); await settle(); ok("can be reshaped", g.vm.visible and find("Save as object", g.bar) == null); await shot("m_reshape")
	var low: MeshInstance3D = g.root().get_node("Cylinder"); await click(px(g.vm.cam.unproject_position(low.global_position))); ok("tap another shape to work on it", g.vm.visible and g.vm.sel == low and g.sel == low, g.vm.sel); await tap(find("Arrange", g.bar)); await wait(6); ok("Arrange shows the whole object", not g.vm.visible and g.bar.visible and find("Reshape", g.bar) != null); await shot("m_arrange")
	await tap(g.play_b); await g.get_tree().create_timer(.4).timeout; await wait(1); await shot("m_save"); await name_it("Rocket", "Save"); await settle(); await wait(10)
	ok("saved under its name", FileAccess.file_exists("res://objects/rocket.tscn") and not FileAccess.file_exists(draft)); ok("back in the level", g.root() and g.root().scene_file_path == level and g.made == "" and g.play_b.text == "Play", g.root().scene_file_path if g.root() else "none")
	var n: Node = load("res://objects/rocket.tscn").instantiate(); ok("solid, with both shapes", n.name == "Rocket" and n.get_node_or_null("Collision") != null and n.get_node("Collision").shape is ConcavePolygonShape3D and n.has_node("Cylinder") and n.has_node("Cone"), n.get_children()); n.free()
	await tap(g.add_b); await wait(6); await b_in("Ready-made"); await wait(20); await shot("m_ready"); ok("in Ready-made", find_tile("Rocket") != null); await tap(find_tile("Rocket")); await wait(6); ok("goes in the level", g.sel != null and g.sel.name.begins_with("Rocket") and g.root().scene_file_path == level)
	# Throw one away
	await tap(g.pill); await tap(find("Make", g.tray)); await wait(20); await tap(find_tile("Ball")); await settle(); draft = g.made; await tap(g.pill); await wait(3); await tap(find("3D level", g.tray)); await wait(4); await shot("m_leave"); await b_in("Throw this object away"); await settle(); await wait(10)
	ok("thrown away", not FileAccess.file_exists(draft) and g.root().scene_file_path == level and g.made == "", [draft, g.root().scene_file_path if g.root() else "none"])
	# Change an old one
	await tap(g.pill); await tap(find("Make", g.tray)); await wait(20); var t := find_tile("Rocket"); g.make_ui.body.ensure_control_visible(t); await wait(4); await tap(t); await settle(); ok("opens an old one", g.made == "res://objects/rocket.tscn" and not g.made_new); await tap(g.play_b); await wait(4); await b_in("Save"); await settle(); await wait(10); ok("saves over it", g.root().scene_file_path == level and not FileAccess.file_exists("res://objects/rocket_2.tscn"))
	g.frame.index = 5; g.frame.upright = true; g.frame.arrange(); await wait(8); g.start_making("Cube"); await settle(); await wait(12)
	var top := -1; for i in g.vm.shape.faces.size(): if g.vm.shape.normal(i).y > .9: top = i
	g.vm.picks = [top]; g.vm.redraw(); g.vm.changed.emit(); await wait(6); var r1: Rect2 = g.bar.get_global_rect(); var plus: Rect2 = g.add_b.get_global_rect(); ok("fits upright", r1.position.x >= 0 and r1.end.x <= g.size.x and not r1.intersects(plus), [r1, plus]); g.toast("Hello"); await wait(3); ok("messages leave the switch free", not g.toast_l.get_global_rect().intersects(g.vm.kinds.get_global_rect()), [g.toast_l.get_global_rect(), g.vm.kinds.get_global_rect()]); await shot("m_upright")
	say("DONE fails=%d" % fails); g.get_tree().quit()
