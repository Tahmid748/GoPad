@tool
extends "res://tests/test_files.gd"
## Edit points: paths, lines and outlines in the level.
## Run with --gopad-ipad --points.

const Outlines := preload("res://addons/gopad/scene/node_gizmos.gd")


func at2(n: CanvasItem, p: Vector2) -> Vector2:
	return px(Outlines.xf2(g.viewport_2d, n) * p)


func at3(p: Vector3) -> Vector2:
	return px(g.viewport_3d.cam.unproject_position(p))


func hint() -> String:
	return g.editor.card.find_child("Hint", true, false).text if g.editor else "closed"


func hit(text: String) -> void:
	var b := find(text, g.editor)
	if b == null:
		ok(
			"button " + text,
			false,
			g.editor.find_children("*", "Button", true, false).map(func(x): return x.text)
		)
		return
	await tap(b)
	await wait(4)


func open_tool(n: Node, button := "Edit points") -> void:
	g.close_editor()
	g.jump_to(n)
	await wait(4)
	var b := find(button, g.bar)
	# icon only, when there is little room
	if b == null:
		for x in g.bar.find_children("*", "Button", true, false):
			if x.tooltip_text == button:
				b = x
	if b == null:
		var convert := func(x): return x.text + "/" + x.tooltip_text
		ok(
			"bar has %s for %s" % [button, n.name],
			false,
			[g.sel, g.bar.visible, g.bar.find_children("*", "Button", true, false).map(convert)]
		)
		snap("no_button")
		return
	await tap(b)
	await wait(5)


# kids: [node, parent]
func make_scene(r: Node, f: String) -> void:
	for n in r.find_children("*", "", true, false):
		n.owner = r
	var p := PackedScene.new()
	p.pack(r)
	ResourceSaver.save(p, f)
	r.free()
	EditorInterface.open_scene_from_path(f)
	await settle()
	await wait(6)


func put(n: Node, name: String, up: Node, at: Variant = null) -> Node:
	n.name = name
	up.add_child(n)
	if at != null:
		n.position = at
	return n


# everything on the card is in sight
func fits() -> bool:
	var matches := func(b):
		return (
			g.editor.card.get_global_rect().grow(1).encloses(b.get_global_rect()) and b.size.y >= 44
		)
	return (
		Rect2(Vector2.ZERO, g.size).encloses(g.editor.card.get_global_rect())
		and g.editor.card.find_children("*", "Button", true, false).all(matches)
	)


