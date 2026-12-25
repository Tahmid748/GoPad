@tool
extends "res://addons/gopad/scene/editors/docked_editor.gd"
# Frames: the pictures and animations of an AnimatedSprite2D or AnimatedSprite3D.
# What plays in the level is a stand-in, so looking at an animation never changes the scene.

const Pick := preload("res://addons/gopad/file_system/file_picker.gd")
const Cut := preload("res://addons/gopad/scene/editors/sprite_sheet_slicer.gd")
const LOOKS := [
	"sprite_frames",
	"centered",
	"offset",
	"flip_h",
	"flip_v",
	"self_modulate",
	"light_mask",
	"texture_filter",
	"texture_repeat",
	"material",
	"pixel_size",
	"axis",
	"billboard",
	"transparent",
	"shaded",
	"double_sided",
	"no_depth_test",
	"fixed_size",
	"alpha_cut",
	"render_priority",
	"material_override",
	"layers"
]
var anim := &"default"
var at := 0  # the chosen frame
var playing := true
var shown := 0  # the frame on show
var clock := 0.0
var way := 1
var twin: Node
var strip: Strip
var face: Button
var built := []


func start() -> String:
	anim = node.animation
	open_panel()
	refresh()
	return ""


func stop() -> void:
	undress()


func frames() -> SpriteFrames:
	return node.sprite_frames


func count() -> int:
	return frames().get_frame_count(anim) if frames() and frames().has_animation(anim) else 0


func bare() -> bool:
	var matches := func(a): return frames().get_frame_count(a) == 0
	return frames() == null or Array(frames().get_animation_names()).all(matches)


func picture(i: int) -> Texture2D:
	return frames().get_frame_texture(anim, i) if i >= 0 and i < count() else null


func is_sharp() -> bool:
	return node.texture_filter == sharp_value(true)


func sharp_value(on: bool) -> int:
	if node is Node3D:
		return (
			BaseMaterial3D.TEXTURE_FILTER_NEAREST
			if on
			else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		)
	return TEXTURE_FILTER_NEAREST if on else TEXTURE_FILTER_PARENT_NODE


# ---- The panel ----
func refresh() -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	if frames() and not frames().has_animation(anim):
		var names := frames().get_animation_names()
		anim = (
			node.animation
			if frames().has_animation(node.animation)
			else StringName(names[0]) if names else &""
		)
	at = clampi(at, 0, maxi(0, count() - 1))
	shown = clampi(shown, 0, maxi(0, count() - 1))
	dress()
	var now := [frames(), anim, at, playing, node.autoplay, node.texture_filter, node.name]
	if now != built:
		built = now
		build()


func edited(n: Node, _p: Array) -> void:
	if n == node:
		dress()
		if strip:
			strip.queue_redraw()


