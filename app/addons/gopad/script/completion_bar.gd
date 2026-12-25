@tool
extends Control
## Suggestions while typing: a row of names and lines, and the best one in gray after the cursor.
## Names come from Godot's own completion, queried through a scratch copy of the script; whole lines
## come from line_predictor.gd. Everything runs on the device.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Guess := preload("res://addons/gopad/script/line_predictor.gd")
const SCRATCH := "res://.godot/gopad_predict.gd"
const LIKED := [
	"position",
	"global_position",
	"rotation",
	"scale",
	"velocity",
	"visible",
	"show",
	"hide",
	"move_and_slide",
	"is_on_floor",
	"queue_free",
	"get_tree",
	"print",
	"Input",
	"is_action_pressed",
	"is_action_just_pressed",
	"get_vector",
	"get_axis",
	"Vector2",
	"Vector3",
	"ZERO",
	"UP",
	"create_timer",
	"create_tween",
	"tween_property",
	"timeout",
	"play",
	"stop",
	"text",
	"connect",
	"emit",
	"length",
	"normalized",
	"x",
	"y",
	"z",
	"lerp",
	"clamp",
	"move_toward",
	"randf_range",
	"randi_range",
	"return",
	"var",
	"func",
	"export",
	"onready",
	"append",
	"size",
	"is_in_group",
	"body_entered",
	"look_at",
	"rotate_y",
	"_ready",
	"_process",
	"_physics_process",
	"_input",
	"_unhandled_input",
	"true",
	"false",
	"self",
	"delta",
	"instantiate",
	"add_child"
]
const COLORS := {0: "8fd6b4", 1: "7cc4f0", 2: "e6c477", 6: "9fd49a", 7: "9fd49a", 8: "e6c477"}


class Quiet:
	extends Logger
	var line := 0

	func _log_error(
		_fn: String,
		_file: String,
		l: int,
		_what: String,
		_why: String,
		_n: bool,
		type: int,
		_b: Array[ScriptBacktrace]
	) -> void:
		if type == 2 and line == 0:
			line = l


var code: CodeEdit
var facts := {}  # About the script: base, actions, nodes.
var names := []  # What the row shows: {show, put, from, to, kind, caret} or {line}
var best := {}
var shown := Rect2()  # Where the gray guess was last drawn.
var chips := HBoxContainer.new()
var row := ScrollContainer.new()
var guess: RefCounted
var other: CodeEdit  # Godot's own editor for the scratch script, never on screen
var picks := {}  # What the person chose before.
var stale := false
var now: RefCounted  # Guess, with this script as it is this moment.
static var liked := {}
var on := false
var dollar: Array[Dictionary] = []


func _init(c: CodeEdit) -> void:
	code = c
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	clip_contents = true
	code.add_child(self)
	draw.connect(draw_best)
	row.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	row.custom_minimum_size.y = 46 * UI.scale
	row.add_child(chips)
	chips.add_theme_constant_override("separation", int(6 * UI.scale))
	UI.steady(row)
	for w in LIKED:
		liked[w] = true
	code.text_changed.connect(ask_soon)
	code.caret_changed.connect(ask_soon)


func ask_soon() -> void:
	stale = true


func _process(_d: float) -> void:
	if stale and on:
		stale = false
		ask()
	if best:
		queue_redraw()


func start(f: Dictionary) -> void:
	facts = f
	on = true
	stale = true
	dollar.clear()
	for n in facts.nodes:
		dollar.append(
			{
				"path": n.path,
				"kind": n.kind,
				"find": RegEx.create_from_string("\\Q%s\\E(?![\\w/])" % n.path)
			}
		)
	guess = Guess.new()
	picks = EditorInterface.get_editor_settings().get_project_metadata("gopad", "predicted", {})
	for p in scripts("res://"):
		if p != facts.path:
			guess.learn(FileAccess.get_file_as_string(p))
	if (
		is_instance_valid(other)
		or EditorInterface.get_editor_settings().get_setting(
			"text_editor/external/use_external_editor"
		)
	):
		return
	if not FileAccess.file_exists(SCRATCH):
		var w := FileAccess.open(SCRATCH, FileAccess.WRITE)
		if w:
			w.store_string("extends Node\n")
			w.close()
	var s := load(SCRATCH) as GDScript
	var se := EditorInterface.get_script_editor()
	if s == null:
		return
	EditorInterface.edit_script(s, -1, 0, false)
	for e in se.get_open_script_editors():
		if (
			e.get_base_editor() is CodeEdit
			and e.get_base_editor().text == s.source_code
			and s in se.get_open_scripts()
		):
			other = e.get_base_editor()


