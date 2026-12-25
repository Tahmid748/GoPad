@tool
extends "res://tests/test_points.gd"
## Collision: makes objects solid.
## Run with --gopad-ipad --collide.

const Solid := preload("res://addons/gopad/modeler/collision_builder.gd")


func shapes(b: Node) -> Array:
	return Solid.shapes_in(b)


func one(b: Node) -> CollisionShape3D:
	return shapes(b)[0] if shapes(b).size() == 1 else null


func mesh(m: Mesh) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = m
	return n


func ray(s: Node, from: Vector3, to: Vector3) -> Node:
	var got := (s as Node3D).get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to)
	)
	return got.get("collider")


func in_game(code: String) -> Dictionary:
	DirAccess.remove_absolute(OUT + "two.json")
	var f := FileAccess.open("res://spy.gd", FileAccess.WRITE)
	(
		f
		. store_string(
			(
				'extends Node\nvar t := 0.0\nvar out := {}\nfunc _process(d):\n\tt += d\n%s\n\tif t > 1.0:\n\t\tt = 0.0; var f := FileAccess.open("user://shots/two.json", FileAccess.WRITE); f.store_string(JSON.stringify(out)); f.close()\n'
				% code
			)
		)
	)
	f.close()
	EditorInterface.get_resource_filesystem().update_file("res://spy.gd")
	g.set_prop("Spy", g.root(), {"script": load("res://spy.gd")})
	await wait(2)
	g.play()
	return await spied()


func spied() -> Dictionary:
	DirAccess.remove_absolute(OUT + "two.json")
	for i in 50:
		await g.get_tree().create_timer(.25).timeout
		await wait(1)
		if FileAccess.file_exists(OUT + "two.json"):
			var d = JSON.parse_string(FileAccess.get_file_as_string(OUT + "two.json"))
			if d is Dictionary:
				return d
	return {}


