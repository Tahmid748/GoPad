@tool
extends "res://addons/gopad/scene/editors/node_editor.gd"
# Animate: a timeline under the level. Turn on Record, move the red marker, then move things.
# What you see at the marker is only a preview: the level's own values come back before every save, undo and Play.

const Pose := preload("res://addons/gopad/animation/animation_pose.gd")
const Line := preload("res://addons/gopad/animation/animation_timeline.gd")
const Watch := preload("res://addons/gopad/animation/animation_save_guard.gd")
const Panel_ := preload("res://addons/gopad/animation/animation_pages.gd")
const EASES := [
	["Smooth", -2.0], ["Straight", 1.0], ["Jump", 100000.0], ["Ease in", 2.0], ["Ease out", .5]
]


static func high() -> float:
	return 224.0 if UI.wide else 300.0


var pose := Pose.new()
var line: Control = Line.new()
var watch: Node
var cur := ""  # the open animation, "walk" or "library/walk"
var time := 0.0
var recording := false
var playing := false
var way := 1.0  # -1 on the way back
var key := {}  # the chosen dot: {path, type, t}
var picked := {}  # the chosen row: {path, type}
var clip := {}
var dock_p := PanelContainer.new()
var head := HBoxContainer.new()
var foot := HBoxContainer.new()
var middle := Control.new()
var looks := ""
var shut := false
var kb := 0.0
var speaker := AudioStreamPlayer.new()


func dock() -> float:
	return high()


func stays(_n: Node) -> bool:
	return true


func both_views() -> bool:
	return true


func rest() -> void:
	pose.rest()


func start() -> String:
	pose.base = node.get_node_or_null(node.root_node)
	if pose.base == null:
		pose.base = node.get_parent()
	watch = Watch.new()
	watch.ed = self
	shell.root().add_child(watch, false, INTERNAL_MODE_BACK)
	add_child(speaker)
	add_child(dock_p)
	dock_p.mouse_filter = MOUSE_FILTER_STOP
	line.ed = self
	middle.size_flags_vertical = SIZE_EXPAND_FILL
	middle.add_child(line)
	line.set_anchors_preset(PRESET_FULL_RECT)
	dock_p.add_child(UI.row([head, middle, foot], true))
	head.custom_minimum_size.y = 46 * UI.S
	foot.custom_minimum_size.y = 46 * UI.S
	resized.connect(layout)
	cur = first_name()
	pose.read(anim())
	layout()
	fit.call_deferred()
	return ""


func stop() -> void:
	shut = true
	playing = false
	pose.rest()
	if is_instance_valid(watch):
		watch.free()
	shell.live.sync.call_deferred()


func layout() -> void:
	var b := UI.box(UI.PANEL, 20, 12, 8)
	b.corner_radius_bottom_left = 0
	b.corner_radius_bottom_right = 0
	b.content_margin_bottom = maxf(8 * UI.S, UI.safe_bottom(shell))
	dock_p.add_theme_stylebox_override("panel", b)
	kb = UI.keyboard_height(shell)
	looks = ""
	fill()
	settle()
	settle.call_deferred()


func settle() -> void:
	dock_p.size = Vector2(size.x, high() * UI.S)
	dock_p.position = Vector2(0, size.y - high() * UI.S)


func fit() -> void:
	line.fit()


# ---- The animation ----
func anim() -> Animation:
	return node.get_animation(cur) if cur != "" and node.has_animation(cur) else null


func length() -> float:
	var a := anim()
	return a.length if a else 0.0


func rows() -> Array:
	return pose.rows


func names() -> Array:
	var keep := func(n): return n.get_file() != "RESET"
	return Array(node.get_animation_list()).map(func(n): return String(n)).filter(keep)


func first_name() -> String:
	var l := names()
	return node.autoplay if node.autoplay in l else l[0] if l else ""


static func lib_of(n: String) -> String:
	return n.get_slice("/", 0) if "/" in n else ""


