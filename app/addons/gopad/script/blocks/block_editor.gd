@tool
extends Control
## Block view of the script editor: a palette on the left and the script on the right. Never saves;
## code goes in through load_text() and comes out through "changed".

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const B := preload("res://addons/gopad/script/blocks/block_parser.gd")
const List := preload("res://addons/gopad/script/blocks/block_library.gd")
const Grip := preload("res://addons/gopad/gui/split_handle.gd")
const SIGNS := {
	"==": "=", "!=": "≠", "<=": "≤", ">=": "≥", "*": "×", "/": "÷", "%": "mod", "-": "−"
}
const OPS := {
	"compare": ["==", "!=", ">", "<", ">=", "<="],
	"math": ["+", "-", "*", "/", "%"],
	"logic": ["and", "or"]
}
const OP_WORDS := {
	"==": "is equal to",
	"!=": "is not equal to",
	">": "is more than",
	"<": "is less than",
	">=": "is at least",
	"<=": "is at most",
	"+": "plus",
	"-": "minus",
	"*": "times",
	"/": "divided by",
	"%": "remainder of",
	"and": "and",
	"or": "or"
}
signal changed(text: String)

var doc := {}
var base := "Node"  # What kind of node the script is for.
var nodes := []  # Nodes inside the scripted one, as code.
var kinds := {}  # what those are: code -> {kind, signals}
var wired := {}  # functions the scene itself runs: name -> {path, signal}
## functions this script connects when it starts: name -> {path, signal, b}. The event says it, so
## the line for it stays out of sight
var wires := {}
var show_start := false  # "when the game starts" is wanted, though it only connects
var bad := -1  # Line with a mistake.
var group := 0
var tray_open := false  # On narrow screens.
var sel_line := -1
var board: Control
var tray: Control
var top: Control
var card: PanelContainer
var note: Label
var note_t := 0
var pic := fresh_pic()
var tray_pic := fresh_pic()
var at := Vector2.ZERO  # scroll.
var tray_at := 0.0
var ty := 0.0  # How far down the tray is filled.
var glide := Vector2.ZERO
var hold := {}  # The finger that is down.
var fingers := {}
var drag := {}  # The block being carried.
var target := {}
var editing := {}
var want_w := 0.0  # How wide you pulled the tray, in points; 0 is as wide as usual.
var folded := false  # The tray is put away; its groups stay.
var fold := 0.0  # Blocks wider than this carry on below, so the tray never cuts one off.

var zoom := 1.0  # How big the blocks are; pinch, or the two buttons in the corner.
var u := 1.0  # One point at that size.
var pinch := {}  # Two fingers: where they were and how far apart.
var next_zoom := {}  # At most one new size a frame.
var zoomer: PanelContainer


func _init() -> void:
	clip_contents = true
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_STOP
	board = layer(
		func():
			paint(board, pic, -at)
			mark(board)
	)
	tray = layer(paint_tray)
	top = layer(paint_drag)
	card = PanelContainer.new()
	var face := UI.box(UI.BACK, 18, 12, 12)
	face.border_color = UI.FIELD2
	face.set_border_width_all(1)
	card.add_theme_stylebox_override("panel", face)
	add_child(card)
	card.hide()
	card.minimum_size_changed.connect(place_card)
	note = UI.label("", 16, UI.INK, true)
	note.add_theme_stylebox_override("normal", UI.box(UI.FIELD2, 14, 16, 10))
	note.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(note)
	note.hide()
	var memory := EditorInterface.get_editor_settings()
	want_w = float(memory.get_project_metadata("gopad", "tray_w", 0.0))
	folded = bool(memory.get_project_metadata("gopad", "tray_folded", false))
	zoomer = PanelContainer.new()
	zoomer.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 16, 4, 4))
	add_child(zoomer)
	move_child(zoomer, card.get_index())
	var less := UI.button("", "minus", func(): zoom_by(1 / 1.15))
	less.tooltip_text = "Smaller blocks"
	var bigger := UI.button("", "plus", func(): zoom_by(1.15))
	bigger.tooltip_text = "Bigger blocks"
	zoomer.add_child(UI.row([less, bigger]))
	zoom = clampf(
		float(memory.get_project_metadata("gopad", zoom_key(), .8 if UI.phone else 1.0)),
		LITTLE,
		BIG
	)
	resized.connect(
		func():
			lay()
			place_card()
			show_editing()
	)


const LITTLE := .45
const BIG := 1.6


func zoom_key() -> String:
	return "blocks_zoom_phone" if UI.phone else "blocks_zoom"


func zoom_by(f: float) -> void:
	set_zoom(zoom * f, board.position + board.size / 2)
	keep_zoom()


## What is under your fingers stays there.
func set_zoom(z: float, mid: Vector2) -> void:
	z = clampf(z, LITTLE, BIG)
	var by := z / zoom
	if is_equal_approx(by, 1):
		return
	var m := mid - board.position if mid.x > tray_w() else Vector2.ZERO
	at = (at + m) * by - m
	tray_at = (tray_at + mid.y) * by - mid.y if mid.x <= tray_w() else tray_at * by
	zoom = z
	glide = Vector2.ZERO
	lay()
	show_zoom()


func keep_zoom() -> void:
	EditorInterface.get_editor_settings().set_project_metadata("gopad", zoom_key(), zoom)


func show_zoom() -> void:
	say("%d%%" % roundi(zoom * 100))
	note_t = Time.get_ticks_msec() + 700


func gap_now() -> Dictionary:
	var v := fingers.values()
	return {"mid": (v[0] + v[1]) / 2, "gap": maxf(v[0].distance_to(v[1]), 1.0)}


func layer(paint_it: Callable) -> Control:
	var c := Control.new()
	c.clip_contents = true
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.draw.connect(paint_it)
	add_child(c)
	return c


func narrow() -> bool:
	return size.x < 760 * UI.scale


func strip_w() -> float:
	return (78 if UI.phone else 104) * UI.scale


func tray_shown() -> bool:
	return tray_open if narrow() else not folded


func tray_w() -> float:
	return strip_w() + (tray_room() if tray_shown() else 0.0)


const LEAST := 264.0  # the tray's narrowest


## What you pulled it to, as long as the script keeps its own room.
func tray_room() -> float:
	var most := size.x - strip_w() - (24 if narrow() else 320) * UI.scale
	return clampf(
		(want_w if want_w > 0 else 300.0) * UI.scale, minf(LEAST * UI.scale, most), maxf(most, 0)
	)


## Reaches over the edge, where a finger lands.
func grip_rect() -> Rect2:
	return Rect2(tray_w() - 8 * UI.scale, 0, 26 * UI.scale, size.y) if tray_shown() else Rect2()


func pull_tray(x: float) -> void:
	var w := (x - strip_w()) / UI.scale
	hold.shut = w < LEAST * .55
	want_w = maxf(w, LEAST)
	lay()
	place_card()


func end_pull() -> void:
	want_w = tray_room() / UI.scale
	if hold.get("shut", false):
		put_away(true)
	EditorInterface.get_editor_settings().set_project_metadata("gopad", "tray_w", want_w)
	lay()
	place_card()


func put_away(on: bool) -> void:
	if narrow():
		tray_open = not on
	else:
		folded = on
		EditorInterface.get_editor_settings().set_project_metadata("gopad", "tray_folded", on)


func board_x() -> float:
	return strip_w() if narrow() else tray_w()


func say(t: String) -> void:
	note.text = t
	note.show()
	note_t = Time.get_ticks_msec() + 2600
	note.reset_size()
	note.position = Vector2(board_x() + (size.x - board_x() - note.size.x) / 2, 14 * UI.scale)