func run_ipad() -> void:
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	var r := Node3D.new()
	r.name = "Deep"
	var lone := put(mesh(BoxMesh.new()), "Lone", r, Vector3(-4, 1, 0))
	lone.scale = Vector3(1, 2, 3)
	lone.rotation = Vector3(0, .5, 0)
	var ring := put(mesh(TorusMesh.new()), "Ring", r, Vector3(0, 1, 0))
	ring.mesh.inner_radius = .8
	ring.mesh.outer_radius = 1.2
	var group := put(Node3D.new(), "Group", r, Vector3(4, 0, 0))
	put(mesh(BoxMesh.new()), "Low", group, Vector3(0, .5, 0))
	put(mesh(SphereMesh.new()), "High", group, Vector3(0, 2, 0))
	var ball := put(RigidBody3D.new(), "Ball", r, Vector3(0, 1, 4))
	put(mesh(SphereMesh.new()), "Main", ball)
	var old := put(CollisionShape3D.new(), "Old", ball)
	old.shape = BoxShape3D.new()
	var pair := put(StaticBody3D.new(), "Pair", r, Vector3(-4, 1, 4))
	put(mesh(BoxMesh.new()), "A", pair, Vector3(-1, 0, 0))
	put(mesh(BoxMesh.new()), "B", pair, Vector3(1, 0, 0))
	put(DirectionalLight3D.new(), "Sun", r, Vector3(0, 9, 0))
	put(Camera3D.new(), "Eye", r, Vector3(0, 3, 14))
	await make_scene(r, "res://solid_test.tscn")
	r = g.root()
	g.viewport_3d.dist = 16
	g.viewport_3d.aim()
	# A lone mesh gets a static body of its own
	lone = r.get_node("Lone")
	await open_tool(lone, "Collision")
	ok("opens", g.editor != null and fits(), hint())
	await shot("co_start")
	var h0: int = g.hist().get_history_count()
	await hit("Box")
	var b: Node = lone.get_node_or_null("Solid")
	ok(
		"static body added",
		b is StaticBody3D and b.owner == r and one(b) != null and one(b).owner == r
	)
	ok(
		"box is as big as it looks, unscaled",
		(
			one(b).shape is BoxShape3D
			and one(b).shape.size.is_equal_approx(Vector3(1, 2, 3))
			and b.global_basis.is_equal_approx(b.global_basis.orthonormalized())
		),
		[one(b).shape.size, b.global_basis]
	)
	ok("one undo step", g.hist().get_history_count() == h0 + 1)
	await shot("co_box")
	for k in [
		["Ball", "SphereShape3D"],
		["Capsule", "CapsuleShape3D"],
		["Cylinder", "CylinderShape3D"],
		["Wrapped", "ConvexPolygonShape3D"],
		["Simple wrap", "ConvexPolygonShape3D"],
		["Exact", "ConcavePolygonShape3D"]
	]:
		await hit(k[0])
		b = lone.get_node("Solid")
		ok(k[0], one(b) != null and one(b).shape.is_class(k[1]), shapes(b))
		if k[0] == "Capsule":
			ok(
				"capsule lies along it",
				is_equal_approx(one(b).shape.height, 3) and absf(one(b).basis.y.z) > .9,
				one(b).basis
			)
	g.undo()
	await wait(3)
	ok("undo goes back one kind", one(b).shape is ConvexPolygonShape3D and one(b).owner == r)
	g.redo()
	await wait(3)
	ok("redo", one(b).shape is ConcavePolygonShape3D and one(b).owner == r)
	await hit("Only notices touches")
	ok(
		"becomes an area",
		shapes(lone.get_node_or_null("Area")).size() == 1 and not lone.has_node("Solid")
	)
	await hit("Only notices touches")
	ok("and back", lone.has_node("Solid") and not lone.has_node("Area"))
	g.undo()
	await wait(3)
	ok(
		"undo brings the area back",
		(
			lone.has_node("Area")
			and lone.get_node("Area").owner == r
			and one(lone.get_node("Area")).owner == r
		)
	)
	g.redo()
	await wait(3)
	await hit("Remove")
	ok("remove", lone.get_child_count() == 0)
	g.undo()
	await wait(3)
	ok("undo remove", one(lone.get_node("Solid")) != null)
	await hit("Box")
	await hit("Adjust")
	ok(
		"adjust opens Shape",
		g.editor and g.editor.node == one(lone.get_node("Solid")) and g.editor.handles().size() > 0
	)
	await hit("Done")
	# A ring keeps its hole in pieces
	ring = r.get_node("Ring")
	await open_tool(ring, "Collision")
	var t0 := Time.get_ticks_msec()
	await hit("Pieces")
	say("pieces took %d ms" % (Time.get_ticks_msec() - t0))
	b = ring.get_node("Solid")
	var matches := func(s): return s.shape is ConvexPolygonShape3D and s.owner == r
	ok("pieces", shapes(b).size() > 3 and shapes(b).all(matches), shapes(b).size())
	await shot("co_pieces")
	await hit("Done")
	# A group: together, or one each
	group = r.get_node("Group")
	await open_tool(group, "Collision")
	await hit("Box")
	b = group.get_node("Solid")
	ok(
		"one box around both",
		one(b) != null and is_equal_approx(one(b).shape.size.y, 2.5),
		shapes(b)
	)
	await hit("One for each part")
	ok("one each", shapes(b).size() == 2 and shapes(b).all(func(s): return s.owner == r), shapes(b))
	await shot("co_each")
	g.undo()
	await wait(3)
	ok("undo each", shapes(b).size() == 1 and shapes(b)[0].owner == r)
	g.redo()
	await hit("Done")
	# In a body that moves, the old shape is replaced and Exact is off
	ball = r.get_node("Ball")
	await open_tool(ball, "Collision")
	ok("no body switch", find("Only notices touches", g.editor) == null)
	ok("Exact is off", find("Exact", g.editor).disabled)
	ok("own shape is recognised", "Your own" in hint(), hint())
	await hit("Ball")
	ok(
		"goes on the body",
		(
			one(ball) != null
			and one(ball).shape is SphereShape3D
			and is_equal_approx(one(ball).shape.radius, .5)
			and ball.get_child_count() == 2
		),
		shapes(ball)
	)
	await shot("co_ball")
	g.undo()
	await wait(3)
	ok(
		"old shape back in its place",
		one(ball).name == "Old" and one(ball).get_index() == 1 and one(ball).owner == r
	)
	g.redo()
	await hit("Done")
	# Two meshes in one body, each with its own
	pair = r.get_node("Pair")
	await open_tool(pair.get_node("A"), "Collision")
	await hit("Box")
	await open_tool(pair.get_node("B"), "Collision")
	await hit("Ball")
	var matches_2 := func(s): return s.shape is BoxShape3D and is_equal_approx(s.position.x, -1)
	var matches_3 := func(s): return s.shape is SphereShape3D and is_equal_approx(s.position.x, 1)
	ok(
		"each mesh has its own",
		shapes(pair).size() == 2 and shapes(pair).any(matches_2) and shapes(pair).any(matches_3),
		shapes(pair)
	)
	await hit("Done")
	g.select(null)
	# Reshaping keeps the kind
	var m: MeshInstance3D = ball.get_node("Main")
	var was := m.mesh
	g.select(ball)
	g.reshape()
	await wait(6)
	if g.model_viewport.visible:
		var big := BoxMesh.new()
		big.size = Vector3(3, 1, 1)
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, big.get_mesh_arrays())
		m.mesh = am
		g.commit_shape("Test", m, {"mesh": was})
		await wait(2)
		ok(
			"follows a reshape",
			one(ball).shape is SphereShape3D and is_equal_approx(one(ball).shape.radius, 1.5),
			one(ball).shape
		)
		g.undo()
		await wait(2)
		ok("undo reshape", is_equal_approx(one(ball).shape.radius, .5))
		g.end_reshape()
	else:
		ok("reshape opens", false)
	# Saved, and really solid
	await wait(3)
	EditorInterface.save_scene()
	var s: Node = (
		ResourceLoader
		. load("res://solid_test.tscn", "", ResourceLoader.CACHE_MODE_IGNORE)
		. instantiate()
	)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	g.add_child(vp)
	vp.add_child(s)
	for i in 4:
		await g.get_tree().physics_frame
	ok(
		"lone one stops a ray",
		ray(s, Vector3(-4, 5, 0), Vector3(-4, -5, 0)) == s.get_node("Lone/Solid")
	)
	ok("hole stays open", ray(s, Vector3(0, 5, 0), Vector3(0, -5, 0)) == null)
	ok("ring is solid", ray(s, Vector3(1, 5, 0), Vector3(1, -5, 0)) == s.get_node("Ring/Solid"))
	ok("group is solid", ray(s, Vector3(4, 5, 0), Vector3(4, -5, 0)) == s.get_node("Group/Solid"))
	vp.queue_free()
	# Works in the game, and changes reach it while it runs
	var code := '\tvar sp = $Ring.get_world_3d().direct_space_state\n\tfor k in [["hole", 0.0], ["ring", 1.0]]: out[k[0]] = not sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(k[1], 5, 0), Vector3(k[1], -5, 0))).is_empty()'
	var d := await in_game(code)
	ok("solid in the game, hole open", d.get("ring") == true and d.get("hole") == false, d)
	g.show_game(false)
	await open_tool(r.get_node("Ring"), "Collision")
	ok("opens beside the game", g.editor != null)
	await hit("Remove")
	g.show_game(true)
	d = await spied()
	d = await spied()
	ok("removing it reaches the game", d.get("ring") == false, d)
	g.show_game(false)
	await open_tool(r.get_node("Ring"), "Collision")
	await hit("Exact")
	g.show_game(true)
	d = await spied()
	d = await spied()
	ok("a new one reaches the game", d.get("ring") == true and d.get("hole") == false, d)
	EditorInterface.stop_playing_scene()
	await wait(20)
	# Saving in Make keeps the kind, and makes it fit new parts
	var made := StaticBody3D.new()
	put(mesh(BoxMesh.new()), "A", made)
	var c: Node
	g.add_child(made)
	for x in Solid.build("Box", false, made, made.global_transform):
		c = Solid.node_for(x, "Box")
		made.add_child(c)
	put(mesh(BoxMesh.new()), "B", made, Vector3(2, 0, 0))
	var Make := preload("res://addons/gopad/modeler/object_library.gd")
	Make.make_solid(made)
	ok(
		"Make keeps the kind and fits new parts",
		(
			one(made) != null
			and one(made).shape is BoxShape3D
			and is_equal_approx(one(made).shape.size.x, 3)
		),
		shapes(made)
	)
	one(made).set_meta(Solid.KIND, Solid.OWN)
	var hand := one(made).shape
	Make.make_solid(made)
	ok("a shape changed by hand is left alone", one(made).shape == hand)
	made.queue_free()
	# Upright mini
	g.frame.index = 5
	g.frame.upright = true
	g.frame.arrange()
	await wait(6)
	await open_tool(r.get_node("Group"), "Collision")
	await wait(6)
	ok("fits upright on iPad mini", fits(), g.editor.card.get_global_rect())
	await shot("co_mini")
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