func stop() -> void:
	on = false
	clear()
	if is_instance_valid(other):
		other.tag_saved_version()
		EditorInterface.get_script_editor().close_file(SCRATCH)
	other = null


func clear() -> void:
	names = []
	best = {}
	queue_redraw()
	for c in chips.get_children():
		chips.remove_child(c)
		c.queue_free()


static func scripts(dir: String, depth := 0) -> Array:
	var out := []
	if depth > 6:
		return out
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == "gd":
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and not (dir == "res://" and d == "addons"):
			out.append_array(scripts(dir.path_join(d), depth + 1))
	return out.slice(0, 300)


func ask() -> void:
	clear()
	var at := code.get_caret_line()
	var col := code.get_caret_column()
	if code.has_selection() or code.get_caret_count() > 1 or code.is_in_comment(at, col) != -1:
		return
	var line := code.get_line(at)
	var head := line.left(col)
	var tail := line.substr(col)
	var quoted := code.is_in_string(at, col) != -1
	var kind := RegEx.create_from_string("(?m)^extends (\\w+)").search(code.text)
	if kind and ClassDB.class_exists(kind.get_string(1)):
		facts.base = kind.get_string(1)
	now = guess_now()
	if tail.strip_edges() == "" and not quoted:
		for l in checked(now.lines(code.text, at, head, facts), at):
			names.append({"line": l, "show": l.strip_edges()})
	names.append_array(words(at, col, head, tail, quoted))
	for i in names.size():
		chips.add_child(chip(names[i], i == 0))
	row.scroll_horizontal = 0
	if names and tail.strip_edges() == "":
		best = names[0]


## Typing on in one line leaves the rest of the script as it was, so what was learned from it is
## kept.
var learned := ""  # the script without this line, when "now" was made
var asked := {}  # The last question to Godot: {key, part, got}


## What other scripts taught, plus this one as it is now.
func guess_now() -> RefCounted:
	var all := code.text.split("\n")
	all.remove_at(code.get_caret_line())
	var rest := "\n".join(all)
	if now != null and rest == learned:
		return now
	learned = rest
	var g: RefCounted = Guess.new()
	g.words = guess.words.duplicate()
	g.known = guess.known.duplicate()
	g.follows = guess.follows.duplicate(true)
	g.after_dot = guess.after_dot.duplicate(true)
	g.learn(rest)
	return g


## Only lines that really work in this script, at most two.
func checked(list: Array, at: int) -> Array:
	var out := []
	var all := plain(code.text).split("\n")
	for l: String in list.filter(func(x): return here(x)).slice(0, 6):
		all[at] = (
			l
			+ (
				"\n" + "\t".repeat(l.length() - l.strip_edges(true, false).length() + 1) + "pass"
				if l.ends_with(":")
				else ""
			)
		)
		var g := GDScript.new()
		g.source_code = "\n".join(all)
		var q := Quiet.new()
		OS.add_logger(q)
		var bad := g.reload() != OK
		OS.remove_logger(q)
		if not bad or not q.line in [0, at + 1, at + 2]:
			out.append(l)
		if out.size() == 2:
			break
	return out


## A line learned from another script may be about nodes that this scene doesn't have.
func here(l: String) -> bool:
	for m in RegEx.create_from_string('[$%](\\w[\\w/]*|"[^"]+")').search_all(l):
		# "%" also works out a rest, or fills in a text
		if (
			m.get_string().begins_with("%")
			and m.get_start() > 0
			and l[m.get_start() - 1] in [" ", '"', ")"]
		):
			continue
		var is_node := func(n): return n.path == m.get_string()
		if not m.get_string() in code.text and not facts.nodes.any(is_node):
			return false
	return true