func build() -> void:
	var add := [
		choice("Pictures", "One picture for each frame", "image", add_pictures),
		choice("Sprite sheet", "One picture with all the frames in it", "grid", add_sheet)
	]
	if bare():
		strip = null
		face = null
		fill(
			[
				UI.row(
					[
						title(node.name),
						UI.label("Add the pictures to animate", 16, UI.SUB),
						UI.gap(),
						done_button()
					]
				),
				UI.row(add, UI.phone and not UI.wide)
			]
		)
		return
	var which := UI.button(String(anim), "down", animations, "fill")
	which.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	which.tooltip_text = "Animations"
	var rows := [
		UI.row(
			[
				title(node.name),
				UI.label("Animation", 15, UI.SUB),
				which,
				UI.button("New", "plus", new_animation),
				UI.gap(),
				done_button()
			]
		)
	]
	rows.append_array(file_note(frames()))
	if count() == 0:
		strip = null
		face = null
		rows.append(UI.row(add, UI.phone and not UI.wide))
	else:
		var keep := strip.off if strip else 0.0
		strip = Strip.new()
		strip.ed = self
		strip.off = keep
		strip.size_flags_horizontal = SIZE_EXPAND_FILL
		face = UI.button("", "", play_or_stop, "fill")
		face.tooltip_text = "Stop" if playing else "Play it here"
		face.custom_minimum_size = Vector2(112, 104) * UI.S
		face.draw.connect(draw_face)
		var plus := UI.button("Add", "plus", add_page, "tile")
		plus.tooltip_text = "Add frames"
		plus.custom_minimum_size = Vector2(72, 104) * UI.S
		rows.append(UI.row([face, strip, plus]))
	var tools := []
	if count():
		var hold := UI.label("%sx" % str(snappedf(length(at), .01)), 16, UI.INK, true)
		hold.custom_minimum_size.x = 38 * UI.S
		hold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var less := UI.button("−", "", hold_for.bind(-.5), "fill")
		less.tooltip_text = "Hold this frame shorter"
		var more := UI.button("+", "", hold_for.bind(.5), "fill")
		more.tooltip_text = "Hold this frame longer"
		tools = [
			UI.button("Copy", "copy", copy_frame, "fill"),
			UI.button("Delete", "trash", delete_frame, "fill"),
			UI.row([UI.label("  Hold", 16), less, hold, more])
		]
	var on_speed := func(v):
		change("Animation speed", func(f): f.set_animation_speed(anim, v), {}, true)
	var on_repeat := func(on): change("Repeat", func(f): f.set_animation_loop(anim, on))
	var on_starts_by_itself := func(on):
		shell.set_prop(
			"Starts by itself",
			node,
			{"animation": anim, "autoplay": String(anim), "frame": 0} if on else {"autoplay": ""}
		)
	var on_sharp_pixels := func(on):
		shell.set_prop("Sharp pixels", node, {"texture_filter": sharp_value(on)})
	tools.append_array(
		[
			number("Speed", frames().get_animation_speed(anim), 0, 1, on_speed),
			toggle("Repeat", frames().get_animation_loop(anim), on_repeat),
			toggle("Starts by itself", node.autoplay == String(anim), on_starts_by_itself),
			toggle("Sharp pixels", is_sharp(), on_sharp_pixels)
		]
	)
	var code := short(UI.label(play_code(), 15, UI.ACCENT), 44, 360)
	var on_copy := func():
		DisplayServer.clipboard_set(play_code())
		shell.toast("Copied. Paste it in a script")
	var cp := UI.button("", "copy", on_copy)
	cp.tooltip_text = "Copy this line"
	tools.append(UI.row([UI.label("  How do I play it?", 15, UI.SUB), code, cp]))
	rows.append(flow(tools))
	fill(rows)


func play_code() -> String:
	var r: Node = shell.root()
	var call_it := 'play("%s")' % String(anim).c_escape()
	if node == r:
		return call_it
	var p := String(r.get_path_to(node))
	var matches_2 := func(x): return x.is_valid_ascii_identifier()
	return ("$%s." % p if Array(p.split("/")).all(matches_2) else '$"%s".' % p) + call_it


func draw_face() -> void:
	var t := picture(shown)
	face.texture_filter = TEXTURE_FILTER_NEAREST if is_sharp() else TEXTURE_FILTER_LINEAR
	if t:
		put(face, t, Rect2(Vector2(6, 6) * UI.S, face.size - Vector2(12, 12) * UI.S))
	var c := Vector2(20, face.size.y - 20 * UI.S)
	c.x *= UI.S
	face.draw_circle(c, 15 * UI.S, UI.PANEL, true, -1, true)
	var ic := UI.icon("stop" if playing else "play", 18)
	face.draw_texture(ic, c - ic.get_size() / 2)


static func put(on: Control, t: Texture2D, r: Rect2) -> void:
	var s := t.get_size()
	if s.x <= 0 or s.y <= 0:
		return
	s *= minf(r.size.x / s.x, r.size.y / s.y)
	on.draw_texture_rect(t, Rect2(r.get_center() - s / 2, s), false)


# ---- Playing it here ----
func play_or_stop() -> void:
	playing = not playing
	clock = 0.0
	way = 1
	shown = 0 if playing else at
	refresh()


func choose(i: int) -> void:
	at = i
	shown = i
	playing = false
	refresh()


func length(i: int) -> float:
	return frames().get_frame_duration(anim, i)


