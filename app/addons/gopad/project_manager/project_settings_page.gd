@tool
extends RefCounted
## The project settings most games need. Changes are saved immediately.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Row := preload("res://addons/gopad/inspector/property_row.gd")
const Ops := preload("res://addons/gopad/file_system/file_operations.gd")
const W := "display/window/size/viewport_width"
const H := "display/window/size/viewport_height"


static func read(key: String, other: Variant) -> Variant:
	return ProjectSettings.get_setting(key, other)


static func write(shell: Control, key: String, v: Variant) -> void:
	ProjectSettings.set_setting(key, v)  # A name is typed letter by letter: save once it rests.
	shell.project_wait.start()


static func scenes(dir := "res://") -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in ["tscn", "scn"]:
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and not (dir == "res://" and d in ["addons", "tests", "tools"]):
			out.append_array(scenes(dir.path_join(d)))
	return out


static func open(shell: Control) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * UI.scale))
	var again := open.bind(shell)
	var name := Row.Words.new()
	name.setup("Name", false)
	name.show_value(read("application/config/name", ""))
	name.changed.connect(
		func(t):
			if t.strip_edges() != "":
				write(shell, "application/config/name", t.strip_edges())
	)
	v.add_child(name)
	var on_plays_first := func():
		var is_level := func(p): return not p.begins_with("res://objects/")
		var to_choice := func(p):
			return [
				(
					Ops.title(p)
					+ (
						""
						if p.get_base_dir() == "res://"
						else "   in " + p.get_base_dir().trim_prefix("res://")
					)
				),
				p
			]
		var all := scenes().filter(is_level).map(to_choice)
		var set_main := func(p):
			write(shell, "application/run/main_scene", p)
			again.call()
		Row.Kit.open_list(shell, "Which scene plays first?", all, Ops.main_scene(), set_main)
	var first := Row.Kit.line("Plays first", on_plays_first)
	first.get_meta("value").text = (
		Ops.title(Ops.main_scene()) if Ops.main_scene() != "" else "Not chosen"
	)
	v.add_child(first)
	head(v, "Screen")
	pick(
		v,
		shell,
		"Phones are held",
		[
			["Sideways", DisplayServer.SCREEN_SENSOR_LANDSCAPE],
			["Upright", DisplayServer.SCREEN_PORTRAIT],
			["Both", DisplayServer.SCREEN_SENSOR]
		],
		shell.game_turn(),
		func(x): shell.turn_game(x)
	)
	var a: int = read(W, 1152)
	var b: int = read(H, 648)
	var on_dx_d := func(x: String):
		var s := x.split("x")
		var up: bool = int(read(W, 1152)) < int(read(H, 648))
		write(shell, W, int(s[1 if up else 0]))
		write(shell, H, int(s[0 if up else 1]))
		if shell.flat:
			shell.viewport_2d.fit()
		shell.viewport_2d.overlay.queue_redraw()
		again.call()
	pick(
		v,
		shell,
		"Size",
		[
			["Standard, 1180 x 820", "1180x820"],
			["Wide, 1280 x 720", "1280x720"],
			["Sharp, 1920 x 1080", "1920x1080"],
			["Pixel art, 640 x 360", "640x360"],
			["Tiny pixel art, 320 x 180", "320x180"]
		],
		"%dx%d" % [maxi(a, b), mini(a, b)],
		on_dx_d
	)
	var on_keep := func(x):
		write(shell, "display/window/stretch/mode", "canvas_items")
		write(shell, "display/window/stretch/aspect", x)
	pick(
		v,
		shell,
		"On a screen of another shape",
		[["Show more", "expand"], ["Add bars", "keep"]],
		read("display/window/stretch/aspect", "keep"),
		on_keep
	)
	var on := Row.Switch.new()
	on.setup("Keep the screen on")
	on.show_value(read("display/window/energy_saving/keep_screen_on", true))
	on.changed.connect(func(x): write(shell, "display/window/energy_saving/keep_screen_on", x))
	v.add_child(on)
	head(v, "Looks")
	var c := Row.Tint.new()
	c.setup("Background")
	c.show_value(read("rendering/environment/defaults/default_clear_color", Color(.3, .3, .3)))
	c.changed.connect(
		func(x): write(shell, "rendering/environment/defaults/default_clear_color", x)
	)
	v.add_child(c)
	var on_rendering_textures_canvas := func(x):
		write(shell, "rendering/textures/canvas_textures/default_texture_filter", x)
	pick(
		v,
		shell,
		"2D pictures",
		[["Smooth", 1], ["Sharp pixels", 0]],
		read("rendering/textures/canvas_textures/default_texture_filter", 1),
		on_rendering_textures_canvas
	)
	var on_rendering_anti_aliasing := func(x):
		write(shell, "rendering/anti_aliasing/quality/msaa_3d", x)
	pick(
		v,
		shell,
		"3D edges",
		[["Fast", 0], ["Smooth", 1], ["Smoothest", 2]],
		read("rendering/anti_aliasing/quality/msaa_3d", 0),
		on_rendering_anti_aliasing
	)
	var on_application_run_max := func(x): write(shell, "application/run/max_fps", x)
	pick(
		v,
		shell,
		"Pictures a second",
		[["30, saves battery", 30], ["60", 60], ["Most", 0]],
		read("application/run/max_fps", 0),
		on_application_run_max
	)
	head(v, "Physics")
	for g in [
		["Gravity in 3D", "physics/3d/default_gravity", 9.8, 40.0, .1],
		["Gravity in 2D", "physics/2d/default_gravity", 980.0, 4000.0, 10.0]
	]:
		var n := Row.NumberField.new()
		n.low = 0
		n.high = g[3]
		n.step = g[4]
		n.bar = true
		n.setup(g[0])
		n.show_value(read(g[1], g[2]))
		n.changed.connect(func(x): write(shell, g[1], x))
		v.add_child(n)
	var note := (
		UI
		. label(
			"For things that fall by themselves, like balls and boxes. A character falls as its own script says.",
			14,
			UI.SUB
		)
	)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 100 * UI.scale
	v.add_child(note)
	Row.Kit.sheet(shell, "Project settings", v)


static func head(v: Control, text: String) -> void:
	v.add_child(UI.label(text, 17, UI.INK, true))


static func pick(
	v: Control, shell: Control, label: String, list: Array, now: Variant, cb: Callable
) -> void:
	var c := Row.Choice.new()
	c.setup(Shown.new(shell), label, list)
	c.show_value(now)
	c.changed.connect(
		func(x):
			c.show_value(x)
			cb.call(x)
	)
	v.add_child(c)


## What a Choice asks for its page.
class Shown:
	extends Control
	var shell: Control

	func _init(s: Control = null) -> void:
		shell = s