## A copy may not claim the same class name.
static func plain(t: String) -> String:
	return RegEx.create_from_string("(?m)^class_name[^\\n]*").sub(t, "", true)


## The scratch copy says what the nodes and arguments are, so Godot knows what they can do.
func typed(l: String, whole := true) -> String:
	for d in dollar:
		var found: Array = d.find.search_all(l)
		found.reverse()
		for m: RegExMatch in found:
			if whole or m.get_end() < l.length():
				l = l.left(m.get_start()) + "(%s as %s)" % [d.path, d.kind] + l.substr(m.get_end())
	if l.begins_with("func "):
		var two := ClassDB.is_parent_class(facts.base, "Node2D")
		for a in [
			["body", "Node2D" if two else "Node3D"],
			["area", "Area2D" if two else "Area3D"],
			["event", "InputEvent"],
			["delta", "float"]
		]:
			l = RegEx.create_from_string("\\b%s(?=\\s*[,)])" % a[0]).sub(l, "%s: %s" % a)
	return l


func from_godot(at: int, head: String, tail: String) -> Array:
	if not is_instance_valid(other):
		return []
	var all := plain(code.text).split("\n")
	for i in all.size():
		if i != at:
			all[i] = typed(all[i])
	head = typed(head, false)
	all[at] = head + typed(tail)
	other.cancel_code_completion()
	other.text = "\n".join(all)
	other.set_caret_line(at, false)
	other.set_caret_column(head.length(), false)
	other.code_completion_requested.emit()
	var out := other.get_code_completion_options()
	other.cancel_code_completion()
	other.set_code_hint("")
	other.clear_undo_history()
	other.tag_saved_version()
	return out


