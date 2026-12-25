@tool
extends "res://tests/test_files.gd"
# Painting on 3D objects with simulated fingers. Run with --gopad-ipad --paint.

const Sheet := preload("res://addons/gopad/modeler/paint/paint_texture.gd")
const Doc := preload("res://addons/gopad/modeler/paint/paint_document.gd")
const Tips := preload("res://addons/gopad/modeler/paint/paint_brush.gd")


func e() -> Control:
	return g.editor


func spot(m: Node3D, p: Vector3) -> Vector2:
	return px(g.viewport_3d.cam.unproject_position(m.global_transform * p))


# what the part shows here, read from what is really on it
func col(m: MeshInstance3D, p: Vector3) -> Color:
	var d: RefCounted = Doc.open(m)
	var best := 0
	var least := INF
	for i in d.patches.size():
		var x: float = d.closest(d.patches[i], p * d.aspect).distance_to(p * d.aspect)
		if x < least:
			least = x
			best = i
	return d.color_at({"at": p * d.aspect, "patch": best})


func like(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < .06


func tool_b(tip: String) -> Button:
	for b in e().find_children("*", "Button", true, false):
		if b.tooltip_text == tip or b.text == tip:
			return b
	ok("button " + tip, false)
	return null


func hit_tool(t: String) -> void:
	await tap(tool_b(t))
	await wait(2)


func files() -> Array:
	return (
		Array(DirAccess.get_files_at(Sheet.DIR)) if DirAccess.dir_exists_absolute(Sheet.DIR) else []
	)


func open_paint(n: Node) -> void:
	g.select(n)
	await wait(3)
	await tap(find("Paint", g.bar))
	await wait(6)


# iPad Mode's Alt-click is a two-finger tap, with Shift three
func fingers(n: int, p := Vector2(200, 300)) -> void:
	var x := InputEventMouseButton.new()
	x.position = px(p)
	x.button_index = MOUSE_BUTTON_LEFT
	x.alt_pressed = true
	x.shift_pressed = n == 3
	for d in [true, false]:
		x.pressed = d
		w.push_input(x.duplicate(), true)
		await wait(2)
	await wait(3)


# paint all along a line on the screen
func unbroken(a: Vector2, b: Vector2, c: Color) -> bool:
	for i in range(0, 41):
		var h: Dictionary = e().find(a.lerp(b, i / 40.0))
		if h.is_empty() or not like(h.doc.color_at(h), c):
			return false
	return true


func run_ipad() -> void:
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	var r: Node = g.root()
	var red := Color("ef5b45")
	g.add_at = g.viewport_3d.cam.unproject_position(Vector3(4, 0, 3))
	g.add_object("res://objects/cube.tscn")
	await wait()
	var c: Node3D = g.sel
	var m: MeshInstance3D = c.get_node("Main")
	var first := m.mesh
	var blue: Color = m.get_active_material(0).albedo_color
	var box := m.mesh.get_aabb()
	var top := box.get_center() + Vector3(0, box.size.y / 2, 0)
	var front := box.get_center() + Vector3(0, 0, box.size.z / 2)
	var back := box.get_center() - Vector3(0, 0, box.size.z / 2)
	var u := box.size.x / 10
	await open_paint(c)
	ok("Paint opens", e() != null and e().get_script().resource_path.ends_with("paint.gd"))
	ok("opening changes nothing", m.mesh == first)
	await shot("p_open")
	var yaw: float = g.viewport_3d.yaw
	await drag(px(Vector2(150, 400)), px(Vector2(210, 400)))
	ok("beside it looks around", g.viewport_3d.yaw != yaw and m.mesh == first)
	g.viewport_3d.yaw = .4
	g.viewport_3d.aim()
	# One fast stroke over the edge from the front to the top
	await tap(tool_b("#ef5b45"))
	if e().tip.soft:
		await hit_tool("Soft or hard edge")
	e().set_big(.35)
	e().slowest = 0
	await drag(spot(m, front - Vector3(u, 0, 0)), spot(m, top - Vector3(u, 0, 0)))
	await wait(3)
	await shot("p_stroke")
	ok(
		"paint under the finger",
		(
			like(col(m, front - Vector3(u, 0, 0)), red)
			and like(col(m, top - Vector3(u, 0, 0)), red)
			and unbroken(
				g.viewport_3d.cam.unproject_position(
					m.global_transform * (front - Vector3(u, 0, 0))
				),
				g.viewport_3d.cam.unproject_position(m.global_transform * (top - Vector3(u, 0, 0))),
				red
			)
		),
		[col(m, front - Vector3(u, 0, 0)), col(m, top - Vector3(u, 0, 0))]
	)
	ok(
		"nothing elsewhere",
		like(col(m, back), blue) and like(col(m, front + Vector3(u * 3, 0, 0)), blue)
	)
	ok(
		"quick",
		e().slowest < 8000,
		"%.1f ms at worst for one move, %d px" % [e().slowest / 1000.0, e().docs[0].side]
	)
	await tap(g.undo_button)
	ok("undo", m.mesh == first and like(col(m, front - Vector3(u, 0, 0)), blue))
	await tap(g.redo_button)
	ok("redo", m.mesh != first and like(col(m, front - Vector3(u, 0, 0)), red))
	await tap(tool_b("#3b5bdb"))
	await drag(spot(m, front + Vector3(u * 2, 0, 0)), spot(m, front + Vector3(u * 2, u * 2, 0)))
	ok("second stroke", like(col(m, front + Vector3(u * 2, u, 0)), Color("3b5bdb")))
	await fingers(2)
	ok(
		"two-finger tap undoes just that",
		(
			like(col(m, front + Vector3(u * 2, u, 0)), blue)
			and like(col(m, front - Vector3(u, 0, 0)), red)
		)
	)
	await fingers(3)
	ok("three fingers redo", like(col(m, front + Vector3(u * 2, u, 0)), Color("3b5bdb")))
	var tall: int = g.hist().get_history_count()
	await fingers(2, g.viewport_3d.cam.unproject_position(m.global_transform * front))
	ok(
		"two fingers on the object leave no dab",
		(
			like(col(m, front), blue)
			and like(col(m, front + Vector3(u * 2, u, 0)), blue)
			and g.hist().get_history_count() == tall
		),
		[tall, g.hist().get_history_count()]
	)
	await fingers(3)
	# Fill, eraser, pick, soft
	await hit_tool("Fill")
	await tap(tool_b("#ffd23f"))
	await click(spot(m, top + Vector3(u * 3, 0, 0)))
	ok(
		"fill one side",
		like(col(m, top), Color("ffd23f")) and like(col(m, front - Vector3(u, 0, 0)), red)
	)
	await hit_tool("Eraser")
	await click(spot(m, front - Vector3(u, 0, 0)))
	ok("eraser", like(col(m, front - Vector3(u, 0, 0)), blue))
	await hit_tool("Pick")
	await click(spot(m, top))
	ok("pick", like(e().tip.color, Color("ffd23f")) and e().tool == "paint")
	await hit_tool("Soft or hard edge")
	await drag(
		spot(m, front - Vector3(u * 3, u * 3, 0)), spot(m, front + Vector3(u * 3, -u * 3, 0))
	)
	await hit_tool("Patterns")
	await shot("p_patterns")
	await hit_tool("Bricks")
	await hit_tool("Fill")
	await click(spot(m, front + Vector3(u * 3, u * 3, 0)))
	await wait(3)
	await shot("p_bricks")
	await hit_tool("Patterns")
	await hit_tool("Paint")
	# Saving
	EditorInterface.save_scene()
	await settle()
	var t: Texture2D = m.get_active_material(0).albedo_texture
	var disk: Image = (
		ResourceLoader.load(t.resource_path, "", ResourceLoader.CACHE_MODE_IGNORE).get_image()
	)
	var now: Image = e().docs[0].img
	ok(
		"picture is a file of its own",
		(
			t.resource_path.begins_with("res://textures/")
			and disk.get_size() == now.get_size()
			and disk.get_pixel(200, 200).is_equal_approx(now.get_pixel(200, 200))
		),
		t.resource_path
	)
	ok(
		"the scene stays small",
		(
			FileAccess.get_file_as_string(r.scene_file_path).length() < 200000
			and t.resource_path in FileAccess.get_file_as_string(r.scene_file_path)
		),
		FileAccess.get_file_as_string(r.scene_file_path).length()
	)
	var saved: PackedByteArray = now.get_data()
	await tap(tool_b("#ffffff"))
	await drag(spot(m, top - Vector3(u, 0, 0)), spot(m, top + Vector3(u, 0, 0)))
	ok(
		"painting on leaves the saved file alone",
		m.get_active_material(0).albedo_texture != t and now.get_data() == saved
	)
	await tap(g.undo_button)
	ok("undo goes back to the saved one", m.get_active_material(0).albedo_texture == t)
	await tap(find("Done", e()))
	await wait(4)
	ok("Done", e() == null and g.sel == c)
	g.save()
	await settle()
	ok("no unused files", files().size() == 1, files())
	# A copy has its own paint
	g.copy()
	await wait()
	var twin: MeshInstance3D = g.sel.get_node("Main")
	await open_paint(g.sel)
	await hit_tool("Fill")
	await tap(tool_b("#26262b"))
	await hit_tool("Whole object")
	await shot("p_fill")
	await click(spot(twin, top))
	await wait(3)
	ok(
		"copies stay apart",
		like(col(twin, top), Color("26262b")) and like(col(m, top), Color("ffd23f"))
	)
	await tap(find("Done", e()))
	g.save()
	await settle()
	ok("a file each", files().size() == 2, files())
	var fresh: Node = load("res://island.tscn").duplicate(true).instantiate()
	ok(
		"loads the same",
		(
			fresh.has_node(r.get_path_to(m))
			and (
				(
					fresh
					. get_node(r.get_path_to(m))
					. mesh
					. surface_get_material(0)
					. albedo_texture
					. resource_path
				)
				== t.resource_path
			)
		)
	)
	fresh.free()
	# Several parts
	var tree: Node3D = r.get_node_or_null("Tree")
	if tree == null:
		g.add_object("res://objects/tree.tscn")
		await wait()
		tree = g.sel
	await open_paint(tree)
	g.viewport_3d.tilt = .3
	g.viewport_3d.aim()
	await hit_tool("Fill")
	await hit_tool("One side")
	await hit_tool("Paint")
	await tap(tool_b("#ffffff"))
	if e().tip.soft:
		await hit_tool("Soft or hard edge")
	var trunk: MeshInstance3D = tree.get_node("Trunk")
	var leaves: MeshInstance3D = tree.get_node("Main")
	var had := [trunk.mesh, leaves.mesh]
	await wait(4)
	await click(px(g.viewport_3d.cam.unproject_position(leaves.global_position)))
	await wait(2)
	ok("only the part you touch", trunk.mesh == had[0] and leaves.mesh != had[1])
	await drag(
		px(g.viewport_3d.cam.unproject_position(trunk.global_position) + Vector2(0, 40)),
		px(g.viewport_3d.cam.unproject_position(trunk.global_position) + Vector2(0, 10))
	)
	ok("then the other", trunk.mesh != had[0])
	await wait(3)
	await shot("p_tree")
	await tap(find("Done", e()))
	await wait(3)
	g.undo()
	g.undo()
	ok("undo after leaving", trunk.mesh == had[0] and leaves.mesh == had[1])
	# Make: a cube, painted, saved to Ready-made and placed
	await tap(g.pill)
	await wait(3)
	await tap(find("Make", g.tray))
	await wait(12)
	await tap(find_tile("Cube"))
	await settle()
	await wait(6)
	await tap(find("Paint", g.bar))
	await wait(6)
	await hit_tool("Fill")
	await tap(tool_b("#8f6bd8"))
	var made: MeshInstance3D = g.sel
	await click(spot(made, Vector3(0, .5, 0)))
	await wait(3)
	await shot("p_make")
	await tap(g.play_button)
	await wait(8)
	await name_it("Painted box", "Save")
	await settle()
	await wait(6)
	await tap(g.add_button)
	await wait(6)
	await b_in("Ready-made")
	await wait(10)
	var card := find_tile("Painted Box")
	ok("in Ready-made", card != null)
	if card:
		for sc in g.sheet.find_children("*", "ScrollContainer", true, false):
			if sc.is_ancestor_of(card):
				sc.ensure_control_visible(card)
		await wait(3)
		await shot("p_ready")
		await tap(card)
		await wait(6)
		var put: MeshInstance3D = g.sel.find_children("*", "MeshInstance3D", true, false)[0]
		ok(
			"placed with its paint",
			(
				like(col(put, Vector3(0, .5, 0)), Color("8f6bd8"))
				and like(col(put, Vector3(0, 0, .5)), Color("cfc8bb"))
			),
			col(put, Vector3(0, .5, 0))
		)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