func run_ipad() -> void:
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	var r := Node2D.new()
	r.name = "Flat"
	var h := put(Node2D.new(), "Holder", r, Vector2(500, 380))
	h.rotation = .4
	h.scale = Vector2(1.5, 1.2)
	put(Path2D.new(), "Track", h, Vector2(20, 10))
	put(Line2D.new(), "Rope", r, Vector2(300, 300))
	put(LightOccluder2D.new(), "Shade", r, Vector2(300, 300))
	var layer := put(CanvasLayer.new(), "Hud", r)
	layer.offset = Vector2(120, 60)
	layer.scale = Vector2(.8, .8)
	var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	im.fill(Color("4fa8d8"))
	im.fill_rect(Rect2i(0, 0, 32, 32), Color("ffcc44"))
	var pic := put(Polygon2D.new(), "Pic", layer, Vector2(400, 300))
	pic.texture = ImageTexture.create_from_image(im)
	pic.polygon = PackedVector2Array(
		[Vector2(-100, -100), Vector2(100, -100), Vector2(100, 100), Vector2(-100, 100)]
	)
	pic.uv = PackedVector2Array([Vector2(0, 0), Vector2(64, 0), Vector2(64, 64), Vector2(0, 64)])
	var body := put(StaticBody2D.new(), "Wall", r, Vector2(600, 400))
	put(CollisionPolygon2D.new(), "Edge", body)
	var box := put(CollisionShape2D.new(), "Box", body)
	box.shape = RectangleShape2D.new()
	box.shape.size = Vector2(60, 60)
	put(NavigationRegion2D.new(), "Ground", r, Vector2(600, 400))
	put(Marker2D.new(), "Spot", r, Vector2(150, 650))
	put(AudioStreamPlayer2D.new(), "Hum", body)
	await make_scene(r, "res://flat_test.tscn")
	r = g.root()
	ok("2D scene open", r.name == "Flat" and g.flat, r.name)
	# Things without a picture
	g.select(null)
	await wait(4)
	await shot("p_icons")
	await click(at2(r.get_node("Spot"), Vector2.ZERO))
	ok("icon can be tapped", g.sel == r.get_node("Spot"), g.sel)
	g.select(r.get_node("Wall"))
	await wait(3)
	var keep := func(o): return o.node.name == "Box"
	var chip: Dictionary = Outlines.icons(g.viewport_2d).filter(keep)[0]
	await shot("p_outline")
	await click(px(chip.at))
	ok("collision can be tapped", g.sel == r.get_node("Wall/Box"), g.sel)
	g.select(r.get_node("Wall"))
	await wait(3)
	var keep_2 := func(o): return o.node.name == "Hum"
	var hum: Dictionary = Outlines.icons(g.viewport_2d).filter(keep_2)[0]
	await drag(px(hum.at), px(hum.at) + Vector2(60, 0))
	ok(
		"dragging an icon moves the object",
		(
			g.sel.name == "Wall"
			and g.sel.position.x > 610
			and r.get_node("Wall/Hum").position == Vector2.ZERO
		),
		g.sel.position
	)
	g.undo()
	# Path2D, in a turned and stretched parent
	var t: Path2D = r.get_node("Holder/Track")
	await open_tool(t)
	ok("empty: how to start", hint().begins_with("Tap to place"), hint())
	ok("card fits", fits(), g.editor.card.get_global_rect())
	await shot("p_empty")
	var spots := [Vector2(400, 300), Vector2(520, 240), Vector2(640, 320), Vector2(560, 440)]
	for s in spots:
		await click(px(g.viewport_2d.xf() * s))
		await wait(3)
	ok(
		"taps place points",
		t.curve != null and t.curve.point_count == 4,
		t.curve.point_count if t.curve else 0
	)
	var got: Vector2 = t.get_global_transform() * t.curve.get_point_position(2)
	ok(
		"right under the finger",
		got.distance_to(spots[2]) < 5 and got.distance_to(got.snapped(Vector2(4, 4))) < .01,
		got
	)
	ok("nothing else got picked", g.sel == t and g.editor != null)
	var was := t.curve.get_point_position(1)
	await drag(at2(t, was), at2(t, was) + Vector2(60, -40))
	got = t.curve.get_point_position(1)
	ok("dot drags", got.distance_to(was) > 10, [was, got])
	g.undo()
	await wait(2)
	ok(
		"one undo per drag",
		t.curve.get_point_position(1).is_equal_approx(was) and t.curve.point_count == 4
	)
	g.redo()
	ok("redo", t.curve.get_point_position(1).is_equal_approx(got))
	var pan0: Vector2 = g.viewport_2d.shift
	await drag(px(Vector2(200, 600)), px(Vector2(260, 620)))
	ok("dragging nothing moves the view", g.viewport_2d.shift != pan0 and t.curve.point_count == 4)
	var e2 := InputEventMouseButton.new()
	e2.position = px(Vector2(300, 600))
	e2.button_index = MOUSE_BUTTON_LEFT
	e2.alt_pressed = true
	for d in [true, false]:
		e2.pressed = d
		w.push_input(e2.duplicate(), true)
		await wait(2)
	ok(
		"two-finger tap undoes, adds nothing",
		t.curve.point_count == 4 and t.curve.get_point_position(1).is_equal_approx(was),
		t.curve.point_count
	)
	await hit("Smooth all")
	ok(
		"smooth all",
		t.curve.get_point_out(1) != Vector2.ZERO and t.curve.get_point_in(3) != Vector2.ZERO
	)
	await click(at2(t, t.curve.get_point_position(1)))
	await wait(3)
	await shot("p_smooth")
	var o := t.curve.get_point_out(1)
	var knob := at2(t, t.curve.get_point_position(1) + o)
	await drag(knob, knob + Vector2(20, 60))
	ok(
		"handle bends",
		(
			t.curve.get_point_out(1).distance_to(o) > 10
			and (
				t.curve.get_point_in(1).normalized().dot(t.curve.get_point_out(1).normalized())
				< -.99
			)
		),
		[o, t.curve.get_point_out(1)]
	)
	await hit("Smooth")
	ok(
		"one corner",
		t.curve.get_point_out(1) == Vector2.ZERO and t.curve.get_point_out(2) != Vector2.ZERO
	)
	await hit("Close loop")
	ok(
		"loop closed",
		(
			t.curve.point_count == 5
			and t.curve.get_point_position(0).is_equal_approx(t.curve.get_point_position(4))
		)
	)
	was = t.curve.get_point_position(0)
	await drag(at2(t, was), at2(t, was) + Vector2(-40, 20))
	ok(
		"loop stays closed",
		(
			t.curve.get_point_position(0) != was
			and t.curve.get_point_position(0).is_equal_approx(t.curve.get_point_position(4))
		)
	)
	var len0 := t.curve.get_baked_length()
	var mid: Vector2 = t.curve.sample(2, .5)
	await click(at2(t, mid))
	await wait(3)
	ok(
		"tapping the line adds a point and keeps the bend",
		t.curve.point_count == 6 and absf(t.curve.get_baked_length() - len0) < 1,
		[t.curve.point_count, len0, t.curve.get_baked_length()]
	)
	await hit("Delete")
	ok("delete", t.curve.point_count == 5)
	await shot("p_loop")
	await hit("Follow this path")
	ok(
		"follower added",
		(
			t.has_node("Follower")
			and t.get_node("Follower") is PathFollow2D
			and g.sel == t.get_node("Follower")
			and t.get_node("Follower").owner == r
		)
	)
	g.undo()
	await wait(2)
	ok("follower undone", not t.has_node("Follower"))
	# A picture in a shifted canvas layer
	pic = r.get_node("Hud/Pic")
	await open_tool(pic)
	await shot("p_pic")
	await click(at2(pic, Vector2(0, -100)))
	await wait(3)
	ok(
		"picture keeps its place",
		(
			pic.polygon.size() == 5
			and pic.polygon[1].distance_to(Vector2(0, -100)) < .1
			and pic.uv.size() == 5
			and pic.uv[1].distance_to(Vector2(32, 0)) < .1
		),
		[pic.polygon, pic.uv]
	)
	await drag(at2(pic, Vector2(0, -100)), at2(pic, Vector2(0, -180)))
	ok("uv follows", pic.uv[1].y < -20 and absf(pic.uv[1].x - 32) < 2, [pic.polygon[1], pic.uv[1]])
	g.undo()
	g.undo()
	ok("back to four", pic.polygon.size() == 4 and pic.uv.size() == 4)
	# Outline that crosses itself
	var e: CollisionPolygon2D = r.get_node("Wall/Edge")
	await open_tool(e)
	for s in [Vector2(-90, -90), Vector2(90, -90), Vector2(90, 90)]:
		await click(at2(e, s))
		await wait(3)
	ok("says how to finish", "first dot" in hint(), hint())
	await shot("p_placing")
	await click(at2(e, Vector2(-90, 90)))
	await wait(3)
	await click(at2(e, e.polygon[0]))
	await wait(3)
	ok("tap first dot finishes", not g.editor.placing and e.polygon.size() == 4, e.polygon)
	ok("no complaint", not "crosses" in hint(), hint())
	await drag(at2(e, e.polygon[1]), at2(e, Vector2(-130, 40)))
	await wait(3)
	ok("warns", "crosses itself" in hint(), hint())
	await shot("p_cross")
	g.undo()
	# Ground to walk on, around the wall
	var nav: NavigationRegion2D = r.get_node("Ground")
	await open_tool(nav)
	await hit("Square")
	var np := nav.navigation_polygon
	ok(
		"walk area baked",
		np != null and np.get_outline_count() == 1 and np.get_polygon_count() > 1,
		[np.get_polygon_count(), np.vertices] if np else null
	)
	var inside := false
	for i in np.get_polygon_count():
		var a := PackedVector2Array()
		for k in np.get_polygon(i):
			a.append(np.vertices[k])
		if Geometry2D.is_point_in_polygon(Vector2(5, 5), a):
			inside = true
	ok("goes around the wall", not inside)
	await shot("p_nav")
	# Line and shadow
	var l: Line2D = r.get_node("Rope")
	await open_tool(l)
	await hit("Triangle")
	ok("line starter", l.points.size() == 3 and l.closed)
	await hit("Close loop")
	ok("line opens", not l.closed)
	await hit("Done")
	g.select(null)
	await click(at2(l, (l.points[1] + l.points[2]) / 2))
	ok("a line can be tapped", g.sel == l, g.sel)
	var sh: LightOccluder2D = r.get_node("Shade")
	await open_tool(sh)
	await hit("Circle")
	ok("shadow starter", sh.occluder and sh.occluder.polygon.size() == 12 and sh.occluder.closed)
	await shot("p_circle")
	await hit("Done")
	ok("done closes", g.editor == null)
	# Saved, and it really works
	EditorInterface.save_scene()
	var c: Node = (
		ResourceLoader
		. load("res://flat_test.tscn", "", ResourceLoader.CACHE_MODE_IGNORE)
		. instantiate()
	)
	ok(
		"saved",
		(
			c.get_node("Holder/Track").curve.point_count == 5
			and (
				c.get_node("Ground").navigation_polygon.get_polygon_count()
				== np.get_polygon_count()
			)
		),
		[c.get_node("Holder/Track").curve, c.get_node("Ground").navigation_polygon]
	)
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	g.add_child(vp)
	vp.add_child(c)
	var m := vp.world_2d.navigation_map
	for i in 20:
		await g.get_tree().physics_frame
	var way := NavigationServer2D.map_get_path(m, Vector2(430, 400), Vector2(770, 400), true)
	ok(
		"a character finds the way around",
		way.size() > 2 and way[-1].distance_to(Vector2(770, 400)) < 5,
		way
	)
	vp.queue_free()
	# Upright and small
	g.frame.index = 5
	g.frame.upright = true
	g.frame.arrange()
	await wait(6)
	await open_tool(t)
	await click(at2(t, t.curve.get_point_position(1)))
	await wait(6)
	ok(
		"fits upright on iPad mini",
		(
			fits()
			and g.add_button.get_global_rect().end.y < g.editor.card.get_global_rect().position.y
		),
		[g.size, g.editor.card.get_global_rect()]
	)
	await shot("p_mini")
	g.frame.upright = false
	g.frame.arrange()
	await wait(8)
	ok("fits on iPad mini", fits())
	g.close_editor()
	g.frame.index = 1
	g.frame.arrange()
	await wait(4)
	await deep()
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func deep() -> void:
	var r := Node3D.new()
	r.name = "Deep"
	var h := put(Node3D.new(), "Holder", r, Vector3(2, 0, 1))
	h.rotation.y = .5
	h.scale = Vector3.ONE * 1.5
	put(Path3D.new(), "Track", h, Vector3(0, .5, 0))
	var floor_m := put(MeshInstance3D.new(), "Floor", r)
	floor_m.mesh = PlaneMesh.new()
	floor_m.mesh.size = Vector2(14, 14)
	var body := put(StaticBody3D.new(), "Wall", r, Vector3(-3, 1, 0))
	put(CollisionPolygon3D.new(), "Edge", body)
	put(Marker3D.new(), "Spot", r, Vector3(-5, 0, 3))
	put(Area3D.new(), "Zone", r, Vector3(5, 1, -3))
	var zone := put(CollisionShape3D.new(), "Shape", r.get_node("Zone"))
	zone.shape = BoxShape3D.new()
	await make_scene(r, "res://deep_test.tscn")
	r = g.root()
	ok("3D scene open", r.name == "Deep" and not g.flat, r.name)
	g.select(null)
	g.viewport_3d.target = Vector3.ZERO
	g.viewport_3d.dist = 20
	g.viewport_3d.aim()
	await wait(3)
	await shot("p3_icons")
	await click(at3(r.get_node("Zone").position))
	ok("empty area can be tapped", g.sel == r.get_node("Zone"), g.sel)
	await shot("p3_zone")
	await click(at3(r.get_node("Spot").position))
	ok("marker can be tapped", g.sel == r.get_node("Spot"), g.sel)
	var t: Path3D = r.get_node("Holder/Track")
	await open_tool(t)
	await shot("p3_empty")
	ok("card fits in 3D", fits())
	for s in [Vector3(-2, 0, 2), Vector3(1, 0, -2), Vector3(4, 0, 1), Vector3(3, 0, 3.5)]:
		await click(at3(s))
		await wait(3)
	var w := func(i): return t.global_transform * t.curve.get_point_position(i)
	ok(
		"points land on the ground",
		t.curve and t.curve.point_count == 4 and w.call(1).distance_to(Vector3(1, 0, -2)) < .05,
		[w.call(0), w.call(1)] if t.curve and t.curve.point_count > 1 else null
	)
	await drag(at3(w.call(1)), at3(Vector3(0, 0, -3)))
	ok("drags along the ground", w.call(1).distance_to(Vector3(0, 0, -3)) < .05, w.call(1))
	var up: Vector2 = px(g.editor.lift_at())
	await drag(up, up - Vector2(0, 70))
	ok(
		"height handle",
		(
			w.call(1).y > .4
			and absf(w.call(1).x) < .05
			and is_equal_approx(w.call(1).y, snappedf(w.call(1).y, .25))
		),
		w.call(1)
	)
	await shot("p3_height")
	await drag(at3(w.call(1)), at3(w.call(1)) + Vector2(50, 0))
	ok("keeps its height", w.call(1).y > .4 and w.call(1).x > .4, w.call(1))
	g.undo()
	g.undo()
	await wait(2)
	ok("height undone", absf(w.call(1).y) < .01)
	g.redo()
	await wait(3)
	await hit("Smooth all")
	await hit("Close loop")
	ok(
		"3D loop",
		t.curve.closed and t.curve.point_count == 4 and t.curve.get_point_out(0) != Vector3.ZERO,
		[t.curve.closed, t.curve.point_count, t.curve.get_point_out(0), hint()]
	)
	await shot("p3_loop")
	var yaw: float = g.viewport_3d.yaw
	await drag(px(Vector2(150, 600)), px(Vector2(250, 610)))
	ok("looks around", g.viewport_3d.yaw != yaw and t.curve.point_count == 4)
	await hit("From above")
	ok("from above", g.viewport_3d.tilt == 1.5)
	await wait(2)
	await shot("p3_above")
	await click(at3(w.call(2)))
	await wait(3)
	await drag(at3(w.call(2)), at3(w.call(2)) + Vector2(40, 0))
	await hit("Follow this path")
	ok("3D follower", t.get_node_or_null("Follower") is PathFollow3D)
	g.undo()
	var e: CollisionPolygon3D = r.get_node("Wall/Edge")
	await open_tool(e)
	await hit("Square")
	ok("3D outline", e.polygon.size() == 4, e.polygon)
	await wait(3)
	await shot("p3_outline")
	var c3 := func(p: Vector2): return at3(e.global_transform * Vector3(p.x, p.y, 0))
	await drag(c3.call(e.polygon[2]), c3.call(Vector2(1, 1.5)))
	ok("3D dot drags on its sheet", e.polygon[2].distance_to(Vector2(1, 1.5)) < .05, e.polygon)
	g.undo()
	await wait(2)
	ok("3D undo", e.polygon[2].distance_to(Vector2(.5, -.5)) < .01, e.polygon)
	g.close_editor()
	EditorInterface.save_scene()
	var c: Node = (
		ResourceLoader
		. load("res://deep_test.tscn", "", ResourceLoader.CACHE_MODE_IGNORE)
		. instantiate()
	)
	ok(
		"3D saved",
		c.get_node("Holder/Track").curve.closed and c.get_node("Wall/Edge").polygon.size() == 4
	)
	c.free()