func words(at: int, col: int, head: String, tail: String, quoted: bool) -> Array:
	var g := now
	var part := ""
	var from := col
	while from > 0 and (head[from - 1].is_valid_identifier() or head[from - 1].is_valid_int()):
		from -= 1
	part = head.substr(from)
	var before := head.left(from)
	var last := before.right(1)
	if part != "" and part[0].is_valid_int():
		return []
	var to := col
	while (
		to - col < tail.length()
		and (tail[to - col].is_valid_identifier() or tail[to - col].is_valid_int())
	):
		to += 1
	var out := []
	var seen := {}
	# Nodes: $Bo -> $Body
	var node := RegEx.create_from_string("\\$[\\w/]*$").search(head)
	if node and not quoted:
		for n in facts.nodes:
			if (
				n.path.to_lower().begins_with(node.get_string().to_lower())
				and n.path != node.get_string()
			):
				out.append(
					{
						"show": n.path,
						"put": n.path,
						"from": node.get_start(),
						"to": to,
						"kind": 7,
						"score": 50 - n.path.length() * .1
					}
				)
		return ranked(out)
	var free := (
		part == ""
		and not last in [".", "(", "@", '"', "'"]
		and not RegEx.create_from_string("(^|\\s)(func|extends|as|is)\\s$|:\\s$").search(before)
	)
	if free:
		return []
	var owner := RegEx.create_from_string("(\\w+)\\.$").search(before)
	var mates: Dictionary = g.after_dot.get(owner.get_string(1), {}) if owner else {}
	var untyped := not "->" in code.text
	# Every further letter only narrows the same list down, so Godot is asked once a word.
	var key := [at, before, tail.substr(to - col), learned.hash(), facts.hash()]
	var got: Array
	if not quoted and part != "" and asked.get("key") == key and part.begins_with(asked.part):
		var still_fits := func(o):
			return part.to_lower().is_subsequence_of(o.insert_text.to_lower())
		got = asked.got.filter(still_fits)
	else:
		got = from_godot(at, head, tail)
		asked = {"key": key, "part": part, "got": got}
	for o in got:
		var put: String = o.insert_text
		var a := from
		var b := to
		var name := put.get_slice("(", 0)
		# A whole string: an action, a path. Replace what is there, quotes and all.
		if put[0] in ['"', "'"]:
			name = put.substr(1, put.length() - 2)
			if name.begins_with("ui_") and not part.begins_with("ui"):
				continue
			if quoted:
				a = maxi(head.rfind('"'), head.rfind("'"))
				var shut := tail.find(put[0])
				b = col + shut + 1 if shut >= 0 else to
				if not name.to_lower().begins_with(head.substr(a + 1).to_lower()):
					continue
			out.append(
				{
					"show": put,
					"put": put,
					"from": a,
					"to": b,
					"kind": 7,
					"score": 40 - out.size() * .1
				}
			)
			continue
		if quoted:
			continue
		var fresh := before.strip_edges().ends_with("func")
		if fresh and names.any(func(x): return x.show.begins_with("func " + name + "(")):
			continue
		if fresh:
			if untyped:
				put = (
					RegEx.create_from_string(":\\s*[\\w\\[\\]., ]+?(?=[,)])").sub(
						put.get_slice(" ->", 0), "", true
					)
					+ ":"
				)
			if name in g.look(code.text.split("\n"), at, facts).funcs:
				continue
		if name == part and put == part:
			continue
		if seen.has(name):
			continue
		seen[name] = true
		var s := (
			match_of(name, part)
			+ near(o.location)
			+ minf(log(1.0 + g.words.get(name, 0)) * 9, 28)
			+ minf(log(1.0 + mates.get(name, 0)) * 20, 45)
			+ minf(log(1.0 + picks.get(name, 0)) * 12, 30)
			+ (18 if liked.has(name) else 0)
			- name.length() * .15
		)
		if name.length() > 1 and name == name.to_upper() and part != part.to_upper():
			s -= 25
		if name.begins_with("_") and not fresh and not part.begins_with("_"):
			s -= 25
		if "internal" in name or "accessibility" in name or "NOTIFICATION" in name:
			s -= 40
		var caret := 0
		if not fresh and put.ends_with("("):
			caret = 0 if tail.substr(b - col).begins_with("(") else 1
			put = put.trim_suffix("(") if caret == 0 else put + ")"
		elif not fresh and put.ends_with("()") and tail.substr(b - col).begins_with("("):
			put = put.trim_suffix("()")
		out.append(
			{
				"show": name + ("()" if "(" in put and not fresh else ""),
				"put": put,
				"from": from,
				"to": to,
				"kind": o.kind,
				"caret": caret,
				"score": s,
				"fresh": fresh
			}
		)
	# Godot can't tell what it is: offer what you used on it before.
	if owner and not quoted and not out:
		for n: String in mates:
			if n.to_lower().begins_with(part.to_lower()) and n != part:
				out.append(
					{"show": n, "put": n, "from": from, "to": to, "kind": 3, "score": mates[n]}
				)
	var is_own_script := func(n): return n.get("own", []) and before.ends_with(n.path + ".")
	var scripted: Array = facts.nodes.filter(is_own_script)
	if scripted:
		for n: String in scripted[0].own:
			if n.to_lower().begins_with(part.to_lower()) and not seen.has(n):
				out.append(
					{
						"show": n,
						"put": n,
						"from": from,
						"to": to,
						"kind": 1 if n.ends_with(")") else 3,
						"score": 150
					}
				)
	return ranked(out)


static func ranked(out: Array) -> Array:
	out.sort_custom(func(a, b): return a.score > b.score)
	return out.slice(0, 12)


## Mas finds move_and_slide.
static var snakes := {}  # name -> [its snake_case, the first letters of its words]


static func match_of(name: String, part: String) -> float:
	if part == "":
		return 0
	var n := name.to_lower().trim_prefix("_" if not part.begins_with("_") else "")
	var p := part.to_lower()
	if n.begins_with(p):
		return 100.0 + (8 if name.begins_with(part) else 0)
	var k: Array = snakes.get(name, [])
	if not k:
		k = [
			name.to_snake_case(),
			"".join(Array(name.to_snake_case().split("_", false)).map(func(w): return w[0]))
		]
		snakes[name] = k
	if p.length() > 1 and k[1].begins_with(p):
		return 85
	return 60.0 if ("_" + p) in k[0] else 35.0 if p in n else 5.0


