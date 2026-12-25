extends SceneTree
# Rebuilds the sample objects and level:
#   Godot --headless --path app --script res://tools/make_sample.gd

const O := "res://objects/"


func _init() -> void:
	settings()
	for id in [
		"cube",
		"ball",
		"cylinder",
		"cone",
		"ramp",
		"grass_block",
		"stone_block",
		"crate",
		"tower",
		"tree",
		"pine",
		"rock",
		"player",
		"slime",
		"coin",
		"goal_flag",
		"lamp"
	]:
		var n: Node3D = call(id)
		n.name = id.capitalize()
		pack(n, O + id + ".tscn")
	level()
	print("SAMPLE OK")
	quit()


func settings() -> void:
	var keys := {
		"left": [KEY_A, KEY_LEFT],
		"right": [KEY_D, KEY_RIGHT],
		"forward": [KEY_W, KEY_UP],
		"back": [KEY_S, KEY_DOWN],
		"jump": [KEY_SPACE]
	}
	for a in keys:
		var ev := []
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			ev.append(e)
		ProjectSettings.set_setting("input/" + a, {"deadzone": 0.2, "events": ev})
	ProjectSettings.set_setting("application/run/main_scene", "res://island.tscn")
	ProjectSettings.set_setting("display/window/size/viewport_width", 1180)
	ProjectSettings.set_setting("display/window/size/viewport_height", 820)
	ProjectSettings.set_setting("display/window/stretch/mode", "canvas_items")
	ProjectSettings.set_setting("display/window/stretch/aspect", "expand")
	ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", 2)
	ProjectSettings.set_setting("rendering/textures/vram_compression/import_etc2_astc", true)
	ProjectSettings.set_setting(
		"editor_plugins/enabled", PackedStringArray(["res://addons/gopad/plugin.cfg"])
	)
	ProjectSettings.save()


func own(n: Node, r: Node) -> void:
	for c in n.get_children():
		c.owner = r
		own(c, r)


func pack(n: Node, path: String) -> void:
	own(n, n)
	var p := PackedScene.new()
	p.pack(n)
	ResourceSaver.save(p, path)
	n.free()


func flat(m: Mesh, file: String) -> Mesh:
	var path := O + "meshes/" + file + ".res"
	var st := SurfaceTool.new()
	st.create_from(m, 0)
	st.deindex()
	var arr := st.commit_to_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, v.size(), 3):
		var nrm := (v[i + 2] - v[i]).cross(v[i + 1] - v[i])
		if nrm.length() < 0.000001:
			continue
		for k in 3:
			out.set_normal(nrm.normalized())
			out.add_vertex(v[i + k])
	ResourceSaver.save(out.commit(), path)
	return load(path)


