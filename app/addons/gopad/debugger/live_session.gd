@tool
extends EditorDebuggerPlugin
# Keeps the running game in step with the level open in GoPad.
# After every change it compares the level with what it last sent, and sends only the differences.

const SKIP := ["name", "owner", "scene_file_path", "unique_name_in_owner"]
var shell: Control
var linked := false
var level := ""
var seen := {}  # node id -> {name, up (parent id), path, props}
var files := 0


func _has_capture(c: String) -> bool:
	return c == "gopad"


func _capture(m: String, _data: Array, _id: int) -> bool:
	if m == "gopad:answer":
		answered(_data[0], _data[1])
		return true
	if m != "gopad:ready":
		return false
	linked = true
	shell.sent_shape = []
	sync()
	hold(not shell.in_game)
	return true


func send(what: String, data: Array) -> void:
	for s in get_sessions():
		if s.is_active():
			s.send_message("gopad:" + what, data)


# Godot's own debugger knows why a game stopped. Listen to it.
var stuck := false  # the game waits at a mistake
var reason := ""
var able := false  # it waits at a line you chose, so it can go on line by line


func listen() -> void:
	for d in EditorInterface.get_base_control().find_children(
		"*", "ScriptEditorDebugger", true, false
	):
		if d.is_connected("breaked", on_break):
			continue
		d.connect("breaked", on_break)
		d.connect("stack_dump", on_steps)
		d.connect("debug_data", on_data)


func on_break(yes: bool, can_debug: bool, why: String, has_steps: bool) -> void:
	stuck = yes
	reason = why.strip_edges().trim_prefix("Parser Error: ").trim_prefix("Parse Error: ")
	able = can_debug
	steps = []
	if yes and not can_debug and not has_steps:
		shell.console.add("bad", reason)
	if yes and not has_steps:
		tell.call_deferred([])


var steps := []


func mine(f: String) -> bool:
	return (
		f.begins_with("res://") and not f.begins_with("res://addons/") and FileAccess.file_exists(f)
	)


func on_steps(all: Array) -> void:
	if not stuck:
		return
	steps = all.filter(func(s): return mine(s.file))
	if not able:
		shell.console.add(
			"bad", reason, steps[0].file if steps else "", steps[0].line if steps else 0
		)
	tell.call_deferred(steps)


# Everything the game tells Godot's debugger passes by here too.
func on_data(m: String, d: Array) -> void:
	match m:
		"output":
			for i in d[0].size():
				for l in (plain(d[0][i]) if d[1][i] == 2 else String(d[0][i])).split("\n"):
					if not hello(l):
						shell.console.add("bad" if d[1][i] == 1 else "print", l)
		# hour, minute, second, ms, file, function, line, what, why, is it only a warning, how many step parts, then file, function, line of each step
		"error":
			var f: String = d[4]
			var line: int = d[6]
			if not mine(f):
				f = ""
				line = 0
				for i in range(11, d.size() - 2, 3):
					if mine(d[i]):
						f = d[i]
						line = d[i + 2]
						break
			shell.console.add("warn" if d[9] else "bad", d[8] if d[8] != "" else d[7], f, line)
		"stack_frame_vars":
			shell.code.pause.fresh()
			whole = false
		"stack_frame_var":
			if d[0] == "self":
				whole = true
			if d[1] < 2:
				shell.code.pause.value(d[0], d[3])
		"evaluation_return":
			if naming.has(d[0]):
				var n: String = naming[d[0]]
				naming.erase(d[0])
				var l: Label = shell.code.pause.rows.get(n)
				if l:
					l.text = str(d[3]).left(400)
			else:
				answered(d[0], shell.code.pause.words(d[3]))


# Godot says this at every start
static func hello(l: String) -> bool:
	var matches := func(k): return l.begins_with(k) and "Using Device" in l
	return (
		l.begins_with("Godot Engine v") or ["Vulkan ", "D3D12 ", "Metal ", "OpenGL "].any(matches)
	)