func _process(dt: float) -> void:
	super(dt)
	if not is_instance_valid(node) or not is_instance_valid(twin):
		return
	var n := count()
	var was := shown
	if playing and n > 1:
		clock += dt * frames().get_animation_speed(anim)
		var mode := frames().get_animation_loop_mode(anim)
		for i in 100:
			# rest a moment, then show it again
			var last := shown == n - 1 and mode == SpriteFrames.LOOP_NONE
			var d := (
				maxf(length(shown), .01)
				+ (frames().get_animation_speed(anim) * .7 if last else 0.0)
			)
			if clock < d:
				break
			clock -= d
			if mode == SpriteFrames.LOOP_PINGPONG:
				if shown + way < 0 or shown + way >= n:
					way = -way
				shown += way
			else:
				shown = (shown + 1) % n
	if was != shown or twin.frame != shown:
		twin.frame = shown
		if face:
			face.queue_redraw()
			strip.queue_redraw()


# the stand-in looks like the node, which itself is not drawn while this is open
func dress() -> void:
	if count() == 0:
		undress()
		return
	if not is_instance_valid(twin):
		twin = ClassDB.instantiate(node.get_class())
		node.add_child(twin, false, INTERNAL_MODE_FRONT)
	for k in LOOKS:
		if k in node:
			twin.set(k, node.get(k))
	if twin.animation != anim:
		twin.animation = anim
	twin.frame = shown
	if node is CanvasItem:
		RenderingServer.canvas_item_set_self_modulate(node.get_canvas_item(), Color(1, 1, 1, 0))
	else:
		RenderingServer.instance_set_visible(node.get_instance(), false)


func undress() -> void:
	if not is_instance_valid(twin):
		return
	if twin.get_parent():
		twin.get_parent().remove_child(twin)
	twin.queue_free()
	twin = null
	if not is_instance_valid(node):
		return
	if node is CanvasItem:
		RenderingServer.canvas_item_set_self_modulate(node.get_canvas_item(), node.self_modulate)
	else:
		RenderingServer.instance_set_visible(
			node.get_instance(), node.is_inside_tree() and node.is_visible_in_tree()
		)


# ---- Changing it. Always on a copy, so undo, other sprites and the running game are right. ----
func change(what: String, how: Callable, more := {}, merge := false) -> void:
	var f: SpriteFrames = frames().duplicate() if frames() else SpriteFrames.new()
	how.call(f)
	var v := {
		"sprite_frames": f,
		"animation": node.animation,
		"autoplay": node.autoplay,
		"frame": node.frame
	}
	v.merge(more, true)
	if not f.has_animation(v.animation):
		v.animation = StringName(f.get_animation_names()[0])
		v.frame = 0
	if v.autoplay != "" and not f.has_animation(v.autoplay):
		v.autoplay = ""
	v.frame = clampi(v.frame, 0, maxi(0, f.get_frame_count(v.animation) - 1))
	shell.set_prop(what, node, v, merge)


func add_page() -> void:
	var p := pop()
	p.page(
		"Add frames",
		Callable(),
		[],
		UI.row(
			[
				choice("Pictures", "One picture for each frame", "image", add_pictures),
				choice("Sprite sheet", "One picture with all the frames in it", "grid", add_sheet)
			],
			true
		)
	)


func add_pictures() -> void:
	Pick.pick(shell, "Picture", func(p): add_frames(p.map(func(f): return load(f))), true)


func add_sheet() -> void:
	Pick.pick(shell, "Picture", func(p): Cut.frames(shell, load(p[0]), add_frames))


func add_frames(list: Array) -> void:
	var more := {}
	var n := count()
	var fresh := bare()
	list = list.filter(func(t): return t is Texture2D)
	if list.is_empty() or not is_instance_valid(node):
		return
	if anim == &"":
		anim = &"default"
	# the first ones: make it work right away
	if fresh:
		more = {"animation": anim, "autoplay": String(anim), "frame": 0}
		var s: Vector2 = list[0].get_size()
		if maxf(s.x, s.y) <= 64:
			more.texture_filter = sharp_value(true)
	at = n
	playing = true
	shown = 0
	clock = 0.0
	var how := func(f: SpriteFrames):
		if not f.has_animation(anim):
			f.add_animation(anim)
		if n == 0 and f.get_animation_speed(anim) == 5.0:
			f.set_animation_speed(anim, 8)
		for t in list:
			f.add_frame(anim, t)
	change("Add frames", how, more)