func open(t: String, base_type: String, inside: Array) -> void:
	base = base_type
	nodes = inside
	at = Vector2.ZERO
	tray_at = 0
	sel_line = -1
	tray_open = false
	show_start = false
	close_card()
	load_text(t)


func load_text(t: String) -> void:
	doc = B.parse(t)
	drag = {}
	hold = {}
	target = {}
	lay()


func commit(b = null) -> void:
	var t := B.text(doc)
	if b != null:
		sel_line = b.line
	changed.emit(t)


func set_bad(line: int) -> void:
	bad = line
	board.queue_redraw()


func go_to(fn: String) -> void:
	for h in pic.hits:
		if h.what == "block" and h.top and B.signature(h.b.raw).name == fn:
			glide = Vector2.ZERO
			at.y = h.r.position.y - 16 * UI.scale
			keep_in()
			return


func find_wires() -> void:
	wires = {}
	var known := {}
	for f in functions():
		known[f.name] = true
	for t in doc.tops:
		if t.kids != null and B.signature(t.raw).name == "_ready":
			for b in t.kids:
				var m := (
					B
					. rx('^(?:([$%][\\w/%]+|\\$"[^"]+")\\.)?(\\w+)\\.connect\\((\\w+)\\)$')
					. search(b.raw)
				)
				if m and known.has(m.get_string(3)) and not wires.has(m.get_string(3)):
					wires[m.get_string(3)] = {
						"path": m.get_string(1), "signal": m.get_string(2), "b": b
					}


func quiet(b: Dictionary) -> bool:
	return wires.values().any(func(w): return is_same(w.b, b))


func only_wires(t: Dictionary) -> bool:
	return (
		not show_start
		and t.kids != null
		and B.signature(t.raw).name == "_ready"
		and not t.kids.is_empty()
		and t.kids.all(quiet)
	)


func unseen(line: String) -> bool:
	return B.signature(line).name == "_ready" and doc.tops.any(only_wires)


## What the top of a function says.
func face(b: Dictionary) -> Dictionary:
	var sh := B.show(b, true)
	if b.kids == null:
		return sh
	var g := B.signature(b.raw)
	var w: Dictionary = wires.get(g.name, wired.get(g.name, {}))
	if w.is_empty():
		return sh
	var to_argument := func(x): return {"s": x, "give": x}
	return {"group": "Events", "parts": [B.say(heard(w))] + g.args.map(to_argument)}


func heard(w: Dictionary) -> String:
	var p: String = w.path
	return List.said(
		base if p == "" else kinds[p].kind if kinds.has(p) else "",
		w.signal,
		"this" if p == "" else p.trim_prefix("$").trim_prefix("%").replace('"', "").get_file()
	)


## [heading, events], first for this node, then for those inside it
func events() -> Array:
	var mine := []
	for b in doc.tops:
		if not b.raw.begins_with("signal "):
			continue
		var h := B.head(b.raw).trim_prefix("signal ")
		var argument_name := func(a): return a.get_slice(":", 0).strip_edges()
		mine.append(
			[
				h.get_slice("(", 0).strip_edges(),
				(
					Array(h.get_slice("(", 1).get_slice(")", 0).split(",", false)).map(
						argument_name
					)
					if "(" in h
					else []
				)
			]
		)
	var out := [["", List.EVENTS + List.events_of("", base, mine)]]
	for n in nodes:
		if not kinds.has(n):
			continue
		var got := List.events_of(n, kinds[n].kind, kinds[n].get("signals", []))
		if got:
			out.append([n.trim_prefix("$").replace('"', ""), got])
	return out


## "func _ready():" -> "when the game starts"
func name_of(line: String) -> String:
	var w: Dictionary = wires.get(B.signature(line).name, wired.get(B.signature(line).name, {}))
	if w:
		return heard(w)
	var ps: Array = B.hat(line).parts
	return (
		ps[0].s
		if ps[0].s != "to do" and ps[0].s != "when"
		else B.signature(line).name.trim_prefix("_").replace("_", " ")
	)


func words(s: String, bold := true, px := 16) -> float:
	return UI.font(bold).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px * u)).x


func short(s: String, n := 38) -> String:
	return s if s.length() <= n else s.left(n - 1) + "…"


func label_of(p: Dictionary) -> String:
	if p.type in ["text", "action", "scene"]:
		return short(
			(
				p.text.substr(1, p.text.length() - 2).get_file()
				if p.type == "scene"
				else p.text.substr(1, p.text.length() - 2)
			)
		)
	return short(SIGNS.get(p.text, p.text) if OPS.has(p.type) else p.text)


func picks(p: Dictionary) -> bool:
	return p.type in ["axis", "action", "scene"] or OPS.has(p.type)


func measure(parts: Array) -> Vector2:
	var w := 0.0
	var h := 26 * u
	for p in parts:
		if p.has("give"):
			p.size = Vector2(words(p.s) + 22 * u, 32 * u)
		elif p.has("s"):
			p.size = Vector2(words(short(p.s, 70)), 24 * u)
		elif p.parts:
			p.size = measure(p.parts) + Vector2(20, 8) * u
		else:
			p.size = Vector2(
				maxf(words(label_of(p), false) + (36 if picks(p) else 22) * u, 40 * u), 32 * u
			)
		w += p.size.x
		h = maxf(h, p.size.y)
	return Vector2(w + maxi(parts.size() - 1, 0) * 8 * u, h)


func put_parts(
	out: Dictionary, parts: Array, x: float, mid: float, info: Dictionary, back: Color
) -> void:
	for p in parts:
		var r := Rect2(x, mid - p.size.y / 2, p.size.x, p.size.y)
		x += p.size.x + 8 * u
		if p.has("give"):
			box(out, r, List.color("Variables"), 16, Color(1, 1, 1, .35))
			text(out, p.s, r, Color.WHITE, true)
			out.hits.append(info.merged({"r": r, "what": "give", "raw": p.give}, true))
		elif p.has("s"):
			text(out, short(p.s, 70), r, Color.WHITE, true)
		else:
			out.hits.append(info.merged({"r": r.grow(3 * u), "what": "slot", "slot": p}, true))
			if p.parts:
				var c := List.color(p.group)
				c = c.lightened(.14) if c.is_equal_approx(back) else c
				box(out, r, c, 16, Color(1, 1, 1, .35))
				put_parts(out, p.parts, r.position.x + 10 * u, mid, info, c)
			elif picks(p):
				box(out, r, back.darkened(.35), 16)
				text(
					out,
					label_of(p),
					Rect2(r.position, r.size - Vector2(12 * u, 0)),
					Color.WHITE,
					false
				)
				out.draw.append({"k": "tri", "p": Vector2(r.end.x - 15 * u, mid)})
			else:
				box(out, r, UI.INK, 16)
				text(out, label_of(p), r, UI.BACK, false)


## The same parts on as many lines as they need to stay within "fold". Long words go below, never
## off the edge.
func lines_of(parts: Array, side: float) -> Array:
	measure(parts)
	if fold <= 0 or measure(parts).x + side <= fold:
		return [parts]
	var room := maxf(fold - side, 60 * u)
	var bits := []
	var out := [[]]
	for p in parts:
		if p.has("s") and not p.has("give"):
			for w in short(p.s, 70).split(" ", false):
				bits.append({"s": w})
		else:
			bits.append(p)
	for b in bits:
		var line: Array = out[-1]
		var last: Dictionary = line[-1] if line else {}
		var plain: bool = (
			b.has("s") and not b.has("give") and last.has("s") and not last.has("give")
		)
		var next: Array = line.slice(0, -1) + [{"s": last.s + " " + b.s}] if plain else line + [b]
		if line.is_empty() or measure(next).x <= room:
			out[-1] = next
		else:
			out.append([b])
	return out


