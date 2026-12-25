extends SceneTree
## Builds the 3D and 2D templates, their objects and the scenery of the island sample.
##
## [codeblock]
## godot --path app -s res://tools/build_templates.gd
## [/codeblock]
## Needs a window: without one, Godot does not save the grass. Overwrites app/templates and the objects built here. Meshes come from art/alligator/alligator.glb
## and art/props/props.glb.

const Stick := preload("res://addons/gopad/scene/touch_controls_factory.gd")
const OBJ := "res://objects/"
const GRASS := Color("74b84a")
const DIRT := Color("9a6b45")
const WOOD := Color("c98d4e")
const DARK := Color("8a5a35")
const STONE := Color("a9a49c")
const PURPLE := Color("7460d6")
const GOLD := Color("ffc93c")
const NAVY := Color("131a33")
## Paths on the islands, kept free of grass. The same as in art/props/props.py.
const PATHS := {
	"island_home": [[0, 6.5], [0, 2], [1.6, -2], [3.2, -6], [5, -7.6], [5, -10]],
	"island_meadow": [[0, 5.2], [0, 2], [2.4, 0], [6, 0]],
	"island_crystal": [[-1.6, 0], [0, -0.4], [0, -4.2]],
	"island_finish": [[0, 5.2], [0, -0.4]],
	"island_start": [[-4, 1], [0, 1], [6.2, 0.2]]
}
var mats := {}
var shapes := {}


func _init() -> void:
	seed(5)
	import_props()
	scenery()
	alligator()
	friend()
	step_button()
	bounce_pad()
	sign_post()
	crystal()
	level_3d()
	flat()
	level_2d()
	island_sample()
	print("DONE")
	quit()


# ---- Small helpers ----
func put(parent: Node, n: Node, name: String, at: Variant = null) -> Node:
	n.name = name
	parent.add_child(n, true)
	if at != null:
		n.position = at
	return n


func keep(top: Node, path: String) -> void:
	claim(top, top)
	var p := PackedScene.new()
	var e := p.pack(top)
	if e == OK:
		e = ResourceSaver.save(p, path)
	if e != OK:
		push_error("%s: %s" % [path, error_string(e)])
	top.free()


func claim(n: Node, top: Node) -> void:
	for c in n.get_children():
		c.owner = top
		if c.scene_file_path == "":
			claim(c, top)


func mat(c: Color, glow := 0.0) -> StandardMaterial3D:
	var k := c.to_html() + str(glow)
	if mats.has(k):
		return mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic_specular = .1
	mats[k] = m
	if c.a < 1:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func mesh(
	parent: Node, name: String, m: Mesh, c: Color, at := Vector3.ZERO, glow := 0.0
) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = m
	i.set_surface_override_material(0, mat(c, glow))
	return put(parent, i, name, at)


