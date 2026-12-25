@tool
extends Control
## Draws the timeline: a ruler with the playhead, and a row of keys for each animated property.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const RULER := 36.0
const ROW := 46.0
var ed: Control
var pps := 200.0  # Pixels for each second.
var from := 0.0  # Time at the left edge.
var top := 0.0  # How far the rows are scrolled.
var pts := {}
var one := {}
var multi := {}
var ghost := {}  # A key being dragged: {row, k, t}


func _init() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	size_flags_vertical = SIZE_EXPAND_FILL
	size_flags_horizontal = SIZE_EXPAND_FILL


func names() -> float:
	return (210 if size.x > 900 * UI.scale else 150) * UI.scale


func zero() -> float:
	return names() + 26 * UI.scale


func x(t: float) -> float:
	return zero() + (t - from) * pps


func t_at(px: float) -> float:
	return from + (px - zero()) / pps


func step() -> float:
	return .1 if pps < 420 * UI.scale else .05 if pps < 900 * UI.scale else .01


func snap(t: float) -> float:
	return maxf(0, snappedf(t, step()))


func fit() -> void:
	from = 0
	pps = clampf(
		(size.x - zero() - 30 * UI.scale) / maxf(ed.length(), .1), 20 * UI.scale, 1600 * UI.scale
	)
	queue_redraw()


func zoom(f: float, at := -1.0) -> void:
	if at < 0:
		at = clampf(x(ed.time), zero(), size.x)
	var t := t_at(at)
	pps = clampf(pps * f, 20 * UI.scale, 1600 * UI.scale)
	from = t - (at - zero()) / pps
	settle()


func settle() -> void:
	from = clampf(from, 0, maxf(0, ed.length() + 1.0 - (size.x - zero()) / pps * .5))
	top = clampf(top, 0, maxf(0, ed.rows().size() * ROW * UI.scale - (size.y - RULER * UI.scale)))
	queue_redraw()


## Keep the marker in sight.
func reveal(t: float) -> void:
	if x(t) > size.x - 24 * UI.scale:
		from = t - (size.x - zero()) * .3 / pps
		settle()
	elif t < from:
		from = maxf(0, t - .1)
		settle()
	queue_redraw()


func reveal_row(i: int) -> void:
	var h := ROW * UI.scale
	var room := size.y - RULER * UI.scale
	if i * h < top:
		top = i * h
	elif (i + 1) * h > top + room:
		top = (i + 1) * h - room
	settle()


func row_y(i: int) -> float:
	return RULER * UI.scale + i * ROW * UI.scale - top


func key_pos(i: int, t: float) -> Vector2:
	return Vector2(x(t), row_y(i) + ROW * UI.scale / 2)


