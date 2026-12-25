@tool
extends "res://tests/test_paint.gd"
## More on painting: reshaping, sharp pixels, pictures, round shapes, small screens and the
## running game.
## Run with --gopad-ipad --paint2.


func run_ipad() -> void:
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	var r: Node = g.root()
	var c: Node3D = r.get_node("Crate 3")
	var m: MeshInstance3D = c.get_node("Main")
	var red := Color("ef5b45")
	# The game shows the paint, and keeps up while it is paused
	await open_paint(c)
	await hit_tool("Fill")
	await tap(tool_b("#ef5b45"))
	await hit_tool("Whole object")
	await click(px(at(c)))
	await wait(3)
	var matches := func(x): return x.get_active_material(0).albedo_texture != null
	ok("whole object, all parts", c.find_children("*", "MeshInstance3D", true, false).all(matches))
	await hit_tool("One side")
	DirAccess.remove_absolute(OUT + "game.json")
	await tap(g.play_button)
	for i in 24:
		if g.live.linked:
			break
		await g.get_tree().create_timer(.5).timeout
	var s := await game()
	s = await game()
	ok("the game shows it", s.get("color", "") == "ffffff", s.get("color"))
	w.gui_embed_subwindows = true
	await tap(g.pill)
	await tap(find("3D level", g.tray))
	await wait(6)
	await open_paint(c)
	await hit_tool("Paint")
	await tap(tool_b("#4fa8d8"))
	e().set_big(.9)
	await drag(px(at(c)), px(at(c) + Vector2(30, 10)))
	await hit_tool("Fill")
	await click(px(at(c)))
	await wait(6)
	s = await game()
	ok("still the paint", s.get("color", "") == "ffffff")
	await tap(find("Done", e()))
	await tap(g.pill)
	await tap(find("Game", g.tray))
	s = await game()
	await g.get_tree().create_timer(.4).timeout
	EditorInterface.stop_playing_scene()
	await wait(30)
	# Reshape after painting, then paint again
	g.select(null)
	g.add_at = g.viewport_3d.cam.unproject_position(Vector3(4, 0, 3))
	g.add_object("res://objects/cube.tscn")
	await wait()
	c = g.sel
	m = c.get_node("Main")
	await open_paint(c)
	await hit_tool("Fill")
	await tap(tool_b("#74b84a"))
	var box := m.mesh.get_aabb()
	var top := box.get_center() + Vector3(0, box.size.y / 2, 0)
	await click(spot(m, top))
	await hit_tool("Paint")
	e().set_big(.3)
	await tap(tool_b("#ef5b45"))
	await drag(spot(m, top - Vector3(.3, 0, 0)), spot(m, top + Vector3(.3, 0, 0)))
	await tap(find("Done", e()))
	await wait(3)
	g.reshape()
	await wait(5)
	var up := -1
	for i in g.model_viewport.shape.faces.size():
		if g.model_viewport.shape.normal(i).y > .9:
			up = i
	ok(
		"clean faces to reshape",
		g.model_viewport.shape.faces.size() == 6,
		g.model_viewport.shape.faces.size()
	)
	g.model_viewport.picks = [up]
	g.model_viewport.apply("Pull", g.model_viewport.Ops.pull(g.model_viewport.shape, [up], .5))
	await wait(6)
	await shot("q_pull")
	g.end_reshape()
	await wait(3)
	ok(
		"paint moves with the face",
		(
			like(col(m, top + Vector3(0, .5, 0)), red)
			and like(col(m, top + Vector3(.3, .5, .3)), Color("74b84a"))
		)
	)
	ok(
		"new walls match",
		like(col(m, top + Vector3(.5, .25, .3)), Color("74b84a")),
		col(m, top + Vector3(.5, .25, .3))
	)
	await open_paint(c)
	await tap(tool_b("#3b5bdb"))
	await click(spot(m, top + Vector3(.2, .25, .5)))
	ok(
		"new walls take paint",
		(
			like(col(m, top + Vector3(.2, .25, .5)), Color("3b5bdb"))
			and like(col(m, top + Vector3(0, .5, 0)), red)
		)
	)
	# Sharp pixels and a picture
	await hit_tool("More")
	await hit_tool("Sharp pixels")
	await wait(3)
	ok(
		"sharp",
		(
			e().docs[0].side <= 128
			and m.get_active_material(0).texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST
			and like(col(m, top + Vector3(0, .5, 0)), red)
		),
		e().docs[0].side
	)
	await hit_tool("More")
	await drag(spot(m, top + Vector3(-.3, -.6, .5)), spot(m, top + Vector3(.3, -.4, .5)))
	await wait(3)
	await shot("q_sharp")
	g.undo()
	g.undo()
	await wait(4)
	ok("undo sharp", not e().sharp and e().docs[0].side == 1024)
	DirAccess.make_dir_recursive_absolute("res://pictures")
	var pic: Image = g.viewport_3d.port.get_texture().get_image()
	pic.resize(300, 200)
	pic.save_png("res://pictures/view.png")
	await load("res://addons/gopad/file_system/file_picker.gd").import(["res://pictures/view.png"])
	await wait(5)
	await hit_tool("More")
	await hit_tool("Picture")
	await wait(8)
	await hit_file2("res://pictures/view.png")
	await wait(4)
	ok("picture is ready", e().tool == "picture")
	e().set_big(.8)
	var had: PackedByteArray = e().docs[0].img.get_data()
	await click(spot(m, top + Vector3(0, -.3, .5)))
	await wait(3)
	ok("stamped", e().docs[0].img.get_data() != had)
	await shot("q_picture")
	await tap(find("Done", e()))
	await wait(3)
	# A smooth ball from below, on small screens
	g.frame.index = 5
	g.frame.arrange()
	await wait(6)
	g.add_object("res://objects/ball.tscn")
	await wait()
	c = g.sel
	m = c.find_children("*", "MeshInstance3D", true, false)[0]
	g.undo()
	g.redo()
	g.select(c)
	var mat: Material = m.get_active_material(0)
	await open_paint(c)
	e().set_big(.45)
	await tap(tool_b("#ffd23f"))
	if not e().tip.soft:
		await hit_tool("Soft or hard edge")
	e().slowest = 0
	await drag(px(at(c)) - Vector2(70, 50), px(at(c)) + Vector2(90, 10))
	await hit_tool("Soft or hard edge")
	await tap(tool_b("#26262b"))
	await drag(px(at(c)) - Vector2(70, 0), px(at(c)) + Vector2(80, 60))
	ok(
		"quick on a ball",
		e().slowest < 8000,
		(
			"%.1f ms, %d patches, %d px"
			% [e().slowest / 1000.0, e().docs[0].patches.size(), e().docs[0].side]
		)
	)
	await wait(3)
	await shot("q_ball")
	await drag(px(Vector2(150, 350)), px(Vector2(150, 150)))
	await wait(3)
	g.viewport_3d.tilt = -.5
	g.viewport_3d.aim()
	e().set_alone(true)
	await wait(2)
	await tap(tool_b("#74b84a"))
	await click(px(at(c)))
	ok(
		"paint from below",
		e().alone and like(e().docs[0].color_at(e().find(at(c))), Color("74b84a"))
	)
	await wait(3)
	await shot("q_below")
	g.frame.upright = true
	g.frame.arrange()
	await wait(8)
	await hit_tool("Patterns")
	await hit_tool("Any color")
	await wait(5)
	await shot("q_upright")
	ok(
		"bar fits",
		(
			e().panel.get_global_rect().position.x >= 0
			and e().panel.get_global_rect().end.x <= g.size.x
		),
		e().panel.get_global_rect()
	)
	await tap(find("Done", e()))
	var n := files().size()
	g.select(c)
	load("res://addons/gopad/modeler/mesh_export.gd").save_object(c)
	ok("Save as object gets its own file", files().size() > n)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func hit_file2(p: String) -> void:
	var b := file(p)
	if b:
		await tap(b)