func copy_frame() -> void:
	var i := at
	playing = false
	at = i + 1
	shown = at
	var on_copy_frame := func(f):
		f.add_frame(anim, f.get_frame_texture(anim, i), f.get_frame_duration(anim, i), i + 1)
	change("Copy frame", on_copy_frame)


func delete_frame() -> void:
	var i := at
	at = mini(i, maxi(0, count() - 2))
	shown = at
	change("Delete frame", func(f): f.remove_frame(anim, i))


func hold_for(by: float) -> void:
	var i := at
	var d := maxf(.5, length(i) + by)
	if d != length(i):
		change("Hold frame", func(f): f.set_frame(anim, i, f.get_frame_texture(anim, i), d))


func reorder(a: int, b: int) -> void:
	at = b
	shown = b
	playing = false
	if a == b:
		refresh()
		return
	var on_move_frame := func(f):
		var t: Texture2D = f.get_frame_texture(anim, a)
		var d: float = f.get_frame_duration(anim, a)
		f.remove_frame(anim, a)
		f.add_frame(anim, t, d, b)
	change("Move frame", on_move_frame)


# ---- Animations ----
func animations() -> void:
	var p := pop()
	var v := VBoxContainer.new()
	for a in frames().get_animation_names():
		var n := frames().get_frame_count(a)
		var on_film := func():
			shell.sheet.hide()
			go(a)
		var b: Button = p.line(
			"%s   (%d frame%s)" % [a, n, "" if n == 1 else "s"],
			"film",
			on_film,
			"on" if a == String(anim) else "fill"
		)
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.set_meta("animation", a)
		var convert := func(t):
			var x := UI.button("", t[0], t[2], "fill")
			x.tooltip_text = "%s %s" % [t[1], a]
			x.custom_minimum_size.y = 52 * UI.S
			return x
		var tools := (
			[
				["text", "Rename", rename_animation.bind(p, a)],
				["copy", "Copy", copy_animation.bind(p, a)],
				["trash", "Delete", delete_animation.bind(p, a)]
			]
			. map(convert)
		)
		v.add_child(UI.row([b] + tools))
	p.page(
		"Animations", Callable(), [UI.button("New", "plus", new_animation, "main")], UI.scroll(v)
	)


func go(a: StringName) -> void:
	anim = a
	at = 0
	shown = 0
	clock = 0.0
	way = 1
	playing = true
	refresh()


func tidy(n: String) -> String:
	return n.replace("/", "_").replace(",", "_").replace(":", "_").replace('"', "")


func new_animation() -> void:
	var on_make_animation := func(n):
		n = tidy(n)
		if frames().has_animation(n):
			return "That name is taken"
		shell.sheet.hide()
		anim = n
		at = 0
		shown = 0
		var on_new_animation_2 := func(f):
			f.add_animation(n)
			f.set_animation_speed(n, 8)
		change("New animation", on_new_animation_2)
		return ""
	pop().ask("New animation", "", "Make animation", Callable(), on_make_animation)


func rename_animation(p: Files, a: StringName) -> void:
	var on_rename := func(n):
		n = tidy(n)
		if n == String(a):
			animations()
			return ""
		if frames().has_animation(n):
			return "That name is taken"
		var more := {}
		if node.animation == a:
			more.animation = StringName(n)
		if node.autoplay == String(a):
			more.autoplay = n
		if anim == a:
			anim = n
		change("Rename animation", func(f): f.rename_animation(a, n), more)
		animations()
		return ""
	p.ask("Rename", a, "Rename", animations, on_rename)


func copy_animation(_p: Files, a: StringName) -> void:
	var n := "%s 2" % a
	var i := 3
	while frames().has_animation(n):
		n = "%s %d" % [a, i]
		i += 1
	change("Copy animation", func(f): f.duplicate_animation(a, n))
	animations()


func delete_animation(_p: Files, a: StringName) -> void:
	var only := frames().get_animation_names().size() == 1
	var on_delete_animation := func(f):
		f.remove_animation(a)
		if only:
			f.add_animation("default")
	change("Delete animation", on_delete_animation)
	shell.toast("Deleted. Undo brings it back")
	if only:
		shell.sheet.hide()
	else:
		animations()