func _draw() -> void:
	var s := UI.scale
	var f := UI.font()
	var rows: Array = ed.rows()
	var end := x(ed.length())
	var nm := names()
	var mid := ROW * s / 2
	draw_rect(Rect2(nm, 0, size.x - nm, size.y), Color("131a33"))
	draw_rect(Rect2(nm, 0, maxf(0, end - nm), size.y), UI.FIELD)
	var gap := 60.0
	for g in [.1, .2, .5, 1.0, 2.0, 5.0, 10.0, 30.0, 60.0]:
		if g * pps >= 58 * s:
			gap = g
			break
	var marks := []
	var t := maxf(0, floorf(from / gap) * gap)
	while x(t) < size.x:
		marks.append(t)
		t += gap
	for m in marks:
		if x(m) >= nm:
			draw_line(Vector2(x(m), RULER * s), Vector2(x(m), size.y), Color(1, 1, 1, .05), s)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var y := row_y(i)
		if y > size.y or y + ROW * s < RULER * s:
			continue
		if ed.is_row(r):
			draw_rect(Rect2(nm, y, size.x - nm, ROW * s), Color(UI.ACCENT, .1))
		draw_line(Vector2(nm, y + ROW * s), Vector2(size.x, y + ROW * s), Color(0, 0, 0, .3), s)
		for k in maxi(0, r.keys.size() - 1):
			if r.prop != "" and ed.flows(r, k):
				draw_line(
					key_pos(i, r.keys[k]),
					key_pos(i, r.keys[k + 1]),
					Color(1, 1, 1, .22),
					4 * s,
					true
				)
		for k in r.keys.size():
			if ghost and ghost.i == i and ghost.k == k:
				continue
			dot(key_pos(i, r.keys[k]), ed.is_key(r, r.keys[k]), r.lock)
		if ghost and ghost.i == i:
			dot(key_pos(i, ghost.t), true, false)
	draw_rect(Rect2(0, 0, nm, size.y), UI.PANEL)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var y := row_y(i)
		if y > size.y or y + ROW * s < RULER * s:
			continue
		if ed.is_row(r):
			draw_style_box(UI.box(UI.TINT, 10), Rect2(0, y + 2 * s, nm - 6 * s, ROW * s - 4 * s))
		var room := int(nm - 20 * s)
		var ink: Color = UI.SUB if r.lock else UI.BAD if r.missing else UI.INK
		var fs := int(15 * s)
		if r.lock:
			room -= int(22 * s)
			draw_texture(UI.icon("lock", 16), Vector2(nm - 28 * s, y + mid - 8 * s), UI.SUB)
		if f.get_string_size(r.title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= room:
			draw_string(
				f,
				Vector2(8 * s, y + mid + 5 * s),
				r.title,
				HORIZONTAL_ALIGNMENT_LEFT,
				room,
				fs,
				ink
			)
		else:
			trimmed(f, Vector2(8 * s, y + mid - 3 * s), r.who, room, int(14 * s), ink)
			trimmed(f, Vector2(8 * s, y + mid + 13 * s), r.word, room, int(13 * s), UI.SUB)
	draw_rect(Rect2(0, 0, size.x, RULER * s), UI.PANEL)
	draw_rect(Rect2(nm, 0, size.x - nm, RULER * s), UI.FIELD2 if ed.length() > 0 else UI.FIELD)
	if end < size.x:
		draw_rect(Rect2(maxf(end, nm), 0, size.x - maxf(end, nm), RULER * s), UI.FIELD)
	for m in marks:
		if x(m) < nm:
			continue
		draw_line(Vector2(x(m), (RULER - 8) * s), Vector2(x(m), RULER * s), UI.SUB, s)
		draw_string(
			f,
			Vector2(x(m) - 30 * s, 20 * s),
			str(snappedf(m, .01)),
			HORIZONTAL_ALIGNMENT_CENTER,
			60 * s,
			int(13 * s),
			UI.SUB if m <= ed.length() + .001 else Color(UI.SUB, .4)
		)
	draw_string(
		f, Vector2(8 * s, 23 * s), "Seconds", HORIZONTAL_ALIGNMENT_LEFT, nm, int(13 * s), UI.SUB
	)
	var px := x(ed.time)
	if px >= nm:
		draw_line(Vector2(px, 28 * s), Vector2(px, size.y), UI.ACCENT, 2 * s, true)
		var w := 52 * s
		var tag := Rect2(px - w / 2, 2 * s, w, 27 * s)
		tag.position.x = clampf(tag.position.x, nm, size.x - w)
		draw_style_box(UI.box(UI.ACCENT, 9), tag)
		draw_string(
			UI.font(true),
			tag.position + Vector2(0, 19 * s),
			"%.2f" % ed.time,
			HORIZONTAL_ALIGNMENT_CENTER,
			w,
			int(14 * s),
			UI.ON
		)


func trimmed(f: Font, p: Vector2, text: String, room: int, fs: int, ink: Color) -> void:
	var l := TextLine.new()
	l.add_string(text, f, fs)
	l.width = room
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.draw(get_canvas_item(), p - Vector2(0, l.get_line_ascent()), ink)


func dot(p: Vector2, on: bool, lock: bool) -> void:
	var r := (12.0 if on else 9.5) * UI.scale
	if on:
		draw_circle(p, r + 3 * UI.scale, UI.INK, true, -1, true)
	draw_circle(p, r, UI.SUB.darkened(.35) if lock else UI.ACCENT if on else UI.INK, true, -1, true)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			down(e.index, e.position)
		else:
			up(e.index, e.canceled)
	elif e is InputEventScreenDrag:
		moved(e.index, e.position)
	elif e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		pass
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			zoom(1.15, e.position.x)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			zoom(1 / 1.15, e.position.x)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				down(100, e.position)
			else:
				up(100, false)
	elif e is InputEventMouseMotion and pts.has(100):
		moved(100, e.position)
	elif e is InputEventMagnifyGesture:
		zoom(e.factor, e.position.x)
	elif e is InputEventPanGesture:
		from += e.delta.x * 12 / pps
		top += e.delta.y * 12
		settle()
	accept_event()


func row_at(p: Vector2) -> int:
	var i := int(floorf((p.y - RULER * UI.scale + top) / (ROW * UI.scale)))
	return i if p.y > RULER * UI.scale and i >= 0 and i < ed.rows().size() else -1


func key_at(i: int, p: Vector2) -> int:
	var best := -1
	var near := 24 * UI.scale
	if i >= 0 and p.x > names() - 4 * UI.scale:
		var ks: Array = ed.rows()[i].keys
		for k in ks.size():
			if absf(x(ks[k]) - p.x) < near:
				near = absf(x(ks[k]) - p.x)
				best = k
	return best


func down(id: int, p: Vector2) -> void:
	pts[id] = p
	if pts.size() > 1:
		one = {}
		ghost = {}
		multi = middle()
		queue_redraw()
		return
	var i := row_at(p)
	var k := key_at(i, p)
	one = {
		"id": id,
		"at": p,
		"last": p,
		"i": i,
		"k": k,
		"kind":
		(
			"scrub"
			if p.y <= RULER * UI.scale and p.x > names() - 10 * UI.scale
			else "key" if k >= 0 else "pan"
		),
		"moved": false
	}
	if one.kind == "scrub":
		ed.scrub(near_key(t_at(p.x)))


func middle() -> Dictionary:
	var v := pts.values()
	return {"mid": (v[0] + v[1]) / 2.0, "gap": maxf(absf(v[0].x - v[1].x), 30 * UI.scale)}


## The marker sticks to dots.
func near_key(t: float) -> float:
	var best := snap(t)
	var gap := 9 * UI.scale / pps
	for r in ed.rows():
		for k in r.keys:
			if absf(k - t) < gap:
				gap = absf(k - t)
				best = k
	return clampf(best, 0, ed.length())


func moved(id: int, p: Vector2) -> void:
	if not pts.has(id):
		return
	pts[id] = p
	if multi:
		if pts.size() < 2:
			return
		var m := middle()
		from -= (m.mid.x - multi.mid.x) / pps
		top -= m.mid.y - multi.mid.y
		zoom(m.gap / multi.gap, m.mid.x)
		multi = m
		return
	if one.is_empty() or one.id != id:
		return
	if not one.moved and p.distance_to(one.at) < 8 * UI.scale and one.kind != "scrub":
		return
	one.moved = true
	var d: Vector2 = p - one.last
	one.last = p
	match one.kind:
		"scrub":
			ed.scrub(near_key(t_at(p.x)))
		"pan":
			from -= d.x / pps
			top -= d.y
			settle()
		"key":
			var r: Dictionary = ed.rows()[one.i] if one.i < ed.rows().size() else {}
			if r.is_empty() or r.lock or one.k >= r.keys.size():
				return
			ghost = {"i": one.i, "k": one.k, "t": snap(r.keys[one.k] + (p.x - one.at.x) / pps)}
			queue_redraw()


func up(id: int, cancel: bool) -> void:
	if not pts.erase(id):
		return
	if multi:
		if pts.is_empty():
			multi = {}
		return
	var o := one
	var g := ghost
	one = {}
	ghost = {}
	queue_redraw()
	if o.is_empty() or cancel or o.i >= ed.rows().size():
		return
	if g:
		ed.move_key(ed.rows()[g.i], g.k, g.t)
	elif o.moved or o.kind == "scrub":
		return
	elif o.kind == "key":
		ed.pick_key(ed.rows()[o.i], o.k)
	elif o.i >= 0:
		if o.at.x > names():
			ed.scrub(near_key(t_at(o.at.x)))
		ed.pick_row(ed.rows()[o.i])
	else:
		ed.unpick()
