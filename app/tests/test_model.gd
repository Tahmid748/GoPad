@tool
extends "res://tests/test_gopad.gd"
## Drives Reshape with simulated input. Add --model to any run_test.sh command to run this
## instead.


func p2(p: Vector2) -> Vector2:
	return px(p) if g.frame else p


func face_to(d: Vector3) -> int:
	for i in g.model_viewport.shape.faces.size():
		if (
			(g.model_viewport.sel.global_basis * g.model_viewport.shape.normal(i)).normalized().dot(
				d
			)
			> .98
		):
			return i
	return -1


func settle_model() -> void:
	await g.get_tree().create_timer(.3).timeout


func on_face(i: int) -> Vector2:
	return p2(
		g.model_viewport.cam.unproject_position(
			g.model_viewport.sel.global_transform * g.model_viewport.shape.center(i)
		)
	)


func pull(k: String, metres: float) -> void:
	await settle_model()
	var a: Dictionary = g.model_viewport.arrows()[k]
	await drag(p2(a.at), p2(a.at + a.pull * metres))


func tall() -> float:
	return g.model_viewport.sel.mesh.get_aabb().size.y


func run(shell: Control) -> void:
	g = shell
	w = g.get_window()
	DirAccess.make_dir_recursive_absolute(OUT)
	FileAccess.open(OUT + "log.txt", FileAccess.WRITE).close()
	say("start")
	g.get_tree().create_timer(55).timeout.connect(
		func():
			say("TIMED OUT")
			g.get_tree().quit()
	)
	OS.low_processor_usage_mode = false
	await wait(60)
	w.gui_embed_subwindows = true
	await g.get_tree().create_timer(1.0).timeout
	say(
		(
			"monitor %d of %d, main is %d, window %s, sound %s"
			% [
				w.current_screen,
				DisplayServer.get_screen_count(),
				DisplayServer.get_primary_screen(),
				Rect2i(w.position, w.size),
				AudioServer.get_driver_name()
			]
		)
	)
	var r: Node = g.root()
	var tag := "ipad_model_" if g.frame else "model_"
	g.add_at = g.viewport_3d.cam.unproject_position(Vector3(4, 0, 3))
	g.add_object("res://objects/cube.tscn")
	await wait()
	var c: Node3D = g.sel
	var m: MeshInstance3D = c.get_node("Main")
	var first := m.mesh
	var paint: Material = m.get_active_material(0)
	var v: Control = g.model_viewport
	await shot(tag + "1_level")
	await hit_b(find("Reshape", g.bar))
	await wait(5)
	ok(
		"Reshape opens",
		(
			v.visible
			and not g.viewport_3d.visible
			and v.shape
			and v.shape.faces.size() == 6
			and not g.add_button.is_visible_in_tree()
		)
	)
	ok("opening changes nothing", m.mesh == first)
	await shot(tag + "2_open")
	var yaw: float = v.yaw
	var top := face_to(Vector3.UP)
	await drag(on_face(top), on_face(top) + Vector2(60, 0))
	ok("dragging the object looks around", v.yaw != yaw and v.picks.is_empty() and m.mesh == first)
	v.yaw = yaw
	v.aim()
	await click(on_face(top))
	ok("tap picks a face", v.picks == [top], v.picks)
	await click(on_face(top))
	ok("tap again lets go", v.picks.is_empty())
	await click(on_face(top))
	await shot(tag + "3_picked")
	ok("tools appear", tool_b("Pull") != null and tool_b("Move") != null)
	var a: Dictionary = v.arrows().out
	var from: Vector2 = p2(a.at)
	mouse(from, true)
	await wait(2)
	for i in range(1, 9):
		var e := InputEventMouseMotion.new()
		e.position = from.lerp(p2(a.at + a.pull * .8), i / 8.0)
		e.button_mask = 1
		w.push_input(e, true)
		await wait(1)
	await shot(tag + "4_pulling")
	ok("shape follows the finger", is_equal_approx(tall(), 1.8), tall())
	mouse(p2(a.at + a.pull * .8), false)
	await settle_model()
	ok("camera makes room for arrows", v.fits())
	ok(
		"pull adds walls",
		v.shape.faces.size() == 10 and is_equal_approx(tall(), 1.8),
		[v.shape.faces.size(), tall()]
	)
	ok("face stays picked", v.picks == [top])
	ok("keeps its color", m.get_active_material(0) == paint)
	g.undo()
	await wait()
	ok(
		"one undo takes it back",
		(
			m.mesh == first
			and m.get_surface_override_material(0) == paint
			and v.shape.faces.size() == 6
		)
	)
	g.redo()
	await wait()
	ok("redo", is_equal_approx(tall(), 1.8) and v.shape.faces.size() == 10)
	var kept := m.mesh
	from = p2(v.arrows().out.at)
	mouse(from, true)
	await wait(2)
	var e2 := InputEventMouseMotion.new()
	e2.position = from - Vector2(0, 90)
	e2.button_mask = 1
	w.push_input(e2, true)
	await wait(3)
	var mid := m.mesh
	mouse(from, false)
	await wait(3)
	ok("dragging back makes no change", mid != kept and m.mesh == kept, [mid, m.mesh])
	await hit_b(tool_b("Move"))
	await settle_model()
	ok("Move has three arrows", v.arrows().size() == 3 and v.fits(), v.arrows().keys())
	await shot(tag + "5_move")
	await pull("across", .3)
	ok(
		"move slants",
		v.shape.faces.size() == 10 and m.mesh.get_aabb().size.x + m.mesh.get_aabb().size.z > 2.2,
		m.mesh.get_aabb()
	)
	g.undo()
	await wait()
	await hit_b(tool_b("Pull"))
	await click(on_face(top))
	ok("undo keeps Pull usable", v.picks.is_empty())
	var side := -1
	var near := INF
	for i in v.shape.faces.size():
		if (
			absf(v.shape.normal(i).y) < .1
			and v.face_at(v.cam.unproject_position(m.global_transform * v.shape.center(i))) == i
		):
			var d: float = (m.global_transform * v.shape.center(i)).distance_to(
				v.cam.global_position
			)
			if d < near:
				near = d
				side = i
	await click(on_face(side))
	var before := m.mesh.get_aabb().size
	await pull("out", .5)
	ok(
		"side pulls out",
		m.mesh.get_aabb().size.length() > before.length() + .1,
		[before, m.mesh.get_aabb().size]
	)
	await settle_model()
	await shot(tag + "6_shape")
	await pull("out", -5)
	ok(
		"can't be pushed through itself",
		v.shape.problems().is_empty() and v.shape.is_closed(),
		v.shape.problems()
	)
	g.undo()
	await wait()
	var done := m.mesh
	await hit_b(find("Done", g.bar))
	await wait(5)
	ok(
		"Done returns to the level",
		(
			g.viewport_3d.visible
			and not v.visible
			and g.sel == c
			and m.mesh == done
			and g.add_button.is_visible_in_tree()
		)
	)
	await shot(tag + "7_done")
	g.copy()
	await wait()
	var twin: MeshInstance3D = g.sel.get_node("Main")
	g.reshape()
	await wait()
	await click(on_face(face_to(Vector3.UP)))
	await pull("out", .4)
	ok("copies stay apart", m.mesh == done and twin.mesh != done)
	await hit_b(find("Done", g.bar))
	g.select(c)
	g.reshape()
	await wait()
	ok(
		"reshaping again keeps the shape",
		v.shape.faces.size() == Array(done.get_meta("gopad_model").sizes).size()
	)
	await click(on_face(face_to(Vector3.UP)))
	var had: int = v.shape.faces.size()
	var esc := InputEventKey.new()
	esc.keycode = KEY_DELETE
	esc.pressed = true
	# the "PC keyboard" switch
	if g.frame:
		g.frame.keyboard.enabled = false
	w.push_input(esc, true)
	await wait()
	if g.frame:
		g.frame.keyboard.enabled = true
	ok(
		"Delete key removes the face, not the object",
		(
			v.shape.faces.size() == had - 1
			and is_instance_valid(c)
			and c.is_inside_tree()
			and v.visible
			and EditorInterface.get_base_control().find_children("*", "ConfirmationDialog", true, false).all(
				func(d): return not d.visible
			)
		)
	)
	g.undo()
	g.end_reshape()
	await wait()
	var crate: Node3D = r.get_node("Crate")
	g.select(crate)
	g.reshape()
	await wait(5)
	ok("several parts: asks which", v.shape == null and tool_b("Pull") == null)
	await shot(tag + "8_parts")
	await click(p2(v.cam.unproject_position(crate.global_transform * Vector3(0, .5, .45))))
	ok("tapping picks a part", v.shape != null and v.sel.get_parent() == crate, v.sel)
	await shot(tag + "9_part")
	g.end_reshape()
	g.select(r.get_node("Player"))
	g.reshape()
	await wait()
	ok(
		"scripted objects are refused",
		not v.visible and g.toast_panel.visible,
		g.toast_panel.get_child(0).get_child(0).text
	)
	g.select(c)
	g.reshape()
	await wait()
	g.undo()
	g.undo()
	g.undo()
	g.undo()
	g.undo()
	await wait()
	ok(
		"undoing the object itself leaves Reshape",
		not c.is_inside_tree() and not v.visible and g.viewport_3d.visible,
		[c.is_inside_tree(), v.visible]
	)
	for i in 5:
		g.redo()
	await wait()
	g.save()
	await wait(20)
	var file: Node = (
		ResourceLoader.load(r.scene_file_path, "", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	)
	var saved: MeshInstance3D = file.get_node(r.get_path_to(m))
	ok(
		"saved in the level",
		(
			saved.mesh is ArrayMesh
			and saved.mesh.has_meta("gopad_model")
			and saved.mesh.get_aabb().is_equal_approx(m.mesh.get_aabb())
		)
	)
	file.free()
	if OS.get_cmdline_user_args().has("--cuts"):
		await cuts(tag)
		say("DONE fails=%d" % fails)
		g.get_tree().quit()
		return
	await chair(tag)
	await house(tag)
	await finish(tag)
	if not OS.get_cmdline_user_args().has("--no-play"):
		await in_game()
	g.select(null)
	say("DONE fails=%d" % fails)
	await wait(10)
	g.get_tree().quit()


# Builds a chair on one leg from a cube, using every face tool.
func use(t: String) -> void:
	await hit_b(tool_b(t))
	await settle_model()


func tool_b(t: String) -> Button:
	for b in g.bar.find_children("*", "Button", true, false):
		if b.tooltip_text == t:
			return b
	return null


func only(i: int) -> void:
	g.model_viewport.picks = [i]
	g.model_viewport.redraw()
	g.model_viewport.make_room()
	g.model_viewport.changed.emit()
	await settle_model()


func chair(tag: String) -> void:
	g.select(null)
	g.add_at = g.viewport_3d.cam.unproject_position(Vector3(4, 0, 3))
	g.add_object("res://objects/cube.tscn")
	await wait()
	g.sel.position = Vector3(1, 2, 4)
	var v: Control = g.model_viewport
	g.reshape()
	await settle_model()
	var m: MeshInstance3D = v.sel
	await click(on_face(face_to(Vector3.UP)))
	var top: int = v.picks[0]
	await pull("out", -.8)
	ok(
		"pushing the top makes a slab",
		v.shape.faces.size() == 6 and is_equal_approx(tall(), .2),
		[v.shape.faces.size(), tall()]
	)
	await use("Shrink")
	ok("Shrink has one arrow", v.arrows().keys() == ["in"])
	await shot(tag + "chair_1_shrink")
	await pull("in", .2)
	ok(
		"shrink",
		(
			v.shape.faces.size() == 10
			and is_equal_approx(v.shape.area_of(v.shape.faces[top]).length(), .36)
		),
		v.shape.area_of(v.shape.faces[top]).length()
	)
	g.undo()
	await wait()
	ok("undo shrink", v.shape.faces.size() == 6)
	g.redo()
	await wait()
	await use("Resize")
	var a: Dictionary = v.arrows().size
	await drag(p2(a.at), p2(a.at + Vector2(20, 20) * v.UI.scale))
	ok(
		"resize",
		is_equal_approx(v.shape.area_of(v.shape.faces[top]).length(), .36 * 1.44),
		v.shape.area_of(v.shape.faces[top]).length()
	)
	g.undo()
	await wait()
	await use("Turn")
	a = v.arrows().turn
	await drag(p2(a.at), p2(a.at + Vector2(PI / 12 * 2 / .012, 0) * v.UI.scale))
	ok(
		"turn",
		(
			v.shape.faces.size() == 10
			and not v.shape.points[v.shape.faces[top][0]].is_equal_approx(
				m.mesh.get_meta("gopad_model").points[0]
			)
			and v.shape.problems().is_empty()
		)
	)
	await shot(tag + "chair_2_turn")
	g.undo()
	await wait()
	await use("Pull")
	await pull("out", .8)
	ok("back rises", is_equal_approx(tall(), 1.0), tall())
	await use("Color")
	await wait()
	await shot(tag + "chair_3_colors")
	var sw: Button = tool_b("#3d8062")
	await hit_b(sw)
	ok(
		"color one face",
		(
			m.mesh.get_surface_count() == 2
			and m.mesh.surface_get_material(1).albedo_color.is_equal_approx(Color("3d8062"))
		)
	)
	await hit_b(tool_b("#3d8062"))
	ok("same color again shares it", m.mesh.get_surface_count() == 2)
	await use("Any color")
	ok(
		"full picker opens",
		(
			v.wheel_box != null
			and v.wheel_box.visible
			and v.get_global_rect().encloses(v.wheel_box.get_global_rect())
		),
		v.wheel_box.get_global_rect()
	)
	await shot(tag + "chair_3_wheel")
	var pick: ColorPicker = v.wheel_box.get_child(0).get_child(0).picker
	var one_color := func() -> Color: return v.shape.materials[v.shape.mats[top]].albedo_color
	for i in 6:
		pick.color_changed.emit(Color(.1 * i, .2, .9))
		await wait()
	ok(
		"color shows while choosing",
		one_color.call().is_equal_approx(Color(.5, .2, .9)),
		one_color.call()
	)
	await g.get_tree().create_timer(.5).timeout
	g.undo()
	await wait()
	ok(
		"one undo for one choice",
		one_color.call().is_equal_approx(Color("3d8062")),
		one_color.call()
	)
	g.redo()
	await wait()
	pick.color_changed.emit(Color.RED)
	g.undo()
	await wait()
	ok(
		"undo right away is safe",
		one_color.call().is_equal_approx(Color(.5, .2, .9)),
		one_color.call()
	)
	await use("Any color")
	ok("picker closes", not v.wheel_box.visible)
	await use("Color")
	v.tilt = -.5
	v.aim()
	await click(on_face(face_to(Vector3.DOWN)))
	ok("underside can be reached", face_to(Vector3.DOWN) in v.picks)
	await only(face_to(Vector3.DOWN))
	await use("Shrink")
	await pull("in", .4)
	await use("Pull")
	await pull("out", .6)
	ok("leg grows down", is_equal_approx(tall(), 1.6), tall())
	ok("chair is sound", v.shape.problems().is_empty() and v.shape.is_closed(), v.shape.problems())
	v.tilt = .35
	v.aim()
	await shot(tag + "chair_4")
	var n: int = v.shape.faces.size()
	await only(top)
	await hit_b(tool_b("Delete"))
	ok("delete a face", v.shape.faces.size() == n - 1 and v.picks.is_empty())
	g.undo()
	await wait()
	ok("undo delete", v.shape.faces.size() == n)
	await hit_b(find("Done", g.bar))
	await wait()


# Cuts: a swipe across, a swipe on one face, joined points, from an edge.
func pixel(i: int) -> Color:
	return g.model_viewport.front.get_texture().get_image().get_pixelv(
		Vector2i(
			g.model_viewport.cam.unproject_position(
				(
					g.model_viewport.sel.global_transform
					* (g.model_viewport.shape.center(i) + Vector3(.05, .05, .05))
				)
			)
		)
	)


func cuts(tag: String) -> void:
	g.select(null)
	g.add_at = g.viewport_3d.cam.unproject_position(Vector3(4, 0, 3))
	g.add_object("res://objects/cube.tscn")
	await wait()
	g.sel.position = Vector3(1, 2, 4)
	g.reshape()
	await settle_model()
	var v: Control = g.model_viewport
	var m: MeshInstance3D = v.sel
	var first := m.mesh
	var shades := []
	for t in [[.5, .5], [2.1, .5], [3.6, .5], [5.2, .5], [.5, -1.2]]:
		v.yaw = t[0]
		v.tilt = t[1]
		v.aim()
		await wait(4)
		for i in 6:
			if (
				v.shape.normal(i).dot(
					(
						v.sel.global_transform.affine_inverse() * v.cam.global_position
						- v.shape.center(i)
					)
				)
				> .8
			):
				shades.append([i, pixel(i).get_luminance()])
	var low: float = shades.map(func(x): return x[1]).min()
	var high: float = shades.map(func(x): return x[1]).max()
	var by := {}
	var steady := true
	for x in shades:
		if by.has(x[0]) and absf(by[x[0]] - x[1]) > .02:
			steady = false
		by[x[0]] = x[1]
	ok("every side is well lit", by.size() == 6 and low > high * .7, shades)
	var kinds_of := by.values()
	kinds_of.sort()
	var matches := func(i): return kinds_of[i + 1] - kinds_of[i] > .005
	ok("sides can be told apart", range(5).all(matches), kinds_of)
	ok("light stays the same as you look around", steady, shades)
	v.yaw = .5
	v.tilt = .5
	v.aim()
	await wait()
	await hit_b(tool_b("Cut"))
	ok("Cut asks for a swipe", v.cutting and find("Finish cutting", g.bar) != null)
	var side := face_to(Vector3.BACK)
	var a: Vector2 = v.cam.unproject_position(
		m.global_transform * (v.shape.center(side) + Vector3(-.62, .17, 0))
	)
	var b: Vector2 = v.cam.unproject_position(
		m.global_transform * (v.shape.center(side) + Vector3(.62, .2, 0))
	)
	mouse(p2(a), true)
	await wait(2)
	for i in range(1, 9):
		var e := InputEventMouseMotion.new()
		e.position = p2(a.lerp(b, i / 8.0))
		e.button_mask = 1
		w.push_input(e, true)
		await wait(1)
	await wait(2)
	await shot(tag + "cut_1_swipe")
	ok("nothing changes until you let go", m.mesh == first)
	mouse(p2(b), false)
	await wait(3)
	var matches_2 := func(p): return is_equal_approx(p.y, .2)
	ok(
		"a swipe cuts all the way around",
		v.shape.faces.size() == 10 and v.shape.is_closed() and Array(v.shape.points).any(matches_2),
		v.shape.points
	)
	await shot(tag + "cut_2_done")
	g.undo()
	await wait()
	ok("one undo", m.mesh == first and v.cutting)
	g.redo()
	await wait()
	var yaw: float = v.yaw
	await drag(p2(Vector2(60, v.size.y * .5)), p2(Vector2(160, v.size.y * .5)))
	ok("further away still looks around", v.yaw != yaw and v.shape.faces.size() == 10)
	v.yaw = yaw
	v.aim()
	await click(on_face(face_to(Vector3.UP)))
	ok("tap limits the cut to a face", v.picks.size() == 1 and v.cutting)
	var top: int = v.picks[0]
	await shot(tag + "cut_3_face")
	a = v.cam.unproject_position(m.global_transform * (v.shape.center(top) + Vector3(0, 0, -.6)))
	b = v.cam.unproject_position(m.global_transform * (v.shape.center(top) + Vector3(0, 0, .6)))
	await drag(p2(a), p2(b))
	ok(
		"only that face",
		v.shape.faces.size() == 11 and v.picks.size() == 2,
		[v.shape.faces.size(), v.picks]
	)
	await hit_b(find("Finish cutting", g.bar))
	await only(top)
	await pull("out", .4)
	ok("the half can be pulled", is_equal_approx(tall(), 1.4), tall())
	await shot(tag + "cut_4_pulled")
	await hit_b(find("Edges", v.kinds))
	var keep := func(e):
		return (
			is_equal_approx(v.shape.points[e.x].y, -.5)
			and is_equal_approx(v.shape.points[e.y].y, -.5)
		)
	var edge: Vector2i = v.shape.edges().filter(keep)[0]
	await only2([edge])
	var n: int = v.shape.points.size()
	await shot(tag + "cut_5_edge")
	await hit_b(tool_b("Cut"))
	ok(
		"an edge cuts on from its middle",
		(
			v.shape.points.size() > n + 1
			and v.kind == "point"
			and v.picks.size() == v.shape.points.size() - n
			and v.shape.is_closed()
		),
		[n, v.shape.points.size(), v.picks]
	)
	await settle_model()
	await shot(tag + "cut_6_ring")
	g.undo()
	await wait()
	await hit_b(find("Edges", v.kinds))
	await only2([edge])
	await hit_b(tool_b("Add point"))
	ok(
		"Add point adds just one",
		v.shape.points.size() == n + 1 and v.picks.size() == 1 and v.kind == "point"
	)
	await settle_model()
	var y: float = v.shape.points[v.picks[0]].y
	await pull("up", .2)
	ok("and it can be moved", v.shape.points[v.picks[0]].y > y + .1)
	var f: PackedInt32Array = v.shape.faces[face_to(Vector3.UP)]
	await only2([f[0], f[2]])
	n = v.shape.faces.size()
	await hit_b(tool_b("Cut"))
	ok("two points are joined", v.shape.faces.size() == n + 1 and v.shape.is_closed())
	await shot(tag + "cut_7_points")
	await connects(tag)
	await draws(tag)
	await edge_pulls(tag)
	f = v.shape.faces[face_to(Vector3.UP)]
	f = v.shape.faces[face_to(Vector3.UP)]
	n = v.shape.faces.size() - 1
	await only2([f[0], f[1]])
	await hit_b(tool_b("Cut"))
	ok("neighbours are refused", v.shape.faces.size() == n + 1 and g.toast_panel.visible)


func connects(tag: String) -> void:
	await hit_b(find("Done", g.bar))
	await wait(4)
	g.select(null)
	g.add_at = g.viewport_3d.cam.unproject_position(Vector3(4, 0, 3))
	g.add_object("res://objects/cube.tscn")
	await wait()
	g.sel.position = Vector3(1, 2, 4)
	g.reshape()
	await settle_model()
	var v: Control = g.model_viewport
	for d in [Vector3.BACK, Vector3.FORWARD]:
		await only(face_to(d))
		await use("Shrink")
		await pull("in", .2)
	await only2([face_to(Vector3.BACK), face_to(Vector3.FORWARD)])
	await shot(tag + "join_1_picked")
	await hit_b(tool_b("Connect"))
	ok(
		"Connect makes a tunnel",
		v.shape.faces.size() == 16 and v.shape.is_closed() and v.picks.is_empty(),
		v.shape.faces.size()
	)
	v.yaw = .3
	v.tilt = .3
	v.dist = 9
	v.aim()
	await wait(4)
	await shot(tag + "join_2_tunnel")
	g.undo()
	await wait()
	ok("one undo", v.shape.faces.size() == 14)
	g.redo()
	await wait()
	g.viewport_3d.target = g.sel.position
	g.viewport_3d.dist = .5
	g.viewport_3d.aim()
	await hit_b(find("Done", g.bar))
	await wait(4)
	ok(
		"Done never leaves you inside the object",
		not g.viewport_3d.bad_view(g.sel) and is_equal_approx(g.viewport_3d.yaw, .3),
		[g.viewport_3d.dist, g.viewport_3d.yaw]
	)
	await shot(tag + "join_3_done")
	g.viewport_3d.dist = 14
	g.viewport_3d.yaw = 1.0
	g.viewport_3d.aim()
	g.reshape()
	await wait(4)
	await hit_b(find("Done", g.bar))
	await wait(4)
	ok("a good view of the level is kept", is_equal_approx(g.viewport_3d.dist, 14.0))
	g.reshape()
	await wait(4)
	await hit_b(find("Points", v.kinds))
	await settle_model()


func at3(x: float, y: float, z: float) -> Vector2:
	return p2(
		g.model_viewport.cam.unproject_position(
			g.model_viewport.sel.global_transform * Vector3(x, y, z)
		)
	)


# a freehand line through these places
func trace(line: Array) -> void:
	mouse(line[0], true)
	await wait(2)
	for k in line.size() - 1:
		for i in range(1, 7):
			var e := InputEventMouseMotion.new()
			e.position = line[k].lerp(line[k + 1], i / 6.0)
			e.button_mask = 1
			w.push_input(e, true)
			await wait(1)


func draws(tag: String) -> void:
	await hit_b(find("Done", g.bar))
	await wait(4)
	g.select(null)
	g.add_at = g.viewport_3d.cam.unproject_position(Vector3(4, 0, 3))
	g.add_object("res://objects/cube.tscn")
	await wait()
	g.sel.position = Vector3(1, 2, 4)
	g.reshape()
	await settle_model()
	var v: Control = g.model_viewport
	v.yaw = .5
	v.tilt = .6
	v.aim()
	await wait(4)
	await hit_b(tool_b("Cut"))
	await hit_b(tool_b("Draw"))
	ok("Draw is one tap away", v.drawing and v.cutting)
	await shot(tag + "draw_0_empty")
	for p in [[-.3, .5, -.3], [.3, .5, -.3], [.3, .5, .3]]:
		await click(at3(p[0], p[1], p[2]))
		await settle_model()
	ok(
		"taps lay a line on the grid",
		v.trail.size() == 3 and v.trail[1].at.is_equal_approx(Vector3(.3, .5, -.3)),
		v.trail.map(func(s): return s.at)
	)
	ok("nothing is cut yet", v.shape.faces.size() == 6)
	await shot(tag + "draw_1_taps")
	g.undo()
	await wait()
	ok("undo takes back one point", v.trail.size() == 2 and v.shape.faces.size() == 6)
	await click(at3(.3, .5, .3))
	await settle_model()
	await click(at3(-.3, .5, -.3))
	await settle_model()
	ok(
		"tapping the first point closes it",
		v.shape.faces.size() == 8 and v.shape.is_closed() and v.trail.is_empty(),
		v.shape.faces.size()
	)
	ok(
		"the new face is picked",
		(
			v.picks.size() == 1
			and not v.cutting
			and v.shape.faces[v.picks[0]].size() == 3
			and v.arrows().has("out")
		),
		v.picks
	)
	await pull("out", .3)
	ok("and can be pulled", is_equal_approx(tall(), 1.3), tall())
	await shot(tag + "draw_2_pulled")
	g.undo()
	await wait()
	g.undo()
	await wait()
	ok("undone in two steps", v.shape.faces.size() == 6)
	await only(face_to(Vector3.UP))
	v.picks = []
	v.changed.emit()
	await wait()
	await hit_b(tool_b("Cut"))
	ok("Draw is remembered", v.drawing)
	await click(at3(0, .5, .1))
	await settle_model()
	await click(at3(.2, 0, .5))
	await settle_model()
	ok("a line may go over an edge", v.trail.size() == 2)
	await shot(tag + "draw_3_over")
	await hit_b(tool_b("Cut"))
	ok(
		"Cut cuts it",
		v.shape.faces.size() == 8 and v.cutting and v.shape.is_closed(),
		v.shape.faces.size()
	)
	g.undo()
	await wait()
	var ring := []
	for i in 13:
		ring.append(at3(cos(i * TAU / 12) * .3, .5, sin(i * TAU / 12) * .3))
	await trace(ring)
	await shot(tag + "draw_4_freehand")
	mouse(ring[-1], false)
	await settle_model()
	ok(
		"a freehand loop cuts by itself",
		(
			v.shape.faces.size() == 8
			and v.shape.is_closed()
			and v.picks.size() == 1
			and v.shape.faces[v.picks[0]].size() > 5
		),
		[v.shape.faces.size(), v.picks]
	)
	await pull("out", -.3)
	await shot(tag + "draw_5_hollow")
	g.undo()
	await wait()
	g.undo()
	await wait()
	v.picks = []
	v.changed.emit()
	await wait()
	await hit_b(tool_b("Cut"))
	await trace([at3(-.4, .3, .5), at3(-.1, -.2, .5), at3(.2, .2, .5), at3(.4, -.1, .5)])
	mouse(at3(.4, -.1, .5), false)
	await settle_model()
	ok(
		"a freehand line waits for Cut",
		v.trail.size() >= 4 and v.shape.faces.size() == 6,
		v.trail.size()
	)
	await hit_b(tool_b("Cut"))
	ok("then cuts", v.shape.faces.size() == 7 and v.shape.is_closed(), v.shape.faces.size())
	await shot(tag + "draw_6_line")
	var yaw: float = v.yaw
	await drag(p2(Vector2(60, v.size.y * .5)), p2(Vector2(160, v.size.y * .5)))
	ok("beside the shape looks around", v.yaw != yaw and v.trail.is_empty())
	await hit_b(tool_b("Straight"))
	ok("back to swiping", not v.drawing)
	await hit_b(find("Finish cutting", g.bar))
	await hit_b(find("Points", v.kinds))
	await settle_model()


func edge_pulls(tag: String) -> void:
	await hit_b(find("Done", g.bar))
	await wait(4)
	g.select(null)
	g.add_at = g.viewport_3d.cam.unproject_position(Vector3(4, 0, 3))
	g.add_object("res://objects/cube.tscn")
	await wait()
	g.sel.position = Vector3(1, 2, 4)
	g.reshape()
	await settle_model()
	var v: Control = g.model_viewport
	v.yaw = .5
	v.tilt = .5
	v.aim()
	await wait(4)
	var first: Mesh = v.sel.mesh
	await hit_b(find("Points", v.kinds))
	await only2([0])
	ok("no Pull for a point", tool_b("Pull") == null)
	await hit_b(find("Edges", v.kinds))
	var keep := func(x):
		return (
			v.shape.points[x.x].y > .4
			and v.shape.points[x.y].y > .4
			and v.shape.points[x.x].z > .4
			and v.shape.points[x.y].z > .4
		)
	var e: Vector2i = v.shape.edges().filter(keep)[0]
	await only2([e])
	await use("Pull")
	ok(
		"two ways to pull an edge",
		v.arrows().has("up") and v.arrows().has("depth") and not v.arrows().has("side"),
		v.arrows().keys()
	)
	await shot(tag + "edge_1_pull")
	await pull("up", .5)
	ok(
		"the edge grows a wall",
		v.shape.faces.size() == 8 and is_equal_approx(tall(), 1.5) and v.shape.is_closed(),
		[v.shape.faces.size(), tall()]
	)
	ok(
		"the new edge is picked",
		v.picks.size() == 1 and is_equal_approx(v.shape.points[v.picks[0].x].y, 1),
		v.picks
	)
	await shot(tag + "edge_2_wall")
	await pull("depth", .4)
	ok("and pulls on", v.shape.faces.size() == 10, v.shape.faces.size())
	await shot(tag + "edge_3_roof")
	g.undo()
	await wait()
	g.undo()
	await wait()
	ok("one undo each", v.sel.mesh == first and v.shape.faces.size() == 6)
	await only2([e])
	await use("Move")
	await pull("up", .2)
	ok("Move still just moves", v.shape.faces.size() == 6 and is_equal_approx(tall(), 1.2))
	g.undo()
	await wait()
	await only2([e])
	await use("Pull")
	await pull("up", .5)
	await hit_b(find("Faces", v.kinds))
	await only(v.shape.faces.size() - 1)
	await use("Pull")
	await pull("out", .2)
	ok(
		"a wall can be made thick",
		v.shape.is_closed() and v.shape.faces.size() == 12,
		v.shape.faces.size()
	)
	await shot(tag + "edge_4_thick")
	await hit_b(find("Points", v.kinds))
	await settle_model()


func only2(p: Array) -> void:
	g.model_viewport.picks = p
	g.model_viewport.redraw()
	g.model_viewport.changed.emit()
	await settle_model()


# A ramp becomes a house: walls pulled down from below, ridge moved to the middle.
func house(tag: String) -> void:
	g.select(null)
	g.add_at = g.viewport_3d.cam.unproject_position(Vector3(4, 0, 3))
	g.add_object("res://objects/ramp.tscn")
	await wait()
	g.sel.position = Vector3(1, 2, 4)
	g.reshape()
	await settle_model()
	var v: Control = g.model_viewport
	var m: MeshInstance3D = v.sel
	await hit_b(find("Edges", v.kinds))
	ok("Edges can be chosen", v.kind == "edge" and v.picks.is_empty())
	await shot(tag + "house_1_edges")
	var keep := func(e): return v.shape.points[e.x].y > .4 and v.shape.points[e.y].y > .4
	var ridge: Vector2i = v.shape.edges().filter(keep)[0]
	var spot: Vector2 = v.cam.unproject_position(
		m.global_transform * ((v.shape.points[ridge.x] + v.shape.points[ridge.y]) / 2)
	)
	await click(p2(spot + Vector2(0, -12 * v.UI.scale)))
	ok("tapping near an edge picks it", v.picks == [ridge], [v.picks, ridge])
	await settle_model()
	await shot(tag + "house_2_ridge")
	ok(
		"an edge gets Pull, Move, Turn, Resize",
		tool_b("Pull") != null and tool_b("Turn") != null and v.arrows().size() == 3
	)
	var to: float = -v.shape.points[ridge.x].x * signf(v.arrows().side.axis.x)
	await pull("side", to)
	ok(
		"ridge moves to the middle",
		absf(v.shape.points[ridge.x].x) < .01 and absf(v.shape.points[ridge.y].x) < .01,
		v.shape.points[ridge.x]
	)
	g.undo()
	await wait()
	ok("undo keeps the edge picked", v.picks == [ridge] and absf(v.shape.points[ridge.x].x) > .5)
	g.redo()
	await wait()
	await hit_b(find("Faces", v.kinds))
	await only(face_to(Vector3.DOWN))
	await pull("out", .8)
	ok("walls under the roof", is_equal_approx(tall(), 1.8), tall())
	ok("house is sound", v.shape.problems().is_empty() and v.shape.is_closed())
	v.picks = []
	v.redraw()
	await shot(tag + "house_3_done")
	await hit_b(find("Points", v.kinds))
	await shot(tag + "house_4_points")
	var seen := -1
	for i in v.shape.points.size():
		if v.near_at(v.cam.unproject_position(m.global_transform * v.shape.points[i])) == i:
			seen = i
	await click(p2(v.cam.unproject_position(m.global_transform * v.shape.points[seen])))
	ok("tap picks a point", v.picks == [seen], [v.picks, seen])
	await settle_model()
	ok("one point only moves", tool_b("Turn") == null and tool_b("Move") != null)
	var y: float = v.shape.points[seen].y
	await pull("up", .3)
	ok(
		"point moves up",
		is_equal_approx(v.shape.points[seen].y, y + .3),
		v.shape.points[seen].y - y
	)
	await shot(tag + "house_5_point")
	g.undo()
	await wait()
	var keep_4 := func(i):
		return v.near_at(v.cam.unproject_position(m.global_transform * v.shape.points[i])) != i
	var hidden := range(v.shape.points.size()).filter(keep_4)
	ok("points at the back can't be tapped", hidden.size() >= 1, hidden)
	var n: int = v.shape.points.size()
	await hit_b(tool_b("Delete"))
	ok(
		"deleting a point",
		v.shape.points.size() == n - 1 and v.shape.is_closed(),
		[n, v.shape.points.size()]
	)
	g.undo()
	await wait()
	await hit_b(find("Done", g.bar))
	await wait()


# Mirror, collision, Save as object, Export.
func finish(tag: String) -> void:
	g.select(null)
	g.add_at = g.viewport_3d.cam.unproject_position(Vector3(4, 0, 3))
	g.add_object("res://objects/cube.tscn")
	await wait()
	var n: Node3D = g.sel
	n.name = "Test bench"
	var solid: CollisionShape3D = n.get_node("Collision")
	var old := solid.shape
	g.reshape()
	await settle_model()
	var v: Control = g.model_viewport
	await shot(tag + "finish_1_bar")
	await hit_b(tool_b("Snap"))
	ok("snap can be turned off", not v.snap and not g.viewport_3d.snap)
	await hit_b(tool_b("Snap"))
	ok("and on", v.snap and g.viewport_3d.snap)
	await only(face_to(Vector3.RIGHT))
	await hit_b(tool_b("Mirror"))
	ok(
		"mirror doubles it",
		is_equal_approx(v.sel.mesh.get_aabb().size.x, 2.0) and v.shape.is_closed(),
		v.sel.mesh.get_aabb()
	)
	await settle_model()
	await shot(tag + "finish_2_mirror")
	ok(
		"collision follows the shape",
		(
			solid.shape is ConcavePolygonShape3D
			and is_equal_approx(solid.shape.get_debug_mesh().get_aabb().size.x, 2.0)
		),
		solid.shape
	)
	g.undo()
	await wait()
	ok("one undo restores both", solid.shape == old and v.shape.faces.size() == 6)
	g.redo()
	await wait()
	ok("redo too", solid.shape is ConcavePolygonShape3D)
	v.picks = []
	v.changed.emit()
	await wait()
	await hit_b(tool_b("Save as object"))
	var f := "res://objects/test_bench.tscn"
	ok(
		"saved as an object",
		FileAccess.file_exists(f),
		g.toast_panel.get_child(0).get_child(0).text
	)
	await shot(tag + "finish_3_saved")
	await hit_b(tool_b("Export"))
	var glb := "res://exports/test_bench.glb"
	var st := GLTFState.new()
	var doc := GLTFDocument.new()
	ok(
		"exported",
		(
			FileAccess.file_exists(glb)
			and doc.append_from_file(ProjectSettings.globalize_path(glb), st) == OK
		),
		g.toast_panel.get_child(0).get_child(0).text
	)
	var back: Node = doc.generate_scene(st)
	var box := AABB()
	for m in back.find_children("*", "MeshInstance3D", true, false):
		box = m.mesh.get_aabb()
		ok("export has the right size", is_equal_approx(box.size.x, 2.0), box)
	back.free()
	await hit_b(find("Done", g.bar))
	await wait()
	g.select(null)
	g.open_add("ready")
	await wait(20)
	await shot(tag + "finish_4_add")
	await press_tile("Test Bench")
	ok(
		"can be added again",
		(
			g.sel != null
			and g.sel != n
			and g.sel.get_node("Main").mesh.has_meta("gopad_model")
			and g.sel.get_node("Main").mesh != n.get_node("Main").mesh
		),
		g.sel
	)
	g.save()
	await wait(20)
	var text := FileAccess.get_file_as_string(g.root().scene_file_path)
	ok("the level doesn't need GoPad", not "addons/gopad" in text and "gopad_model" in text)
	DirAccess.copy_absolute(g.root().scene_file_path, OUT + "saved_level.tscn")
	var keep := func(m): return m.mesh.has_meta("gopad_model")
	var convert := func(m): return [str(g.root().get_path_to(m)), str(m.mesh.get_aabb().size)]
	say(
		(
			"sizes %s"
			% JSON.stringify(
				g.root().find_children("*", "MeshInstance3D", true, false).filter(keep).map(convert)
			)
		)
	)


func press_tile(t: String) -> void:
	var b := find_tile(t)
	ok("in the Add menu", b != null)
	if b == null:
		return
	var up: Node = b
	while not up is ScrollContainer:
		up = up.get_parent()
	up.ensure_control_visible(b)
	await wait()
	await hit_b(b)
	await wait()


func in_game() -> void:
	var c: Node3D = g.root().get_node("Crate 3")
	await hit_b(g.play_button)
	for i in 24:
		if g.live.linked:
			break
		await g.get_tree().create_timer(.5).timeout
	var s := await game()
	s = await game()
	if s.is_empty():
		ok("game starts", false)
		return
	g.show_game(false)
	g.select(c)
	g.reshape()
	await wait()
	g.model_viewport.open(c.get_node("Main"))
	g.model_viewport.look_at_it()
	await wait()
	await click(on_face(face_to(Vector3.UP)))
	await pull("out", .7)
	s = await game()
	ok("new shape reaches the running game", is_equal_approx(s.tall, 1.6), s.tall)
	g.undo()
	s = await game()
	ok("undo reaches it too", is_equal_approx(s.tall, .9), s.tall)
	g.show_game(true)
	ok(
		"going back to the game closes Reshape",
		(
			not g.model_viewport.visible
			and g.pill.is_visible_in_tree()
			and not g.add_button.is_visible_in_tree()
		)
	)
	await hit_b(g.play_button)
	await g.get_tree().create_timer(1.5).timeout
