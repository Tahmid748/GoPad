@tool
extends "res://tests/test_points.gd"
## Shape: what is solid, fitted to what you see.
## Run with --gopad-ipad --collision.


func handle(axis: int, sign: int) -> Vector2:
	for h in g.editor.handles():
		if h.get("axis") == axis and h.get("sign") == sign:
			return px(h.p)
	ok("handle %d %d" % [axis, sign], false)
	return Vector2.ZERO


func run_ipad() -> void:
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	var r := Node2D.new()  # see-through around it
	r.name = "Flat"
	var im := Image.create(100, 100, false, Image.FORMAT_RGBA8)
	im.fill_rect(Rect2i(20, 10, 40, 80), Color("ffcc44"))
	var hero := put(CharacterBody2D.new(), "Hero", r, Vector2(500, 380))
	hero.rotation = .3
	var pic := put(Sprite2D.new(), "Pic", hero)
	pic.texture = ImageTexture.create_from_image(im)
	pic.scale = Vector2(2, 2)
	put(CollisionShape2D.new(), "Solid", hero, Vector2(5, 5))
	await make_scene(r, "res://flat_test.tscn")
	r = g.root()
	var c: CollisionShape2D = r.get_node("Hero/Solid")
	await open_tool(c, "Shape")
	ok(
		"empty one gets fitted",
		(
			c.shape is RectangleShape2D
			and c.shape.size.is_equal_approx(Vector2(80, 160))
			and c.position.distance_to(Vector2(-20, 0)) < .1
		),
		[c.shape, c.shape.size if c.shape else null, c.position]
	)
	ok("card fits", fits())
	await shot("c_box")
	var old := c.shape
	var pos := c.position
	await drag(handle(0, 1), handle(0, 1) + Vector2.from_angle(.3) * 40)
	ok(
		"side pulls",
		(
			c.shape.size.x > 90
			and is_equal_approx(c.shape.size.y, 160)
			and is_equal_approx(fmod(c.shape.size.x, 4), 0)
		),
		c.shape.size
	)
	ok(
		"other side stays",
		(
			is_equal_approx(c.position.x - c.shape.size.x / 2, pos.x - 40)
			and absf(c.position.y - pos.y) < .01
		),
		c.position
	)
	g.undo()
	await wait(2)
	ok(
		"one undo brings the old one back",
		c.shape == old and c.shape.size.is_equal_approx(Vector2(80, 160)) and c.position == pos
	)
	g.redo()
	await wait(2)
	ok("redo", c.shape != old and c.shape.size.x > 90)
	await drag(at2(c, Vector2.ZERO), at2(c, Vector2(40, 0)))
	ok(
		"dragging the middle moves it",
		c.position.x > pos.x + 20 and c.shape.size.x > 90,
		c.position
	)
	await hit("Fit to picture")
	ok(
		"fits again",
		(
			c.shape.size.is_equal_approx(Vector2(80, 160))
			and c.position.distance_to(Vector2(-20, 0)) < .1
		),
		[c.shape.size, c.position]
	)
	await hit("Capsule")
	ok(
		"capsule",
		(
			c.shape is CapsuleShape2D
			and is_equal_approx(c.shape.radius, 40)
			and is_equal_approx(c.shape.height, 160)
		),
		[c.shape]
	)
	await drag(handle(1, -1), handle(1, -1) - Vector2(0, 40))
	ok(
		"capsule grows",
		c.shape.height > 170 and is_equal_approx(c.shape.radius, 40),
		c.shape.height
	)
	await shot("c_capsule")
	await hit("Circle")
	var rad: float = c.shape.radius
	await drag(handle(0, 1), handle(0, 1) - Vector2(20, 0))
	ok("circle shrinks", c.shape is CircleShape2D and c.shape.radius < rad, [rad, c.shape.radius])
	await hit("Line")
	ok("line", c.shape is SegmentShape2D)
	await hit("Flat wall")
	ok("wall", c.shape is WorldBoundaryShape2D)
	await shot("c_wall")
	await hit("Box")
	ok(
		"back to a box, fitted",
		c.shape is RectangleShape2D and c.shape.size.is_equal_approx(Vector2(80, 160)),
		c.shape
	)
	await hit("Done")
	EditorInterface.save_scene()
	var s: Node = (
		ResourceLoader
		. load("res://flat_test.tscn", "", ResourceLoader.CACHE_MODE_IGNORE)
		. instantiate()
	)
	ok("saved", s.get_node("Hero/Solid").shape.size.is_equal_approx(Vector2(80, 160)))
	s.free()
	await deep_shapes()
	g.close_editor()
	g.frame.index = 5
	g.frame.upright = true
	g.frame.arrange()
	await wait(6)
	await open_tool(g.root().get_node("Rock/Solid"), "Shape")
	await wait(6)
	ok("fits upright on iPad mini", fits(), g.editor.card.get_global_rect())
	await shot("c_mini")
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func deep_shapes() -> void:
	var r := Node3D.new()
	r.name = "Deep"
	for x in [
		["Rock", StaticBody3D.new(), Vector3(-2, .5, 0)],
		["Ball", RigidBody3D.new(), Vector3(2, 1, 0)]
	]:
		var b := put(x[1], x[0], r, x[2])
		b.rotation.y = .4
		var m := put(MeshInstance3D.new(), "Main", b, Vector3(0, .25, 0))
		m.mesh = BoxMesh.new() if x[0] == "Rock" else TorusMesh.new()
		put(CollisionShape3D.new(), "Solid", b)
	r.get_node("Rock/Main").scale = Vector3(1, 1.5, 2)
	r.get_node("Rock/Solid").shape = SphereShape3D.new()
	await make_scene(r, "res://deep_test.tscn")
	r = g.root()
	var c: CollisionShape3D = r.get_node("Rock/Solid")
	g.viewport_3d.target = Vector3.ZERO
	g.viewport_3d.dist = 14
	g.viewport_3d.aim()
	g.select(r.get_node("Rock"))
	await wait(3)
	await shot("c3_outline")
	var chip: Dictionary = Outlines.icons(g.viewport_3d).filter(func(o): return o.node == c)[0]
	await click(px(chip.at))
	ok("solid outline can be tapped", g.sel == c, g.sel)
	await open_tool(c, "Shape")
	await wait(4)
	await shot("c3_ball")
	var rad: float = c.shape.radius
	var hs: Array = g.editor.handles()
	ok("ball has a handle", hs.size() == 1, hs.size())
	await drag(px(hs[0].p), px(hs[0].p + hs[0].way * .3))
	ok("ball grows", absf(c.shape.radius - rad - .3) < .06, c.shape.radius)
	await hit("Box")
	await hit("Fit to object")
	ok(
		"fits the object",
		(
			c.shape is BoxShape3D
			and c.shape.size.is_equal_approx(Vector3(1, 1.5, 2))
			and c.position.is_equal_approx(Vector3(0, .25, 0))
		),
		[c.shape.size, c.position]
	)
	await wait(4)
	await shot("c3_box")
	var keep := func(h): return h.axis == 1 and h.sign == 1
	var top: Dictionary = g.editor.handles().filter(keep)[0]
	await drag(px(top.p), px(top.p + top.way * .5))
	ok(
		"top pulls up, bottom stays",
		absf(c.shape.size.y - 2) < .06 and absf(c.position.y - c.shape.size.y / 2 + .5) < .01,
		[c.shape.size, c.position]
	)
	g.undo()
	await wait(2)
	ok(
		"3D undo",
		(
			c.shape.size.is_equal_approx(Vector3(1, 1.5, 2))
			and c.position.is_equal_approx(Vector3(0, .25, 0))
		)
	)
	await hit("Exact")
	ok("exact", c.shape is ConcavePolygonShape3D and not "move" in hint(), hint())
	await shot("c3_exact")
	await hit("Cylinder")
	ok(
		"cylinder keeps the size",
		c.shape is CylinderShape3D and is_equal_approx(c.shape.height, 1.5),
		c.shape
	)
	await hit("Capsule")
	await hit("Fit to object")
	ok(
		"capsule lies along it",
		absf(c.basis.y.z) > .99 and is_equal_approx(c.shape.height, 2),
		[c.basis, c.shape.height]
	)
	var d: CollisionShape3D = r.get_node("Ball/Solid")
	await open_tool(d, "Shape")
	await hit("Exact")
	ok("warns about exact on moving things", "don't move" in hint(), hint())
	await hit("Wrapped")
	ok(
		"wrapped",
		(
			d.shape is ConvexPolygonShape3D
			and d.shape.points.size() > 8
			and d.shape.points.size() < 300
		),
		d.shape.points.size() if d.shape is ConvexPolygonShape3D else 0
	)
	await shot("c3_wrap")
	await hit("Done")
	EditorInterface.save_scene()
	var s: Node = (
		ResourceLoader
		. load("res://deep_test.tscn", "", ResourceLoader.CACHE_MODE_IGNORE)
		. instantiate()
	)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	g.add_child(vp)
	vp.add_child(s)
	for i in 4:
		await g.get_tree().physics_frame
	var q := PhysicsRayQueryParameters3D.create(Vector3(-2, 5, 0), Vector3(-2, -5, 0))
	var got := vp.find_world_3d().direct_space_state.intersect_ray(q)
	ok("really solid once saved", got.has("position") and got.collider.name == "Rock", got)
	vp.queue_free()