static func plain(t: String) -> String:
	return RegEx.create_from_string("\\[/?[a-z_]+[^\\]]*\\]").sub(t, "", true)


# ---- Looking up values ----
# the step has an object of its own; Godot can only work things out inside one
var whole := false
var naming := {}
var asked := {}


func to_game(what: String, d: Array) -> void:
	for s in get_sessions():
		if s.is_active():
			s.send_message(what, d)


func values_of(step: int) -> void:
	naming.clear()
	whole = false
	to_game("get_stack_frame_vars", [step])


# the debugger sends only a number for a node, so ask what it is
func name_thing(n: String, step: int) -> void:
	if whole and n.is_valid_identifier():
		naming["str(%s)" % n] = n
		to_game("evaluate", ["str(%s)" % n, step])


func ask(t: String) -> bool:
	if stuck:
		var step: Dictionary = shell.code.pause.at
		if not whole or step.is_empty():
			shell.toast("Can't look things up at this line")
			return true
		var full := nodes(t)
		asked[full] = t
		to_game("evaluate", [full, step.frame])
		return true
	if not linked:
		return false
	asked[nodes(t)] = t
	send("ask", [nodes(t)])
	return true


# $Player and $"Crate 3", the way code writes them
static func nodes(t: String) -> String:
	return RegEx.create_from_string("\\$([A-Za-z_][\\w/]*)").sub(
		RegEx.create_from_string('\\$("[^"]+")').sub(t, "get_node($1)", true),
		'get_node("$1")',
		true
	)


func answered(what: String, text: String) -> void:
	what = asked.get(what, what)
	shell.console.add("answer", "%s = %s" % [what, text])
	if stuck:
		shell.code.pause.answer(what, text)


# ---- Lines the game pauses at ----
func stops() -> Dictionary:
	return EditorInterface.get_editor_settings().get_project_metadata("gopad", "stops", {})


# lines count from 0
func set_stops(path: String, lines: Array) -> void:
	var all := stops().duplicate()
	var was: Array = all.get(path, [])
	all[path] = lines
	if was == lines:
		return
	if lines.is_empty():
		all.erase(path)
	EditorInterface.get_editor_settings().set_project_metadata("gopad", "stops", all)
	for l in was:
		if not l in lines:
			to_game("breakpoint", [path, l + 1, false])
	for l in lines:
		if not l in was:
			to_game("breakpoint", [path, l + 1, true])


func stop_list() -> PackedStringArray:
	var out := PackedStringArray()
	var all := stops()
	for f in all:
		if FileAccess.file_exists(f):
			for l in all[f]:
				out.append("%s:%d" % [f, l + 1])
	return out


# "next", "step" (inside) or "out"
func step(how: String) -> void:
	if not stuck:
		return
	stuck = false
	to_game(how, [])
	await shell.get_tree().create_timer(.6).timeout
	# nothing left to step through: it plays on
	if not stuck and EditorInterface.is_playing_scene() and not shell.in_game:
		shell.show_game(true)


# Godot's own script editor, hidden under GoPad, opens a script when a game stops in it. Its copy goes stale and would be saved over your changes.
func shut_scripts(keep := false) -> void:
	var se := EditorInterface.get_script_editor()
	if se == null or not se.has_method("close_file"):
		return
	if keep:
		se.save_all_scripts()
	for s in se.get_open_scripts():
		if s.resource_path != "" and not "::" in s.resource_path:
			se.close_file(s.resource_path)


func tell(all: Array) -> void:
	shut_scripts()
	if not stuck or not EditorInterface.is_playing_scene():
		return
	shell.show_game(false)
	if able and all:
		shell.sheet.hide()
		shell.code.pause.show_steps(all, "")
	else:
		preload("res://addons/gopad/debugger/error_report.gd").say(shell, reason, all)


