@tool
extends CanvasLayer
# Plays the game inside GoPad's own program, for iPads and iPhones, where an app can't start a second one.
# The editor steps aside and stands still, the game gets Godot's real root, and afterwards everything is put back.
# This needs GoPad's own build of Godot: EditorInterface.set_game_inside().

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Loading := preload("res://addons/gopad/gui/loading_screen.gd")
const Helper := preload("res://addons/gopad/run/game_helper.gd")
signal ended
var shell: Control
var on := false
# GoPad's buttons over the game, in real screen points whatever size the game asks for
var host := Control.new()
var stop_b: Button
var trouble_b: Button
var ears: Ears
var kept := {}
var helper: CanvasLayer
var level := ""
var ending := false
var starting := false

# asked by name, as other builds of Godot don't have these
static var engine: Object = Engine.get_singleton("EditorInterface")


static func can() -> bool:
	return engine.has_method("set_game_inside")


func setup(s: Control) -> void:
	shell = s
	layer = 127
	process_mode = PROCESS_MODE_ALWAYS
	hide()
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.theme = UI.theme()
	add_child(host)
	stop_b = UI.button("Stop", "stop", stop, "main")
	trouble_b = UI.button("", "console", shell.open_console, "fill")
	var c: PanelContainer = shell.card([trouble_b, stop_b])
	c.name = "Buttons"
	host.add_child(c)


func start(path: String) -> void:
	if on:
		return
	on = true
	ending = false
	starting = true
	level = path
	var root := get_tree().root
	var wait := Loading.over(shell, "Starting your game")
	await wait.seen()
	# A new project is still being read in when you are quick. Godot does that on other threads, and they must not meet the game.
	var files := EditorInterface.get_resource_filesystem()
	var from := Time.get_ticks_msec()
	while files.is_scanning() and Time.get_ticks_msec() - from < 60000:
		wait.to(files.get_scanning_progress() * .1)
		await get_tree().process_frame
	# The game's own copy, so nothing it changes ends up in the level you edit.
	var pack: PackedScene
	var err := ResourceLoader.load_threaded_request(
		path, "", false, ResourceLoader.CACHE_MODE_IGNORE
	)
	while err == OK:
		var far := []
		var s := ResourceLoader.load_threaded_get_status(path, far)
		if s == ResourceLoader.THREAD_LOAD_LOADED:
			pack = ResourceLoader.load_threaded_get(path)
			break
		if s != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			break
		wait.to(far[0] * .9)
		await get_tree().process_frame
	if pack == null:
		wait.done()
		on = false
		starting = false
		shell.toast("Couldn't load this level")
		ended.emit()
		return
	wait.to(1)
	await wait.seen()
	step_aside(root)
	wait.done()
	ears = Ears.new()
	OS.add_logger(ears)
	engine.set_game_inside(true)
	kept.globals = []
	var starters := []
	for p in ProjectSettings.get_property_list():
		if p.name.begins_with("autoload/"):
			var n: String = p.name.trim_prefix("autoload/")
			if n != "GoPadPlay" and not root.has_node(n):
				starters.append(n)
	# scripts look for these names
	for n in starters:
		if ProjectSettings.get_setting("autoload/" + n).begins_with("*"):
			engine.set_game_global(n, null)
			kept.globals.append(n)
	# Godot leaves a game's scripts half asleep in the editor
	for f in scripts("res://"):
		if ResourceLoader.has_cached(f):
			var s := load(f) as GDScript
			if s and not s.is_tool():
				s.reload()
	for n in starters:
		var one := make(ProjectSettings.get_setting("autoload/" + n).trim_prefix("*"))
		if one == null:
			continue
		one.name = n
		if n in kept.globals:
			engine.set_game_global(n, one)
		root.add_child(one)
	helper = Helper.new()
	helper.inside = true
	helper.name = "Helper"
	add_child(helper)
	show()
	fit()
	if get_tree().change_scene_to_packed(pack) == OK:
		await get_tree().scene_changed
	starting = false
	shell.look_play()


func make(f: String) -> Node:
	var r := load(ResourceUID.ensure_path(f))
	if r is PackedScene:
		return r.instantiate()
	if r is Script and r.can_instantiate():
		var n: Object = r.new()
		if n is Node:
			return n
	push_error("Couldn't start " + f)
	return null