# One step in the history. change gets a copy of the library to work on, sets is [[node, property, value]].
func act(
	what: String, lib: String, change: Callable, sets := [], merge := false, more := Callable()
) -> void:
	pose.rest()
	var ur: EditorUndoRedoManager = shell.ur()
	var old: AnimationLibrary = (
		node.get_animation_library(lib) if node.has_animation_library(lib) else null
	)
	ur.create_action(what, UndoRedo.MERGE_ENDS if merge else UndoRedo.MERGE_DISABLE, shell.root())
	if change.is_valid():
		var now: AnimationLibrary = old.duplicate() if old else AnimationLibrary.new()
		change.call(now)
		if old:
			ur.add_do_property(node, "libraries/" + lib, now)
			ur.add_undo_property(node, "libraries/" + lib, old)
		else:
			ur.add_do_method(node, "add_animation_library", lib, now)
			ur.add_undo_method(node, "remove_animation_library", lib)
	for s in sets:
		ur.add_do_property(s[0], s[1], s[2])
		ur.add_undo_property(s[0], s[1], s[0].get(s[1]))
	if more.is_valid():
		more.call(ur)
	ur.commit_action()
	shell.refresh()
	show_pose()


# The usual case: change the open animation.
func alter(what: String, change: Callable, merge := false, sets := [], more := Callable()) -> void:
	var a := anim()
	if a == null:
		return
	var b: Animation = a.duplicate()
	change.call(b)
	act(what, lib_of(cur), func(l): l.add_animation(cur.get_file(), b), sets, merge, more)


func choose(n: String) -> void:
	playing = false
	cur = n
	time = 0
	key = {}
	picked = {}
	refresh()
	fit()


func clean(t: String) -> String:
	for c in "/:,[":
		t = t.replace(c, "")
	return t.strip_edges()


func ideas() -> Array:
	var b := pose.base
	var all := (
		["idle", "walk", "jump"]
		if b is CharacterBody3D or b is CharacterBody2D
		else (
			["appear", "pulse", "slide_in"]
			if b is Control or b is CanvasLayer
			else ["move", "spin", "bounce", "open"]
		)
	)
	return all.filter(func(n): return not n in names())


func new_anim(t: String) -> String:
	t = clean(t)
	if t == "":
		return "Type a name first"
	if node.has_animation(t):
		return "That name is taken"
	var a := Animation.new()
	a.length = 1.0
	act("New animation " + t, "", func(l): l.add_animation(t, a))
	choose(t)
	recording = true
	refresh()
	shell.toast("Recording. Move the red marker, then move things")
	return ""


func copy_anim() -> void:
	var n := cur.get_file() + "_copy"
	var i := 2
	var a: Animation = anim().duplicate()
	var lib := lib_of(cur)
	var pre := lib + "/" if lib != "" else ""
	while node.has_animation(pre + n):
		n = "%s_copy_%d" % [cur.get_file(), i]
		i += 1
	act("Copy " + cur, lib, func(l): l.add_animation(n, a))
	choose(pre + n)


func delete_anim() -> void:
	var n := cur
	var on_delete := func(l): l.remove_animation(n.get_file())
	act("Delete " + n, lib_of(n), on_delete, [[node, "autoplay", ""]] if node.autoplay == n else [])
	choose(first_name())
	shell.toast("Deleted. Undo brings it back")


func rename_anim(t: String) -> String:
	t = clean(t)
	var lib := lib_of(cur)
	var was := cur.get_file()
	var full := lib + "/" + t if lib != "" else t
	if t == "":
		return "Type a name first"
	if full == cur:
		return ""
	if node.has_animation(full):
		return "That name is taken"
	# Godot's own rename also follows autoplay, blends and "next", so it has to happen while the library is in use.
	pose.rest()
	playing = false
	var ur: EditorUndoRedoManager = shell.ur()
	var old: AnimationLibrary = node.get_animation_library(lib)
	var now: AnimationLibrary = old.duplicate()
	var prop := "libraries/" + lib
	ur.create_action("Rename " + was, UndoRedo.MERGE_DISABLE, shell.root())
	ur.add_do_property(node, prop, now)
	ur.add_do_method(now, "rename_animation", was, t)
	ur.add_undo_method(now, "rename_animation", t, was)
	ur.add_undo_property(node, prop, old)
	ur.commit_action()
	cur = full
	shell.refresh()
	return ""


func set_length(v: float) -> void:
	alter("Length", func(a): a.length = maxf(v, .05), true)
	fit()


func set_loop(m: int) -> void:
	alter("Loop", func(a): a.loop_mode = m)


func next_loop() -> void:
	var m := (anim().loop_mode + 1) % 3
	set_loop(m)
	shell.toast(["Plays once", "Loops", "Plays back and forth"][m])


func set_speed(v: float) -> void:
	act("Speed", "", Callable(), [[node, "speed_scale", v]], true)