# The row of frames. Tap one to choose it. Drag the chosen one, or hold any, to move it; other drags slide the row.
class Strip:
	extends Control
	const W := 88.0
	var ed: Control
	var off := 0.0
	var held := -1
	var down := false
	var mode := ""
	var x0 := 0.0
	var x := 0.0
	var off0 := 0.0
	var t0 := 0

	func _init() -> void:
		clip_contents = true
		custom_minimum_size = Vector2(120, 104) * UI.S
		resized.connect(func(): keep_in())

	func w() -> float:
		return W * UI.S

	func keep_in() -> void:
		off = clampf(off, 0, maxf(0, ed.count() * w() - size.x))
		queue_redraw()

	func spot(px: float) -> int:
		return clampi(int((px + off) / w()), 0, ed.count() - 1)

	func middle(i: int) -> Vector2:
		return Vector2((i + .5) * w() - off, size.y / 2)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			x = e.position.x
			if e.pressed:
				down = true
				mode = ""
				x0 = x
				off0 = off
				t0 = Time.get_ticks_msec()
				held = spot(x) if x + off < ed.count() * w() else -1
			elif down:
				down = false
				var m := mode
				mode = ""
				if held >= 0 and m == "":
					ed.choose(held)
				elif held >= 0 and m == "move":
					ed.reorder(held, spot(x))
			accept_event()
		elif e is InputEventMouseMotion and down:
			x = e.position.x
			if mode == "" and absf(x - x0) > 8 * UI.S:
				mode = (
					"move"
					if held >= 0 and (held == ed.at or ed.count() * w() <= size.x)
					else "slide"
				)
			if mode == "slide":
				off = off0 + x0 - x
				keep_in()
			accept_event()
		queue_redraw()

	func _process(dt: float) -> void:
		if not down:
			return
		if mode == "" and held >= 0 and Time.get_ticks_msec() - t0 > 380:
			mode = "move"
			queue_redraw()
		if mode == "move":
			var by := -1.0 if x < 40 * UI.S else 1.0 if x > size.x - 40 * UI.S else 0.0
			if by:
				off += by * dt * 420 * UI.S
				keep_in()

	func _draw() -> void:
		draw_style_box(UI.box(UI.FIELD, 12), Rect2(Vector2.ZERO, size))
		texture_filter = TEXTURE_FILTER_NEAREST if ed.is_sharp() else TEXTURE_FILTER_LINEAR
		var to := spot(x) if mode == "move" else -1
		for i in ed.count():
			if to >= 0 and i == held:
				continue
			var k: int = i
			if to >= 0:
				k -= 1 if i > held else 0
				k += 1 if k >= to else 0
			one(i, k * w() - off, false)
		if to >= 0:
			one(held, x - w() / 2, true)

	func one(i: int, left: float, lifted: bool) -> void:
		if left > size.x or left < -w():
			return
		var r := Rect2(left + 3 * UI.S, 4 * UI.S, w() - 6 * UI.S, size.y - 8 * UI.S)
		var on: bool = i == ed.at or lifted
		draw_style_box(UI.box(UI.TINT if on else UI.FIELD2, 10), r)
		if on:
			var b := UI.box(Color(0, 0, 0, 0), 10)
			b.set_border_width_all(int(2 * UI.S))
			b.border_color = UI.ACCENT
			draw_style_box(b, r)
		var t: Texture2D = ed.picture(i)
		if t:
			ed.put(
				self, t, Rect2(r.position + Vector2(5, 5) * UI.S, r.size - Vector2(10, 32) * UI.S)
			)
		var f := UI.font(true)
		var fs := int(14 * UI.S)
		var y := r.end.y - 8 * UI.S
		var d: float = ed.length(i)
		draw_string(
			f,
			Vector2(r.position.x + 8 * UI.S, y),
			str(i + 1),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			fs,
			UI.ACCENT if on else UI.INK
		)
		if d != 1.0:
			draw_string(
				f,
				Vector2(r.position.x, y),
				"%sx" % str(snappedf(d, .01)),
				HORIZONTAL_ALIGNMENT_RIGHT,
				r.size.x - 8 * UI.S,
				fs,
				UI.SUB
			)
		if ed.playing and i == ed.shown:
			draw_rect(
				Rect2(r.position.x + 10 * UI.S, r.end.y - 5 * UI.S, r.size.x - 20 * UI.S, 3 * UI.S),
				UI.ACCENT
			)