static func scripts(d: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(d):
		if f.ends_with(".gd"):
			out.append(d.path_join(f))
	for s in DirAccess.get_directories_at(d):
		if not s.begins_with(".") and s != "addons":
			out.append_array(scripts(d.path_join(s)))
	return out


const WINDOW := [
	"content_scale_mode",
	"content_scale_aspect",
	"content_scale_stretch",
	"content_scale_size",
	"content_scale_factor",
	"theme",
	"disable_3d",
	"world_3d",
	"world_2d",
	"canvas_transform",
	"global_canvas_transform",
	"audio_listener_enable_2d",
	"audio_listener_enable_3d",
	"physics_object_picking",
	"transparent_bg",
	"msaa_2d",
	"msaa_3d",
	"screen_space_aa",
	"use_taa",
	"use_hdr_2d",
	"scaling_3d_scale",
	"scaling_3d_mode",
	"canvas_item_default_texture_filter",
	"canvas_item_default_texture_repeat",
	"snap_2d_transforms_to_pixel",
	"snap_2d_vertices_to_pixel",
	"gui_embed_subwindows",
	"title",
	"positional_shadow_atlas_size",
	"mesh_lod_threshold",
	"gui_disable_input"
]


func step_aside(root: Window) -> void:
	shell.select(null)
	var ed: Node = EditorInterface.get_base_control()
	while ed.get_parent() != root:
		ed = ed.get_parent()
	kept = {
		"editor": ed,
		"window": {},
		"away": [],
		"nodes": root.get_children(),
		"tweens": get_tree().get_processed_tweens(),
		"bus": AudioServer.generate_bus_layout(),
		"actions": {},
		"low": OS.low_processor_usage_mode,
		"mouse": Input.mouse_mode,
		"touch": Input.emulate_touch_from_mouse,
		"finger": Input.emulate_mouse_from_touch,
		"fps": Engine.max_fps,
		"ticks": Engine.physics_ticks_per_second,
		"clear": RenderingServer.get_default_clear_color(),
		"swallow": get_tree().auto_accept_quit
	}
	for p in WINDOW:
		if p in root:
			kept.window[p] = root.get(p)
	for a in InputMap.get_actions():
		kept.actions[a] = [InputMap.action_get_deadzone(a), InputMap.action_get_events(a)]
	# or groups, cameras and lights of the level would mix with the game's
	var r: Node = shell.root()
	if r and r.is_inside_tree():
		take(r)
	for n in (
		ed.find_children("*", "DirectionalLight3D", true, false)
		+ ed.find_children("*", "WorldEnvironment", true, false)
	):
		if not shell.is_ancestor_of(n):
			take(n)
	ed.process_mode = Node.PROCESS_MODE_DISABLED
	EditorInterface.get_base_control().hide()
	var g := func(n: String, other: Variant) -> Variant:
		return (
			ProjectSettings.get_setting_with_override(n)
			if ProjectSettings.has_setting(n)
			else other
		)
	root.world_3d = World3D.new()
	root.world_2d = World2D.new()
	root.disable_3d = false
	root.canvas_transform = Transform2D()
	root.audio_listener_enable_2d = true
	root.audio_listener_enable_3d = true
	root.physics_object_picking = g.call("physics/common/enable_object_picking", true)
	root.content_scale_mode = (
		{
			"canvas_items": Window.CONTENT_SCALE_MODE_CANVAS_ITEMS,
			"viewport": Window.CONTENT_SCALE_MODE_VIEWPORT
		}
		. get(g.call("display/window/stretch/mode", "disabled"), Window.CONTENT_SCALE_MODE_DISABLED)
	)
	root.content_scale_aspect = (
		{
			"ignore": Window.CONTENT_SCALE_ASPECT_IGNORE,
			"keep_width": Window.CONTENT_SCALE_ASPECT_KEEP_WIDTH,
			"keep_height": Window.CONTENT_SCALE_ASPECT_KEEP_HEIGHT,
			"expand": Window.CONTENT_SCALE_ASPECT_EXPAND
		}
		. get(g.call("display/window/stretch/aspect", "keep"), Window.CONTENT_SCALE_ASPECT_KEEP)
	)
	root.content_scale_stretch = (
		Window.CONTENT_SCALE_STRETCH_INTEGER
		if g.call("display/window/stretch/scale_mode", "fractional") == "integer"
		else Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	)
	root.content_scale_size = Vector2i(
		g.call("display/window/size/viewport_width", 1152),
		g.call("display/window/size/viewport_height", 648)
	)
	root.content_scale_factor = g.call("display/window/stretch/scale", 1.0)
	var look: String = g.call("gui/theme/custom", "")
	root.theme = load(look) if look != "" else null
	root.msaa_2d = g.call("rendering/anti_aliasing/quality/msaa_2d", 0)
	root.msaa_3d = g.call("rendering/anti_aliasing/quality/msaa_3d", 0)
	root.screen_space_aa = g.call("rendering/anti_aliasing/quality/screen_space_aa", 0)
	root.scaling_3d_scale = g.call("rendering/scaling_3d/scale", 1.0)
	root.scaling_3d_mode = g.call("rendering/scaling_3d/mode", 0)
	root.canvas_item_default_texture_filter = g.call(
		"rendering/textures/canvas_textures/default_texture_filter", 1
	)
	root.canvas_item_default_texture_repeat = g.call(
		"rendering/textures/canvas_textures/default_texture_repeat", 0
	)
	root.snap_2d_transforms_to_pixel = g.call(
		"rendering/2d/snap/snap_2d_transforms_to_pixel", false
	)
	root.snap_2d_vertices_to_pixel = g.call("rendering/2d/snap/snap_2d_vertices_to_pixel", false)
	root.gui_embed_subwindows = true
	RenderingServer.set_default_clear_color(
		g.call("rendering/environment/defaults/default_clear_color", Color(.3, .3, .3))
	)
	InputMap.load_from_project_settings()
	OS.low_processor_usage_mode = false
	Engine.max_fps = g.call("application/run/max_fps", 0)
	Input.emulate_mouse_from_touch = g.call("input_devices/pointing/emulate_mouse_from_touch", true)
	Input.emulate_touch_from_mouse = (
		g.call("input_devices/pointing/emulate_touch_from_mouse", false)
		or (
			not shell.Ops.on_device
			and shell.UI.S > 0
			and "--gopad-touch" in OS.get_cmdline_user_args()
		)
	)
	# sideways whichever way you hold it, never upside down
	if shell.Ops.on_device:
		var way: int = g.call("display/window/handheld/orientation", 0)
		DisplayServer.screen_set_orientation(
			DisplayServer.SCREEN_SENSOR_LANDSCAPE if way == DisplayServer.SCREEN_LANDSCAPE else way
		)
	shell.console.get_parent().remove_child(shell.console)
	host.add_child(shell.console)
	shell.console.clear()
	shell.console.hide()


func take(n: Node) -> void:
	kept.away.append([n, n.get_parent(), n.get_index(true)])
	n.get_parent().remove_child(n)


func stop() -> void:
	if not on or ending:
		return
	ending = true  # or the game would open after it was stopped
	while starting:
		await get_tree().process_frame
	# it couldn't start
	if not on:
		return
	await get_tree().process_frame  # not in the middle of the game's own work
	var root := get_tree().root
	get_tree().paused = false
	OS.remove_logger(ears)
	hear()
	ears = null
	hide()
	get_tree().current_scene = null
	for t in get_tree().get_processed_tweens():
		if not t in kept.tweens:
			t.kill()
	var left := root.get_children().filter(func(n): return not n in kept.nodes and n != self)
	left.reverse()
	for n in left:
		root.remove_child(n)
		n.free()
	remove_child(helper)
	helper.free()
	helper = null
	for n in kept.globals:
		engine.set_game_global(n, null)
	engine.set_game_inside(false)
	shell.console.get_parent().remove_child(shell.console)
	shell.console.hide()
	shell.stage.add_child(shell.console)
	var worlds := [root.world_3d, root.world_2d]
	for p in kept.window:
		root.set(p, kept.window[p])
	worlds.clear()  # only now, or Godot looks for them once more
	RenderingServer.set_default_clear_color(kept.clear)
	AudioServer.set_bus_layout(kept.bus)
	Engine.time_scale = 1
	Engine.max_fps = kept.fps
	Engine.physics_ticks_per_second = kept.ticks
	OS.low_processor_usage_mode = kept.low
	get_tree().auto_accept_quit = kept.swallow
	Input.mouse_mode = kept.mouse
	Input.emulate_touch_from_mouse = kept.touch
	Input.emulate_mouse_from_touch = kept.finger
	for a in InputMap.get_actions():
		InputMap.erase_action(a)
	for a in kept.actions:
		InputMap.add_action(a, kept.actions[a][0])
		for e in kept.actions[a][1]:
			InputMap.action_add_event(a, e)
	if shell.Ops.on_device:
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR)
		DisplayServer.virtual_keyboard_hide()
	clean(level, {})  # before the level comes back, so it shows what is in the files
	var away: Array = kept.away
	away.reverse()
	for a in away:
		if is_instance_valid(a[0]) and a[0].get_parent() == null:
			a[1].add_child(a[0])
			a[1].move_child(a[0], clampi(a[2], 0, a[1].get_child_count() - 1))
	kept.editor.process_mode = Node.PROCESS_MODE_INHERIT
	EditorInterface.get_base_control().show()
	kept = {}
	on = false
	ending = false
	shell.after_inside()
	ended.emit()


