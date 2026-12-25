@tool
extends RefCounted
# Ready starts: what a new node looks like, and simple choices for materials, skies, effects and shapes.

const SQUARE := [Vector2(-50, -50), Vector2(50, -50), Vector2(50, 50), Vector2(-50, 50)]
const TEXT := {
	"Button": "Button",
	"CheckBox": "Check box",
	"CheckButton": "On or off",
	"MenuButton": "Menu",
	"LinkButton": "Link",
	"Label": "Text",
	"Label3D": "Text",
	"RichTextLabel": "Text with [b]bold[/b] and [color=orange]color[/color]"
}
# everything else: 320 x 220
const SIZES := {
	"Label": Vector2(220, 52),
	"RichTextLabel": Vector2(360, 120),
	"Button": Vector2(220, 72),
	"CheckBox": Vector2(220, 56),
	"CheckButton": Vector2(260, 56),
	"OptionButton": Vector2(260, 60),
	"MenuButton": Vector2(180, 60),
	"LinkButton": Vector2(160, 40),
	"ColorPickerButton": Vector2(160, 60),
	"TextureButton": Vector2(160, 160),
	"LineEdit": Vector2(300, 60),
	"TextEdit": Vector2(360, 200),
	"CodeEdit": Vector2(420, 260),
	"SpinBox": Vector2(200, 56),
	"ProgressBar": Vector2(300, 36),
	"TextureProgressBar": Vector2(300, 36),
	"HSlider": Vector2(300, 40),
	"VSlider": Vector2(40, 300),
	"HScrollBar": Vector2(300, 24),
	"VScrollBar": Vector2(24, 300),
	"HSeparator": Vector2(300, 12),
	"VSeparator": Vector2(12, 300),
	"TabBar": Vector2(360, 48),
	"MenuBar": Vector2(360, 48),
	"TextureRect": Vector2(200, 200),
	"VideoStreamPlayer": Vector2(480, 270),
	"FoldableContainer": Vector2(320, 160)
}