func set_auto(on: bool) -> void:
	act("Play when the game starts", "", Callable(), [[node, "autoplay", cur if on else ""]])


# ---- Moving through time ----
func show_pose() -> void:
	if shut or not is_instance_valid(node) or shell.view().one.get("kind") == "edit":
		return
	var a := anim()
	if a:
		pose.at(a, time)
	else:
		pose.rest()
	line.queue_redraw()
	shell.v3.overlay.queue_redraw()
	shell.v2.overlay.queue_redraw()
	shell.settings.refresh()


func scrub(t: float) -> void:
	playing = false
	time = clampf(t, 0, length())
	if key and absf(key.t - time) > .001:
		key = {}
	fill()
	show_pose()


func play() -> void:
	playing = not playing and anim() != null
	key = {}
	way = 1.0
	if playing and time >= length() - .01:
		time = 0
	fill()
	show_pose()


func to_start() -> void:
	scrub(0)
	line.reveal(0)


func _process(dt: float) -> void:
	if kb != UI.keyboard_height(shell):
		layout()
	if not playing:
		return
	var a := anim()
	if a == null or shell.view().one.get("kind") == "edit":
		playing = false
		fill()
		return
	var was := time
	var step: float = dt * (absf(node.speed_scale) if node.speed_scale != 0 else 1.0) * way
	time += step
	sounds(a, was, time)
	match a.loop_mode:
		Animation.LOOP_NONE:
			if time >= a.length:
				time = a.length
				playing = false
				fill()
		Animation.LOOP_LINEAR:
			if time >= a.length:
				time = fposmod(time, a.length)
				sounds(a, -.001, time)
		Animation.LOOP_PINGPONG:
			if time >= a.length:
				time = a.length
				way = -1.0
			elif time <= 0:
				time = 0
				way = 1.0
	show_pose()
	line.reveal(time)


func sounds(a: Animation, t0: float, t1: float) -> void:
	for r in pose.rows:
		if r.type == Animation.TYPE_AUDIO:
			for k in r.keys.size():
				if r.keys[k] >= t0 and r.keys[k] < t1:
					speaker.stream = a.audio_track_get_key_stream(r.i, k)
					speaker.play()


# ---- Rows and dots ----
func is_row(r: Dictionary) -> bool:
	return not picked.is_empty() and picked.path == r.path and picked.type == r.type


func is_key(r: Dictionary, t: float) -> bool:
	return (
		not key.is_empty() and key.path == r.path and key.type == r.type and absf(key.t - t) < .001
	)


func flows(r: Dictionary, k: int) -> bool:
	var a := anim()
	return (
		a != null
		and r.i < a.get_track_count()
		and k < a.track_get_key_count(r.i)
		and not steps(a, r)
		and a.track_get_key_transition(r.i, k) < 1000
	)


func steps(a: Animation, r: Dictionary) -> bool:
	return (
		r.type in [Animation.TYPE_METHOD, Animation.TYPE_AUDIO, Animation.TYPE_ANIMATION]
		or (
			r.type == Animation.TYPE_VALUE
			and a.value_track_get_update_mode(r.i) == Animation.UPDATE_DISCRETE
		)
	)


func the_row() -> Dictionary:
	for r in pose.rows:
		if is_row(r):
			return r
	return {}


# its place in the row, or -1
func the_key() -> int:
	var r := the_row()
	if r and key:
		for k in r.keys.size():
			if is_key(r, r.keys[k]):
				return k
	return -1


func pick_row(r: Dictionary) -> void:
	key = {}
	picked = {"path": r.path, "type": r.type}
	go_to(r.node)


func pick_key(r: Dictionary, k: int) -> void:
	playing = false
	time = clampf(r.keys[k], 0, length())
	picked = {"path": r.path, "type": r.type}
	key = {"path": r.path, "type": r.type, "t": r.keys[k]}
	go_to(r.node)
	show_pose()


func unpick() -> void:
	key = {}
	picked = {}
	fill()
	line.queue_redraw()


func go_to(n: Node) -> void:
	if is_instance_valid(n) and n != shell.sel and (n == shell.root() or n.owner == shell.root()):
		shell.jump_to(n)
	else:
		refresh()


func said(t: float) -> String:
	return str(snappedf(t, .01)) + " s"


