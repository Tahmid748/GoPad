@tool
extends "res://addons/gopad/scene/editors/node_editor.gd"
## Base class for node editors that work directly in the viewport, with a small toolbar and touch-
## sized handles.

const Outlines := preload("res://addons/gopad/scene/node_gizmos.gd")
const REACH := 24.0
var own_handles := true  # The views leave out their own arrows and boxes.
var v: Control  # The view the node is in.
var deep := false
var card: PanelContainer
var act := {}  # What the finger is doing.


func start() -> String:
	deep = node is Node3D
	v = shell.viewport_3d if deep else shell.viewport_2d
	if (
		deep and absf(node.global_basis.determinant()) < 1e-9
		or not deep and absf(node.get_global_transform().determinant()) < 1e-9
	):
		return "Its size is zero. Make it bigger first"
	resized.connect(func(): refresh.call_deferred())
	return begin()


func begin() -> String:
	return ""


func dock() -> float:
	return card.size.y / UI.scale + 8 if card else 0.0


func show_card(title: String, hint: String, bad: bool, kids: Array) -> void:
	if card:
		remove_child(card)
		card.queue_free()
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 18, 8, 8))
	card.mouse_filter = MOUSE_FILTER_STOP
	var room := size.x - 40 * UI.scale
	var head := [UI.label(" " + title, 17, UI.INK, true)]
	if bad:
		var i := TextureRect.new()
		i.texture = UI.icon("warn", 20)
		i.modulate = UI.BAD
		i.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		head.append(i)
	var h := UI.label(hint, 15, UI.BAD if bad else UI.SUB)
	h.size_flags_horizontal = SIZE_EXPAND_FILL
	h.name = "Hint"
	head.append(h)
	var under := UI.phone and not UI.wide and hint != ""  # Upright, a hint gets its own line.
	if under:
		head.erase(h)
		head.append(UI.gap())
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.custom_minimum_size.x = room - 8 * UI.scale
	head.append(UI.button("Done", "check", shell.close_editor, "main"))
	var tools := HFlowContainer.new()
	for c in ["h_separation", "v_separation"]:
		tools.add_theme_constant_override(c, int(6 * UI.scale))
	tools.alignment = FlowContainer.ALIGNMENT_CENTER
	for k in kids:
		tools.add_child(k)
	var top := UI.row(head)
	top.add_theme_constant_override("separation", int(10 * UI.scale))
	card.add_child(UI.row([top] + ([h] if under else []) + ([tools] if kids else []), true))
	if not kids:
		tools.queue_free()
	add_child(card)
	shell.place(card, PRESET_CENTER_BOTTOM, Vector2.ZERO)
	var low := maxf(12 * UI.scale, UI.safe_bottom(self))
	card.offset_top = -low
	card.offset_bottom = -low
	var wide := 0.0
	for k in kids:
		wide += k.get_combined_minimum_size().x + 6 * UI.scale
	tools.custom_minimum_size.x = minf(wide, room)
	if under:
		top.custom_minimum_size.x = room
	elif top.get_combined_minimum_size().x > room:
		h.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		h.custom_minimum_size.x = 40 * UI.scale
		top.custom_minimum_size.x = room
	card.resized.connect(func(): shell.arrange.call_deferred())


func tool_b(text: String, ic: String, cb: Callable, on := false, off := false) -> Button:
	var b := UI.button(text, ic, cb, "on" if on else "fill")
	b.disabled = off
	if off:
		b.modulate.a = .35
		b.add_theme_stylebox_override("disabled", UI.box(UI.FIELD))
	return b


func dot(p: Vector2, on := false, r := 10.0) -> void:
	v.overlay.draw_circle(p, (r + 2.5) * UI.scale, Color(0, 0, 0, .55), true, -1, true)
	v.overlay.draw_circle(p, r * UI.scale, UI.ACCENT if on else UI.INK, true, -1, true)


## Along a direction inside a 3D node: how far on the screen, per unit. Pulling a handle divides by
## it.
func way(at: Vector3, d: Vector3) -> Vector2:
	var a := Outlines.spot(v, node.global_transform * at)
	var b := Outlines.spot(v, node.global_transform * (at + d * .1))
	return (b - a) * 10 if a != Vector2.INF and b != Vector2.INF else Vector2.ZERO


## The part of the view the card leaves free.
func free_view() -> Rect2:
	return Rect2(Vector2(20, 84) * UI.scale, size - Vector2(40, 84 + 150) * UI.scale)


## Bring something into sight, and closer if it would be too small to touch.
func show_2d(r: Rect2, least: float) -> void:
	var on := Outlines.xf2(v, node) * r
	var room := free_view()
	var big := maxf(on.size.x, on.size.y)
	if (
		room.encloses(on) and big >= least * UI.scale
		or r.size == Vector2.ZERO and room.has_point(on.position)
	):
		return
	var k := 1.0
	if big > 0.0:
		k = (
			least * UI.scale / big
			if big < least * UI.scale
			else minf(
				1.0, minf(room.size.x / maxf(on.size.x, 1), room.size.y / maxf(on.size.y, 1)) * .9
			)
		)
	v.zoom(k, on.get_center())
	on = Outlines.xf2(v, node) * r
	v.pan(room.get_center() - on.get_center())


func show_3d(b: AABB, least: float) -> void:
	var a := PackedVector2Array()
	var behind := false
	for i in 8:
		var p := Outlines.spot(v, b.get_endpoint(i))
		if p == Vector2.INF:
			behind = true
		else:
			a.append(p)
	if not behind:
		var r := Rect2(a[0], Vector2.ZERO)
		for p in a:
			r = r.expand(p)
		if (
			free_view().encloses(r)
			and (r.size.length() >= least * UI.scale or b.size == Vector3.ZERO)
		):
			return
	v.target = b.get_center() - Vector3(0, b.size.y * .12, 0)
	v.dist = clampf(b.size.length() * 2.9, 2, 60) if b.size != Vector3.ZERO else v.dist
	v.aim()


## An empty spot is ours too, so a tap there never picks another object. Dragging from there still
## moves the view. what is under the finger.
func grab(_p: Vector2) -> Dictionary:
	return {"kind": "empty"}


func pull(_p: Vector2) -> void:
	pass


func tapped(_p: Vector2) -> void:
	pass


func dropped() -> void:
	pass


## The properties a drag changes.
func now() -> Dictionary:
	return {}


func view_down(w: Control, p: Vector2) -> bool:
	if w != v or not is_instance_valid(node) or not node.is_inside_tree():
		return false
	act = {"at": p, "last": p, "moved": false, "before": now()}
	act.merge(grab(p), true)
	return true


func view_move(_w: Control, p: Vector2) -> void:
	if act.is_empty() or not act.moved and p.distance_to(act.at) < 7 * UI.scale:
		return
	act.moved = true
	if act.kind == "empty":
		v.look(p - act.last)
	else:
		pull(p)
	act.last = p


func view_up(_w: Control, p: Vector2, cancel: bool) -> void:
	if act.is_empty():
		return
	var a := act
	v.tip = ""
	if cancel:
		act = {}
		if a.moved and a.kind != "empty":
			for k in a.before:
				node.set(k, a.before[k])
		refresh()
	elif not a.moved:
		tapped(p)
		act = {}
	else:
		if a.kind != "empty":
			dropped()
		act = {}
	v.overlay.queue_redraw()


func stop() -> void:
	if not act.is_empty():
		view_up(v, act.last, false)
	v.tip = ""


func show_tip(text: String, p: Vector2) -> void:
	v.tip = text
	v.tip_at = v.in_view(p - Vector2(0, 34) * UI.scale)