# ---- New nodes ----
static func make(type: String, parent: Node = null) -> Node:
	var n: Node = ClassDB.instantiate(type)
	n.name = type
	var flat := type.ends_with("2D")
	if n is Control:
		set_up_control(n, type)
	if TEXT.has(type):
		n.text = TEXT[type]
	if n is VehicleBody3D:
		car(n)
	elif n is PhysicalBone3D or n is PhysicalBone2D:
		pass
	elif n is CollisionObject3D:
		solid(n, not n is Area3D)
	elif n is CollisionObject2D:
		solid_2d(n, not n is Area2D)
	elif n is SoftBody3D:
		n.mesh = SphereMesh.new()
		n.pressure_coefficient = .5
	elif n is MeshInstance3D:
		n.mesh = BoxMesh.new()
	elif n is MeshInstance2D:
		n.mesh = QuadMesh.new()
		n.mesh.size = Vector2(100, 100)
	elif n is MultiMeshInstance3D:
		n.multimesh = many(BoxMesh.new(), true)
	elif n is MultiMeshInstance2D:
		n.multimesh = many(QuadMesh.new(), false)
	elif n is CollisionShape3D:
		n.shape = BoxShape3D.new()
	elif n is CollisionShape2D:
		n.shape = RectangleShape2D.new()
		n.shape.size = Vector2(64, 64)
	elif n is CollisionPolygon2D or n is Polygon2D:
		n.polygon = PackedVector2Array(SQUARE)
	elif n is CollisionPolygon3D:
		n.polygon = PackedVector2Array(
			[Vector2(-.5, -.5), Vector2(.5, -.5), Vector2(.5, .5), Vector2(-.5, .5)]
		)
	elif n is Sprite2D or n is Sprite3D:
		n.texture = blank(200 if flat else 100)
	elif n is TouchScreenButton:
		n.texture_normal = dot(128, true)
		n.shape = CircleShape2D.new()
		n.shape.radius = 64
	elif n is Camera3D:
		n.rotation_degrees.x = -20
	elif n is DirectionalLight3D:
		n.rotation_degrees = Vector3(-50, 30, 0)
		n.shadow_enabled = true
	elif n is SpotLight3D:
		n.rotation_degrees.x = -90
		n.spot_range = 8
		n.spot_angle = 35
	elif n is OmniLight3D:
		n.omni_range = 6
	elif n is AreaLight3D:
		n.rotation_degrees.x = -90
	elif n is PointLight2D:
		n.texture = dot(256)
		n.texture_scale = 2
	elif n is LightOccluder2D:
		n.occluder = OccluderPolygon2D.new()
		n.occluder.polygon = PackedVector2Array(SQUARE)
	elif n is CanvasModulate:
		n.color = Color(.55, .55, .8)
	elif n is WorldEnvironment:
		n.environment = sky("Clear day")
	elif n is Label3D:
		n.font_size = 96
		n.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	elif n is Decal:
		n.texture_albedo = dot(128)
		n.modulate = Color(0, 0, 0, .7)
		n.size = Vector3(2, 1, 2)
	elif n is Line2D:
		n.points = PackedVector2Array([Vector2(-100, 0), Vector2(0, -60), Vector2(100, 0)])
		n.joint_mode = Line2D.LINE_JOINT_ROUND
		n.begin_cap_mode = Line2D.LINE_CAP_ROUND
		n.end_cap_mode = Line2D.LINE_CAP_ROUND
	elif n is Path3D:
		n.curve = Curve3D.new()
		for p in [Vector3(-2, 0, 0), Vector3(0, 0, -1), Vector3(2, 0, 0)]:
			n.curve.add_point(p, Vector3(-.7, 0, 0), Vector3(.7, 0, 0))
	elif n is Path2D:
		n.curve = Curve2D.new()
		for p in [Vector2(-150, 0), Vector2(0, -80), Vector2(150, 0)]:
			n.curve.add_point(p, Vector2(-50, 0), Vector2(50, 0))
	elif n is ShapeCast3D:
		n.shape = SphereShape3D.new()
	elif n is ShapeCast2D:
		n.shape = CircleShape2D.new()
		n.shape.radius = 20
	elif n is SpringArm3D:
		n.spring_length = 4
		n.rotation_degrees.x = -20
		kid(n, Camera3D.new(), "Camera")
	elif n is CSGMesh3D:
		n.mesh = BoxMesh.new()
		n.use_collision = true
	elif n is CSGShape3D:
		n.use_collision = true
	elif n is Trail3D:
		n.width = .4
	elif n is Parallax2D:
		n.scroll_scale = Vector2(.5, .5)
		var s := Sprite2D.new()
		s.texture = blank(200)
		kid(n, s, "Picture")
	elif n is ParallaxLayer:
		n.motion_scale = Vector2(.5, .5)
	elif n is Timer:
		n.autostart = true
	elif n is OccluderInstance3D:
		n.occluder = BoxOccluder3D.new()
	elif n is FogVolume:
		n.material = FogMaterial.new()
	elif n is NavigationRegion3D:
		n.navigation_mesh = NavigationMesh.new()
	elif n is NavigationRegion2D:
		n.navigation_polygon = floor_2d()
	elif n is NavigationLink3D:
		n.start_position = Vector3(-1, 0, 0)
		n.end_position = Vector3(1, 0, 0)
	elif n is NavigationLink2D:
		n.start_position = Vector2(-60, 0)
		n.end_position = Vector2(60, 0)
	elif n is NavigationObstacle3D:
		n.radius = .5
	elif n is NavigationObstacle2D:
		n.radius = 40
	elif n is SubViewport:
		n.size = Vector2i(480, 270)
	elif n is AcceptDialog:
		n.dialog_text = "Are you sure?" if n is ConfirmationDialog else "Well done!"
		n.title = "Message"
	elif n is PopupMenu:
		items(n, "item_%d/text", ["First", "Second", "Third"])
	elif n is Window:
		n.title = "Window"
		n.size = Vector2i(320, 220)
	if "amount" in n and "one_shot" in n:
		for k in effect(n, "Fire"):
			n.set(k, effect(n, "Fire")[k])
	# some only work inside another kind
	if parent:
		for w in [
			[PathFollow3D, Path3D, "Path3D"],
			[PathFollow2D, Path2D, "Path2D"],
			[ParallaxLayer, ParallaxBackground, "ParallaxBackground"]
		]:
			if is_instance_of(n, w[0]) and not is_instance_of(parent, w[1]):
				var outer := make(w[2])
				kid(outer, n, type)
				return outer
	return n


