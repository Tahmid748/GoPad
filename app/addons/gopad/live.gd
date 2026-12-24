@tool
extends EditorDebuggerPlugin
# Keeps the running game in step with the level open in GoPad.
# After every change it compares the level with what it last sent, and sends only the differences.

const SKIP := ["name", "owner", "scene_file_path", "unique_name_in_owner"]
var shell: Control
var linked := false
var level := ""
var seen := {} # node id -> {name, up (parent id), path, props}
var files := 0

func _has_capture(c: String) -> bool: return c == "gopad"
func _capture(m: String, _data: Array, _id: int) -> bool:
	if m != "gopad:ready": return false
	linked = true; shell.sent_shape = []; sync(); hold(not shell.in_game); return true

func send(what: String, data: Array) -> void:
	for s in get_sessions(): if s.is_active(): s.send_message("gopad:" + what, data)

# Godot's own debugger knows why a game stopped. Listen to it.
var stuck := false # the game waits at a mistake
var reason := ""
func listen() -> void:
	for d in EditorInterface.get_base_control().find_children("*", "ScriptEditorDebugger", true, false):
		if d.is_connected("breaked", on_break): continue
		d.connect("breaked", on_break); d.connect("stack_dump", on_steps)
func on_break(yes: bool, _can_debug: bool, why: String, has_steps: bool) -> void:
	stuck = yes; reason = why
	if yes and not has_steps: tell.call_deferred([])
func on_steps(steps: Array) -> void: if stuck: tell.call_deferred(steps)
# Godot's own script editor, hidden under GoPad, opens a script when a game stops in it. Its copy goes stale and would be saved over your changes.
func shut_scripts(keep := false) -> void:
	var se := EditorInterface.get_script_editor(); if se == null or not se.has_method("close_file"): return
	if keep: se.save_all_scripts() # you may have typed there, in Full Godot
	for s in se.get_open_scripts(): if s.resource_path != "" and not "::" in s.resource_path: se.close_file(s.resource_path)
func tell(steps: Array) -> void:
	shut_scripts()
	if stuck and EditorInterface.is_playing_scene(): shell.show_game(false); preload("res://addons/gopad/mistake.gd").say(shell, reason, steps)
func go_on() -> void:
	stuck = false
	for s in get_sessions(): if s.is_active() and s.is_breaked(): s.send_message("continue")

# Freeze or resume the game with Godot's own suspend. Live changes still arrive while it is frozen.
func hold(on: bool) -> void:
	if linked:
		for s in get_sessions(): if s.is_active(): s.send_message("scene:suspend_changed", [on])

# Call when the game starts, right after saving.
func begin() -> void:
	listen(); shut_scripts(); stuck = false; linked = false; var r: Node = shell.root(); level = r.scene_file_path if r else ""; seen = look()
	DirAccess.make_dir_recursive_absolute("user://gopad_live")
	for f in DirAccess.get_files_at("user://gopad_live"): DirAccess.remove_absolute("user://gopad_live/" + f)
func finish() -> void: stuck = false; linked = false; seen = {}

func on() -> bool: return linked and shell.root() and shell.root().scene_file_path == level

func look() -> Dictionary:
	var out := {}; var r: Node = shell.root()
	if r == null: return out
	for n in [r] + r.find_children("*", "", true, false):
		if n == r or n.owner == r: out[n.get_instance_id()] = {"name": n.name, "up": n.get_parent().get_instance_id(), "path": r.get_path_to(n), "props": props(n)}
	return out
func props(n: Node) -> Dictionary:
	var out := {}
	for p in n.get_property_list():
		if p.usage & PROPERTY_USAGE_STORAGE and not p.name in SKIP and not p.name.begins_with("metadata/"): out[p.name] = n.get(p.name)
	return out

func sync() -> void:
	if not on(): return
	var now := look(); var r: Node = shell.root()
	for id in seen:
		if not now.has(id) and now.has(seen[id].up): send("remove", [seen[id].path])
	for id in now: # parents come before children
		var n: Dictionary = now[id]
		if not seen.has(id):
			if seen.has(n.up): add(instance_from_id(id), now[n.up].path)
			continue
		var old: Dictionary = seen[id]
		if old.name != n.name and id != r.get_instance_id(): send("rename", [NodePath(str(now[n.up].path) + "/" + old.name), n.name])
		changes(n.path, old.props, n.props)
	seen = now

# One node, for following a finger while it drags.
func follow(n: Node) -> void:
	if not on() or not seen.has(n.get_instance_id()): return
	var s: Dictionary = seen[n.get_instance_id()]; var now := props(n); changes(s.path, s.props, now); s.props = now

func changes(path: NodePath, a: Dictionary, b: Dictionary) -> void:
	for k in b:
		if a.has(k) and typeof(a[k]) == typeof(b[k]) and a[k] == b[k]: continue
		if b[k] is Object and not b[k] is Resource: continue
		send("set", [path, k, pack(b[k])])

# Resources travel as files: the game is a separate program.
func pack(v: Variant) -> Variant:
	if not v is Resource: return v
	if v.resource_path != "" and not "::" in v.resource_path: return {"gopad_file": v.resource_path}
	return {"gopad_file": store(v, "tres")}
func store(v: Resource, ext: String) -> String:
	files += 1
	var f := "user://gopad_live/%d.%s" % [files, ext]; ResourceSaver.save(v, f); return f

func add(n: Node, parent: NodePath) -> void:
	var d := n.duplicate()
	for c in n.find_children("*", "", true, false):
		if c.owner == shell.root(): var twin := d.get_node_or_null(n.get_path_to(c)); if twin: twin.owner = d
	var s := PackedScene.new(); s.pack(d); send("add", [parent, store(s, "scn"), n.get_index(), n.name]); d.free()

func script(path: String, text: String) -> void:
	if linked: send("script", [path, text])