func move_key(r: Dictionary, k: int, t: float) -> void:
	if absf(r.keys[k] - t) < .001:
		return
	playing = false
	time = t
	key = {"path": r.path, "type": r.type, "t": t}
	picked = {"path": r.path, "type": r.type}
	var on_move_key := func(a):
		var v: Variant = a.track_get_key_value(r.i, k)
		var e: float = a.track_get_key_transition(r.i, k)
		a.track_remove_key(r.i, k)
		a.track_insert_key(r.i, t, v, e)
		a.length = maxf(a.length, t)
	alter("Move key", on_move_key)


func delete_key() -> void:
	var r := the_row()
	var k := the_key()
	key = {}
	alter("Delete key", func(a): a.track_remove_key(r.i, k))


func ease_key(v: float) -> void:
	var r := the_row()
	var k := the_key()
	alter("Change motion", func(a): a.track_set_key_transition(r.i, k, v))


func flip_key() -> void:
	var r := the_row()
	var k := the_key()
	var on_show_or_hide := func(a): a.track_set_key_value(r.i, k, not a.track_get_key_value(r.i, k))
	alter("Show or hide", on_show_or_hide)


func copy_key() -> void:
	var a := anim()
	var r := the_row()
	var k := the_key()
	clip = {
		"path": r.path,
		"type": r.type,
		"prop": r.prop,
		"v": a.track_get_key_value(r.i, k),
		"e": a.track_get_key_transition(r.i, k),
		"steps": steps(a, r)
	}
	key = {}
	picked = {}
	refresh()
	shell.toast("Copied. Move the red marker, then tap Paste")


func paste_key() -> void:
	var to := the_row()
	if to.is_empty() or to.lock or to.type != clip.type or to.prop != clip.prop:
		to = {}
		for r in pose.rows:
			if r.path == clip.path and r.type == clip.type:
				to = r
	var path: String = to.path if to else clip.path
	picked = {"path": path, "type": clip.type}
	key = picked.merged({"t": time})
	var on_paste_key := func(a):
		var i: int = to.i if to else a.add_track(clip.type)
		if to.is_empty():
			a.track_set_path(i, path)
			if clip.type == Animation.TYPE_VALUE and clip.steps:
				a.value_track_set_update_mode(i, Animation.UPDATE_DISCRETE)
		a.track_insert_key(i, time, clip.v, clip.e)
	alter("Paste key", on_paste_key)


func delete_row() -> void:
	var r := the_row()
	picked = {}
	key = {}
	alter("Delete row", func(a): a.remove_track(r.i))


func retarget(n: Node) -> void:
	var r := the_row()
	var p: String = (
		str(pose.base.get_path_to(n))
		+ (
			(
				":"
				+ r.path.get_slice(":", 1)
				+ (":" + r.path.get_slice(":", 2) if r.path.get_slice_count(":") > 2 else "")
			)
			if ":" in r.path
			else ""
		)
	)
	picked.path = p
	alter("Use for " + n.name, func(a): a.track_set_path(r.i, p))


# ---- Adding keys ----
# Something changed in the level or in Settings. If it belongs in the animation, swap that change for a key.
func edited(n: Node, props: Array) -> void:
	if (
		shut
		or "name" in props
		or anim() == null
		or n == node
		or not is_instance_valid(n)
		or not n.is_inside_tree()
	):
		return
	# an ordinary change to the level
	if not recording and not pose.shown(n, props):
		return
	var h: UndoRedo = shell.hist()
	if h == null or not h.has_undo():
		return
	playing = false
	time = snappedf(time, .001)
	# pinned to another place on the screen
	var smooth: bool = not ("transform" in props or "offset_left" in props)
	var fixed := props.any(func(p): return p.begins_with("anchor_"))
	var list := props if fixed else plain(n, props)
	var after := {}
	for p in list:
		after[p] = value(n, p)
	var to: Transform3D = n.transform if n is Node3D else Transform3D()
	h.undo()
	var changed := []
	for p in list:
		if n is Node3D and "transform" in props:
			var was: Transform3D = n.transform
			if {
				"position": not was.origin.is_equal_approx(to.origin),
				"rotation":
				not was.basis.get_rotation_quaternion().is_equal_approx(
					to.basis.get_rotation_quaternion()
				),
				"scale": not was.basis.get_scale().is_equal_approx(to.basis.get_scale())
			}[p]:
				changed.append(p)
		elif not is_same(value(n, p), after[p]) and value(n, p) != after[p]:
			changed.append(p)
	if changed.is_empty():
		h.redo()
		show_pose()
		return
	pose.rest()
	var keys := []
	var sets := []
	for p in changed:
		var m: BaseMaterial3D = after[p] if after[p] is BaseMaterial3D else null
		if (
			not fixed
			and m
			and p.begins_with("surface_material_override/")
			and (recording or pose.animated(n, p + ":albedo_color"))
		):
			keys.append(color_key(n, p, m.albedo_color, sets))
		elif not fixed and keyable(n, p) and (recording or pose.animated(n, p)):
			keys.append([n, p, after[p], value(n, p)])
		else:
			sets.append([n, p, after[p]])
	if keys.is_empty():
		act("Change " + n.name, "", Callable(), sets, smooth)
	else:
		if not recording:
			shell.toast("Key added at " + said(time))
		put(keys, sets, smooth)