# Where a new node in the level sits, counted from the spot on the ground.
static func lift(n: Node) -> Vector3:
	if n is Camera3D:
		return Vector3(0, 2, 5)
	if n is DirectionalLight3D or n is SpotLight3D or n is AreaLight3D:
		return Vector3(0, 3, 0)
	if n is OmniLight3D:
		return Vector3(0, 2, 0)
	if n is Label3D or n is SpringArm3D:
		return Vector3(0, 1, 0)
	if (
		n is Sprite3D
		or n is AnimatedSprite3D
		or n is MeshInstance3D
		or n is CollisionShape3D
		or n is CSGBox3D
		or n is CSGSphere3D
		or n is CSGMesh3D
		or n is MultiMeshInstance3D
	):
		return Vector3(0, .5, 0)
	if n is CSGCylinder3D:
		return Vector3(0, 1, 0)
	return Vector3.ZERO


# everything made along with it
static func kids(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		out.append(c)
		out.append_array(kids(c))
	return out


static func kid(n: Node, c: Node, title: String) -> Node:
	c.name = title
	n.add_child(c)
	return c


static func solid(n: Node3D, seen: bool) -> void:
	var pill := n is CharacterBody3D
	var up := Vector3(0, 1 if pill else .5, 0)
	if seen:
		var m := MeshInstance3D.new()
		m.mesh = CapsuleMesh.new() if pill else BoxMesh.new()
		m.position = up
		kid(n, m, "Main")
	var c := CollisionShape3D.new()
	c.shape = CapsuleShape3D.new() if pill else BoxShape3D.new()
	c.position = up
	kid(n, c, "Collision")


static func solid_2d(n: Node2D, seen: bool) -> void:
	if seen:
		var s := Sprite2D.new()
		s.texture = blank(64)
		kid(n, s, "Picture")
	var c := CollisionShape2D.new()
	c.shape = RectangleShape2D.new()
	c.shape.size = Vector2(64, 64)
	kid(n, c, "Collision")


static func car(n: VehicleBody3D) -> void:
	n.mass = 40
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.mesh.size = Vector3(1.4, .6, 3)
	m.position.y = .8
	kid(n, m, "Main")
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = m.mesh.size
	c.position.y = .8
	kid(n, c, "Collision")
	for i in 4:
		var w := VehicleWheel3D.new()
		w.position = Vector3(-.8 if i % 2 else .8, .6, 1 if i < 2 else -1)
		w.wheel_radius = .35
		w.wheel_rest_length = .15
		w.use_as_steering = i < 2
		w.use_as_traction = i > 1
		kid(n, w, ["Front left", "Front right", "Back left", "Back right"][i])
		var t := MeshInstance3D.new()
		t.mesh = CylinderMesh.new()
		t.mesh.top_radius = .35
		t.mesh.bottom_radius = .35
		t.mesh.height = .25
		t.rotation_degrees.z = 90
		t.mesh.material = matter("Rubber")
		kid(w, t, "Tire")


static func many(m: Mesh, deep: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D if deep else MultiMesh.TRANSFORM_2D
	m.size = Vector3.ONE * .4 if deep else Vector2(24, 24)
	mm.mesh = m
	mm.instance_count = 25
	for i in 25:
		var at := Vector2(i % 5 - 2, i / 5 - 2)
		if deep:
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3(at.x, 0, at.y)))
		else:
			mm.set_instance_transform_2d(i, Transform2D(0, at * 40))
	return mm