# Files the level is made of are shared with the game. Read them again, in case it recoloured a material.
func clean(f: String, seen: Dictionary) -> void:
	for d in ResourceLoader.get_dependencies(f):
		var p := (
			ResourceUID.ensure_path(d.get_slice("::", 0))
			if d.begins_with("uid://")
			else d.get_slice("::", 2) if "::" in d else d
		)
		if seen.has(p) or not p.get_extension() in ["tscn", "tres"]:
			continue
		seen[p] = true
		clean(p, seen)
		if ResourceLoader.has_cached(p):
			ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_REPLACE)


func fit() -> void:
	var root := get_tree().root
	transform = root.get_final_transform().affine_inverse()
	host.size = root.size
	var e := UI.safe_edges(shell)
	var c: Control = host.get_node("Buttons")
	var t := str(mini(shell.console.trouble, 99)) if shell.console.trouble else ""
	if trouble_b.text != t:
		trouble_b.text = t
		UI.style(trouble_b, "on" if t != "" else "fill")
	c.reset_size()
	c.position = Vector2(host.size.x - c.size.x - e[2] - 12 * UI.S, e[1] + 12 * UI.S)


func _process(_d: float) -> void:
	if not on or not visible or ending:
		return
	fit()
	hear()
	if engine.is_game_inside_done():
		stop()


