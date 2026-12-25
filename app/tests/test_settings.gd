@tool
extends "res://tests/test_files.gd"
## Settings and the node list, for every kind of node.
## Run with --gopad-ipad --settings.

const List := preload("res://addons/gopad/scene/create_node_panel.gd")
const Pick := preload("res://addons/gopad/file_system/file_picker.gd")


# counts what goes wrong
class Ears:
	extends Logger
	var heard := []

	func _log_error(
		_f: String, file: String, at: int, code: String, why: String, _n: bool, kind: int, _b: Array
	) -> void:
		if kind != ERROR_TYPE_WARNING and not "openxr" in file:
			heard.append("%s:%d %s %s" % [file.get_file(), at, code, why])


var ears := Ears.new()


# the widget with this label
func rows(label: String, under: Node = g.settings) -> Control:
	for c in under.find_children("*", "Control", true, false):
		if (c is Label or c is Button) and c.text == label and c.is_visible_in_tree():
			if c is Button:
				return c
			var p: Node = c
			while p and p.get_parent() != g.settings.body and not p.has_signal("dropped"):
				p = p.get_parent()
			return p
	ok("row " + label, false)
	return null


func show_it(c: Control) -> void:
	g.settings.scroll().ensure_control_visible(c)
	await wait(3)


func tap_row(label: String) -> void:
	var c := rows(label)
	if c:
		await show_it(c)
		await tap(c)
		await wait(3)


# drag a number sideways
func pull(label: String, by: float) -> void:
	var c := rows(label)
	if c == null:
		return
	await show_it(c)
	var p := c.get_global_rect().get_center()
	await drag(px(p), px(p + Vector2(by, 0)))
	await wait(3)


func in_row(label: String, button: String) -> void:
	var c := rows(label)
	if c == null:
		return
	var b := find(button, c)
	if b == null:
		ok("button %s in %s" % [button, label], false)
		return
	await show_it(b)
	await tap(b)
	await wait(3)


func add(type: String, into: Node = null) -> Node:
	if g.settings.visible:
		g.settings.closed.emit()
	g.add_at = Vector2(-1, -1)
	g.add_node(type, into if into else g.root())
	await wait(2)
	await tap(find("Settings", g.bar))
	await wait(4)
	return g.sel


func steps() -> int:
	return g.hist().get_history_count()


# a picture and a short sound to choose
func make_files() -> void:
	DirAccess.make_dir_recursive_absolute("res://pictures")
	DirAccess.make_dir_recursive_absolute("res://sounds")
	var im := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	im.fill(Color("ffcc33"))
	im.fill_rect(Rect2i(16, 16, 32, 32), Color("cc5522"))
	im.save_png("res://pictures/coin.png")
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	var d := PackedByteArray()
	d.resize(44100)
	w.data = d
	w.save_to_wav("res://sounds/ding.wav")
	await Pick.import(["res://pictures/coin.png", "res://sounds/ding.wav"])
	await wait(4)


