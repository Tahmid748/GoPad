@tool
extends Control
## Touch and mouse handling shared by the 3D and 2D viewports.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Outlines := preload("res://addons/gopad/scene/node_gizmos.gd")
signal picked(node: Node)
signal add_wanted(where: Vector2)
signal touched
signal undo_wanted
signal redo_wanted
signal committed(name: String, node: Node, before: Dictionary)

var root: Node
var sel: Node
var snap := true
var overlay: Control
var tip := ""
var tip_at := Vector2.ZERO
var pts := {}
var one := {}
var multi := {}
var got_touch := false
var guest: Control  # An open node editor, which may take one finger for itself.


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true


func make_overlay() -> void:
	overlay = Control.new()
	overlay.set_anchors_preset(PRESET_FULL_RECT)
	overlay.mouse_filter = MOUSE_FILTER_STOP
	overlay.gui_input.connect(on_input)
	overlay.draw.connect(
		func():
			if live():
				paint()
				if is_instance_valid(guest):
					guest.view_paint(self)
	)
	add_child(overlay)


func live() -> bool:
	return is_instance_valid(root) and root.is_inside_tree()


func has_sel() -> bool:
	return live() and is_instance_valid(sel) and sel.is_inside_tree()


## Filled in by each view.
func paint() -> void:
	pass


func handle_at(_p: Vector2) -> String:
	return ""


func pick(_p: Vector2) -> Node:
	return null


func can_drag(_n: Node) -> bool:
	return true


func start_edit(_p: Vector2, _mode: String) -> void:
	pass


func edit(_p: Vector2) -> void:
	pass


func state(_n: Node) -> Dictionary:
	return {}


func look(_d: Vector2) -> void:
	pass


func pan(_d: Vector2) -> void:
	pass


func zoom(_f: float, _at: Vector2) -> void:
	pass


func top_object(n: Node) -> Node:
	while n and n != root and n.get_parent() != root and not (n.get_parent() is CanvasLayer):
		n = n.get_parent()
	return n


func locked(n: Node) -> bool:
	return n.has_meta("_edit_lock_")


func on_input(e: InputEvent) -> void:
	if not live():
		return
	if e is InputEventScreenTouch:
		got_touch = true
		if e.pressed:
			down(e.index, e.position, false)
		else:
			up(e.index, e.position, e.canceled)
	elif e is InputEventScreenDrag:
		moved(e.index, e.position)
	elif e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		pass
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(1.1, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1 / 1.1, e.position)
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if e.pressed:
				down(100, e.position, e.button_index != MOUSE_BUTTON_LEFT)
			else:
				up(100, e.position, false)
	elif e is InputEventMouseMotion and pts.has(100):
		moved(100, e.position)
	elif e is InputEventMagnifyGesture:
		zoom(e.factor, e.position)
	elif e is InputEventPanGesture:
		pan(-e.delta * 12)
	overlay.accept_event()


func down(id: int, p: Vector2, alt: bool) -> void:
	touched.emit()
	pts[id] = p
	if pts.size() == 1:
		if is_instance_valid(guest) and not alt and guest.view_down(self, p):
			one = {
				"id": id,
				"at": p,
				"last": p,
				"alt": alt,
				"handle": "",
				"hit": null,
				"kind": "guest",
				"t": Time.get_ticks_msec()
			}
			overlay.queue_redraw()
			return
		var h := "" if alt else handle_at(p)
		one = {
			"id": id,
			"at": p,
			"last": p,
			"alt": alt,
			"handle": h,
			"hit": null if h != "" else pick(p),
			"kind": "",
			"t": Time.get_ticks_msec()
		}
	else:
		stop_one(true)
		if multi.is_empty():
			multi = {"n": 0, "t": Time.get_ticks_msec(), "move": 0.0, "way": ""}
		multi.n = maxi(multi.n, pts.size())
		multi.merge(middle(), true)
		multi.from = middle()


## Two fingers sliding never keep exactly the same distance, so sliding only moves. It zooms once
## they clearly part or close.
func choose_way(m: Dictionary) -> void:
	if multi.way == "zoom" or multi.move <= 14 * UI.scale:
		return
	var slid: float = m.mid.distance_to(multi.from.mid)
	var spread := absf(m.gap - multi.from.gap)
	# A long slide: small changes on the way don't add up.
	if multi.way == "":
		if maxf(slid, spread) < 8 * UI.scale:
			return
		multi.way = "zoom" if spread > slid * 1.2 else "pan"
		multi.from = m
	elif spread > maxf(56 * UI.scale, slid * .7):
		multi.way = "zoom"
		multi.merge(m, true)
	elif slid > 120 * UI.scale:
		multi.from = m