static func plain(n: Node, props: Array) -> Array:
	var out := []
	for p in props:
		var to: Array = (
			["position", "rotation", "scale"]
			if p in ["transform", "basis", "global_transform"]
			else ["position", "size"] if n is Control and p in Pose.LAYOUT else [p]
		)
		for x in to:
			if not x in out:
				out.append(x)
	return out


static func value(n: Node, prop: String) -> Variant:
	var v: Variant = n.get_indexed(":" + prop)
	if v == null and prop.begins_with("theme_override_colors/"):
		return n.get_theme_color(prop.get_file())
	if v == null and prop.begins_with("theme_override_font_sizes/"):
		return n.get_theme_font_size(prop.get_file())
	return v


static func keyable(n: Node, prop: String) -> bool:
	var matches := func(x): return prop.begins_with(x)
	if (
		(
			prop
			in [
				"name",
				"script",
				"owner",
				"unique_name_in_owner",
				"scene_file_path",
				"editor_description",
				"top_level",
				"rotation_edit_mode",
				"rotation_order"
			]
		)
		or (
			[
				"anchor",
				"offset_",
				"grow_",
				"process_",
				"metadata",
				"physics_interpolation",
				"layout_",
				"auto_translate"
			]
			. any(matches)
		)
	):
		return false
	var v: Variant = value(n, prop)
	return (
		(
			typeof(v)
			in [
				TYPE_BOOL,
				TYPE_INT,
				TYPE_FLOAT,
				TYPE_STRING,
				TYPE_VECTOR2,
				TYPE_VECTOR2I,
				TYPE_VECTOR3,
				TYPE_VECTOR3I,
				TYPE_VECTOR4,
				TYPE_COLOR,
				TYPE_RECT2,
				TYPE_QUATERNION
			]
		)
		or v is Texture2D
		or v is Mesh
	)


# A color on a 3D object lives in its material. The object needs a material of its own, or others would change along.
func color_key(n: MeshInstance3D, p: String, c: Color, sets: Array) -> Array:
	var m: BaseMaterial3D = n.get(p) if n.get(p) is BaseMaterial3D else null
	var here: String = shell.root().scene_file_path + "::"
	var used := 0
	for x: MeshInstance3D in shell.root().find_children("*", "MeshInstance3D", true, false):
		for i in x.get_surface_override_material_count():
			if m and x.get_surface_override_material(i) == m:
				used += 1
	if m == null or used > 1 or (m.resource_path != "" and not m.resource_path.begins_with(here)):
		var from := n.get_active_material(p.get_file().to_int()) as BaseMaterial3D
		m = from.duplicate() if from else StandardMaterial3D.new()
		sets.append([n, p, m])
	return [n, p + ":albedo_color", c, m.albedo_color]


# keys is [[node, property, value, the level's own value]]
func put(keys: Array, sets := [], merge := false) -> void:
	var b: Animation = anim().duplicate()
	var said_n := []
	var last := {}
	for k in keys:
		last = put_one(b, k[0], k[1], k[2], k[3])
		said_n.append(Pose.word(k[1], k[0]).to_lower())
	if last:
		picked = {"path": last.path, "type": last.type}
		key = picked.merged({"t": time}) if keys.size() == 1 else {}
	var on_and_more := func(l): l.add_animation(cur.get_file(), b)
	act(
		(
			"Key %s %s%s"
			% [keys[0][0].name, ", ".join(said_n), "" if sets.is_empty() else " and more"]
		),
		lib_of(cur),
		on_and_more,
		sets,
		merge
	)
	line.reveal_row(maxi(0, pose.rows.find_custom(is_row)))