func run_ipad() -> void:
	OS.add_logger(ears)
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	var r: Node = g.root()
	await make_files()
	# The node list
	await tap(g.add_button)
	await wait(8)
	await shot("s_list")
	var l: Node = g.sheet.find_children("*", "ScrollContainer", true, false)[0].get_parent()
	var many := r.get_child_count()
	var a := px(find("CharacterBody3D", g.sheet).get_global_rect().get_center())
	await drag(a, a - Vector2(0, 120 * g.frame.k))
	await wait(4)
	ok(
		"a finger on a node scrolls the list",
		l.page.scroll_vertical > 60 and g.sheet.visible and r.get_child_count() == many,
		l.page.scroll_vertical
	)
	await tap(find("Physics", g.sheet))
	await wait(4)
	ok("browse a group", find("RigidBody3D", g.sheet) != null and find("Label", g.sheet) == null)
	await shot("s_group")
	l.box.text = "coin"
	l.box.text_changed.emit("coin")
	await wait(4)
	ok("search by plain word", l.rows.get_child(0).get_child(0).text == "Area3D")
	await shot("s_search")
	await tap(find("Area3D", g.sheet))
	await wait(6)
	var n: Node = g.sel
	ok(
		"area comes with its outline",
		(
			n is Area3D
			and n.get_child_count() == 1
			and n.get_child(0).owner == r
			and n.get_child(0).shape != null
		),
		n
	)
	g.undo()
	await wait(2)
	# Sound
	n = await add("AudioStreamPlayer")
	ok("the next step is on top", g.settings.body.get_child(0).text == "Choose a sound")
	await shot("s_sound_new")
	await tap(g.settings.body.get_child(0))
	await wait(10)
	await shot("s_pick")
	await tap(file("res://sounds/ding.wav"))
	await wait(6)
	ok(
		"sound chosen",
		(
			n.stream != null
			and n.stream.resource_path.ends_with("ding.wav")
			and rows("Sound") != null
			and find("Choose a sound", g.settings) == null
		),
		n.stream
	)
	await tap(g.settings.ear)
	ok("listen", g.settings.player.playing)
	await shot("s_sound")
	await tap(g.settings.ear)
	ok("stop listening", not g.settings.player.playing)
	var at := steps()
	await pull("Volume", -60)
	ok(
		"volume drags, in one step",
		n.volume_db < -1 and steps() == at + 1,
		[n.volume_db, steps() - at]
	)
	var low: float = n.volume_db
	g.undo()
	await wait(3)
	ok(
		"undo volume",
		is_equal_approx(n.volume_db, 0.0) and absf(rows("Volume").value - 100) < 1,
		n.volume_db
	)
	g.redo()
	await wait(2)
	ok("redo volume", is_equal_approx(n.volume_db, low))
	await tap_row("Play on start")
	ok("switch", n.autoplay)
	var box: Control = rows("Speed and pitch")
	await show_it(box)
	var y0: int = g.settings.scroll().scroll_vertical
	var was: float = n.pitch_scale
	var mid: Vector2 = box.get_global_rect().get_center()
	await drag(px(mid), px(mid - Vector2(0, 80)))
	await wait(3)
	ok(
		"a finger moving up scrolls and changes nothing",
		(
			is_equal_approx(n.pitch_scale, was)
			and (
				g.settings.scroll().scroll_vertical > y0
				or g.settings.scroll().get_v_scroll_bar().max_value <= g.settings.scroll().size.y
			)
		),
		g.settings.scroll().scroll_vertical
	)
	# Falling body
	n = await add("RigidBody3D")
	await shot("s_body")
	ok(
		"body can be seen and is saved",
		n.get_node("Main").owner == r and n.get_node("Collision").owner == r
	)
	at = steps()
	await pull("Bounciness", 120)
	ok(
		"bounciness",
		(
			n.physics_material_override != null
			and n.physics_material_override.bounce > .2
			and steps() == at + 1
		),
		n.physics_material_override
	)
	g.undo()
	await wait(2)
	ok("undo bounciness", n.physics_material_override == null)
	await in_row("Touches", "3")
	ok("layer 3", n.collision_mask == 5, n.collision_mask)
	g.undo()
	await wait(2)
	ok("undo layer", n.collision_mask == 1)
	g.redo()
	await wait(2)
	# Sky
	n = await add("WorldEnvironment")
	await shot("s_sky")
	await tap_row("Kind of sky")
	await wait(10)
	await shot("s_skies")
	await tap(find_tile("Sunset"))
	await wait(6)
	ok("sunset", n.environment.resource_name == "Sunset")
	var env: Environment = n.environment
	await tap_row("Fog")
	ok(
		"fog turns on in a copy",
		n.environment.fog_enabled and not env.fog_enabled and n.environment != env
	)
	await pull("Fog thickness", 80)
	ok(
		"fog thickness shows up and works",
		n.environment.fog_density > .011,
		n.environment.fog_density
	)
	await shot("s_fog")
	g.undo()
	g.undo()
	await wait(6)
	ok("undo fog", n.environment == env and find_label("Fog thickness") == null)
	g.undo()  # one sky is enough
	g.undo()
	await wait(3)
	# Effects
	n = await add("GPUParticles3D")
	await tap_row("Kind of effect")
	await wait(10)
	await shot("s_effects")
	await tap(find_tile("Snow"))
	await wait(6)
	ok("snow", n.amount == 200 and n.process_material.emission_shape == 3)
	at = steps()
	await pull("Falls", 40)
	ok(
		"gravity in one step",
		n.process_material.gravity.y < -.4 and steps() == at + 1,
		n.process_material.gravity
	)
	await shot("s_effect")
	n = await add("Timer")
	ok("timer runs by itself", n.autostart)
	await tap_row("Repeats")
	ok("repeats off", n.one_shot)
	n = await add("OmniLight3D")
	await pull("Brightness", 60)
	ok("light", n.light_energy > 1.2, n.light_energy)
	await shot("s_light")
	n = await add("HingeJoint3D")
	await tap_row("First body")
	await wait(4)
	await shot("s_nodes")
	await b_in("RigidBody3D")
	await wait(3)
	ok("joint finds its body", n.get_node_or_null(n.node_a) is RigidBody3D, n.node_a)
	g.undo()
	await wait(2)
	ok("undo joint", n.node_a.is_empty())
	n = await add("Label3D")
	ok("3D text", rows("Text") != null)
	var te: TextEdit = rows("Text").edit
	te.text = "Hello"
	te.text_changed.emit()
	ok("types", n.text == "Hello")
	n = await add("Camera3D")
	await in_row("Looks", "Flat")
	await wait(4)
	ok(
		"flat view, with its own number",
		(
			n.projection == 1
			and find_label("Height of the view") != null
			and find_label("Wide view (°)") == null
		)
	)
	await shot("s_camera")
	g.undo()
	await wait(2)
	n = await add("MeshInstance3D")
	await tap_row("Made of")
	await wait(12)
	await shot("s_materials")
	await tap(find_tile("Gold"))
	await wait(4)
	ok("gold", n.get_active_material(0).metallic == 1.0)
	g.undo()
	await wait(2)
	ok("undo gold", n.get_active_material(0) == null)
	n = await add("PathFollow3D")
	ok(
		"path comes along",
		n is Path3D and n.get_child(0) is PathFollow3D and n.get_child(0).owner == r
	)
	EditorInterface.save_scene()
	await wait(3)
	var copy: Node = load(r.scene_file_path).instantiate()
	ok(
		"the saved level has it all",
		(
			copy.get_node_or_null("RigidBody3D/Collision") != null
			and copy.get_node("RigidBody3D").collision_mask == 5
			and copy.get_node("AudioStreamPlayer").stream != null
		),
		""
	)
	copy.free()
	say("errors %s" % [ears.heard.slice(0, 8)])
	ok("no errors", ears.heard.is_empty(), ears.heard.size())
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func find_label(t: String) -> Label:
	for x in g.settings.find_children("*", "Label", true, false):
		if x.text == t and x.is_visible_in_tree():
			return x
	return null