func box(s: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = s
	return m


func tube(top: float, low: float, h: float, n := 16) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = low
	m.height = h
	m.radial_segments = n
	m.rings = 0
	return m


func orb(r: float, n := 16) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2
	m.radial_segments = n
	m.rings = n / 2
	return m


func solid(parent: Node, s: Vector3, at := Vector3.ZERO) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = s
	c.shape = b
	put(parent, c, "Collision", at)


func round_solid(parent: Node, r: float, h: float, at: Vector3) -> void:
	var c := CollisionShape3D.new()
	var b := CylinderShape3D.new()
	b.radius = r
	b.height = h
	c.shape = b
	put(parent, c, "Collision", at)


func sound(parent: Node, name: String, file: String, flat_one := false) -> void:
	var s: Node = AudioStreamPlayer.new()
	s.stream = load(OBJ + "sounds/%s.wav" % file)
	s.volume_db = -6
	put(parent, s, name)


func thing(parent: Node, file: String, name: String, at: Variant, turn := 0.0, big := 1.0) -> Node:
	var n: Node = load(OBJ + file + ".tscn").instantiate()
	put(parent, n, name, at)
	if n is Node3D:
		n.rotation_degrees.y = turn
		n.scale = Vector3.ONE * big
	return n


func words(
	parent: Node, name: String, text: String, at: Vector3, size := 40, width := 360.0
) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = .005
	l.width = width
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color("3a2413")
	l.outline_size = 0
	return put(parent, l, name, at)


func prop_material() -> StandardMaterial3D:
	if not mats.has("prop"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = .9
		m.metallic_specular = .15
		mats.prop = m
	return mats.prop


func import_props() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var file := ProjectSettings.globalize_path("res://").path_join("../art/props/props.glb")
	assert(doc.append_from_file(file, state) == OK)
	var top := doc.generate_scene(state)
	for node: MeshInstance3D in top.find_children("*", "MeshInstance3D", true, false):
		var m: ArrayMesh = node.mesh
		m.surface_set_material(0, null)
		m.resource_name = ""
		ResourceSaver.save(m, OBJ + "meshes/%s.res" % node.name, ResourceSaver.FLAG_COMPRESS)
	top.free()


func prop(parent: Node, name: String, file: String, at := Vector3.ZERO) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = load(OBJ + "meshes/%s.res" % file)
	i.set_surface_override_material(0, prop_material())
	return put(parent, i, name, at)


## Gives an existing mesh node one of the props as its look.
func dress(node: MeshInstance3D, file: String) -> void:
	node.mesh = load(OBJ + "meshes/%s.res" % file)
	node.set_surface_override_material(0, prop_material())


## Rebuilds the look of the ready-made objects, and keeps their collision and scripts.
func scenery() -> void:
	for file in ["tree", "pine", "rock", "tower", "lamp", "crate", "slime", "coin", "player"]:
		var top: Node = load(OBJ + file + ".tscn").instantiate(PackedScene.GEN_EDIT_STATE_MAIN)
		dress_object(top, file)
		keep(top, OBJ + file + ".tscn")
	for file in ["bush", "mushroom"]:
		var top := StaticBody3D.new()
		top.name = file.capitalize()
		prop(top, "Main", file)
		round_solid(top, .4 if file == "bush" else .12, .5, Vector3(0, .25, 0))
		keep(top, OBJ + file + ".tscn")


func dress_object(top: Node, file: String) -> void:
	match file:
		"tree":
			dress(top.get_node("Main"), "leaves")
			top.get_node("Main").scale = Vector3.ONE * 1.1
			top.get_node("Main").position = Vector3(0, 1.6, 0)
			dress(top.get_node("Top"), "leaves")
			top.get_node("Top").position = Vector3(.3, 2.1, .08)
			dress(top.get_node("Trunk"), "trunk")
			top.get_node("Trunk").position = Vector3.ZERO
		"pine":
			for x in [["Main", "pine_a", .42], ["Middle", "pine_b", .98], ["Top", "pine_c", 1.5]]:
				dress(top.get_node(x[0]), x[1])
				top.get_node(x[0]).position = Vector3(0, x[2], 0)
			dress(top.get_node("Trunk"), "trunk")
			top.get_node("Trunk").position = Vector3.ZERO
			top.get_node("Trunk").scale = Vector3(1, .7, 1)
		"rock":
			dress(top.get_node("Main"), "rock")
			dress(top.get_node("Small"), "rock")
		"tower":
			for x in [["Main", "roof"], ["Wall", "tower"], ["Rim", "rim"]]:
				dress(top.get_node(x[0]), x[1])
		"lamp":
			dress(top.get_node("Post"), "lamp_post")
			top.get_node("Post").position = Vector3.ZERO
			top.get_node("Main").mesh = tube(.1, .12, .34, 6)
			top.get_node("Main").position = Vector3(0, 1.42, 0)
			top.get_node("Light").light_energy = .5
		"crate":
			dress(top.get_node("Frame"), "crate")
		"slime":
			dress(top.get_node("Main"), "slime")
			for x in ["Eye0", "Eye2"]:
				var eye: MeshInstance3D = top.get_node(x)
				eye.mesh = orb(.075, 12)
				eye.scale = Vector3(.8, 1.25, .5)
				eye.position = Vector3(-.17 if x == "Eye0" else .17, .42, .47)
				if not eye.has_node("Shine"):
					mesh(eye, "Shine", orb(.026, 8), Color.WHITE, Vector3(.025, .03, .06), .3)
		"coin":
			dress(top.get_node("Main"), "coin")
			top.get_node("Main").rotation = Vector3(PI / 2, 0, 0)
		"player":
			var body := top.get_node("Body")
			for c in body.get_children():
				body.remove_child(c)
				c.free()
			model(body)


## Scatters grass, flowers and mushrooms over an island, away from its path.
func scatter(parent: Node, file: String, at: Vector3, size: Vector2) -> void:
	var spots := {"grass": [], "flower_white": [], "flower_purple": []}
	var amounts := {"grass": 2.2, "flower_white": .16, "flower_purple": .16}
	for kind in amounts:
		for i in int(size.x * size.y * amounts[kind]):
			var p := Vector2(randf_range(-.47, .47) * size.x, randf_range(-.47, .47) * size.y)
			var q := (p / size * 2).abs()
			if pow(q.x, 5) + pow(q.y, 5) > .8 or on_path(PATHS.get(file, []), p):
				continue
			var b := Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * randf_range(.8, 1.5))
			spots[kind].append(Transform3D(b, Vector3(p.x, 0, p.y)))
	for kind in spots:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		# A copy inside the file, so a new project needs no other files for it
		many.mesh = load(OBJ + "meshes/%s.res" % kind).duplicate()
		many.instance_count = spots[kind].size()
		for i in spots[kind].size():
			many.set_instance_transform(i, spots[kind][i])
		var path := OBJ + "meshes/%s_%s.res" % [file, kind]
		ResourceSaver.save(many, path, ResourceSaver.FLAG_COMPRESS)
		var node := MultiMeshInstance3D.new()
		node.multimesh = load(path)
		node.material_override = prop_material()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.set_meta("_edit_lock_", true)
		put(parent, node, kind.capitalize(), at)


func on_path(path: Array, p: Vector2) -> bool:
	for i in path.size() - 1:
		var a := Vector2(path[i][0], path[i][1])
		var b := Vector2(path[i + 1][0], path[i + 1][1])
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < 1.15:
			return true
	return false


# ---- The alligator, from art/alligator/alligator.glb ----
func model(parent: Node) -> void:
	if (
		not ResourceLoader.exists(OBJ + "meshes/alligator_animations.res")
		or not shapes.has("alligator")
	):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		var f := ProjectSettings.globalize_path("res://").path_join(
			"../art/alligator/alligator.glb"
		)
		assert(doc.append_from_file(f, st) == OK)
		var top := doc.generate_scene(st)
		var skin: MeshInstance3D = top.find_children("*", "MeshInstance3D", true, false)[0]
		var play: AnimationPlayer = top.find_children("*", "AnimationPlayer", true, false)[0]
		ResourceSaver.save(skin.mesh, OBJ + "meshes/alligator.res", ResourceSaver.FLAG_COMPRESS)
		skin.mesh = load(OBJ + "meshes/alligator.res")
		var lib := AnimationLibrary.new()
		for n in play.get_animation_list():
			var a: Animation = play.get_animation(n).duplicate(true)
			a.loop_mode = (
				Animation.LOOP_LINEAR
				if n.ends_with("-loop") or n in ["Idle", "Run", "Fall", "Dance"]
				else Animation.LOOP_NONE
			)
			a.optimize(.002, .002, 3)
			lib.add_animation(n.trim_suffix("-loop"), a)
		play.get_parent().remove_child(play)
		play.free()
		ResourceSaver.save(
			lib, OBJ + "meshes/alligator_animations.res", ResourceSaver.FLAG_COMPRESS
		)
		var mine := AnimationPlayer.new()
		mine.name = "AnimationPlayer"
		top.add_child(mine)
		mine.add_animation_library("", load(OBJ + "meshes/alligator_animations.res"))
		mine.autoplay = "Idle"
		mine.deterministic = true
		mine.playback_default_blend_time = .15
		shapes.alligator = top
		print(
			"alligator: ",
			lib.get_animation_list(),
			" ",
			skin.mesh.get_surface_count(),
			" surfaces, ",
			lib.get_animation("Run").get_track_count(),
			" tracks, ",
			lib.get_animation("Run").track_get_path(0)
		)
	put(parent, shapes.alligator.duplicate(), "Model")


func alligator() -> void:
	var r := CharacterBody3D.new()
	r.name = "Alligator"
	r.set_script(load("res://scripts/alligator.gd"))
	var b := put(r, Node3D.new(), "Body")
	model(b)
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = .32
	s.height = 1.42
	c.shape = s
	put(r, c, "Collision", Vector3(0, .71, 0))
	var v := put(r, Node3D.new(), "View", Vector3(0, 1, 0))
	v.rotation.y = .5
	var cam := Camera3D.new()
	cam.current = true
	cam.fov = 45
	put(v, cam, "Camera", Vector3(0, 3.6, 7.8))
	cam.rotation_degrees.x = -23
	sound(r, "Jump", "jump")
	sound(r, "Oops", "oops")
	keep(r, OBJ + "alligator.tscn")


func friend() -> void:
	var r := StaticBody3D.new()
	r.name = "Alligator friend"
	r.set_script(load("res://scripts/alligator_friend.gd"))
	var b := put(r, Node3D.new(), "Body")
	model(b)
	round_solid(r, .36, 1.45, Vector3(0, .72, 0))
	var near := put(r, Area3D.new(), "Near")
	near.input_ray_pickable = false
	var c := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 2.6
	c.shape = s
	put(near, c, "Collision", Vector3(0, .8, 0))
	var l := words(r, "Bubble", "Hi! Tap me and I dance.", Vector3(0, 1.95, 0), 44, 460)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color.WHITE
	l.outline_size = 14
	l.outline_modulate = NAVY
	sound(r, "Hello", "hello")
	keep(r, OBJ + "alligator_friend.tscn")


# ---- Things for the 3D level ----
func step_button() -> void:
	var a := Area3D.new()
	a.name = "Step button"
	a.set_script(load("res://scripts/step_button.gd"))
	mesh(a, "Base", tube(.75, .85, .1, 24), STONE, Vector3(0, .05, 0))
	mesh(a, "Main", tube(.55, .55, .16, 24), Color("ef5b45"), Vector3(0, .14, 0), .15)
	round_solid(a, .6, .7, Vector3(0, .4, 0))
	sound(a, "Click", "click")
	keep(a, OBJ + "step_button.tscn")


func bounce_pad() -> void:
	var a := Area3D.new()
	a.name = "Bounce pad"
	a.set_script(load("res://scripts/bounce_pad.gd"))
	mesh(a, "Base", tube(.9, 1, .16, 24), PURPLE, Vector3(0, .08, 0))
	var m := mesh(a, "Main", tube(.72, .72, .3, 24), GOLD, Vector3(0, .24, 0), .2)
	mesh(m, "Ring", tube(.4, .4, .02, 24), PURPLE, Vector3(0, .155, 0))
	round_solid(a, .65, .5, Vector3(0, .35, 0))
	sound(a, "Bounce", "bounce")
	keep(a, OBJ + "bounce_pad.tscn")


func board(parent: Node, name: String, at: Vector3, text: String, turn := 28.0) -> void:
	var s := put(parent, StaticBody3D.new(), name, at)
	s.rotation_degrees.y = turn
	prop(s, "Main", "sign")
	words(s, "Words", text, Vector3(0, 1.35, .165), 34, 390)
	solid(s, Vector3(2.2, 1.9, .16), Vector3(0, .95, 0))


func sign_post() -> void:
	var t := Node3D.new()
	board(t, "Sign", Vector3.ZERO, "Tap my Words and change them in Settings", 0)
	var s := t.get_child(0)
	t.remove_child(s)
	s.owner = null
	t.free()
	keep(s, OBJ + "sign.tscn")


func crystal() -> void:
	var n := StaticBody3D.new()
	n.name = "Crystal"
	var i := 0
	for x in [
		[Vector3(0, .75, 0), 1.0, 0, 0],
		[Vector3(.36, .42, .1), .55, -18, 0],
		[Vector3(-.3, .36, .16), .5, 16, 14]
	]:
		var m := PrismMesh.new()
		m.size = Vector3(.5, 1.5, .5) * x[1]
		var c := tube(0.0, .28 * x[1], .6 * x[1], 6)
		var b := mesh(
			n,
			"Main" if i == 0 else "Side %d" % i,
			tube(.28 * x[1], .2 * x[1], 1.1 * x[1], 6),
			Color("63d8ff"),
			x[0],
			.7
		)
		mesh(b, "Tip", c, Color("a9ecff"), Vector3(0, .85 * x[1], 0), .7)
		b.rotation_degrees = Vector3(x[3], 0, x[2])
		i += 1
	var l := OmniLight3D.new()
	l.light_color = Color("63d8ff")
	l.light_energy = .7
	l.omni_range = 5
	put(n, l, "Light", Vector3(0, 1.2, .5))
	round_solid(n, .5, 1.6, Vector3(0, .8, 0))
	keep(n, OBJ + "crystal.tscn")


func island(top: Node, name: String, at: Vector3, s: Vector2, file: String) -> Node:
	var b := put(top, StaticBody3D.new(), name, at)
	b.set_meta("_edit_lock_", true)
	var m := prop(b, "Main", file)
	var c := CollisionShape3D.new()
	c.shape = m.mesh.create_trimesh_shape()
	put(b, c, "Collision")
	scatter(b, file, Vector3.ZERO, s)
	return b


func bits(
	parent: Node, name: String, at: Vector3, n: int, life: float, c: Array, size: float
) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.mesh = box(Vector3.ONE * size)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.mesh.material = m
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var at_x := PackedFloat32Array()
	for i in c.size():
		at_x.append(float(i) / c.size())
	g.offsets = at_x
	g.colors = PackedColorArray(c)
	p.color_initial_ramp = g
	return put(parent, p, name, at)


const PARTY := [
	Color("b9f04c"),
	Color("ff7d6b"),
	Color("ffc93c"),
	Color("63d8ff"),
	Color("a56bd6"),
	Color("ffffff")
]


func level_3d() -> void:
	var top := Node3D.new()
	top.name = "Platformer 3D"
	thing(top, "alligator", "Alligator", Vector3(0, 0, 6), 0)
	# home
	var home := put(top, Node3D.new(), "Home")
	island(home, "Home island", Vector3.ZERO, Vector2(26, 20), "island_home")
	board(
		home,
		"Hello sign",
		Vector3(-2.6, 0, 3.2),
		"Walk with the stick, or W A S D. Drag to look around"
	)
	thing(home, "alligator_friend", "Alligator friend", Vector3(3.4, 0, 2.6), 28)
	board(home, "Physics sign", Vector3(-10.4, 0, 1.6), "Run into these! Each is a RigidBody3D", 40)
	var toys := put(home, Node3D.new(), "Toys", Vector3(-7.6, 0, -1.6))
	var k := 1
	for r in 3:
		for i in 3 - r:
			var b := RigidBody3D.new()
			b.mass = .6
			prop(b, "Main", "crate").scale = Vector3.ONE * .93
			solid(b, Vector3.ONE * .92)
			put(toys, b, "Box %d" % k, Vector3((i - (2 - r) / 2.0) * .96, .47 + r * .93, 0))
			k += 1
	for i in 3:
		var b := RigidBody3D.new()
		b.mass = .4
		mesh(b, "Main", orb(.42, 20), [Color("ff7d6b"), Color("ffc93c"), Color("63d8ff")][i])
		var c := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = .42
		c.shape = s
		put(b, c, "Collision")
		put(toys, b, "Ball %d" % (i + 1), Vector3(-1.6 + i * 1.5, .45, 2.4 - i * .3))
	board(
		home,
		"Make sign",
		Vector3(10.4, 0, 2.2),
		"Stop the game, select the white block, then tap Paint or Reshape",
		8
	)
	var block := put(home, StaticBody3D.new(), "Paint me", Vector3(8.2, 0, .6))
	block.rotation_degrees.y = 20
	mesh(block, "Main", box(Vector3(1.8, 1.8, 1.8)), Color.WHITE, Vector3(0, .9, 0))
	solid(block, Vector3(1.8, 1.8, 1.8), Vector3(0, .9, 0))
	var well := put(home, StaticBody3D.new(), "Fountain", Vector3(-1.6, 0, -4))
	prop(well, "Main", "fountain")
	mesh(well, "Water", tube(1.4, 1.4, .04, 24), Color("63c4ee"), Vector3(0, .4, 0), .15)
	round_solid(well, 1.6, .55, Vector3(0, .27, 0))
	var w := bits(
		well,
		"Splash",
		Vector3(0, 1.4, 0),
		60,
		1.0,
		[Color("ffffff"), Color("9fe2ff"), Color("63c4ee")],
		.1
	)
	w.direction = Vector3.UP
	w.spread = 22
	w.initial_velocity_min = 3
	w.initial_velocity_max = 3.8
	board(
		home,
		"Gate sign",
		Vector3(1.2, 0, -6.2),
		"Step on the red button. It plays the gate's animation",
		20
	)
	var gate := put(home, StaticBody3D.new(), "Gate", Vector3(5, 0, -9.4))
	for s in [-1, 1]:
		prop(gate, "Pillar %s" % ("left" if s < 0 else "right"), "pillar", Vector3(s * 1.75, 0, 0))
		solid(gate, Vector3(.7, 2.8, .7), Vector3(s * 1.75, 1.4, 0))
		gate.get_child(-1).name = "Solid %s" % ("left" if s < 0 else "right")
	var door := put(gate, AnimatableBody3D.new(), "Door", Vector3.ZERO)
	mesh(door, "Main", box(Vector3(2.8, .2, .16)), PURPLE, Vector3(0, 2.2, 0))
	mesh(door, "Low bar", box(Vector3(2.8, .2, .16)), PURPLE, Vector3(0, .5, 0))
	for i in 5:
		mesh(
			door,
			"Bar %d" % (i + 1),
			box(Vector3(.14, 2.4, .12)),
			PURPLE.lightened(.2),
			Vector3(-1.1 + i * .55, 1.25, 0)
		)
	solid(door, Vector3(2.8, 2.6, .2), Vector3(0, 1.3, 0))
	var play := AnimationPlayer.new()
	var lib := AnimationLibrary.new()
	var an := Animation.new()
	an.length = 1.2
	var tr := an.add_track(Animation.TYPE_VALUE)
	an.track_set_path(tr, "Door:position")
	an.track_insert_key(tr, 0, Vector3.ZERO, .5)
	an.track_insert_key(tr, 1.2, Vector3(0, -2.7, 0))
	lib.add_animation("open", an)
	play.add_animation_library("", lib)
	put(gate, play, "Moves")
	play.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	var fence := put(home, StaticBody3D.new(), "Fence")
	for s in [[-5.0, 15.8], [10.05, 5.7]]:
		mesh(
			fence,
			"Rail" if s[0] < 0 else "Rail 2",
			box(Vector3(s[1], .14, .1)),
			WOOD,
			Vector3(s[0], .8, -9.4)
		)
		mesh(
			fence,
			"Low rail" if s[0] < 0 else "Low rail 2",
			box(Vector3(s[1], .14, .1)),
			WOOD,
			Vector3(s[0], .4, -9.4)
		)
		solid(fence, Vector3(s[1], 2, .2), Vector3(s[0], 1, -9.4))
		fence.get_child(-1).name = "Collision" if s[0] < 0 else "Collision 2"
	for i in 12:
		var x := -12.7 + i * 1.55 if i < 9 else 8.4 + (i - 9) * 2.1
		if x < 2.6 or x > 7.4:
			prop(fence, "Post %d" % (i + 1), "fence_post", Vector3(x, 0, -9.4))
	var red := thing(home, "step_button", "Step button", Vector3(3.2, 0, -6.6))
	red.gate = play
	for i in 5:
		thing(
			top,
			"coin",
			"Coin %d" % (i + 1),
			(
				Vector3(sin(i * .7) * 1.2, 0, 2.6 - i * 1.3)
				if i < 3
				else Vector3(3.6 + i * .4, 0, -5.4 + (i - 3) * -.9)
			)
		)
	for t in [
		["tree", -11, -7.4, 1.25],
		["tree", -8.2, -7.9, 1.0],
		["pine", -12, -4, 1.2],
		["pine", 11.8, -4.4, 1.3],
		["tree", 10.6, -7.6, 1.15],
		["rock", 7.6, -7.8, .9],
		["pine", -12, 7.8, 1.1],
		["tree", 12, 8, 1.2],
		["rock", -9.4, 7.9, 1.0],
		["lamp", -4.6, 1.2, 1.0],
		["lamp", 6.2, -2.4, 1.0],
		["tower", -5.2, -7.2, 1.0]
	]:
		thing(home, t[0], t[0].capitalize(), Vector3(t[1], 0, t[2]), t[1] * 40, t[3])
	# bridge and meadow
	var bridge := put(top, StaticBody3D.new(), "Bridge", Vector3(5, 0, -13))
	bridge.set_meta("_edit_lock_", true)
	for i in 7:
		prop(bridge, "Planks %d" % (i + 1), "bridge_planks", Vector3(0, -.05, -3.3 + i * 1.1))
	for s in [-1, 1]:
		mesh(
			bridge,
			"Rope %s" % ("left" if s < 0 else "right"),
			box(Vector3(.1, .1, 6.4)),
			DARK,
			Vector3(s * 1.25, .7, 0)
		)
		for z in [-3, 3]:
			mesh(
				bridge,
				"Post %s %s" % ["left" if s < 0 else "right", "back" if z < 0 else "front"],
				box(Vector3(.16, .9, .16)),
				DARK,
				Vector3(s * 1.25, .4, z)
			)
	solid(bridge, Vector3(2.6, .3, 7.8), Vector3(0, -.15, 0))
	var mead := put(top, Node3D.new(), "Meadow")
	island(mead, "Meadow island", Vector3(5, 0, -21), Vector2(16, 10), "island_meadow")
	board(
		mead,
		"Slime sign",
		Vector3(2.2, 0, -17.2),
		"Slimes send you back. Their script has a speed and a distance",
		20
	)
	for i in 2:
		var s := thing(mead, "slime", "Slime %d" % (i + 1), Vector3(4 + i * 2.6, 0, -20 - i * 2.4))
		s.distance = 2.4
		s.speed = 1.1 + i * .4
	for i in 3:
		thing(top, "coin", "Coin %d" % (i + 6), Vector3(3.4 + i * 1.8, 0, -21.4))
	for t in [
		["tree", -1.4, -24.6, 1.2],
		["pine", 1.4, -25, 1.0],
		["rock", -1.6, -18.2, 1.1],
		["pine", 11.6, -17.2, 1.1]
	]:
		thing(mead, t[0], t[0].capitalize(), Vector3(t[1], 0, t[2]), t[1] * 50, t[3])
	thing(mead, "bounce_pad", "Bounce pad", Vector3(11, 0, -21))
	board(
		mead, "Bounce sign", Vector3(9.4, 0, -24.4), "Jump on! This one uses a Tween to squash", 20
	)
	# crystals, up high
	var high := put(top, Node3D.new(), "Crystal garden")
	island(high, "Crystal island", Vector3(18, 3.2, -21), Vector2(8, 8), "island_crystal")
	for i in 3:
		thing(
			high,
			"crystal",
			"Crystal %d" % (i + 1),
			[Vector3(20.8, 3.2, -18.4), Vector3(20.6, 3.2, -23.4), Vector3(15.4, 3.2, -24)][i],
			i * 70,
			1.0 - i * .15
		)
	var glow := bits(
		high,
		"Sparkles",
		Vector3(18, 3.6, -21),
		40,
		3.0,
		[Color("a9ecff"), Color("ffffff"), Color("b9f04c")],
		.06
	)
	glow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	glow.emission_box_extents = Vector3(3.6, .2, 3.6)
	glow.gravity = Vector3(0, .5, 0)
	glow.preprocess = 3
	board(
		high,
		"Crystal sign",
		Vector3(16.2, 3.2, -18.2),
		"Lights and particles, all changeable in Settings",
		0
	)
	for i in 2:
		thing(top, "coin", "Coin %d" % (i + 9), Vector3(18 + i * 1.2, 3.2, -21 - i * 1.4))
	for i in 2:
		var p := put(
			top,
			AnimatableBody3D.new(),
			"Moving platform" if i == 0 else "Moving platform 2",
			Vector3(18, 3.2, -28.2 - i * 4.4)
		)
		p.set_script(load("res://scripts/moving_platform.gd"))
		p.distance = 1.8
		p.speed = .9 + i * .3
		prop(p, "Main", "platform")
		solid(p, Vector3(3, .4, 2.8), Vector3(0, -.2, 0))
	# the end
	var last := put(top, Node3D.new(), "Finish")
	island(last, "Finish island", Vector3(18, 3.2, -40.4), Vector2(10, 10), "island_finish")
	var flag := put(last, Area3D.new(), "Goal", Vector3(18, 3.2, -41))
	flag.set_script(load("res://scripts/finish.gd"))
	mesh(flag, "Main", tube(1.3, 1.4, .16, 32), GOLD, Vector3(0, .05, 0), .2)
	mesh(flag, "Pole", tube(.06, .06, 3, 8), Color.WHITE, Vector3(0, 1.5, -1))
	mesh(flag, "Flag", box(Vector3(1.3, .8, .05)), PURPLE, Vector3(.7, 2.5, -1))
	prop(flag, "Coin", "coin", Vector3(.7, 2.5, -.96)).rotation_degrees.x = 90
	round_solid(flag, 1.2, 1.4, Vector3(0, .7, 0))
	sound(flag, "Music", "win")
	var con := bits(flag, "Confetti", Vector3(0, .6, 0), 90, 2.6, PARTY, .12)
	con.emitting = false
	con.one_shot = true
	con.explosiveness = .9
	con.direction = Vector3.UP
	con.spread = 35
	con.initial_velocity_min = 7
	con.initial_velocity_max = 11
	con.angular_velocity_max = 300
	con.particle_flag_rotate_y = true
	for t in [
		["pine", 14.6, -43.6, 1.2],
		["tree", 21.6, -43.8, 1.2],
		["lamp", 15.2, -37.4, 1.0],
		["lamp", 20.8, -37.4, 1.0]
	]:
		thing(last, t[0], t[0].capitalize(), Vector3(t[1], 3.2, t[2]), t[1] * 30, t[3])
	for i in 2:
		thing(top, "coin", "Coin %d" % (i + 11), Vector3(17 + i * 2, 3.2, -37.6))
	# sky, sea and sun
	outdoors(top)
	screen(top)
	keep(top, "res://templates/platformer_3d.tscn")


## Clouds, sea, sunlight and sky.
func outdoors(top: Node) -> void:
	clouds(top)
	var sea := put(top, MeshInstance3D.new(), "Sea", Vector3(0, -1.5, 0))
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	sea.mesh = pm
	var water := ShaderMaterial.new()
	water.shader = load(OBJ + "water.gdshader")
	sea.set_surface_override_material(0, water)
	sea.set_meta("_edit_lock_", true)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sun := DirectionalLight3D.new()
	put(top, sun, "Sun", Vector3(-6, 8, 5))
	light_up(sun)
	var air := WorldEnvironment.new()
	air.environment = atmosphere()
	put(top, air, "Sky")


func light_up(sun: DirectionalLight3D) -> void:
	sun.light_color = Color("fff0d2")
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.shadow_opacity = .85
	sun.directional_shadow_max_distance = 45
	sun.rotation_degrees = Vector3(-48, -38, 0)


func atmosphere() -> Environment:
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("3b8ee0")
	sky.sky_horizon_color = Color("c9ecf7")
	sky.sky_curve = .12
	sky.ground_horizon_color = Color("c9ecf7")
	sky.ground_bottom_color = Color("c9ecf7")
	sky.sun_angle_max = 12
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("c4d4f2")
	e.ambient_light_energy = .62
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = Color("c9ecf7")
	e.fog_density = 1
	e.fog_depth_begin = 45
	e.fog_depth_end = 150
	e.fog_sky_affect = 0
	return e


func clouds(top: Node) -> void:
	var sky := put(top, Node3D.new(), "Clouds")
	sky.set_script(load("res://scripts/clouds.gd"))
	for i in 9:
		var at := Vector3(-48 + i * 13, 8 + (i * 7) % 9, -34 - (i * 17) % 38)
		var c := prop(sky, "Cloud %d" % (i + 1), "cloud_a" if i % 2 else "cloud_b", at)
		c.scale = Vector3.ONE * (1.2 + (i * 5) % 4 * .35)
		c.rotation.y = i
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# The Island sample gets the same stick, clouds and sound.
func island_sample() -> void:
	var f := "res://templates/island.tscn"
	var top: Node = load(f).instantiate(PackedScene.GEN_EDIT_STATE_MAIN)
	var t := top.get_node("Screen/Touch controls")
	for n in ["Stick", "Jump"]:
		var o := t.get_node(n)
		t.remove_child(o)
		o.free()
	t.add_child(Stick.stick())
	t.add_child(Stick.jump(load("res://scripts/touch_button.gd")))
	var l := top.get_node("Screen/Coin counter")
	if not l.has_node("Sound"):
		sound(l, "Sound", "coin")
	for node in top.get_children():
		if node is MultiMeshInstance3D or node.name.ends_with(" plants"):
			top.remove_child(node)
			node.free()
	for name in ["Clouds", "Sea", "Sun", "Sky"]:
		if top.has_node(name):
			var old := top.get_node(name)
			top.remove_child(old)
			old.free()
	outdoors(top)
	for node in top.get_children():
		for file in ["tree", "pine", "rock", "crate"]:
			if file in node.name.to_lower() and node is StaticBody3D:
				dress_object(node, file)
	for x in [
		["Island floor", "island_start", Vector2(12, 9)],
		["Step 1", "island_step", Vector2(2.7, 2.7)],
		["Step 2", "island_step", Vector2(2.7, 2.7)],
		["Last island", "island_end", Vector2(4.8, 4.8)]
	]:
		var block := top.get_node(x[0])
		var look: MeshInstance3D = block.get_node("Main")
		dress(look, x[1])
		look.scale = Vector3.ONE / block.scale
		look.position = Vector3(0, 1, 0)
		if block.has_node("Dirt"):
			block.get_node("Dirt").free()
		var plants := put(top, Node3D.new(), x[0] + " plants")
		plants.position = block.position + Vector3(0, block.scale.y, 0)
		scatter(plants, x[1], Vector3.ZERO, x[2])
	keep(top, f)


# ---- What is on the screen: stick, button, coins and the last words ----
func screen(top: Node, two := false) -> void:
	var hud := put(top, CanvasLayer.new(), "Screen")
	var t := Control.new()
	put(hud, t, "Touch controls")
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.set_script(load("res://scripts/touch_area.gd"))
	t.set_meta("_edit_lock_", true)
	t.add_child(Stick.stick(not two))
	t.add_child(Stick.jump(load("res://scripts/touch_button.gd")))
	var l := Label.new()
	put(hud, l, "Coin counter")
	l.position = Vector2(28, 20)
	l.size = Vector2(220, 52)
	l.text = "Coins: 0"
	l.set_script(load("res://scripts/coin_counter.gd"))
	l.add_to_group("coins", true)
	sound(l, "Sound", "coin")
	var m := Label.new()
	put(hud, m, "Win message")
	m.set_anchors_preset(Control.PRESET_CENTER)
	m.offset_left = -300
	m.offset_right = 300
	m.offset_top = -230
	m.offset_bottom = -130
	m.text = "You made it!"
	m.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	m.add_to_group("win", true)
	m.hide()
	for x in [[l, 34, 10], [m, 72, 16]]:
		x[0].add_theme_font_size_override("font_size", x[1])
		x[0].add_theme_color_override("font_outline_color", NAVY)
		x[0].add_theme_constant_override("outline_size", x[2])


# ---- Things for the 2D level. 64 pixels are one tile, and each stands on its own origin ----
func pic(name: String) -> Texture2D:
	return load(OBJ + "pictures/%s_2d.png" % name)


# rows: [name, row, count, speed, loops]
func film(tex: Texture2D, cell: Vector2, rows: Array) -> SpriteFrames:
	var f := SpriteFrames.new()
	f.remove_animation("default")
	for r in rows:
		f.add_animation(r[0])
		f.set_animation_speed(r[0], r[3])
		f.set_animation_loop(r[0], r[4])
		for i in r[2]:
			var a := AtlasTexture.new()
			a.atlas = tex
			a.region = Rect2(Vector2(i, r[1]) * cell, cell)
			f.add_frame(r[0], a)
	return f


func sprite(parent: Node, name: String, tex: Texture2D, at := Vector2.ZERO) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	put(parent, s, name, at + Vector2(0, -tex.get_height() / 2.0))
	return s


func actor(parent: Node, frames: SpriteFrames, first: String, at: Vector2) -> AnimatedSprite2D:
	var a := AnimatedSprite2D.new()
	a.sprite_frames = frames
	a.animation = first
	a.autoplay = first
	return put(parent, a, "Picture", at)


func block(parent: Node, s: Vector2, at: Vector2) -> CollisionShape2D:
	var c := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = s
	c.shape = r
	return put(parent, c, "Collision", at)


func film_alligator() -> SpriteFrames:
	return film(
		pic("alligator"),
		Vector2(192, 192),
		[
			["idle", 0, 8, 3, true],
			["run", 1, 8, 15, true],
			["jump", 2, 4, 14, false],
			["fall", 3, 4, 10, true],
			["dance", 4, 8, 12, true]
		]
	)


func bits_2d(
	parent: Node, name: String, at: Vector2, n: int, life: float, c: Array, size: float
) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = n
	p.lifetime = life
	p.scale_amount_min = size * .6
	p.scale_amount_max = size
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var x := PackedFloat32Array()
	for i in c.size():
		x.append(float(i) / c.size())
	g.offsets = x
	g.colors = PackedColorArray(c)
	p.color_initial_ramp = g
	return put(parent, p, name, at)


func flat() -> void:
	var r := CharacterBody2D.new()
	r.name = "Alligator"
	r.set_script(load("res://scripts/alligator_2d.gd"))
	r.z_index = 2
	actor(r, film_alligator(), "idle", Vector2(0, -62)).scale = Vector2.ONE * .75
	var c := CollisionShape2D.new()
	var s := CapsuleShape2D.new()
	s.radius = 22
	s.height = 98
	c.shape = s
	put(r, c, "Collision", Vector2(0, -49))
	var d := bits_2d(r, "Dust", Vector2(0, -4), 10, .4, [Color("ffffffaa"), Color("d9c3a5aa")], 7)
	d.emitting = false
	d.local_coords = false
	d.direction = Vector2.UP
	d.spread = 60
	d.initial_velocity_min = 20
	d.initial_velocity_max = 60
	d.gravity = Vector2.ZERO
	var cam := Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 7
	cam.limit_left = 0
	cam.limit_bottom = 1024
	cam.limit_right = 6848
	put(r, cam, "Camera", Vector2(0, -90))
	sound(r, "Jump", "jump")
	sound(r, "Oops", "oops")
	keep(r, OBJ + "alligator_2d.tscn")
	var o := Area2D.new()
	o.name = "Coin"
	o.set_script(load("res://scripts/coin_2d.gd"))
	actor(o, film(pic("coin"), Vector2(64, 64), [["spin", 0, 6, 9, true]]), "spin", Vector2(0, -34)).scale = (
		Vector2.ONE * .8
	)
	block(o, Vector2(44, 48), Vector2(0, -34))
	keep(o, OBJ + "coin_2d.tscn")
	var l := Area2D.new()
	l.name = "Slime"
	l.set_script(load("res://scripts/slime_2d.gd"))
	actor(
		l,
		film(pic("slime"), Vector2(80, 64), [["wobble", 0, 4, 7, true]]),
		"wobble",
		Vector2(0, -32)
	)
	block(l, Vector2(54, 34), Vector2(0, -18))
	sound(l, "Bounce", "bounce")
	keep(l, OBJ + "slime_2d.tscn")
	var k := Area2D.new()
	k.name = "Spikes"
	k.set_script(load("res://scripts/spikes_2d.gd"))
	sprite(k, "Picture", pic("spikes"))
	block(k, Vector2(108, 20), Vector2(0, -10))
	keep(k, OBJ + "spikes_2d.tscn")
	var g := Area2D.new()
	g.name = "Spring"
	g.set_script(load("res://scripts/spring_2d.gd"))
	var gp := sprite(g, "Picture", pic("spring"))
	gp.centered = false
	gp.offset = Vector2(-36, -44)
	gp.position = Vector2.ZERO
	block(g, Vector2(58, 26), Vector2(0, -26))
	sound(g, "Bounce", "bounce")
	keep(g, OBJ + "spring_2d.tscn")
	var p := AnimatableBody2D.new()
	p.name = "Moving platform"
	p.set_script(load("res://scripts/platform_2d.gd"))
	var pp := sprite(p, "Picture", pic("platform"))
	pp.position = Vector2(0, 20)
	block(p, Vector2(192, 30), Vector2(0, 15)).one_way_collision = true
	keep(p, OBJ + "platform_2d.tscn")
	var b := Node2D.new()
	b.name = "Sign"
	plank(b, "Tap my Words and change them")
	keep(b, OBJ + "sign_2d.tscn")
	var f := Area2D.new()
	f.name = "Goal"
	f.set_script(load("res://scripts/finish_2d.gd"))
	sprite(f, "Picture", pic("flag"), Vector2(37, 0))
	block(f, Vector2(60, 180), Vector2(10, -90))
	sound(f, "Music", "win")
	var con := bits_2d(f, "Confetti", Vector2(0, -60), 90, 2.4, PARTY, 13)
	con.emitting = false
	con.one_shot = true
	con.explosiveness = .9
	con.direction = Vector2.UP
	con.spread = 40
	con.initial_velocity_min = 450
	con.initial_velocity_max = 850
	con.gravity = Vector2(0, 900)
	keep(f, OBJ + "flag_2d.tscn")
	for n in ["tree", "bush", "flower"]:
		var x := Node2D.new()
		x.name = n.capitalize()
		sprite(x, "Picture", pic(n))
		keep(x, OBJ + n + "_2d.tscn")


func plank(s: Node, text: String) -> void:
	sprite(s, "Picture", pic("sign"))
	var l := Label.new()
	put(s, l, "Words")
	l.position = Vector2(-100, -160)
	l.size = Vector2(200, 98)
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color("3a2413"))