func put_one(a: Animation, n: Node, prop: String, v: Variant, was: Variant) -> Dictionary:
	pose.read(a)
	var bent := pose.curves(n, prop)
	if bent:
		for r in bent:
			var x: float = v if r.prop == prop else v[Pose.PARTS[r.prop.get_slice(":", 1)]]
			var at := a.track_find_key(r.i, time, Animation.FIND_MODE_APPROX)
			if at >= 0:
				a.bezier_track_set_key_value(r.i, at, x)
			else:
				a.bezier_track_insert_key(r.i, time, x)
		return bent[0]
	var r := pose.find(n, prop)
	if r and r.lock:
		shell.toast("This row is locked")
		return r
	if r.is_empty():
		var i := a.add_track(Animation.TYPE_VALUE)
		a.track_set_path(i, str(pose.base.get_path_to(n)) + ":" + prop)
		r = pose.row(a, i)
		if typeof(v) in [TYPE_BOOL, TYPE_STRING, TYPE_OBJECT]:
			a.value_track_set_update_mode(i, Animation.UPDATE_DISCRETE)
		# it starts from where it is in the level
		if time > .001:
			a.track_insert_key(i, 0, was, 1.0 if steps(a, r) else -2.0)
	if r.prop == "quaternion" and v is Vector3:
		v = Basis.from_euler(v).get_rotation_quaternion()
	elif r.prop == "rotation_degrees" and prop == "rotation":
		v = v * (180.0 / PI)
	var e := 1.0 if steps(a, r) else -2.0  # move like the dot before it
	var before := a.track_find_key(r.i, time, Animation.FIND_MODE_NEAREST)
	if before >= 0:
		e = a.track_get_key_transition(r.i, before)
	a.track_insert_key(r.i, time, v, e)
	return r


func add_key(n: Node, prop: String, v: Variant = null) -> void:
	playing = false
	time = snappedf(time, .001)
	var now: Variant = value(n, prop)
	put([[n, prop, v if v != null else now, now]])


func add_color(n: Node) -> void:
	var t: Array = shell.settings.color_target(n)
	if not t[0] is MeshInstance3D:
		add_key(t[0], t[1])
		return
	var m := t[0].get_active_material(0) as BaseMaterial3D
	var c := m.albedo_color if m else Color.WHITE
	pose.rest()
	var sets := []
	var k := color_key(t[0], t[1], c, sets)
	put([k], sets)


# [text, icon, what it does]
func common(n: Node) -> Array:
	var out := []
	for p in [
		["position", "move"],
		["rotation", "turn"],
		["scale", "size"],
		["size", "size"],
		["light_energy", "sun"],
		["frame", "film"],
		["text", "text"]
	]:
		if p[0] in n and keyable(n, p[0]):
			out.append([Pose.word(p[0], n), p[1], add_key.bind(n, p[0])])
	if shell.settings.color_target(n):
		out.append(["Color", "color", add_color.bind(n)])
	if "visible" in n:
		out.append(["Show", "eye", add_key.bind(n, "visible", true)])
		out.append(["Hide", "eye_off", add_key.bind(n, "visible", false)])
	return out


func event_key(type: int, path: String, what: String, v: Variant, more := Callable()) -> void:
	playing = false
	time = snappedf(time, .001)
	picked = {"path": path, "type": type}
	key = picked.merged({"t": time})
	var i := -1
	for r in pose.rows:
		if is_row(r):
			i = r.i
	var callback := func(a):
		var to := i
		if to < 0:
			to = a.add_track(type)
			a.track_set_path(to, path)
		if type == Animation.TYPE_AUDIO:
			a.audio_track_insert_key(to, time, v)
		else:
			a.track_insert_key(to, time, v)
	alter(what, callback, false, [], more)


func add_call(n: Node, method: String) -> void:
	event_key(
		Animation.TYPE_METHOD,
		str(pose.base.get_path_to(n)),
		"Call " + method,
		{"method": StringName(method), "args": []}
	)