static func floor_2d() -> NavigationPolygon:
	var p := NavigationPolygon.new()
	var v := PackedVector2Array(SQUARE.map(func(x): return x * 4))
	p.add_outline(v)
	p.vertices = v
	p.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	return p


static func set_up_control(n: Control, type: String) -> void:
	if type in ["Label", "Button"]:
		n.add_theme_font_size_override("font_size", 30)
	if n is TextureRect:
		n.texture = blank(200)
		n.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		n.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	elif n is NinePatchRect:
		n.texture = blank(64)
		for s in ["left", "top", "right", "bottom"]:
			n.set("patch_margin_" + s, 8)
	elif n is TextureButton:
		n.texture_normal = blank(160)
		n.ignore_texture_size = true
		n.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	elif n is TextureProgressBar:
		n.texture_under = plain(Color("3f3f47"))
		n.texture_progress = plain(Color("6fcf5f"))
		n.nine_patch_stretch = true
		n.value = 60
	elif n is VirtualJoystick:
		pass
	elif n is SpinBox:
		n.value = 1
	elif n is Range:
		n.page = 20 if n is ScrollBar else 0
		n.value = 60 if not n is Slider else 50
	elif n is OptionButton or n is MenuButton:
		items(n, "popup/item_%d/text", ["First", "Second", "Third"])
	elif n is ItemList:
		items(n, "item_%d/text", ["First", "Second", "Third"])
	elif n is TabBar:
		n.tab_count = 3
		for i in 3:
			n.set_tab_title(i, "Tab %d" % (i + 1))
	elif n is TabContainer:
		for i in 2:
			kid(n, Control.new(), "Tab %d" % (i + 1))
	elif n is SplitContainer:
		for i in 2:
			var p := Panel.new()
			p.custom_minimum_size = Vector2(60, 60)
			p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			p.size_flags_vertical = Control.SIZE_EXPAND_FILL
			kid(n, p, ["First", "Second"][i])
	elif n is ScrollContainer:
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kid(n, v, "List")
	elif n is MarginContainer:
		for s in ["left", "top", "right", "bottom"]:
			n.add_theme_constant_override("margin_" + s, 16)
	elif n is FoldableContainer:
		n.title = "Section"
	elif n is SubViewportContainer:
		n.stretch = true
		kid(n, SubViewport.new(), "View")
	elif n is GridContainer:
		n.columns = 3
	elif n is ColorPickerButton:
		n.color = Color("b9f04c")
	elif n is LineEdit or n is TextEdit:
		n.placeholder_text = "Type here"
	elif n is VideoStreamPlayer:
		n.expand = true
	elif n is GraphNode or n is GraphFrame:
		n.title = "Box"
	n.size = SIZES.get(type, Vector2(200, 200) if n is VirtualJoystick else Vector2(320, 220)).max(
		n.get_combined_minimum_size() if not n is ColorPicker else Vector2.ZERO
	)


static func items(n: Node, key: String, list: Array) -> void:
	n.item_count = list.size()
	for i in list.size():
		n.set(key % i, list[i])
	if n is OptionButton:
		n.selected = 0


# ---- Pictures made on the spot ----
const BLANK := "No picture yet"  # a calm gray stand-in, instead of Godot's pink one


static func blank(px: int) -> Texture2D:
	var t := GradientTexture2D.new()
	t.width = px
	t.height = px
	t.resource_name = BLANK
	t.fill_from = Vector2.ZERO
	t.fill_to = Vector2.ONE
	t.gradient = Gradient.new()
	t.gradient.set_color(0, Color("b9c0cc"))
	t.gradient.set_color(1, Color("8d95a5"))
	return t


static func is_blank(v: Variant) -> bool:
	return v is PlaceholderTexture2D or (v is GradientTexture2D and v.resource_name == BLANK)