func bx(x: float, y: float, z: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(x, y, z)
	return m


func cy(top: float, bottom: float, h: float, seg := 12) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = seg
	m.rings = 0
	return m


func sp(r: float, seg := 8, rings := 4) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = seg
	m.rings = rings
	return m


func part(
	parent: Node, name: String, m: Mesh, color: String, pos := Vector3.ZERO, glow := 0.0
) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.name = name
	i.mesh = m
	i.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = 1.0
	mat.metallic_specular = 0.1
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(color)
		mat.emission_energy_multiplier = glow
	i.set_surface_override_material(0, mat)
	parent.add_child(i)
	return i


func shape(parent: Node, s: Shape3D, pos: Vector3) -> void:
	var c := CollisionShape3D.new()
	c.name = "Collision"
	c.shape = s
	c.position = pos
	parent.add_child(c)


func bshape(x: float, y: float, z: float) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = Vector3(x, y, z)
	return s


func solid(m: Mesh, color: String, y := 0.5) -> StaticBody3D:
	var b := StaticBody3D.new()
	part(b, "Main", m, color, Vector3(0, y, 0))
	return b


func cube() -> Node3D:
	var b := solid(bx(1, 1, 1), "e59a5c")
	shape(b, bshape(1, 1, 1), Vector3(0, .5, 0))
	return b


func ball() -> Node3D:
	var b := solid(sp(.5, 32, 16), "e8604c")
	var s := SphereShape3D.new()
	s.radius = .5
	shape(b, s, Vector3(0, .5, 0))
	return b


func cylinder() -> Node3D:
	var b := solid(cy(.5, .5, 1, 32), "8f86d8")
	var s := CylinderShape3D.new()
	s.radius = .5
	s.height = 1
	shape(b, s, Vector3(0, .5, 0))
	return b


func cone() -> Node3D:
	var m := cy(0, .5, 1, 32)
	var b := solid(m, "d8647f")
	shape(b, m.create_convex_shape(), Vector3(0, .5, 0))
	return b


func ramp() -> Node3D:
	var m := PrismMesh.new()
	m.left_to_right = 1.0
	m.size = Vector3(2, 1, 1)
	var b := solid(m, "4fa8d8")
	shape(b, m.create_convex_shape(), Vector3(0, .5, 0))
	return b


func grass_block() -> Node3D:
	var b := solid(bx(1, .3, 1), "74b84a", .85)
	part(b, "Dirt", bx(.99, .7, .99), "9a6b45", Vector3(0, .35, 0))
	shape(b, bshape(1, 1, 1), Vector3(0, .5, 0))
	return b


func stone_block() -> Node3D:
	var b := solid(bx(1, 1, 1), "a9a49c")
	shape(b, bshape(1, 1, 1), Vector3(0, .5, 0))
	return b


func crate() -> Node3D:
	var b := solid(bx(.9, .9, .9), "c98d4e")
	var st := SurfaceTool.new()
	for q in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
		var a: float = q[0] * .43
		var c: float = q[1] * .43
		st.append_from(bx(.14, 1, .14), 0, Transform3D(Basis(), Vector3(a, 0, c)))
		st.append_from(bx(1, .14, .14), 0, Transform3D(Basis(), Vector3(0, a, c)))
		st.append_from(bx(.14, .14, 1), 0, Transform3D(Basis(), Vector3(a, c, 0)))
	ResourceSaver.save(st.commit(), O + "meshes/crate_frame.res")
	part(b, "Frame", load(O + "meshes/crate_frame.res"), "8a5a2c", Vector3(0, .5, 0))
	shape(b, bshape(1, 1, 1), Vector3(0, .5, 0))
	return b


func tower() -> Node3D:
	var b := StaticBody3D.new()
	part(b, "Main", flat(cy(0, 1.2, 1.5, 10), "roof"), "c4574a", Vector3(0, 4.5, 0))
	part(b, "Wall", flat(cy(.9, 1, 3.6, 10), "tower"), "a9a49c", Vector3(0, 1.8, 0))
	part(b, "Rim", flat(cy(1.1, 1.1, .3, 10), "rim"), "8f8a83", Vector3(0, 3.6, 0))
	var s := CylinderShape3D.new()
	s.radius = 1
	s.height = 4
	shape(b, s, Vector3(0, 2, 0))
	return b


func tree() -> Node3D:
	var n := StaticBody3D.new()
	var leaf := flat(sp(.75, 7, 4), "leaves")
	part(n, "Main", leaf, "4f9c4b", Vector3(0, 1.45, 0))
	part(n, "Top", leaf, "5aab54", Vector3(.36, 1.95, .1)).scale = Vector3.ONE * .65
	part(n, "Trunk", cy(.12, .18, .9, 7), "8a5a35", Vector3(0, .45, 0))
	var s := CylinderShape3D.new()
	s.radius = .2
	s.height = 1.6
	shape(n, s, Vector3(0, .8, 0))
	return n


func pine() -> Node3D:
	var n := StaticBody3D.new()
	part(n, "Main", flat(cy(0, .8, 1.1, 8), "pine_a"), "3d8062", Vector3(0, .95, 0))
	part(n, "Middle", flat(cy(0, .6, .9, 8), "pine_b"), "458b6b", Vector3(0, 1.6, 0))
	part(n, "Top", flat(cy(0, .4, .7, 8), "pine_c"), "4d9675", Vector3(0, 2.15, 0))
	part(n, "Trunk", cy(.12, .16, .5, 7), "8a5a35", Vector3(0, .25, 0))
	var s := CylinderShape3D.new()
	s.radius = .3
	s.height = 2
	shape(n, s, Vector3(0, 1, 0))
	return n


func rock() -> Node3D:
	var m := flat(sp(.55, 6, 3), "rock")
	var b := solid(m, "9b9690", .34)
	part(b, "Small", m, "a8a39c", Vector3(.55, .16, .2)).scale = Vector3.ONE * .5
	var s := SphereShape3D.new()
	s.radius = .5
	shape(b, s, Vector3(0, .34, 0))
	return b


func player() -> Node3D:
	var p := CharacterBody3D.new()
	p.set_script(load("res://scripts/player.gd"))
	var b := Node3D.new()
	b.name = "Body"
	p.add_child(b)
	part(b, "Main", cy(.3, .36, .62, 16), "ef5b45", Vector3(0, .55, 0))
	part(b, "Head", sp(.34, 20, 10), "f6cfa6", Vector3(0, 1.15, 0))
	part(b, "Hat", cy(.36, .36, .14, 16), "ef5b45", Vector3(0, 1.38, 0))
	for x in [-1, 1]:
		part(b, "Leg" + str(x + 1), bx(.16, .28, .2), "3c3a4a", Vector3(x * .15, .14, 0))
		part(b, "Eye" + str(x + 1), bx(.07, .1, .04), "2a2833", Vector3(x * .12, 1.17, .33))
	var s := CapsuleShape3D.new()
	s.radius = .34
	s.height = 1.46
	shape(p, s, Vector3(0, .73, 0))
	var c := Camera3D.new()
	c.name = "Camera"
	c.top_level = true
	c.current = true
	c.fov = 45
	c.position = Vector3(4, 5, 8)
	p.add_child(c)
	return p


func slime() -> Node3D:
	var a := Area3D.new()
	a.set_script(load("res://scripts/slime.gd"))
	part(a, "Main", flat(sp(.5, 9, 6), "slime"), "a56bd6", Vector3(0, .34, 0)).scale = Vector3(
		1, .72, 1
	)
	for x in [-1, 1]:
		part(a, "Eye" + str(x + 1), bx(.1, .14, .06), "241a2e", Vector3(x * .15, .42, .45))
	var s := SphereShape3D.new()
	s.radius = .42
	shape(a, s, Vector3(0, .35, 0))
	return a


func coin() -> Node3D:
	var a := Area3D.new()
	a.set_script(load("res://scripts/coin.gd"))
	part(a, "Main", cy(.34, .34, .1, 20), "ffc93c", Vector3(0, .55, 0), .25).rotation.x = PI / 2
	var s := SphereShape3D.new()
	s.radius = .5
	shape(a, s, Vector3(0, .55, 0))
	return a


func goal_flag() -> Node3D:
	var a := Area3D.new()
	a.set_script(load("res://scripts/goal.gd"))
	part(a, "Main", bx(.85, .5, .05), "ef5b45", Vector3(.45, 1.7, 0))
	part(a, "Pole", cy(.05, .05, 2, 8), "f1ede6", Vector3(0, 1, 0))
	part(a, "Base", cy(.25, .3, .14, 12), "8f8a83", Vector3(0, .07, 0))
	shape(a, bshape(1, 2, 1), Vector3(0, 1, 0))
	return a


func lamp() -> Node3D:
	var n := Node3D.new()
	part(n, "Main", sp(.2, 16, 8), "ffd98a", Vector3(0, 1.45, 0), 2.0)
	part(n, "Post", cy(.05, .08, 1.3, 10), "4b4650", Vector3(0, .65, 0))
	var l := OmniLight3D.new()
	l.name = "Light"
	l.light_color = Color("ffd98a")
	l.omni_range = 6
	l.light_energy = 1.5
	l.position.y = 1.5
	n.add_child(l)
	return n


var lvl: Node3D


func put(id: String, name: String, pos: Vector3, scl := Vector3.ONE, script := "") -> Node3D:
	var n: Node3D = (load(O + id + ".tscn") as PackedScene).instantiate()
	if n.get_script() == null:
		n.scene_file_path = ""
		if script != "":
			var b := AnimatableBody3D.new()
			for c in n.get_children():
				n.remove_child(c)
				c.owner = null
				b.add_child(c)
			n.free()
			n = b
			n.set_script(load(script))
		for c in n.find_children("*", "", true, false):
			c.owner = null
	n.name = name
	n.position = pos
	n.scale = scl
	lvl.add_child(n)
	n.owner = lvl
	if n.scene_file_path == "":
		own(n, lvl)
	return n


func ui(parent: Node, n: Control, name: String) -> Control:
	n.name = name
	parent.add_child(n)
	n.owner = lvl
	return n


func level() -> void:
	lvl = Node3D.new()
	lvl.name = "Island"
	var V := func(x, y, z): return Vector3(x, y, z)
	put("grass_block", "Island floor", V.call(0, -1, 0), V.call(12, 1, 9)).set_meta(
		"_edit_lock_", true
	)
	put("player", "Player", V.call(-4, 0, 1))
	put("tree", "Tree", V.call(-4.5, 0, -2.5))
	put("tree", "Big tree", V.call(-2, 0, -3.5), Vector3.ONE * 1.3)
	put("pine", "Pine", V.call(1, 0, -3))
	put("pine", "Small pine", V.call(-5, 0, 3.5), Vector3.ONE * .8)
	put("rock", "Rock", V.call(3.5, 0, -2.5), Vector3.ONE * 1.4)
	put("crate", "Crate", V.call(2.5, 0, 1.5))
	put("crate", "Crate 2", V.call(3.5, 0, 1.5))
	put("crate", "Crate 3", V.call(3, 1, 1.5)).rotation.y = .26
	put("slime", "Slime", V.call(1.5, 0, 3.4))
	put("coin", "Coin", V.call(-1, 0, 1))
	put("coin", "Coin 2", V.call(.5, 0, 1))
	put("coin", "Coin 3", V.call(3, 2, 1.5))
	put("coin", "Coin 4", V.call(8, .6, 0))
	put("coin", "Coin 5", V.call(11.5, 1.6, -1))
	put("grass_block", "Step 1", V.call(8, 0, 0), V.call(2.5, .6, 2.5))
	put("grass_block", "Step 2", V.call(11.5, 1, -1), V.call(2.5, .6, 2.5))
	put(
		"stone_block",
		"Moving platform",
		V.call(16, 1.5, -1),
		V.call(2.5, .5, 2.5),
		"res://scripts/moving_platform.gd"
	)
	put("grass_block", "Last island", V.call(21, 2, -1), V.call(4.5, .8, 4.5))
	put("goal_flag", "Goal flag", V.call(21.5, 2.8, -1))
	put("pine", "Pine 2", V.call(20, 2.8, -2.6))
	var sea := MeshInstance3D.new()
	sea.name = "Sea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 300)
	sea.mesh = pm
	sea.position.y = -1.4
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color("3f9fc4")
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sea.set_surface_override_material(0, sm)
	sea.set_meta("_edit_lock_", true)
	lvl.add_child(sea)
	sea.owner = lvl
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.position = V.call(-6, 8, 5)
	sun.rotation_degrees = V.call(-50, -42, 0)
	sun.light_color = Color("fff1d6")
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60
	lvl.add_child(sun)
	sun.owner = lvl
	var we := WorldEnvironment.new()
	we.name = "Sky"
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("8fd0ea")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("dfe6f2")
	e.ambient_light_energy = .55
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = Color("8fd0ea")
	e.fog_depth_begin = 45
	e.fog_depth_end = 130
	we.environment = e
	lvl.add_child(we)
	we.owner = lvl
	var cl := CanvasLayer.new()
	cl.name = "Screen"
	lvl.add_child(cl)
	cl.owner = lvl
	var tc := ui(cl, Control.new(), "Touch controls")
	tc.set_script(load("res://scripts/touch_area.gd"))
	tc.set_anchors_preset(Control.PRESET_FULL_RECT)
	tc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tc.set_meta("_edit_lock_", true)
	var ready_ones: Node = load("res://tools/test_level.tscn").instantiate()
	for n in ["Stick", "Jump"]:
		var t: Node = ready_ones.get_node("Screen/Touch controls/" + n).duplicate()
		tc.add_child(t)
		t.owner = lvl
	ready_ones.free()
	var c: Label = ui(cl, Label.new(), "Coin counter")
	c.text = "Coins: 0"
	c.set_script(load("res://scripts/coin_counter.gd"))
	c.position = Vector2(28, 20)
	c.size = Vector2(220, 52)
	c.add_theme_font_size_override("font_size", 34)
	c.add_theme_color_override("font_outline_color", Color("1c3a48"))
	c.add_theme_constant_override("outline_size", 10)
	c.add_to_group("coins", true)
	var w: Label = ui(cl, Label.new(), "Win message")
	w.text = "You made it!"
	w.set_anchors_preset(Control.PRESET_CENTER)
	w.offset_left = -260
	w.offset_right = 260
	w.offset_top = -210
	w.offset_bottom = -110
	w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	w.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	w.add_theme_font_size_override("font_size", 72)
	w.add_theme_color_override("font_outline_color", Color("1c3a48"))
	w.add_theme_constant_override("outline_size", 16)
	w.add_to_group("win", true)
	w.visible = false
	var p := PackedScene.new()
	p.pack(lvl)
	ResourceSaver.save(p, "res://island.tscn")
