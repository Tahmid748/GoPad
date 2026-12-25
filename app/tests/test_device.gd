@tool
extends "res://tests/test_files.gd"
# What only happens on a real iPad: being closed in the background, no recycle bin, no second program. Run with --device.
const Ops2 := preload("res://addons/gopad/file_system/file_operations.gd")


func run_ipad() -> void:
	await wait(20)
	var r: Node = g.root()
	Ops2.on_device = true
	const LEVEL := "res://island.tscn"
	var c: Node3D = r.get_node("Crate 3")
	g.select(c)
	g.set_prop("Move", c, {"position": Vector3(3.25, 0, 1)})
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await settle()
	ok("level is kept when you leave the app", "3.25" in FileAccess.get_file_as_string(LEVEL))
	g.undo()
	await wait(4)
	ok("undo still works after that", c.position.x != 3.25, c.position)
	# half a drag
	mouse(px(at(c)), true)
	await wait(2)
	move(px(at(c)) + Vector2(80, 0))
	await wait(2)
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await settle()
	ok("no finger left behind", g.viewport_3d.pts.is_empty() and g.viewport_3d.one.is_empty())
	mouse(px(at(c)), false)
	await wait(3)
	# code, also with a mistake in it
	g.open_script("res://scripts/coin.gd")
	g.code.show_blocks(false)
	await wait(6)
	g.code.code.set_caret_line(0)
	g.code.code.insert_text_at_caret("# kept\n")
	await wait(2)
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await settle()
	ok("code is kept", FileAccess.get_file_as_string("res://scripts/coin.gd").begins_with("# kept"))
	g.code.leave()
	await wait(4)
	# an object you made: kept, but Leave without saving still goes back
	var f := "res://objects/crate.tscn"
	var before := FileAccess.get_file_as_string(f)
	g.edit_made(f)
	await wait(20)
	g.end_reshape()
	var part: Node3D = g.root().find_children("*", "MeshInstance3D", true, false)[0]
	g.set_prop("Move", part, {"position": Vector3(0, 7.5, 0)})
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await settle()
	ok(
		"object is kept",
		FileAccess.get_file_as_string(f) != before and FileAccess.file_exists(g.BEFORE)
	)
	ok("and still counts as not saved", g.unsaved())
	g.leave_making(g.to_level)
	await wait(6)
	await b_in("Leave without saving")
	await settle()
	await wait(10)
	ok(
		"leaving without saving puts it back",
		FileAccess.get_file_as_string(f) == before and not FileAccess.file_exists(g.BEFORE)
	)
	var again: Node = load(f).instantiate()
	ok(
		"also for the level",
		again.find_children("*", "MeshInstance3D", true, false)[0].position.y != 7.5
	)
	again.free()
	g.edit_made(f)
	await wait(20)
	g.end_reshape()
	part = g.root().find_children("*", "MeshInstance3D", true, false)[0]
	g.set_prop("Move", part, {"position": Vector3(0, 7.5, 0)})
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await settle()
	g.save_now()
	await settle()
	ok("saving settles it", not g.unsaved() and not FileAccess.file_exists(g.BEFORE))
	await g.back_to_level()
	await wait(10)
	# deleting without a recycle bin
	DirAccess.make_dir_recursive_absolute("res://junk/deep")
	for n in ["res://junk/a.txt", "res://junk/deep/b.txt", "res://junk/.hidden"]:
		FileAccess.open(n, FileAccess.WRITE).close()
	ok(
		"a folder can be deleted",
		Ops2.trash(["res://junk"]) == "" and not DirAccess.dir_exists_absolute("res://junk")
	)
	ok("and it says it is for good", "can't" in Ops2.bin_note())
	# what isn't there yet says so
	g.play()
	await wait(4)
	ok(
		"Play says it isn't ready",
		(
			g.toast_panel.visible
			and "isn't ready" in said()
			and not EditorInterface.is_playing_scene()
		),
		said()
	)
	g.open_project(OS.get_user_data_dir())
	await wait(2)
	ok("so does changing project", not g.leaving and "Changing project" in said(), said())
	Ops2.on_device = false
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func said() -> String:
	return g.toast_panel.get_child(0).get_child(0).text


func move(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	m.button_mask = MOUSE_BUTTON_MASK_LEFT
	w.push_input(m, true)