func size_of(lines: Array) -> Vector2:
	var s := Vector2(0, (lines.size() - 1) * 4 * u)
	for l in lines:
		var m := measure(l)
		s = Vector2(maxf(s.x, m.x), s.y + m.y)
	return s


func put_lines(
	out: Dictionary, lines: Array, x: float, y: float, info: Dictionary, back: Color
) -> void:
	for l in lines:
		var h := measure(l).y
		put_parts(out, l, x, y + h / 2, info, back)
		y += h + 4 * u


func box(out: Dictionary, r: Rect2, c: Color, rad: float, line := Color(0, 0, 0, 0)) -> void:
	out.draw.append({"k": "box", "r": r, "c": c, "rad": rad, "line": line})


func text(out: Dictionary, s: String, r: Rect2, c: Color, bold: bool, left := false) -> void:
	out.draw.append({"k": "text", "s": s, "r": r, "c": c, "bold": bold, "left": left})


func fresh_pic() -> Dictionary:
	return {"nubs": [], "draw": [], "hits": [], "drops": [], "end": Vector2.ZERO}


## One line of a block: its colored body with everything on it. Returns its size.
func bar(
	out: Dictionary,
	x: float,
	y: float,
	sh: Dictionary,
	info: Dictionary,
	wide := 120.0,
	hat := false
) -> Vector2:
	var c := Color("766a48") if sh.group == "Note" else List.color(sh.group)
	var ls := lines_of(sh.parts, 30 * u)
	var m := size_of(ls)
	var s := Vector2(maxf(m.x + 30 * u, wide * u), m.y + (24 if hat else 16) * u)
	out.hits.append(info.merged({"r": Rect2(x, y, s.x, s.y), "what": "block"}))
	box(out, Rect2(x, y, s.x, s.y), c, 18 if hat else 10, c.darkened(.28))
	put_lines(out, ls, x + 15 * u, y + (s.y - m.y) / 2 + (2 * u if hat else 0.0), info, c)
	# The tab that joins this block to the next one.
	if not info.get("top", false) or hat:
		out.nubs.append(
			{
				"k": "nub",
				"p": Vector2(x + (36 if info.b.kids != null and not hat else 18) * u, y + s.y - 1),
				"c": c
			}
		)
	out.end = out.end.max(Vector2(x, y) + s)
	return s


func lay_block(out: Dictionary, b: Dictionary, x: float, y: float, info: Dictionary) -> float:
	var sh := B.show(b)
	if b.kids == null:
		return y + bar(out, x, y, sh, info).y
	var c := List.color(sh.group)
	var spine: int = out.draw.size()
	var from := y
	var w := 160 * u
	out.draw.append({})
	var arms: Array = [b] + b.more
	for k in arms.size():
		var a: Dictionary = arms[k]
		var i := info if k == 0 else info.merged({"b": a, "arm": b}, true)
		var s := bar(out, x, y, B.show(a), i, 160)
		w = maxf(w, s.x)
		y += s.y
		if a.kids != null:
			y = lay_list(out, a.kids, x + 18 * u, y, not B.head(a.raw).begins_with("match "))
	var foot := Rect2(x, y, w, 16 * u)
	box(out, foot, c, 8, c.darkened(.28))
	out.nubs.append({"k": "nub", "p": Vector2(x + 18 * u, foot.end.y - 1), "c": c})
	out.hits.append(info.merged({"r": foot, "what": "block"}))
	out.draw[spine] = {
		"k": "box",
		"r": Rect2(x, from + 20 * u, 18 * u, foot.end.y - from - 20 * u),
		"c": c,
		"rad": 8,
		"line": Color(0, 0, 0, 0)
	}
	out.hits.append(
		info.merged(
			{"r": Rect2(x, from + 40 * u, 18 * u, foot.end.y - from - 40 * u), "what": "block"}
		)
	)
	return foot.end.y


func lay_list(out: Dictionary, list: Array, x: float, y: float, takes := true) -> float:
	var any := false
	takes = takes and not list.any(func(b): return b.fixed)
	for i in list.size():
		var b: Dictionary = list[i]
		if B.hollow(b) or quiet(b):
			continue
		if takes:
			out.drops.append({"list": list, "i": i, "p": Vector2(x, y)})
		any = true
		y = (
			lay_block(
				out, b, x, y, {"b": b, "list": list, "i": i, "top": false, "fixed": not takes}
			)
			+ 2 * u
		)
	if takes:
		out.drops.append({"list": list, "i": list.size(), "p": Vector2(x, y)})
	return y if any else y + 34 * u


func lay() -> void:
	u = UI.scale * zoom
	if doc.is_empty():
		return
	find_wires()
	pic = fresh_pic()
	var x := 24 * u
	var y := 20 * u
	var was_fn := false
	for i in doc.tops.size():
		var b: Dictionary = doc.tops[i]
		var fn: bool = b.kids != null
		if fn and only_wires(b):
			continue
		if i > 0 and (fn or was_fn):
			y += 28 * u
		was_fn = fn
		y += (
			(
				bar(
					pic,
					x,
					y,
					face(b),
					{"b": b, "list": doc.tops, "i": i, "top": true, "fixed": true},
					200 if fn else 120,
					fn
				)
				. y
			)
			+ 2 * u
		)
		if fn:
			y = lay_list(pic, b.kids, x, y)
	if not doc.tops.any(func(b): return b.kids != null):
		text(
			pic,
			"Drag an event from Events to begin",
			Rect2(x, y + 30 * u, 400 * u, 30 * u),
			UI.SUB,
			false,
			true
		)
	lay_tray()
	board.position = Vector2(board_x(), 0)
	board.size = Vector2(maxf(size.x - board_x(), 0), size.y)
	tray.size = Vector2(tray_w(), size.y)
	top.size = size
	keep_in()
	for c in [board, tray, top]:
		c.queue_redraw()


func keep_in() -> void:
	var room: float = (card.size.y + 24 * UI.scale) if card.visible else 0.0
	at = at.clamp(
		Vector2.ZERO,
		(pic.end + Vector2(60 * UI.scale, 90 * UI.scale + room) - board.size).max(Vector2.ZERO)
	)
	tray_at = clampf(tray_at, 0, maxf(tray_pic.end.y + 30 * UI.scale - size.y, 0))
	board.queue_redraw()
	tray.queue_redraw()


func globals() -> Array:
	var out := []
	for b in doc.tops:
		var m := (
			B
			. rx("^(?:@\\w+(?:\\([^)]*\\))?\\s+)*(?:static\\s+)?(?:var|const)\\s+(\\w+)")
			. search(b.raw)
		)
		if m:
			out.append(m.get_string(1))
	return out


func functions() -> Array:
	var is_function := func(b): return b.raw.begins_with("func ")
	return doc.tops.filter(is_function).map(func(b): return B.signature(b.raw))


func function_of(list: Array) -> Dictionary:
	for t in doc.tops:
		if t.kids == null:
			continue
		if is_same(t.kids, list):
			return t
		for b in B.every([t]):
			if b.kids != null and is_same(b.kids, list):
				return t
	return {}


