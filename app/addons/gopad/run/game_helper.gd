# SPDX-License-Identifier: MIT
# This file can run inside games, so it is MIT, unlike the rest of GoPad. See LICENSING.md.
extends CanvasLayer
## GoPad's helper inside the running game. It shapes the embedded window to the iPad's screen,
## leaves openings for GoPad's own buttons, turns the mouse into a finger, and applies live changes.
## Without --gopad-game it removes itself and does nothing.

var corner := 0.0
var holes := []
var level := ""
var scripts := {}
## GoPad plays the game in its own program; then this only answers the console.
var inside := false


func _enter_tree() -> void:
	if inside:
		set_process_input(false)
		return
	var on := false
	var ipad := false
	var phone := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gopad-game="):
			on = true
			phone = a.get_slice("=", 1) == "iphone"
			ipad = phone or a.get_slice("=", 1) == "ipad"
		if a.begins_with("--gopad-level="):
			level = a.get_slice("=", 1)
	if not on or not OS.has_feature("editor") or not EngineDebugger.is_active():
		queue_free()
		return
	layer = 120
	process_mode = PROCESS_MODE_ALWAYS
	set_process_input(ipad)
	if ipad:
		Input.emulate_touch_from_mouse = true
		var keys: Control = load("res://addons/gopad/run/onscreen_keyboard.gd").new()
		keys.phone = phone
		add_child(keys)
	EngineDebugger.register_message_capture("gopad", on_message)
	get_window().size_changed.connect(cut)
	hello()


func hello() -> void:
	while get_tree().current_scene == null:
		await get_tree().process_frame
	EngineDebugger.send_message("gopad:ready", [])


func at(path: NodePath) -> Node:
	var s := get_tree().current_scene
	return s.get_node_or_null(path) if s and s.scene_file_path == level else null


func on_message(what: String, d: Array) -> bool:
	match what:
		"report":
			report()
		"ask":
			EngineDebugger.send_message("gopad:answer", [d[0], find_out(d[0])])
		"shape":
			corner = d[0]
			holes = d[1]
			cut()
		"set":
			var n := at(d[0])
			var v: Variant = d[2]
			if v is Dictionary and v.has("gopad_file"):
				v = load(v.gopad_file)
			# New frames stop a sprite; carry on.
			var on: bool = n and d[1] == "sprite_frames" and n.is_playing()
			if n:
				n.set(d[1], v)
			if on and v:
				n.play()
		"add":
			var p := at(d[0])
			if p:
				var n: Node = load(d[1]).instantiate()
				n.name = d[3]
				p.add_child(n)
				p.move_child(n, mini(d[2], p.get_child_count() - 1))
		"remove":
			var n := at(d[0])
			if n:
				n.get_parent().remove_child(n)
				n.queue_free()
		"rename":
			var n := at(d[0])
			if n:
				n.name = d[1]
		"script":
			var s := load(d[0]) as GDScript
			if s:
				s.source_code = d[1]
				s.reload(true)
	return true


## Work out what you typed in the console. Nodes go by their names: Player.speed, or Player.speed =
## 8 to change it.
func find_out(t: String) -> String:
	var set_it := RegEx.create_from_string("^\\s*(?:(.+)\\.)?(\\w+)\\s*=(?!=)\\s*(.+)$").search(t)
	if set_it == null:
		return words(solve(t))
	var who: Array = (
		solve(set_it.get_string(1))
		if set_it.get_string(1) != ""
		else [true, get_tree().current_scene]
	)
	var v := solve(set_it.get_string(3))
	if not who[0] or not v[0]:
		return words(v if who[0] else who)
	if not who[1] is Object or not set_it.get_string(2) in who[1]:
		return "There is no " + set_it.get_string(2)
	who[1].set(set_it.get_string(2), v[1])
	return words([true, who[1].get(set_it.get_string(2))])


## [did it work, value or what went wrong]
func solve(t: String) -> Array:
	var s := get_tree().current_scene
	var names := []
	var vals := []
	for m in RegEx.create_from_string("[A-Za-z_]\\w*").search_all(t):
		var n := m.get_string()
		if n in names:
			continue
		var hit: Object = s.find_child(n, true, false) if s else null
		if hit == null:
			hit = get_tree().root.get_node_or_null(n)
		if hit == null and Engine.has_singleton(n):
			hit = Engine.get_singleton(n)
		if hit:
			names.append(n)
			vals.append(hit)
	var e := Expression.new()
	if e.parse(t, names) != OK:
		return [false, e.get_error_text()]
	var v: Variant = e.execute(vals, s, false)
	return [false, e.get_error_text()] if e.has_execute_failed() else [true, v]


func words(r: Array) -> String:
	if not r[0]:
		return "can't work that out. " + str(r[1])
	return (
		'"%s"' % r[1]
		if r[1] is String
		else "null (nothing)" if r[1] == null else str(r[1]).left(1000)
	)


## Everything outside this outline is cut away, so the iPad's buttons show and work through the
## openings.
func cut() -> void:
	if not Engine.is_embedded_in_editor():
		return
	var all := rounded(Rect2(Vector2.ZERO, get_window().size), corner)
	var from := all[0]
	for h in holes:
		var edge := rounded(Rect2(h[0], h[1], h[2], h[3]), h[4])
		edge.append(edge[0])
		all.append(from)
		all.append_array(edge)
	all.append(from)
	DisplayServer.window_set_mouse_passthrough(all)


## Test runs only: write down what the game sees. Asked for by message, so it also works while
## frozen.
func report() -> void:
	var s := get_tree().current_scene
	var c := s.get_node_or_null("Crate 3")
	var w := get_window()
	var m = s.get_node_or_null("Crate 3/Main")
	var foe := s.get_node_or_null("Slime")
	var out := {
		"rect": [w.position.x, w.position.y, w.size.x, w.size.y],
		"touch": DisplayServer.is_touchscreen_available(),
		"embedded": Engine.is_embedded_in_editor(),
		"holes": holes.size(),
		"crate": [c.position.x, c.position.y, c.position.z] if c else [],
		"names": s.get_children().map(func(n): return String(n.name)),
		"slime": str(foe.position) if foe else "",
		"color":
		(
			m.get_active_material(0).albedo_color.to_html(false)
			if m and m.get_active_material(0) is StandardMaterial3D
			else ""
		),
		"speed": s.get_node("Player").speed,
		"tall": m.mesh.get_aabb().size.y if m else 0.0
	}
	var f := FileAccess.open("user://shots/game.tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	DirAccess.rename_absolute("user://shots/game.tmp", "user://shots/game.json")


## Fingers only: an iPad has no right button, middle button or wheel.
func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index != MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()


static func rounded(r: Rect2, k: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c in [
		[r.position + Vector2(k, k), PI],
		[Vector2(r.end.x - k, r.position.y + k), PI * 1.5],
		[r.end - Vector2(k, k), 0.0],
		[Vector2(r.position.x + k, r.end.y - k), PI * .5]
	]:
		for i in 13:
			out.append(c[0] + Vector2.from_angle(c[1] + PI * .5 * i / 12.0) * k)
	return out