static func near(where: int) -> float:
	return (
		22.0
		if where < 256
		else maxf(18.0 - (where - 256) * 3, 4) if where < 512 else 10.0 if where < 1024 else 0.0
	)


func take(x: Dictionary) -> void:
	if x.is_empty():
		return
	clear()
	var at := code.get_caret_line()
	code.begin_complex_operation()
	if x.has("line"):
		var s: String = x.line
		var more := s.ends_with(":")
		if code.get_line(at) != "":
			code.remove_text(at, 0, at, code.get_line(at).length())
		var deep := s.length() - s.strip_edges(true, false).length() + (1 if more else 0)
		var stay := not more and deep == 0
		code.insert_text(s + ("" if stay else "\n" + "\t".repeat(deep)), at, 0)
		code.set_caret_line(at if stay else at + 1)
		code.set_caret_column(s.length() if stay else deep)
	else:
		var put: String = x.put
		if x.get("fresh", false):
			put += "\n\t"
		if x.to > x.from:
			code.remove_text(at, x.from, at, x.to)
		code.insert_text(put, at, x.from)
		code.set_caret_line(at + put.count("\n"))
		code.set_caret_column(
			1 if x.get("fresh", false) else x.from + put.length() - x.get("caret", 0)
		)
		var n: String = x.put.get_slice("(", 0)
		picks[n] = mini(picks.get(n, 0) + 1, 50)
		EditorInterface.get_editor_settings().set_project_metadata("gopad", "predicted", picks)
	code.end_complex_operation()
	ask_soon()


func chip(x: Dictionary, first: bool) -> Button:
	# A finger may start on one to slide the row.
	var b := UI.button(
		x.show, "sparkle" if x.has("line") else "", take.bind(x), "on" if first else "fill"
	)
	b.tooltip_text = x.show
	b.mouse_filter = MOUSE_FILTER_PASS
	b.custom_minimum_size.y = 42 * UI.scale
	b.add_theme_font_override("font", code.get_theme_font("font"))
	b.add_theme_font_size_override("font_size", int(16 * UI.scale))
	if not first and not x.has("line") and COLORS.has(x.kind):
		b.add_theme_color_override("font_color", Color(COLORS[x.kind]))
	return b


## The part of the best guess you have not typed yet.
func rest() -> String:
	var head := code.get_line(code.get_caret_line()).left(code.get_caret_column())
	if best.has("line"):
		return best.line.strip_edges(true, false).trim_prefix(head.strip_edges(true, false))
	var had := head.substr(best.from)
	return (
		best.put.get_slice("\n", 0).substr(had.length())
		if best.put.begins_with(had)
		else "  " + best.show
	)


func draw_best() -> void:
	if best.is_empty() or not code.has_focus():
		return
	var at := code.get_caret_line()
	var col := code.get_caret_column()
	if best.has("line") and code.get_line(at).strip_edges() == "":
		col = mini(col, best.line.length() - best.line.strip_edges(true, false).length())
	var r := Rect2(code.get_rect_at_line_column(at, col))
	if r.position.y < 0:
		return
	var f := code.get_theme_font("font")
	var fs := code.get_theme_font_size("font_size")
	var x := r.end.x if col > 0 else r.position.x
	var top := Vector2(x, r.position.y + (r.size.y - f.get_height(fs)) / 2)
	var t := rest()
	shown = Rect2(top, f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs))
	# No room on this row: end in dots, the button below has all of it.
	if UI.phone and shown.end.x > size.x - 12 * UI.scale:
		shown.size.x = size.x - 12 * UI.scale - x
		if shown.size.x < 40 * UI.scale:
			shown.size.x = 0
			return
		var line := TextLine.new()
		line.add_string(t, f, fs)
		line.width = shown.size.x
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.draw(get_canvas_item(), top, Color(UI.INK, .38))
		return
	draw_string(
		f,
		top + Vector2(0, f.get_ascent(fs)),
		t,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		fs,
		Color(UI.INK, .38)
	)