func add_sound(f: String) -> void:
	var s := load(f) as AudioStream
	var r: Node = shell.root()
	if s == null:
		shell.toast("Godot can't use that file")
		return
	var is_player := func(n):
		return n is AudioStreamPlayer or n is AudioStreamPlayer2D or n is AudioStreamPlayer3D
	var to: Node = shell.sel if is_player.call(shell.sel) else null
	if to == null:
		for n in r.find_children("*", "AudioStreamPlayer", true, false):
			if n.owner == r:
				to = n
				break
	if to:
		event_key(Animation.TYPE_AUDIO, str(pose.base.get_path_to(to)), "Add sound", s)
		return
	var p := AudioStreamPlayer.new()
	p.name = "Sounds"
	var i := 2
	while r.has_node(NodePath(p.name)):
		p.name = "Sounds %d" % i
		i += 1
	var on_add_sound := func(ur):
		ur.add_do_method(r, "add_child", p, true)
		ur.add_do_property(p, "owner", r)
		ur.add_do_reference(p)
		ur.add_undo_method(r, "remove_child", p)
	event_key(
		Animation.TYPE_AUDIO,
		String(p.name) if pose.base == r else str(pose.base.get_path_to(r)).path_join(p.name),
		"Add sound",
		s,
		on_add_sound
	)


# ---- The interface ----
func refresh() -> void:
	if shut:
		return
	if not is_instance_valid(node) or not node.is_inside_tree():
		shell.close_editor.call_deferred()
		return
	if anim() == null:
		cur = first_name()
		time = 0
		playing = false
		fit.call_deferred()
	pose.read(anim())
	time = clampf(time, 0, length())
	if the_row().is_empty():
		picked = {}
	if key and the_key() < 0:
		key = {}
	fill()
	line.settle()
	var s: Control = shell.settings
	if s.visible and is_instance_valid(shell.sel) and s.node != shell.sel:
		s.show_node(shell.sel)
	show_pose.call_deferred()  # after edited() has seen what the person did


func sheet(page: String, a: Variant = null) -> void:
	var p: Control = Panel_.new()
	p.shell = shell
	p.ed = self
	shell.show_sheet(p)
	if page == "key":
		p.key_page(a)
	else:
		p.call(page)


func ask_key() -> void:
	var n: Node = shell.sel if is_instance_valid(shell.sel) and shell.sel != node else null
	playing = false
	sheet("key", n)


func record() -> void:
	recording = not recording
	fill()
	shell.toast("Recording. What you change becomes a key" if recording else "Recording is off")