func actions() -> Array:
	var mine := []
	var rest := []
	for p in ProjectSettings.get_property_list():
		if p.name.begins_with("input/"):
			var a: String = p.name.trim_prefix("input/")
			(rest if a.begins_with("ui_") else mine).append(a)
	return (
		mine
		+ ["ui_accept", "ui_left", "ui_right", "ui_up", "ui_down"].filter(func(a): return a in rest)
	)


func start_code(code: String) -> String:
	var s := List.fresh(code)
	var a := actions()
	for d in ["left", "right", "up", "down"]:
		for want in [d, "forward"] if d == "up" else [d, "back"] if d == "down" else [d]:
			if want in a:
				s = s.replace('"ui_%s"' % d, '"%s"' % want)
				break
	if a:
		s = s.replace('"ui_accept"', '"%s"' % ("jump" if "jump" in a else a[0]))
	return s


func lay_tray() -> void:
	tray_pic = fresh_pic()
	if not tray_shown():
		return
	var x := strip_w() + 14 * UI.scale
	fold = tray_w() - x - 18 * UI.scale
	ty = 16 * u
	var g: String = List.GROUPS[group][0]
	var give := func(raw: String) -> void: ty += tray_value(raw, x, ty) + 12 * u
	var give_do := func(raw: String, kids = null, more := []) -> void:
		var b := B.block(raw, kids)
		for m in more:
			b.more.append(B.block(m, [B.block("pass")]))
		ty = (
			lay_block(
				tray_pic,
				b,
				x,
				ty,
				{"b": b, "list": [], "i": 0, "top": false, "fixed": false, "tray": "do"}
			)
			+ 12 * u
		)
	var push := func(t: String, what: String) -> void:
		var r := Rect2(x, ty, words(t) + 34 * u, 42 * u)
		box(tray_pic, r, UI.FIELD2, 12)
		text(tray_pic, t, r, UI.INK, true)
		tray_pic.hits.append({"r": r, "what": what})
		ty += 56 * u
	var hint := func(t: String) -> void:
		text(tray_pic, t, Rect2(x, ty, fold, 24 * u), UI.SUB, false, true)
		ty += 32 * u
	match g:
		"Events":
			for part in events():
				if part[0] != "":
					ty += 6 * u
					hint.call(part[0])
				for e in part[1]:
					ty += (
						(
							bar(
								tray_pic,
								x,
								ty,
								event_face(e),
								{"b": B.block(e[1], []), "tray": "event", "event": e, "top": false},
								120,
								true
							)
							. y
						)
						+ 14 * u
					)
		"Variables":
			push.call("Make a variable", "new_var")
			for v in globals():
				give.call(v)
			if globals():
				give_do.call("%s = 0" % globals()[0])
				give_do.call("%s += 1" % globals()[0])
			give_do.call("var thing = 0")
		"Objects":
			hint.call("Drop these into white spaces")
			give.call("self")
			for n in nodes:
				give.call(n)
			if nodes:
				give_do.call(nodes[0] + ".hide()")
				give_do.call(nodes[0] + ".show()")
		"Functions":
			push.call("Make a function", "new_func")
			for f in functions():
				if not f.name.begins_with("_"):
					give_do.call("%s(%s)" % [f.name, ", ".join(f.args.map(func(_a): return "0"))])
		"Code":
			give_do.call("# Write a note")
			give_do.call("pass # tap to write code")
		_:
			if g == "Control":
				for h in List.HOLD:
					give_do.call(h[1], [B.block("pass")], h[2])
			for e in List.DO:
				if e[0] == g and e[3] != "-" and List.fits(e[3], base):
					give_do.call(start_code(e[2]))
			for e in List.VALUES:
				if e[0] == g and List.fits(e[3], base):
					give.call(start_code(e[2]))
	fold = 0


func tray_value(raw: String, x: float, y: float) -> float:
	var h := float_value(tray_pic, raw, x, y)
	tray_pic.hits.append({"r": Rect2(x, y, h.x, h.y), "what": "block", "tray": "value", "raw": raw})
	tray_pic.end = tray_pic.end.max(Vector2(x, y) + h)
	return h.y


func float_value(out: Dictionary, raw: String, x: float, y: float) -> Vector2:
	var v := B.value(raw, 0, raw.length())
	var name := raw.trim_prefix("$")
	if name.count("/") > 1:
		name = name.replace('"', "").get_file()
	var parts: Array = v.parts if v else [B.say(name)]
	var c := List.color(
		v.group if v else "Objects" if raw in nodes or raw == "self" else "Variables"
	)
	var ls := lines_of(parts, 24 * u)
	var s := size_of(ls) + Vector2(24, 12) * u
	box(out, Rect2(x, y, s.x, s.y), c, 19, Color(1, 1, 1, .35))
	put_lines(out, ls, x + 12 * u, y + 6 * u, {}, c)
	return s


func strip_rect(i: int) -> Rect2:
	var h := minf(56 * UI.scale, (size.y - 12 * UI.scale) / List.GROUPS.size())
	return Rect2(6 * UI.scale, 6 * UI.scale + h * i, strip_w() - 12 * UI.scale, h - 4 * UI.scale)