func go_on() -> void:
	stuck = false
	for s in get_sessions():
		if s.is_active() and s.is_breaked():
			s.send_message("continue")


# Freeze or resume the game with Godot's own suspend. Live changes still arrive while it is frozen.
func hold(on: bool) -> void:
	# one that waits at a line is still already
	if linked and not (on and stuck):
		send_hold(on)


func send_hold(on: bool) -> void:
	to_game("scene:suspend_changed", [on])


# Call when the game starts, right after saving.
func begin() -> void:
	listen()
	shut_scripts()
	shell.console.clear()
	stuck = false
	linked = false
	var r: Node = shell.root()
	level = r.scene_file_path if r else ""
	seen = look()
	DirAccess.make_dir_recursive_absolute("user://gopad_live")
	for f in DirAccess.get_files_at("user://gopad_live"):
		DirAccess.remove_absolute("user://gopad_live/" + f)


func finish() -> void:
	shell.code.unmark()
	stuck = false
	linked = false
	seen = {}


func on() -> bool:
	return linked and shell.root() and shell.root().scene_file_path == level


func look() -> Dictionary:
	var out := {}
	var r: Node = shell.root()
	if r == null:
		return out
	for n in [r] + r.find_children("*", "", true, false):
		if n == r or n.owner == r:
			out[n.get_instance_id()] = {
				"name": n.name,
				"up": n.get_parent().get_instance_id(),
				"path": r.get_path_to(n),
				"props": props(n)
			}
	return out


func props(n: Node) -> Dictionary:
	var out := {}
	for p in n.get_property_list():
		if (
			p.usage & PROPERTY_USAGE_STORAGE
			and not p.name in SKIP
			and not p.name.begins_with("metadata/")
		):
			out[p.name] = n.get(p.name)
	return out


func sync() -> void:
	if not on():
		return
	var now := look()
	var r: Node = shell.root()
	for id in seen:
		if not now.has(id) and now.has(seen[id].up):
			send("remove", [seen[id].path])
	# parents come before children
	for id in now:
		var n: Dictionary = now[id]
		if not seen.has(id):
			if seen.has(n.up):
				add(instance_from_id(id), now[n.up].path)
			continue
		var old: Dictionary = seen[id]
		if old.name != n.name and id != r.get_instance_id():
			send("rename", [NodePath(str(now[n.up].path) + "/" + old.name), n.name])
		changes(n.path, old.props, n.props)
	seen = now


# One node, for following a finger while it drags.
func follow(n: Node) -> void:
	if not on() or not seen.has(n.get_instance_id()):
		return
	var s: Dictionary = seen[n.get_instance_id()]
	var now := props(n)
	changes(s.path, s.props, now)
	s.props = now


func changes(path: NodePath, a: Dictionary, b: Dictionary) -> void:
	for k in b:
		if a.has(k) and typeof(a[k]) == typeof(b[k]) and a[k] == b[k]:
			continue
		if b[k] is Object and not b[k] is Resource:
			continue
		send("set", [path, k, pack(b[k])])


# Resources travel as files: the game is a separate program.
func pack(v: Variant) -> Variant:
	if not v is Resource:
		return v
	if v.resource_path != "" and not "::" in v.resource_path:
		return {"gopad_file": v.resource_path}
	return {"gopad_file": store(v, "tres")}


func store(v: Resource, ext: String) -> String:
	files += 1
	var f := "user://gopad_live/%d.%s" % [files, ext]
	ResourceSaver.save(v, f)
	return f


func add(n: Node, parent: NodePath) -> void:
	var d := n.duplicate()
	for c in n.find_children("*", "", true, false):
		if c.owner == shell.root():
			var twin := d.get_node_or_null(n.get_path_to(c))
			if twin:
				twin.owner = d
	var s := PackedScene.new()
	s.pack(d)
	send("add", [parent, store(s, "scn"), n.get_index(), n.name])
	d.free()


func script(path: String, text: String) -> void:
	if linked:
		send("script", [path, text])