func ask(t: String) -> void:
	shell.console.add("answer", "%s = %s" % [t, helper.find_out(t)])


# ---- What the game says ----
func hear() -> void:
	if ears == null:
		return
	ears.lock.lock()
	var all := ears.said
	ears.said = []
	ears.lock.unlock()
	for s in all:
		shell.console.add(s[0], s[1], s[2], s[3])


# may be called from any thread
class Ears:
	extends Logger
	var lock := Mutex.new()
	var said := []

	func keep(a: Array) -> void:
		lock.lock()
		if said.size() < 300:
			said.append(a)
		lock.unlock()

	func _log_message(t: String, bad: bool) -> void:
		for l in t.strip_edges(false, true).split("\n"):
			keep(["bad" if bad else "print", l, "", 0])

	func _log_error(
		_fn: String,
		file: String,
		line: int,
		code: String,
		why: String,
		_n: bool,
		kind: int,
		steps: Array[ScriptBacktrace]
	) -> void:
		if not mine(file):
			file = ""
			line = 0
			for b in steps:
				for i in b.get_frame_count():
					if file == "" and mine(b.get_frame_file(i)):
						file = b.get_frame_file(i)
						line = b.get_frame_line(i)
		keep(["warn" if kind == 1 else "bad", why if why != "" else code, file, line])

	static func mine(f: String) -> bool:
		return f.begins_with("res://") and not f.begins_with("res://addons/")