func paint(on: Control, p: Dictionary, off: Vector2) -> void:
	var view := Rect2(Vector2.ZERO, on.size)
	for d in p.draw + p.nubs:
		match d.k:
			"box":
				var r := Rect2(d.r.position + off, d.r.size)
				if not view.intersects(r):
					continue
				var s := UI.box(d.c, minf(d.rad * zoom, r.size.y / UI.scale / 2))
				s.set_border_width_all(maxi(int(UI.scale), 1) if d.line.a > 0 else 0)
				s.border_color = d.line
				on.draw_style_box(s, r)
			"text":
				var r := Rect2(d.r.position + off, d.r.size)
				if not view.intersects(r):
					continue
				var f := UI.font(d.bold)
				var px := int(16 * u)
				var y := r.get_center().y + (f.get_ascent(px) - f.get_descent(px)) / 2
				var w := f.get_string_size(d.s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
				on.draw_string(
					f,
					Vector2(r.position.x if d.left else r.get_center().x - w / 2, y).round(),
					d.s,
					HORIZONTAL_ALIGNMENT_LEFT,
					-1,
					px,
					d.c
				)
			"nub":
				var c: Vector2 = d.p + off
				var z := u
				on.draw_colored_polygon(
					[c, c + Vector2(26, 0) * z, c + Vector2(21, 6) * z, c + Vector2(5, 6) * z], d.c
				)
			"tri":
				var c: Vector2 = d.p + off
				var z := 4 * u
				on.draw_colored_polygon(
					[c + Vector2(-z, -z / 2), c + Vector2(z, -z / 2), c + Vector2(0, z / 2 + 1)],
					Color(1, 1, 1, .8)
				)


func ring(on: Control, r: Rect2, c: Color, rad := 11.0) -> void:
	var s := UI.box(Color(0, 0, 0, 0), rad)
	s.draw_center = false
	s.border_color = c
	s.set_border_width_all(int(3 * UI.scale))
	on.draw_style_box(s, r.grow(2 * UI.scale))


func mark(on: Control) -> void:
	var wrong := {}
	for h in pic.hits:
		if h.what != "block":
			continue
		if bad >= 0 and h.b.line <= bad and (wrong.is_empty() or h.b.line > wrong.b.line):
			wrong = h
		if (
			h.b.line == sel_line
			and card.visible
			and not editing.has("slot")
			and h.r.size.x > 20 * u
			and h.r.size.y > 20 * u
		):
			ring(on, Rect2(h.r.position - at, h.r.size), Color.WHITE)
	if wrong:
		ring(on, Rect2(wrong.r.position - at, wrong.r.size), UI.BAD)
	if editing.has("slot"):
		var r := slot_rect()
		if r.size.x > 0:
			ring(on, Rect2(r.position - at, r.size), UI.ACCENT, 18)
	if target.has("p"):
		on.draw_style_box(
			UI.box(Color.WHITE, 3),
			Rect2(target.p - at - Vector2(0, 4 * UI.scale), Vector2(200, 6) * u)
		)
	elif target.has("slot"):
		ring(on, Rect2(target.r.position - at, target.r.size), Color.WHITE, 18)


func paint_tray() -> void:
	tray.draw_rect(Rect2(Vector2.ZERO, tray.size), UI.BACK)
	if tray_shown():
		paint(tray, tray_pic, Vector2(0, -tray_at))
	tray.draw_rect(Rect2(0, 0, strip_w(), size.y), UI.PANEL)
	for i in List.GROUPS.size():
		var r := strip_rect(i)
		var c := Color(List.GROUPS[i][1])
		var on: bool = i == group and tray_shown()
		if on:
			tray.draw_style_box(UI.box(UI.FIELD2, 12), r)
		var f := UI.font(on)
		var px := int((11 if UI.phone else 13) * UI.scale)
		var w := f.get_string_size(List.GROUPS[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var tight := r.size.y < 44 * UI.scale
		var dot := (
			Vector2(r.position.x + 10 * UI.scale, r.get_center().y)
			if tight
			else Vector2(r.get_center().x, r.position.y + r.size.y * .32)
		)
		tray.draw_circle(dot, (5 if tight else 8) * UI.scale, c.lightened(.1), true, -1, true)
		tray.draw_string(
			f,
			(
				(
					Vector2(r.position.x + 20 * UI.scale, r.get_center().y + 5 * UI.scale)
					if tight
					else Vector2(r.get_center().x - w / 2, r.end.y - 7 * UI.scale)
				)
				. round()
			),
			List.GROUPS[i][0],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			px,
			UI.INK if on else UI.SUB
		)
	if tray_shown():
		Grip.mark(
			tray,
			Vector2(tray.size.x - 6 * UI.scale, size.y / 2),
			false,
			hold.get("moving", "") == "size"
		)
	if drag and drag.p.x < tray_w():
		tray.draw_rect(Rect2(Vector2.ZERO, tray.size), Color(UI.PANEL, .8))
		tray.draw_texture(UI.icon("trash", 40), tray.size / 2 - Vector2(20, 20) * UI.scale)


func paint_drag() -> void:
	if drag.is_empty():
		return
	paint(top, drag.pic, drag.p - drag.grab)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			fingers[e.index] = e.position
			if fingers.size() == 1:
				down(e.position)
			else:
				cancel()
				pinch = gap_now().merged({"from": gap_now().gap, "on": false})
		else:
			fingers.erase(e.index)
			if pinch and fingers.size() < 2:
				if pinch.on:
					keep_zoom()
			if fingers.size() < 2:
				pinch = {}
			if fingers.is_empty():
				if e.canceled:
					cancel()
				else:
					up(e.position)
	elif e is InputEventScreenDrag:
		if not fingers.has(e.index):
			return
		var d: Vector2 = e.position - fingers[e.index]
		fingers[e.index] = e.position
		if fingers.size() > 1:
			at -= d / fingers.size()
			keep_in()
			var g := gap_now()
			# Two fingers that only slide don't zoom.
			if not pinch.on and absf(g.gap - pinch.from) > maxf(24 * UI.scale, pinch.from * .12):
				pinch.on = true
				pinch.gap = g.gap
			if pinch.on:
				next_zoom = {"z": next_zoom.get("z", zoom) * g.gap / pinch.gap, "mid": g.mid}
				pinch.gap = g.gap
		else:
			move(e.position)
	elif e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		pass
	elif e is InputEventMouseButton:
		var step := {
			MOUSE_BUTTON_WHEEL_UP: Vector2(0, -60),
			MOUSE_BUTTON_WHEEL_DOWN: Vector2(0, 60),
			MOUSE_BUTTON_WHEEL_LEFT: Vector2(-60, 0),
			MOUSE_BUTTON_WHEEL_RIGHT: Vector2(60, 0)
		}
		if step.has(e.button_index) and e.is_command_or_control_pressed():
			if e.pressed:
				set_zoom(
					zoom * (1.08 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.08),
					e.position
				)
				keep_zoom()
		elif step.has(e.button_index):
			if e.position.x < tray_w():
				tray_at += step[e.button_index].y * UI.scale
			else:
				at += step[e.button_index] * UI.scale
			keep_in()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				down(e.position)
			else:
				up(e.position)
	elif e is InputEventMouseMotion and hold:
		move(e.position)
	elif e is InputEventMagnifyGesture:
		set_zoom(zoom * e.factor, e.position)
		keep_zoom()
	elif e is InputEventPanGesture:
		at += e.delta * 12 * UI.scale
		keep_in()
	accept_event()


func hit(p: Vector2) -> Dictionary:
	if p.x < strip_w():
		for i in List.GROUPS.size():
			if strip_rect(i).grow(2 * UI.scale).has_point(p):
				return {"what": "group", "i": i}
		return {}
	if tray_shown() and p.x >= tray_w() - 8 * UI.scale and p.x < tray_w():
		return {}
	var in_tray := p.x < tray_w()
	var from: Dictionary = tray_pic if in_tray else pic
	var q := p + Vector2(0, tray_at) if in_tray else p - board.position + at
	var got := {}
	# The last one is on top.
	for h in from.hits:
		if h.r.has_point(q) and (not in_tray or h.what != "slot"):
			got = h
	return got.merged({"q": q}) if got else {}


func down(p: Vector2) -> void:
	glide = Vector2.ZERO
	if grip_rect().has_point(p):
		hold = {
			"from": p, "last": p, "hit": {}, "moving": "size", "tray": true, "off": tray_w() - p.x
		}
		tray.queue_redraw()
		return
	if not finish_edit():
		close_card()
	hold = {"from": p, "last": p, "hit": hit(p), "moving": "", "tray": p.x < tray_w()}


func move(p: Vector2) -> void:
	if hold.is_empty():
		return
	if hold.moving == "size":
		pull_tray(p.x + hold.off)
		return
	# Scrolled at first, then pulled out.
	if hold.moving == "":
		if p.distance_to(hold.from) < 9 * UI.scale:
			return
		hold.moving = "scroll"
		pick_up(p)
	elif hold.moving == "scroll" and hold.tray and p.x > tray_w() - 24 * UI.scale:
		pick_up(p, true)
	if hold.moving == "carry":
		drag.p = p
		aim()
	elif hold.tray:
		tray_at -= p.y - hold.last.y
		keep_in()
	else:
		glide = hold.last - p
		at += glide
		keep_in()
	hold.last = p


func up(_p: Vector2) -> void:
	if hold.is_empty():
		return
	if hold.moving == "size":
		end_pull()
		hold = {}
		tray.queue_redraw()
		return
	var h := hold
	hold = {}
	if h.moving == "carry":
		drop()
	elif h.moving == "":
		glide = Vector2.ZERO
		tap(h.hit)
	elif narrow() and tray_open and not h.tray:
		tray_open = false
		lay()


func cancel() -> void:
	if hold.get("moving", "") == "size":
		end_pull()
	hold = {}
	glide = Vector2.ZERO
	if drag:
		drag = {}
		target = {}
		doc = B.parse(B.text(doc)) if not before else before
		before = {}
		lay()


var before := {}  # The script as it was when a block was lifted.


func pick_up(p_now: Vector2, sure := false) -> void:
	var h: Dictionary = hold.hit
	if h.is_empty() or h.what in ["group", "new_var", "new_func"]:
		return
	# In the tray, a sideways pull takes a block out; up and down scrolls.
	var tray_kind: String = h.get("tray", "")
	if hold.tray and not sure and absf(p_now.y - hold.from.y) > absf(p_now.x - hold.from.x):
		return
	var p := fresh_pic()
	var grab: Vector2 = h.q - h.r.position
	if h.what == "give" and tray_kind == "" or tray_kind == "value":
		var raw: String = h.raw
		float_value(p, raw, 0, 0)
		drag = {"kind": "value", "raw": raw}
		if h.what == "give":
			grab = h.r.size / 2
	elif tray_kind == "event":
		drag = {"kind": "event", "event": h.event}
		bar(p, 0, 0, event_face(h.event), {"b": h.b}, 120, true)
	else:
		if h.top or h.fixed or h.has("arm"):
			return
		before = B.parse(B.text(doc)) if tray_kind == "" else {}
		var b: Dictionary = copy(h.get("arm", h.b)) if tray_kind != "" else h.b
		for x in (tray_pic if tray_kind != "" else pic).hits:
			if x.what == "block" and x.has("b") and is_same(x.b, h.get("arm", h.b)):
				grab = h.q - x.r.position
				break
		lay_block(p, b, 0, 0, {"b": b, "list": [], "i": 0, "top": false, "fixed": false})
		if tray_kind == "":
			h.list.remove_at(h.i)
			B.tidy(h.list)
			lay()
		drag = {"kind": "do", "b": b, "new": tray_kind != ""}
	# One that was folded in the tray is a single line again.
	if tray_kind != "":
		grab = grab.clamp(Vector2.ZERO, (p.end - Vector2(8, 8) * UI.scale).max(Vector2.ZERO))
	drag.merge({"pic": p, "grab": grab, "p": hold.last})
	hold.moving = "carry"
	if narrow() and tray_open:
		tray_open = false
		lay()


func copy(b: Dictionary) -> Dictionary:
	return b.duplicate(true)


func aim() -> void:
	target = {}
	top.queue_redraw()
	board.queue_redraw()
	tray.queue_redraw()
	if drag.p.x < tray_w():
		return
	if drag.kind == "value":
		var q: Vector2 = drag.p - board.position + at
		var area := INF
		for h in pic.hits:
			if (
				h.what == "slot"
				and h.slot.type in ["val", "bool", "target"]
				and h.r.grow(6 * UI.scale).has_point(q)
				and h.r.get_area() < area
			):
				target = h
				area = h.r.get_area()
	elif drag.kind == "do":
		var q: Vector2 = drag.p - drag.grab - board.position + at
		var far := 1e9
		for d in pic.drops:
			var gap: Vector2 = (d.p - q).abs()
			if gap.y > 70 * UI.scale or gap.x > 320 * UI.scale:
				continue
			var n := gap.y + gap.x * .35
			if n < far:
				far = n
				target = d


func drop() -> void:
	var d := drag
	var t := target
	drag = {}
	target = {}
	var bin: bool = d.p.x < tray_w()
	top.queue_redraw()
	if d.kind == "event":
		if bin:
			lay()
		else:
			add_event(d.event)
	elif d.kind == "value":
		if t:
			give_value(t.b, t.slot, d.raw)
		else:
			lay()
	elif t:
		before = {}
		insert(d.b, t.list, t.i, d.new)
	elif bin and not d.new:
		before = {}
		say("Block deleted. Undo brings it back.")
		commit()
	else:
		if before:
			doc = before
		before = {}
		lay()


func insert(b: Dictionary, list: Array, i: int, new: bool) -> void:
	if new:
		unique(b, function_of(list))
	b.pre = ""
	list.insert(i, b)
	B.tidy(list)
	commit(b)
	if new and B.show(b).group in ["Code", "Note"] and b.kids == null:
		edit_line(at_line(sel_line))


## A second "for i" inside the first, or a second "var thing", would clash.
func unique(b: Dictionary, fn: Dictionary) -> void:
	if fn.is_empty():
		return
	var m := B.rx("^(?:for|var) (\\w+)").search(b.raw)
	if not m:
		return
	var all := B.write([fn], 0, doc.unit)
	var n := m.get_string(1)
	var now := n
	var k := 1
	while B.rx("\\b%s\\b" % now).search(all):
		k += 1
		now = "ijkmnpqrst"[k - 1] if n == "i" and k <= 10 else n + str(k)
	b.raw = b.raw.replace(" " + n + " ", " " + now + " ")


func tap(h: Dictionary) -> void:
	if h.is_empty():
		if narrow() and tray_open:
			tray_open = false
			lay()
	if h.is_empty():
		return
	match h.what:
		"group":
			var same_one: bool = group == h.i
			group = h.i
			tray_at = 0
			put_away(tray_shown() and same_one)
			lay()
			place_card()
		"new_var":
			ask("Name the variable", "score", make_var)
		"new_func":
			ask("Name the function", "do_something", make_func)
		"slot" when not h.has("tray"):
			edit_slot(h.b, h.slot, h.get("list", []))
		_:
			if h.get("tray", "") == "event":
				add_event(h.event)
			elif h.has("tray"):
				say("Drag it into your script")
			elif h.what == "give":
				say("Drag it into a white space")
			else:
				select(h)


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	if note.visible and Time.get_ticks_msec() > note_t:
		note.hide()
	if next_zoom:
		var n := next_zoom
		next_zoom = {}
		set_zoom(n.z, n.mid)
	zoomer.visible = (
		not card.visible
		and not (narrow() and tray_open)
		and drag.is_empty()
		and board.size.x > 160 * UI.scale
	)
	if zoomer.visible:
		zoomer.reset_size()
		zoomer.position = size - zoomer.size - Vector2(12, 12) * UI.scale
	if drag:
		var edge := 60 * UI.scale
		var go := Vector2.ZERO
		if drag.p.x > tray_w():
			if drag.p.y < edge:
				go.y = drag.p.y - edge
			elif drag.p.y > size.y - edge:
				go.y = drag.p.y - size.y + edge
			if drag.p.x > size.x - edge:
				go.x = drag.p.x - size.x + edge
		if go:
			at += go * dt * 9
			keep_in()
			aim()
	elif hold.is_empty() and glide.length() > .4:
		at += glide
		glide *= pow(.03, dt)
		keep_in()


func at_line(line: int) -> Dictionary:
	for b in B.every(doc.tops):
		if b.line == line:
			return b
	return {}


func give_value(b: Dictionary, s: Dictionary, v: String) -> void:
	if s.tight:
		v = B.snug(v)
	b.raw = b.raw.left(s.a) + v + b.raw.substr(s.b)
	commit(b)


## "" and a message when it cannot be used
func free_name(n: String) -> String:
	n = n.strip_edges().replace(" ", "_")
	if n != "" and n[0] >= "0" and n[0] <= "9":
		say("A name can't start with a number")
		return ""
	if (
		not n.is_valid_ascii_identifier()
		or n in B.WORDS
		or (
			n
			in [
				"var",
				"func",
				"for",
				"self",
				"true",
				"false",
				"null",
				"pass",
				"break",
				"continue",
				"const",
				"class",
				"extends",
				"signal",
				"match"
			]
		)
	):
		say("Use letters, numbers and _")
		return ""
	if n in globals() or functions().any(func(f): return f.name == n):
		say("%s is already used" % n)
		return ""
	if (
		ClassDB.class_has_method(base, n)
		or ClassDB.class_get_property_list(base).any(func(p): return p.name == n)
	):
		say("Godot already uses %s here" % n)
		return ""
	return n


func make_var(n: String) -> bool:
	n = free_name(n)
	if n == "":
		return false
	var i := 0
	var last := -1
	while i < doc.tops.size() and not B.rx("^(static )?func |^class ").search(doc.tops[i].raw):
		if B.rx("^(@\\w+(\\([^)]*\\))? )*var ").search(doc.tops[i].raw):
			last = i
		i += 1
	var spot := last + 1 if last >= 0 else i
	var b := B.block("var %s = 0" % n, null, "" if last >= 0 or spot == 0 else "\n")
	doc.tops.insert(spot, b)
	if spot + 1 < doc.tops.size() and doc.tops[spot + 1].pre == "":
		doc.tops[spot + 1].pre = "\n"
	commit(b)
	return true


func add_func(line: String) -> Dictionary:
	var b := B.block(line, [B.block("pass")], "" if doc.tops.is_empty() else "\n")
	doc.tops.append(b)
	doc.nl = true
	return b


func make_func(n: String) -> bool:
	n = free_name(n)
	if n == "":
		return false
	var b := add_func("func %s():" % n)
	commit(b)
	go_to(n)
	return true


func add_event(e: Array) -> void:
	var n: String = B.signature(e[1]).name
	if n == "_ready" and doc.tops.any(only_wires):
		show_start = true
		lay()
		go_to(n)
		return
	var there := functions().any(func(f): return f.name == n)
	if there and (e[3] == "" or wires.has(n) or wired.has(n)):
		say("Your script already has this event")
		lay()
		go_to(n)
		return
	if e[3] != "":
		var line := "%s.connect(%s)" % [e[3], n]
		var ready := {}
		for t in doc.tops:
			if B.signature(t.raw).name == "_ready":
				ready = t
		if ready.is_empty():
			ready = add_func("func _ready():")
		elif ready.kids == null and ready.raw.ends_with(": pass"):
			ready.raw = ready.raw.trim_suffix(" pass")
			ready.kids = []
		if ready.kids == null or ready.kids.any(func(b): return b.fixed):
			say("Tidy up _ready in Code first")
			lay()
			return
		ready.kids.append(B.block(line))
		B.tidy(ready.kids)
	# It was written, but nothing ran it.
	if there:
		commit()
		say("Now it runs " + e[0])
		go_to(n)
		return
	var b := add_func(e[1])
	commit(b)
	go_to(n)


func event_face(e: Array) -> Dictionary:
	var to_argument := func(x): return {"s": x, "give": x}
	return {"group": "Events", "parts": [B.say(e[0])] + B.signature(e[1]).args.map(to_argument)}


func remove(h: Dictionary) -> void:
	if h.has("arm"):
		h.arm.more.erase(h.b)
	else:
		h.list.remove_at(h.i)
		if not h.top:
			B.tidy(h.list)
		else:
			var n: String = B.signature(h.b.raw).name  # Stop listening for an event that is gone.
			if n != "":
				for b in B.every(doc.tops):
					if b.kids != null:
						var is_other := func(k): return not k.raw.ends_with(".connect(%s)" % n)
						b.kids = b.kids.filter(is_other)
						B.tidy(b.kids)
	sel_line = -1
	commit()
	say("Block deleted. Undo brings it back.")


func open_card(kids: Array) -> void:
	for c in card.get_children():
		card.remove_child(c)
		c.queue_free()
	card.add_child(UI.row(kids, true))
	card.show()
	place_card()
	show_editing.call_deferred()


func close_card() -> void:
	if not card.visible:
		return
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if f and card.is_ancestor_of(f):
		f.release_focus()
	card.hide()
	editing = {}
	board.queue_redraw()


func place_card() -> void:
	if not card.visible:
		return
	var w := minf(size.x - 24 * UI.scale, 760 * UI.scale)
	card.size = Vector2(w, 0)
	card.position = Vector2(
		clampf(
			board_x() + (size.x - board_x() - w) / 2,
			12 * UI.scale,
			maxf(size.x - w - 12 * UI.scale, 12 * UI.scale)
		),
		size.y - card.size.y - maxf(12 * UI.scale, 0.0)
	)


func slot_rect() -> Rect2:
	for h in pic.hits:
		if (
			h.what == "slot"
			and h.b.line == editing.line
			and h.slot.a == editing.slot.a
			and h.slot.b == editing.slot.b
			and h.slot.type == editing.slot.type
		):
			return h.r
	return Rect2()


## Keep what you are changing in sight.
func show_editing() -> void:
	if not card.visible:
		return
	var r := slot_rect() if editing.has("slot") else Rect2()
	if r.size.x == 0:
		for h in pic.hits:
			if h.what == "block" and h.b.line == sel_line:
				r = h.r
				break
	if r.size.x == 0:
		return
	at.y = maxf(at.y, r.end.y + 20 * UI.scale - card.position.y)
	at.y = minf(at.y, r.position.y - 12 * UI.scale)
	keep_in()


## [[label, value], ...]
func chips(list: Array, pick: Callable, now := "") -> Control:
	var f := HFlowContainer.new()
	for c in ["h_separation", "v_separation"]:
		f.add_theme_constant_override(c, int(6 * UI.scale))
	for c in list:
		f.add_child(UI.button(c[0], "", pick.bind(c[1]), "on" if str(c[1]) == now else "fill"))
	var s := UI.scroll(f)
	s.custom_minimum_size.y = minf(ceilf(list.size() / 6.0), 3) * 52 * UI.scale
	return s


func title(t: String) -> Control:
	return UI.row([UI.label(t, 16, UI.INK, true), UI.gap(), UI.button("", "x", close_card)])


func ask(t: String, hint: String, done: Callable) -> void:
	var f := field("")
	f.placeholder_text = hint
	editing = {"ask": true}
	var go := func():
		if done.call(f.text if f.text.strip_edges() != "" else hint):
			close_card()
	f.text_submitted.connect(func(_t): go.call())
	open_card([title(t), UI.row([f, UI.button("Make", "", go, "main")])])
	f.grab_focus()
	f.edit()


func field(t: String) -> LineEdit:
	var f := LineEdit.new()
	f.text = t
	f.size_flags_horizontal = SIZE_EXPAND_FILL
	f.custom_minimum_size.y = 46 * UI.scale
	f.select_all_on_focus = true
	f.keep_editing_on_text_submit = true
	return f


func select(h: Dictionary) -> void:
	var b: Dictionary = h.b
	sel_line = b.line
	editing = {}
	var bs := []
	var sh := B.show(b, h.top)
	var redo := func(what: Callable):
		close_card()
		what.call()
	if not h.top and not h.fixed and not h.has("arm"):
		var on_copy := func():
			var c := copy(b)
			c.pre = ""
			h.list.insert(h.i + 1, c)
			commit(c)
		bs.append(UI.button("Copy", "copy", redo.bind(on_copy), "fill"))
	if b.raw.begins_with("if ") or b.raw.begins_with("elif "):
		var whole_if: Dictionary = h.get("arm", b)
		var place: int = whole_if.more.find(b) + 1
		var on_plus := func():
			var a := B.block("elif true:", [B.block("pass")])
			whole_if.more.insert(place, a)
			commit(a)
		bs.append(UI.button("Else if", "plus", redo.bind(on_plus), "fill"))
		if not whole_if.more.any(func(a): return a.raw.begins_with("else")):
			var add_else := func():
				var a := B.block("else:", [B.block("pass")])
				whole_if.more.append(a)
				commit(a)
			bs.append(UI.button("Else", "plus", redo.bind(add_else), "fill"))
	if h.top and B.rx("^(@export )?var \\w").search(b.raw):
		var on: bool = b.raw.begins_with("@export ")
		var on_sliders := func():
			b.raw = b.raw.trim_prefix("@export ") if on else "@export " + b.raw
			commit(b)
		bs.append(
			UI.button(
				"Hide from Settings" if on else "Show in Settings",
				"sliders",
				redo.bind(on_sliders),
				"fill"
			)
		)
	if not b.fixed and not (h.top and b.kids != null and sh.group == "Events"):
		bs.append(UI.button("Edit code", "code", func(): edit_line(b), "fill"))
	if not (h.top and b.raw.begins_with("extends")) and not (h.fixed and not h.top):
		bs.append(UI.button("Delete", "trash", redo.bind(remove.bind(h)), "fill"))
	if b.fixed:
		say("Open Code to change this part")
	var f := HFlowContainer.new()
	for x in bs:
		f.add_child(x)
	open_card([title("Block"), f])
	board.queue_redraw()


## The block's own line, as text. Whatever is typed becomes blocks again.
func edit_line(b: Dictionary) -> void:
	if b.is_empty():
		return
	editing = {"line": b.line}
	sel_line = b.line
	var f: Control
	var raw: String = b.raw
	var start := (
		raw.trim_prefix("# ")
		if raw.begins_with("#")
		else "" if raw == "pass # tap to write code" else raw
	)
	if "\n" in raw:
		f = TextEdit.new()
		f.text = raw
		f.custom_minimum_size.y = 150 * UI.scale
		f.size_flags_horizontal = SIZE_EXPAND_FILL
	else:
		f = field(start)
		f.placeholder_text = 'print("Hello")'
	editing.apply = func() -> bool:
		var t: String = f.text.strip_edges(true, true) if f is LineEdit else f.text
		if t == "" or t == start:
			return true
		if raw.begins_with("#"):
			t = "# " + t
		if not B.closed(t):
			say("A bracket or quote isn't closed")
			return false
		if b.kids != null and not B.mask(B.head(t)).ends_with(":"):
			say("This line has to end with :")
			return false
		b.raw = t
		commit(b)
		return true
	var go := func():
		if finish_edit():
			close_card()
	if f is LineEdit:
		f.text_submitted.connect(func(_t): go.call())
	open_card(
		[
			title("Note" if raw.begins_with("#") else "Code"),
			UI.row([f, UI.button("Done", "check", go, "main")])
		]
	)
	f.grab_focus()
	if f is LineEdit:
		f.edit()


func finish_edit() -> bool:
	if not card.visible or not editing.has("apply"):
		close_card()
		return true
	var go: Callable = editing.apply
	if not go.call():
		return false
	close_card()
	return true


func edit_slot(b: Dictionary, s: Dictionary, list: Array) -> void:
	sel_line = b.line
	editing = {"line": b.line, "slot": s}
	var pick := func(v: String):
		close_card()
		b.raw = b.raw.left(s.a) + v + b.raw.substr(s.b)
		commit(b)
	var quoted := func(v: String): return '"%s"' % v
	if OPS.has(s.type):
		var put := func(op: String):
			var v := "%s %s %s" % [B.snug(s.left), op, B.snug(s.right)]
			close_card()
			b.raw = b.raw.left(s.from) + ("(%s)" % v if s.tight else v) + b.raw.substr(s.to)
			commit(b)
		var operator_choice := func(o):
			return [
				OP_WORDS[o] if s.type == "logic" else "%s  %s" % [SIGNS.get(o, o), OP_WORDS[o]], o
			]
		open_card([title("Choose"), chips(OPS[s.type].map(operator_choice), put, s.text)])
		return
	match s.type:
		"axis":
			open_card(
				[
					title("Direction"),
					chips(
						(
							[
								["x  left and right", "x"],
								["y  up and down", "y"],
								["z  forward and back", "z"]
							]
							. slice(0, 3 if List.fits("Node3D", base) else 2)
						),
						pick,
						s.text
					)
				]
			)
			return
		"action":
			var action_choice := func(a): return [a, quoted.call(a)]
			open_card([title("Which control?"), chips(actions().map(action_choice), pick, s.text)])
			return
		"scene":
			var out := []
			scenes("res://", out)
			var level_choice := func(f):
				return [f.get_file().get_basename().capitalize(), quoted.call(f)]
			open_card([title("Which level?"), chips(out.map(level_choice), pick, s.text)])
			return
	var is_text: bool = s.type == "text"
	var f := field(s.text.substr(1, s.text.length() - 2) if is_text else s.text)
	var was := f.text
	var fn := function_of(list)
	var fill := []
	editing.apply = func() -> bool:
		var t := f.text.strip_edges() if not is_text else f.text
		if t == was or t == "":
			return true
		if is_text:
			if '"' in t or "\\" in t:
				say("Leave out quotes and \\")
				return false
			t = quoted.call(t)
		elif s.type in ["global", "local"]:
			t = free_name(t)
			if t == "":
				return false
			B.rename(doc.tops if s.type == "global" or fn.is_empty() else [fn], s.text, t)
			commit(b)
			return true
		elif s.type in ["name", "type"]:
			if not t.is_valid_ascii_identifier():
				say("Use letters, numbers and _")
				return false
		elif not B.whole(t) or B.rx("(?<![=!<>])=(?!=)").search(B.mask(t)):
			say("That isn't one value")
			return false
		elif s.tight:
			t = B.snug(t)
		b.raw = b.raw.left(s.a) + t + b.raw.substr(s.b)
		commit(b)
		return true
	var go := func():
		if finish_edit():
			close_card()
	f.text_submitted.connect(func(_t): go.call())
	if s.type in ["val", "bool", "target"]:
		if s.type == "bool":
			fill += ["true", "false"]
		if fn:
			fill += B.signature(fn.raw).args
		if fn:
			for x in B.every(fn.kids):
				var m := B.rx("^(?:var|for) (\\w+)").search(x.raw)
				if m and not m.get_string(1) in fill:
					fill.append(m.get_string(1))
		fill += globals().filter(func(x): return not x in fill)
		var has_property := func(x):
			return (
				s.type == "target"
				and ClassDB.class_get_property_list(base).any(func(p): return p.name == x)
			)
		fill += ["position", "rotation", "scale", "visible"].filter(has_property)
		if s.type != "bool":
			fill += nodes.slice(0, 12)
	elif s.type == "type":
		fill = (
			["CharacterBody3D", "RigidBody3D", "StaticBody3D", "Area3D"]
			if List.fits("Node3D", base)
			else ["CharacterBody2D", "RigidBody2D", "StaticBody2D", "Area2D"]
		)
	elif s.type == "name":
		fill = functions().map(func(x): return x.name)
	var rows := [
		title(
			(
				{
					"global": "Rename everywhere",
					"local": "Rename",
					"text": "Text",
					"type": "Kind of object"
				}
				. get(s.type, "Value")
			)
		),
		UI.row([f, UI.button("Done", "check", go, "main")])
	]
	if fill:
		rows.append(chips(fill.map(func(x): return [x, x]), pick, s.text))
	open_card(rows)
	f.grab_focus()
	f.edit()


func scenes(d: String, out: Array) -> void:
	for f in DirAccess.get_files_at(d):
		if f.ends_with(".tscn"):
			out.append(d.path_join(f))
	for s in DirAccess.get_directories_at(d):
		if not s.begins_with(".") and s != "addons":
			scenes(d.path_join(s), out)