# y is the top of the ground there
func at_tile(x: float, y: float) -> Vector2:
	return Vector2(x * 64, y * 64)


func level_2d() -> void:
	var top := Node2D.new()
	top.name = "Platformer 2D"
	var sky := CanvasLayer.new()
	sky.layer = -10
	put(top, sky, "Sky")
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = [Color("4b9fe6"), Color("a9dcf3"), Color("eaf7f5")]
	fade.gradient.offsets = [0, .6, 1]
	fade.fill_to = Vector2(0, 1)
	fade.width = 8
	fade.height = 256
	var bg := TextureRect.new()
	put(sky, bg, "Color")
	bg.texture = fade
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_meta("_edit_lock_", true)
	for h in [["Mountains", .08], ["Clouds", .12], ["Far hills", .25], ["Near hills", .5]]:
		var p := Parallax2D.new()
		p.scroll_scale = Vector2(h[1], .3 + h[1] * .5)
		p.z_index = -5
		p.repeat_times = 3
		put(top, p, h[0])
		p.set_meta("_edit_lock_", true)
		if h[0] == "Clouds":
			p.repeat_size = Vector2(1500, 0)
			p.autoscroll = Vector2(-12, 0)
			for i in 3:
				sprite(p, "Cloud %d" % (i + 1), pic("cloud"), Vector2(200 + i * 480, [260, 180, 330][i])).scale = (
					Vector2.ONE * [1.0, .7, .85][i]
				)
		else:
			var look: Array = {
				"Mountains": ["mountains", 720],
				"Far hills": ["hills_far", 840],
				"Near hills": ["hills_near", 960]
			}[h[0]]
			p.repeat_size = Vector2(1600, 0)
			sprite(p, "Picture", pic(look[0]), Vector2(800, look[1]))
	# the ground
	var tile_set_2d := TileSet.new()
	tile_set_2d.tile_size = Vector2i(64, 64)
	tile_set_2d.add_physics_layer()
	var src := TileSetAtlasSource.new()
	src.texture = pic("tiles")
	src.texture_region_size = Vector2i(64, 64)
	tile_set_2d.add_source(src, 0)
	for i in 8:
		src.create_tile(Vector2i(i, 0))
		var d := src.get_tile_data(Vector2i(i, 0), 0)
		d.add_collision_polygon(0)
		var low := 32.0 if i < 7 else -10.0
		d.set_collision_polygon_points(
			0,
			0,
			PackedVector2Array(
				[Vector2(-32, -32), Vector2(32, -32), Vector2(32, low), Vector2(-32, low)]
			)
		)
		d.set_collision_polygon_one_way(0, 0, i == 7)
	for i in 4:
		src.create_tile(Vector2i(i, 1))
		var d := src.get_tile_data(Vector2i(i, 1), 0)
		d.add_collision_polygon(0)
		d.set_collision_polygon_points(
			0,
			0,
			PackedVector2Array(
				[Vector2(-32, -32), Vector2(32, -32), Vector2(32, 32), Vector2(-32, 32)]
			)
		)
	var m := TileMapLayer.new()
	m.tile_set = tile_set_2d
	put(top, m, "Ground")
	m.set_meta("_edit_lock_", true)
	for g in [[0, 17, 10], [20, 31, 10], [32, 40, 8], [46, 58, 10], [64, 80, 10], [86, 107, 9]]:
		for x in range(g[0], g[1] + 1):
			for y in range(g[2], 17):
				var l: bool = x == g[0] and not (x == 32 and y >= 10) and x > 0
				var e: bool = x == g[1] and not (x == 31)
				var column := 0 if l else 2 if e else 1
				var tile := Vector2i(column, 0) if y == g[2] else Vector2i(column + 3, 0)
				if y > g[2] and column == 1:
					tile = Vector2i(randi() % 4, 1)
				m.set_cell(Vector2i(x, y), 0, tile)
	for b in [
		[8, 10, 7], [12, 14, 5], [24, 27, 7], [50, 52, 7], [54, 57, 4], [60, 61, 8], [72, 75, 7]
	]:
		for x in range(b[0], b[1] + 1):
			m.set_cell(Vector2i(x, b[2]), 0, Vector2i(7, 0))
	for b in [
		[35, 5],
		[36, 5],
		[37, 5],
		[78, 8],
		[79, 8],
		[79, 7],
		[80, 8],
		[78, 9],
		[79, 9],
		[80, 9],
		[80, 7],
		[80, 6]
	]:
		m.set_cell(Vector2i(b[0], b[1]), 0, Vector2i(6, 0))
	var deco := put(top, Node2D.new(), "Plants")
	for d in [
		["tree", 3.4, 10],
		["bush", 7, 10],
		["flower", 11.3, 10],
		["flower", 12, 10],
		["tree", 15.5, 10],
		["tree", 29.4, 10],
		["bush", 21.2, 10],
		["flower", 34, 8],
		["tree", 38.6, 8],
		["bush", 47.4, 10],
		["tree", 57, 10],
		["flower", 53, 10],
		["tree", 65.2, 10],
		["bush", 73, 10],
		["flower", 76.4, 10],
		["tree", 88, 9],
		["bush", 92.5, 9],
		["tree", 97, 9],
		["flower", 99.4, 9],
		["tree", 105, 9]
	]:
		thing(deco, d[0] + "_2d", d[0].capitalize(), at_tile(d[1], d[2]))
	for s in [
		["Hello sign", 5.4, 10, "Walk with the stick or A and D. Jump up!"],
		["Slime sign", 22.8, 10, "Jump on slimes to squash them"],
		["Tiles sign", 33.6, 8, "Stop, select Ground and draw your own tiles"],
		["Spring sign", 49, 10, "The spring takes you to the coins up there"],
		["Spikes sign", 66.8, 10, "Careful, spikes!"],
		["Last sign", 90.4, 9, "Tap the alligator in 2D to edit how it moves"]
	]:
		thing(top, "sign_2d", s[0], at_tile(s[1], s[2])).get_node("Words").text = s[3]
		top.set_editable_instance(top.get_child(-1), true)
	var coins := put(top, Node2D.new(), "Coins")
	var n := 1
	for c in [
		[8.5, 7],
		[9.5, 7],
		[10.5, 7],
		[12.5, 5],
		[13.5, 5],
		[14.5, 5],
		[18.95, 8],
		[24.5, 7],
		[25.5, 7],
		[26.5, 7],
		[27.5, 7],
		[35.5, 5],
		[36.5, 5],
		[37.5, 5],
		[50.5, 7],
		[51.5, 7],
		[54.5, 4],
		[55.5, 4],
		[56.5, 4],
		[57.5, 4],
		[61, 8],
		[72.5, 7],
		[73.5, 7],
		[74.5, 7],
		[83.5, 7],
		[94, 9],
		[95.2, 9]
	]:
		thing(coins, "coin_2d", "Coin %d" % n, at_tile(c[0], c[1]))
		n += 1
	var foes := put(top, Node2D.new(), "Slimes")
	for s in [[26.5, 10], [37, 8], [55, 10], [74.5, 10], [94.6, 9]]:
		thing(foes, "slime_2d", "Slime", at_tile(s[0], s[1])).distance = (
			64.0 if s[0] == 74.5 else 110.0
		)
	thing(top, "spring_2d", "Spring", at_tile(52.6, 10))
	thing(top, "spikes_2d", "Spikes", at_tile(69, 10))
	thing(top, "platform_2d", "Moving platform", at_tile(43.4, 8.5)).distance = Vector2(70, 0)
	var up := thing(top, "platform_2d", "Moving platform 2", at_tile(83.5, 8.2))
	up.distance = Vector2(0, 90)
	thing(top, "flag_2d", "Goal", at_tile(102, 9))
	thing(top, "alligator_2d", "Alligator", at_tile(2, 10))
	screen(top, true)
	keep(top, "res://templates/platformer_2d.tscn")