func fill() -> void:
	var a := anim()
	var narrow := size.x < 900 * UI.S
	var r := the_row()
	var k := the_key()
	var now := str(
		[
			cur,
			recording,
			playing,
			a.loop_mode if a else 0,
			length(),
			key,
			picked,
			clip.is_empty(),
			rows().size(),
			narrow,
			a.track_get_key_transition(r.i, k) if a and k >= 0 else 0,
			a.track_get_key_value(r.i, k) if a and k >= 0 and steps(a, r) else 0,
			shell.sel,
			shell.settings.visible
		]
	)
	if now == looks:
		return
	looks = now
	for b in [head, foot]:
		for c in b.get_children():
			b.remove_child(c)
			c.queue_free()
	line.visible = a != null
	for c in middle.get_children():
		if c != line:
			middle.remove_child(c)
			c.queue_free()
	var done := UI.button("Done", "check", shell.close_editor, "main")
	if a == null:
		empty(done)
		return
	var name_b := UI.button(cur, "down", sheet.bind("home"), "fill")
	name_b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_b.custom_minimum_size.x = (140 if narrow else 190) * UI.S
	name_b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_b.clip_text = true
	name_b.tooltip_text = "Animations"
	var rec := UI.button(
		"" if narrow else "Recording" if recording else "Record",
		"record",
		record,
		"main" if recording else "fill"
	)
	rec.tooltip_text = "Record"
	if not recording:
		for c in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
			rec.add_theme_color_override(c, UI.ACCENT)
	var add := UI.button("Key" if narrow else "Add key", "plus", ask_key, "fill")
	add.tooltip_text = "Add key"
	var first := UI.button("", "start", to_start)
	first.tooltip_text = "Back to start"
	var go := UI.button("", "stop" if playing else "play", play, "on")
	go.tooltip_text = "Stop" if playing else "Play"
	var again := UI.button(
		"", ["loop", "loop", "slide"][a.loop_mode], next_loop, "on" if a.loop_mode else ""
	)
	again.tooltip_text = "Loop"
	var set_b := UI.button(
		"" if narrow else "Settings",
		"sliders",
		shell.open_settings,
		"on" if shell.settings.visible else ""
	)
	set_b.tooltip_text = "Settings"
	for x in [name_b, first, go, again, UI.gap(), rec, add, set_b, done]:
		head.add_child(x)
	var words := UI.label("", 15, UI.SUB)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.clip_text = true
	if k >= 0:
		words.text = "  %s, %s" % [r.word if narrow else said_key(a, r, k), said(r.keys[k])]
		foot.add_child(words)
		if r.lock:
			words.text += "  Made in desktop Godot, so it stays as it is"
		else:
			if not steps(a, r):
				var e := a.track_get_key_transition(r.i, k)
				if narrow:
					words.hide()
					words.size_flags_horizontal = 0
					foot.add_child(UI.gap())
				for x in EASES:
					foot.add_child(
						UI.button(
							x[0], "", ease_key.bind(x[1]), "on" if same_ease(e, x[1]) else "fill"
						)
					)
			elif a.track_get_key_value(r.i, k) is bool:
				var on: bool = a.track_get_key_value(r.i, k)
				foot.add_child(
					UI.button(
						(
							("Shown" if on else "Hidden")
							if r.prop == "visible"
							else "On" if on else "Off"
						),
						"eye" if on else "eye_off",
						flip_key,
						"fill"
					)
				)
			var c := UI.button("", "copy", copy_key)
			c.tooltip_text = "Copy key"
			var d := UI.button("", "trash", delete_key)
			d.tooltip_text = "Delete key"
			foot.add_child(c)
			foot.add_child(d)
	elif r:
		foot.add_child(words)
		words.text = "  " + r.title
		if r.lock:
			words.text += "  Made in desktop Godot, so it stays as it is"
		else:
			var n: Node = shell.sel
			if r.missing:
				words.text = (
					"  %s is not there any more%s"
					% [
						r.who,
						(
							""
							if is_instance_valid(n) and n != node
							else ". Tap the object that should do this"
						)
					]
				)
				if is_instance_valid(n) and n != node:
					foot.add_child(
						UI.button("Use for " + n.name, "right", retarget.bind(n), "main")
					)
			elif r.prop != "":
				var on_key := func():
					add_key(
						r.node,
						"rotation" if r.prop in ["quaternion", "rotation_degrees"] else r.prop
					)
				foot.add_child(UI.button("Add key here", "key", on_key, "fill"))
			foot.add_child(UI.button("Delete row", "trash", delete_row, "fill"))
	else:
		foot.add_child(words)
		words.text = (
			"  "
			+ (
				"Tap a dot to change it, or drag it to another time"
				if rows()
				else (
					"Move the red marker, then move something in the level"
					if recording
					else "Tap Record, then move things in the level"
				)
			)
		)
	if clip and k < 0:
		foot.add_child(UI.button("Paste", "keep", paste_key, "fill"))
	for z in [["minus", 1 / 1.5, "Show more time"], ["plus", 1.5, "Show less time"]]:
		var b := UI.button("", z[0], line.zoom.bind(z[1]))
		b.tooltip_text = z[2]
		foot.add_child(b)
	for x in [head, foot]:
		UI.squeeze(x, size.x - 24 * UI.S)


static func same_ease(a: float, b: float) -> bool:
	return (
		a > 1000
		if b > 1000
		else (
			a < 0
			if b < 0
			else (
				is_equal_approx(a, 1)
				if b == 1
				else a > 1 and a <= 1000 if b > 1 else a >= 0 and a < 1
			)
		)
	)


func said_key(a: Animation, r: Dictionary, k: int) -> String:
	if r.type == Animation.TYPE_METHOD:
		return "%s: %s()" % [r.who, a.track_get_key_value(r.i, k).get("method", "")]
	if r.type == Animation.TYPE_AUDIO:
		var s := a.audio_track_get_key_stream(r.i, k)
		return "Sound: " + (s.resource_path.get_file() if s else "")
	return r.title


# nothing here yet: lead straight in
func empty(done: Button) -> void:
	for x in [UI.label("  Animate", 18, UI.INK, true), UI.gap(), done]:
		head.add_child(x)
	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", int(8 * UI.S))
	flow.add_theme_constant_override("v_separation", int(8 * UI.S))
	for t in ideas():
		var b := UI.button(t, "film", new_anim.bind(t), "fill")
		b.custom_minimum_size = Vector2(120, 56) * UI.S
		flow.add_child(b)
	var own := UI.button("My own name", "text", sheet.bind("new_page"), "main")
	own.custom_minimum_size.y = 56 * UI.S
	flow.add_child(own)
	var l := UI.label("Make your first animation. What is it for?", 18)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var v := UI.row([l, flow], true)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", int(16 * UI.S))
	v.set_anchors_preset(PRESET_FULL_RECT)
	middle.add_child(v)