# a soft round spot
static func dot(px: int, ring := false) -> GradientTexture2D:
	var t := GradientTexture2D.new()
	t.width = px
	t.height = px
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(.5, .5)
	t.fill_to = Vector2(.5, 0)
	t.gradient = fade(
		(
			[
				[0, Color(1, 1, 1, .35)],
				[.86, Color(1, 1, 1, .35)],
				[.9, Color.WHITE],
				[.97, Color.WHITE],
				[1, Color(1, 1, 1, 0)]
			]
			if ring
			else [[0, Color.WHITE], [1, Color(1, 1, 1, 0)]]
		)
	)
	return t


static func plain(c: Color) -> GradientTexture2D:
	var t := GradientTexture2D.new()
	t.width = 32
	t.height = 32
	t.gradient = fade([[0, c], [1, c]])
	return t


static func fade(stops: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(stops.map(func(s): return s[0]))
	g.colors = PackedColorArray(stops.map(func(s): return s[1]))
	return g


# ---- Simple choices for things kept inside a node ----
const SETS := {
	"material":
	["Plain", "Shiny plastic", "Metal", "Gold", "Glass", "Glowing", "Rubber", "Flat color"],
	"environment": ["Clear day", "Sunset", "Night", "Cloudy", "Foggy", "Space", "Plain color"],
	"curve": ["Steady", "Grow", "Shrink", "Up and down", "Pop in"],
	"gradient": ["Fade out", "Fade in and out", "Fire", "Rainbow", "Cool", "Black to white"],
	"mesh":
	[
		"Box",
		"Ball",
		"Cylinder",
		"Cone",
		"Pill",
		"Donut",
		"Wedge",
		"Flat square",
		"Upright square",
		"Text"
	],
	"shape3": ["Box", "Ball", "Pill", "Cylinder", "Endless floor"],
	"shape2": ["Box", "Circle", "Pill", "Line", "Endless floor"],
	"physics": ["Normal", "Bouncy", "Icy", "Sticky"],
	"look2": ["Normal", "Glowing", "Ignores lights"],
	"effect": ["Fire", "Smoke", "Sparks", "Magic", "Rain", "Snow", "Confetti", "Dust"]
}
const SKIES := {
	"Clear day": ["3b7dd8", "b9d8f0", "5d6b52", 1.0],
	"Sunset": ["3a3a78", "ff9a5a", "4a3a3a", .8],
	"Night": ["060a1c", "1b2748", "080a12", .35],
	"Cloudy": ["8a96a3", "c3cad0", "5a5f62", .8],
	"Foggy": ["a9b4bb", "c9d0d3", "8a9296", .8],
	"Space": ["000003", "07050f", "000003", .3]
}


static func start(kind: String, name: String) -> Resource:
	match kind:
		"material":
			return matter(name)
		"environment":
			return sky(name)
		"curve":
			return curve(name)
		"gradient":
			return colors(name)
		"mesh":
			return mesh(name)
		"shape3":
			return (
				{
					"Box": BoxShape3D,
					"Ball": SphereShape3D,
					"Pill": CapsuleShape3D,
					"Cylinder": CylinderShape3D,
					"Endless floor": WorldBoundaryShape3D
				}[name]
				. new()
			)
		"shape2":
			return shape2(name)
		"physics":
			var p := PhysicsMaterial.new()
			p.bounce = .8 if name == "Bouncy" else 0.0
			p.friction = {"Icy": .02, "Sticky": 1.0}.get(name, .6 if name == "Bouncy" else 1.0)
			p.rough = name == "Sticky"
			return p
		"look2":
			var m := CanvasItemMaterial.new()
			m.blend_mode = (
				CanvasItemMaterial.BLEND_MODE_ADD
				if name == "Glowing"
				else CanvasItemMaterial.BLEND_MODE_MIX
			)
			m.light_mode = (
				CanvasItemMaterial.LIGHT_MODE_UNSHADED
				if name != "Normal"
				else CanvasItemMaterial.LIGHT_MODE_NORMAL
			)
			return m
	return null


static func shape2(name: String) -> Shape2D:
	match name:
		"Circle":
			var c := CircleShape2D.new()
			c.radius = 32
			return c
		"Pill":
			var p := CapsuleShape2D.new()
			p.radius = 24
			p.height = 90
			return p
		"Line":
			var l := SegmentShape2D.new()
			l.a = Vector2(-50, 0)
			l.b = Vector2(50, 0)
			return l
		"Endless floor":
			return WorldBoundaryShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(64, 64)
	return r


static func mesh(name: String) -> Mesh:
	var m: Mesh
	match name:
		"Ball":
			m = SphereMesh.new()
		"Cylinder":
			m = CylinderMesh.new()
			m.height = 1.0
		"Cone":
			m = CylinderMesh.new()
			m.height = 1.0
			m.top_radius = 0
		"Pill":
			m = CapsuleMesh.new()
			m.radius = .3
			m.height = 1.2
		"Donut":
			m = TorusMesh.new()
			m.inner_radius = .25
			m.outer_radius = .5
		"Wedge":
			m = PrismMesh.new()
		"Flat square":
			m = PlaneMesh.new()
			m.size = Vector2(1, 1)
		"Upright square":
			m = QuadMesh.new()
		"Text":
			m = TextMesh.new()
			m.text = "Text"
			m.pixel_size = .03
		_:
			m = BoxMesh.new()
	return m


static func matter(name: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	match name:
		"Shiny plastic":
			m.albedo_color = Color("e0503a")
			m.roughness = .15
		"Metal":
			m.albedo_color = Color("b9bec6")
			m.metallic = 1
			m.roughness = .3
		"Gold":
			m.albedo_color = Color("f2b632")
			m.metallic = 1
			m.roughness = .25
		"Glass":
			m.albedo_color = Color(.75, .9, 1, .3)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = .05
		"Glowing":
			m.albedo_color = Color("ffd24a")
			m.emission_enabled = true
			m.emission = Color("ffb52a")
			m.emission_energy_multiplier = 2
		"Rubber":
			m.albedo_color = Color("2b2b2e")
			m.roughness = 1
			m.metallic_specular = .2
		"Flat color":
			m.albedo_color = Color("5fb0e8")
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_:
			m.albedo_color = Color("cfc8bb")
	return m


static func sky(name: String) -> Environment:
	var e := Environment.new()
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if name == "Plain color":
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color("7fb2d9")
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color.WHITE
		e.ambient_light_energy = .5
		return e
	var c: Array = SKIES.get(name, SKIES["Clear day"])
	var m := ProceduralSkyMaterial.new()
	m.sky_top_color = Color(c[0])
	m.sky_horizon_color = Color(c[1])
	m.ground_horizon_color = Color(c[1])
	m.ground_bottom_color = Color(c[2])
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = m
	e.background_energy_multiplier = c[3] if name != "Clear day" else 1.0
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.fog_light_color = Color(c[1])
	if name in ["Space", "Night"]:
		e.glow_enabled = true
	e.fog_density = .01
	if name == "Foggy":
		e.fog_enabled = true
		e.fog_density = .04
	return e


static func curve(name: String) -> Curve:
	var c := Curve.new()
	for p in (
		{
			"Grow": [[0, 0], [1, 1]],
			"Shrink": [[0, 1], [1, 0]],
			"Up and down": [[0, 0], [.5, 1], [1, 0]],
			"Pop in": [[0, 0], [.15, 1], [1, .8]]
		}
		. get(name, [[0, 1], [1, 1]])
	):
		c.add_point(Vector2(p[0], p[1]))
	return c


static func colors(name: String) -> Gradient:
	match name:
		"Fade in and out":
			return fade(
				[
					[0, Color(1, 1, 1, 0)],
					[.2, Color.WHITE],
					[.7, Color.WHITE],
					[1, Color(1, 1, 1, 0)]
				]
			)
		"Fire":
			return fade(
				[
					[0, Color("fff3a0")],
					[.3, Color("ffa62b")],
					[.7, Color("e0401c", .8)],
					[1, Color("40201c", 0)]
				]
			)
		"Rainbow":
			var convert := func(i): return [i / 6.0, Color.from_hsv(i / 7.0, .8, 1)]
			return fade(range(7).map(convert))
		"Cool":
			return fade([[0, Color("c9f4ff")], [.5, Color("4aa8ff")], [1, Color("3a3aff", 0)]])
		"Black to white":
			return fade([[0, Color.BLACK], [1, Color.WHITE]])
	return fade([[0, Color.WHITE], [.6, Color.WHITE], [1, Color(1, 1, 1, 0)]])


# ---- Effects. One description fits all four kinds of particle node; sizes are in meters, a meter is 100 dots in 2D. ----
const EFFECTS := {  # amount, seconds, size, speed, spread, falls, where from [kind, size], glows, colors
	"Fire":
	[
		48,
		1.0,
		[.5, .9],
		[1.0, 1.8],
		12,
		-1.0,
		[1, .25],
		true,
		[[0, "ffe9a0"], [.3, "ff9a2b"], [.7, "d83a1acc"], [1, "40201c00"]]
	],
	"Smoke":
	[
		32,
		3.0,
		[.8, 1.5],
		[.6, 1.1],
		14,
		-.4,
		[1, .2],
		false,
		[[0, "9a9a9a00"], [.15, "9a9a9a99"], [1, "50505000"]]
	],
	"Sparks":
	[
		40,
		.8,
		[.06, .12],
		[3.0, 6.0],
		45,
		9.8,
		[0, 0],
		true,
		[[0, "fff6c0"], [.5, "ffb52a"], [1, "ff501000"]]
	],
	"Magic":
	[
		40,
		2.0,
		[.1, .25],
		[.3, .8],
		180,
		-.6,
		[1, .7],
		true,
		[[0, "b98cff00"], [.2, "b98cff"], [.6, "6fd6ff"], [1, "6fd6ff00"]]
	],
	"Rain":
	[
		300,
		1.0,
		[.04, .06],
		[9.0, 11.0],
		2,
		9.8,
		[3, 5.0],
		false,
		[[0, "a8c8e8aa"], [1, "a8c8e8aa"]]
	],
	"Snow":
	[
		200,
		6.0,
		[.06, .14],
		[.8, 1.4],
		25,
		.3,
		[3, 5.0],
		false,
		[[0, "ffffff00"], [.1, "ffffff"], [.9, "ffffff"], [1, "ffffff00"]]
	],
	"Confetti": [80, 3.0, [.1, .16], [4.0, 7.0], 30, 5.0, [0, 0], false, []],
	"Dust":
	[
		40,
		5.0,
		[.03, .07],
		[.05, .2],
		180,
		0.0,
		[3, 2.0],
		false,
		[[0, "ffffff00"], [.3, "ffffff80"], [.7, "ffffff80"], [1, "ffffff00"]]
	]
}


# property -> value
static func effect(n: Node, name: String) -> Dictionary:
	var e: Array = EFFECTS[name]
	var flat := n is Node2D
	var gpu := n is GPUParticles2D or n is GPUParticles3D
	var k := 100.0 if flat else 1.0
	var up := -1.0 if flat else 1.0
	var out := {
		"amount": e[0],
		"lifetime": e[1],
		"one_shot": false,
		"emitting": true,
		"explosiveness": 0.0,
		"preprocess": e[1] if name in ["Rain", "Snow", "Dust"] else 0.0,
		"randomness": .3
	}
	var down: bool = e[6][0] == 3 and name != "Dust"
	var dir := Vector3(0, up * (-1 if down else 1), 0)
	var fall := Vector3(0, -up * e[5] * k, 0)
	var sz: Array = [e[2][0] * k / (64.0 if flat else 1.0), e[2][1] * k / (64.0 if flat else 1.0)]
	var p := {
		"direction": dir,
		"spread": float(e[4]),
		"gravity": fall,
		"initial_velocity_min": e[3][0] * k,
		"initial_velocity_max": e[3][1] * k,
		"emission_shape": e[6][0],
		"color": Color.WHITE
	}
	p[("scale_" if gpu else "scale_amount_") + "min"] = sz[0]
	p[("scale_" if gpu else "scale_amount_") + "max"] = sz[1]
	if e[6][0] == 1:
		p.emission_sphere_radius = e[6][1] * k
	if e[6][0] == 3:
		var wide := Vector3(e[6][1], .1 if down else e[6][1], e[6][1]) * k
		if flat and not gpu:
			p.emission_rect_extents = Vector2(wide.x, wide.y)
		else:
			p.emission_box_extents = wide
	var ramp := fade(e[8].map(func(s): return [s[0], Color(s[1])])) if e[8] else null
	var mix: Gradient = colors("Rainbow") if name == "Confetti" else null
	if mix:
		mix.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	if gpu:
		var m := ParticleProcessMaterial.new()
		for q in p:
			m.set(q, p[q])
		if flat:
			m.particle_flag_disable_z = true
		if ramp:
			var t := GradientTexture1D.new()
			t.gradient = ramp
			m.color_ramp = t
		if mix:
			var t := GradientTexture1D.new()
			t.gradient = mix
			m.color_initial_ramp = t
		out.process_material = m
	else:
		if flat:
			for q in ["direction", "gravity"]:
				p[q] = Vector2(p[q].x, p[q].y)
		out.merge(p)
		out.color_ramp = ramp
		out.color_initial_ramp = mix
	var square := name == "Confetti"
	if flat:
		out.texture = plain(Color.WHITE) if square else dot(64)
		if square:
			out.texture.width = 64
			out.texture.height = 64
		out.material = start("look2", "Glowing") if e[7] else null
		if gpu:
			out.visibility_rect = Rect2(-700, -700, 1400, 1400)
	else:
		var q := QuadMesh.new()
		var m := StandardMaterial3D.new()
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if not square:
			m.albedo_texture = dot(64)
		if e[7]:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		if name == "Rain":
			q.size = Vector2(.4, 6)
		q.material = m
		out["draw_pass_1" if gpu else "mesh"] = q
		out.visibility_aabb = AABB(Vector3(-7, -14, -7), Vector3(14, 22, 14))
	return out


# A small picture of a choice that has no 3D shape.
static func swatch(kind: String, name: String) -> Texture2D:
	var t := GradientTexture2D.new()
	t.width = 96
	t.height = 72
	match kind:
		"environment":
			if name == "Plain color":
				return plain(Color("7fb2d9"))
			var c: Array = SKIES[name]
			t.fill_from = Vector2(0, 0)
			t.fill_to = Vector2(0, 1)
			t.gradient = fade(
				[
					[0, Color(c[0])],
					[.6, Color(c[1])],
					[.62, Color(c[2])],
					[1, Color(c[2]).darkened(.2)]
				]
			)
		"gradient":
			t.gradient = colors(name)
		"effect":
			var s: Array = EFFECTS[name][8]
			t.width = 72
			t.fill = GradientTexture2D.FILL_RADIAL
			t.fill_from = Vector2(.5, .5)
			t.fill_to = Vector2(.5, 0)
			var c := Color(s[mini(1, s.size() - 1)][1], 1) if s else Color("ff7ac0")
			t.gradient = fade(
				[
					[0, Color(s[0][1], 1).lerp(Color.WHITE, .4) if s else Color.WHITE],
					[.35, c],
					[1, Color(c, 0)]
				]
			)
		"curve":
			var im := Image.create_empty(96, 72, false, Image.FORMAT_RGBA8)
			var v := curve(name)
			for x in range(8, 88):
				im.fill_rect(Rect2i(x, int(60 - v.sample((x - 8) / 80.0) * 48), 3, 4), Color.WHITE)
			return ImageTexture.create_from_image(im)
		_:
			return null
	return t