func middle() -> Dictionary:
	var v := pts.values()
	return {"mid": (v[0] + v[1]) / 2.0, "gap": maxf(v[0].distance_to(v[1]), 1.0)}


func moved(id: int, p: Vector2) -> void:
	if not pts.has(id):
		return
	pts[id] = p
	if not multi.is_empty():
		if pts.size() < 2:
			return
		var m := middle()
		multi.move += m.mid.distance_to(multi.mid) + absf(m.gap - multi.gap)
		choose_way(m)
		if multi.way != "":
			pan(m.mid - multi.mid)
		if multi.way == "zoom":
			zoom(m.gap / multi.gap, m.mid)
		multi.merge(m, true)
		return
	if one.is_empty() or one.id != id:
		return
	if one.kind == "":
		if p.distance_to(one.at) < 7 * UI.scale:
			return
		# An icon inside the selected object: move all of it.
		if one.hit and Outlines.inner(self, one.hit):
			one.hit = sel
		if one.handle != "":
			begin(one.handle)
		elif not one.alt and one.hit and not locked(one.hit) and can_drag(one.hit):
			if sel != one.hit:
				picked.emit(one.hit)
			begin("move")
		else:
			one.kind = "pan" if one.alt else "look"
	var d: Vector2 = p - one.last
	one.last = p
	match one.kind:
		"look":
			look(d)
		"pan":
			pan(d)
		"edit":
			edit(p)
		"guest":
			if is_instance_valid(guest):
				guest.view_move(self, p)
	overlay.queue_redraw()


func begin(mode: String) -> void:
	one.kind = "edit"
	one.before = state(sel)
	one.word = mode.capitalize()
	start_edit(one.at, mode)


func stop_one(cancel: bool) -> void:
	if one.is_empty():
		return
	if one.kind == "guest" and is_instance_valid(guest):
		guest.view_up(self, one.last, cancel)
	if one.kind == "edit" and is_instance_valid(sel):
		if cancel:
			for k in one.before:
				sel.set(k, one.before[k])
		else:
			committed.emit(one.word + " " + sel.name, sel, one.before)
	one = {}
	tip = ""
	overlay.queue_redraw()


func up(id: int, _p: Vector2, cancel: bool) -> void:
	if not pts.erase(id):
		return
	if not multi.is_empty():
		if pts.size() > 1:
			multi.merge(middle(), true)
			multi.from = middle()
		elif pts.is_empty():
			var m := multi
			multi = {}
			if not cancel and m.move <= 14 * UI.scale and Time.get_ticks_msec() - m.t < 350:
				if m.n == 2:
					undo_wanted.emit()
				else:
					redo_wanted.emit()
		return
	if one.is_empty() or one.id != id:
		return
	var g := one
	stop_one(cancel)
	if g.kind == "" and g.handle == "" and not cancel:
		picked.emit(g.hit)


## The app went away with a finger down: that finger never comes up here.
func let_go() -> void:
	stop_one(false)
	pts.clear()
	multi = {}


func _process(_dt: float) -> void:
	if (
		not one.is_empty()
		and one.kind == ""
		and one.handle == ""
		and not one.alt
		and Time.get_ticks_msec() - one.t > 520
	):
		var g := one
		one = {}
		if g.hit and not locked(g.hit):
			picked.emit(g.hit)
		else:
			add_wanted.emit(g.at)


func draw_handle(p: Vector2, ic: String, on := false) -> void:
	var r := 21 * UI.scale
	overlay.draw_circle(p, r + 2 * UI.scale, Color(0, 0, 0, .35), true, -1, true)
	overlay.draw_circle(p, r, UI.ACCENT if on else UI.PANEL, true, -1, true)
	var t := UI.icon(ic)
	overlay.draw_texture(t, p - t.get_size() / 2, UI.ON if on else UI.INK)


func draw_tip() -> void:
	if tip == "":
		return
	var f := UI.font(true)
	var fs := int(16 * UI.scale)
	var w := f.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var r := Rect2(
		tip_at - Vector2(w.x / 2 + 12 * UI.scale, w.y + 10 * UI.scale),
		w + Vector2(24, 12) * UI.scale
	)
	overlay.draw_style_box(UI.box(UI.PANEL, 10), r)
	overlay.draw_string(
		f,
		r.position + Vector2(12 * UI.scale, 6 * UI.scale + f.get_ascent(fs)),
		tip,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		fs,
		UI.INK
	)


func in_view(p: Vector2) -> Vector2:
	return p.clamp(Vector2(28, 92) * UI.scale, size - Vector2(28, 110) * UI.scale)
