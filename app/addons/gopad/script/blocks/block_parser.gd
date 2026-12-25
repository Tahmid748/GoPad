@tool
extends RefCounted
# Turns GDScript into blocks and back. The code stays the only truth: every block keeps its own line exactly as written
# (raw), and a value on a block is just a stretch of that line. So code nobody touched never changes, comments included.
#
# A block: raw (its line), kids (blocks inside it, or null), more (elif and else), pre (blank lines above it),
# at (how deep it was), fixed (code kept as one lump because its layout is unusual), line (line number in the file).

const List := preload("res://addons/gopad/script/blocks/block_library.gd")
const FILL := "·"
const LONE := [
	"tool",
	"icon",
	"export_category",
	"export_group",
	"export_subgroup",
	"static_unload",
	"warning_ignore_start",
	"warning_ignore_restore"
]
const WORDS := [
	"return", "and", "or", "not", "in", "if", "elif", "else", "while", "is", "await", "as"
]

static var regs := {}


static func rx(p: String) -> RegEx:
	if not regs.has(p):
		regs[p] = RegEx.create_from_string(p)
	return regs[p]


static func block(raw: String, kids = null, pre := "") -> Dictionary:
	return {"raw": raw, "kids": kids, "more": [], "pre": pre, "at": 0, "fixed": false, "line": 0}


# ---- Looking at code without being fooled by strings, comments and brackets ----
static var depth := 0
static var open := false


# Same length as the code, but strings become quotes, and whatever is inside brackets becomes dots.
static func mask(t: String) -> String:
	var out := PackedStringArray()
	var i := 0
	var n := t.length()
	depth = 0
	open = false
	while i < n:
		var c := t[i]
		var j := i + 1
		if c == "#":
			j = t.find("\n", i)
			j = n if j < 0 else j
			out.append("#" + FILL.repeat(j - i - 1) if depth <= 0 else FILL.repeat(j - i))
		elif c == '"' or c == "'":
			var q := c.repeat(3) if t.substr(i, 3) == c.repeat(3) else c
			j = i + q.length()
			while j < n and t.substr(j, q.length()) != q:
				j += 2 if t[j] == "\\" else 1
			if j >= n:
				open = true
			j = mini(j + q.length(), n)
			out.append(('"' if depth <= 0 else FILL).repeat(j - i))
		# a node path; its slashes are not divisions
		elif c == "$" or (c == "%" and not follows(t, i)):
			while (
				j < n
				and (
					letter(t[j])
					or (t[j] in "/%" and j + 1 < n and (letter(t[j + 1]) or t[j + 1] == "%"))
				)
			):
				j += 1
			out.append(("n" if depth <= 0 else FILL).repeat(j - i))
		elif c in "&^" and j < n and t[j] in "\"'" and not follows(t, i):
			out.append('"' if depth <= 0 else FILL)
		elif c in "([{":
			out.append(c if depth <= 0 else FILL)
			depth += 1
		elif c in ")]}":
			depth -= 1
			out.append(c if depth <= 0 else FILL)
		else:
			out.append(c if depth <= 0 else FILL)
		i = j
	return "".join(out)


static func letter(c: String) -> bool:
	return (
		c == "_"
		or (c >= "0" and c <= "9")
		or (c >= "a" and c <= "z")
		or (c >= "A" and c <= "Z")
		or c.unicode_at(0) > 183
	)


# Is there a value just before this spot? Tells a minus sign from a negative number.
static func follows(t: String, i: int) -> bool:
	var j := i - 1
	while j >= 0 and t[j] in " \t":
		j -= 1
	if j < 0:
		return false
	if t[j] in ")]}\"'" or t[j] == FILL:
		return true
	if not letter(t[j]):
		return false
	var e := j
	while j >= 0 and letter(t[j]):
		j -= 1
	return not t.substr(j + 1, e - j) in WORDS


static func closed(t: String) -> bool:
	mask(t)
	return depth <= 0 and not open and not t.ends_with("\\")


# Can this stand as one value?
static func whole(t: String) -> bool:
	var m := mask(t)
	return (
		t.strip_edges() != ""
		and depth == 0
		and not open
		and not "#" in m
		and not "\n" in t
		and not ")" in m.get_slice("(", 0)
		and not "," in m
	)


static func head(raw: String) -> String:
	var i := mask(raw).find("#")
	return (raw if i < 0 else raw.left(i)).strip_edges(false, true)


# ---- Code to blocks ----
static func parse(text: String) -> Dictionary:
	var lines := text.split("\n")
	var nl := text.ends_with("\n")
	if nl:
		lines.remove_at(lines.size() - 1)
	var unit := "\t"
	for l in lines:
		if l.begins_with("\t"):
			break
		if l.begins_with("  "):
			unit = " ".repeat(l.length() - l.lstrip(" ").length())
			break
	var items := []
	var pre := ""
	var i := 0
	while i < lines.size():
		var l := lines[i]
		i += 1
		if l.strip_edges() == "":
			pre += l + "\n"
			continue
		while i < lines.size() and not closed(l):
			l += "\n" + lines[i]
			i += 1
		var ind := l.left(l.length() - l.lstrip(" \t").length())
		var d := ind.length() / unit.length()
		var it := {
			"pre": pre,
			"ind": ind,
			"raw": l.substr(ind.length()),
			"d": d if ind == unit.repeat(d) else -1
		}
		pre = ""
		var a := rx("^@(\\w+)(\\(.*\\))?$").search(it.raw)
		# belongs to the next line
		if ind == "" and a and not a.get_string(1) in LONE:
			pre = it.pre + l + "\n"
			continue
		items.append(it)
	var doc := {"tops": [], "end": pre, "unit": unit, "nl": nl}
	i = 0
	while i < items.size():
		var j := i + 1
		while j < items.size():
			var k := j
			while k < items.size() and items[k].ind == "" and items[k].raw.begins_with("#"):
				k += 1
			if k >= items.size() or items[k].ind == "":
				break
			j = k + 1
		doc.tops.append(top(items[i], items.slice(i + 1, j), unit))
		i = j
	text(doc)  # writing it once fills in the line numbers
	return doc


static func same(items: Array) -> String:
	var s := ""
	for it in items:
		s += it.pre + it.ind + it.raw + "\n"
	return s


static func top(it: Dictionary, sub: Array, unit: String) -> Dictionary:
	var b := block(it.raw, null, it.pre)
	if sub.is_empty():
		return b
	if it.raw.begins_with("func ") or it.raw.begins_with("static func "):
		b.kids = tree(sub, 1, false)
		if b.kids != null and write([b], 0, unit) == same([it] + sub):
			return b
		var lump := block(same(sub).trim_suffix("\n"))
		lump.fixed = true
		b.kids = [lump]
	else:
		b.raw = (it.raw + "\n" + same(sub)).trim_suffix("\n")
	return b


# null when the layout is unusual
static func tree(items: Array, d: int, in_match: bool):
	var out := []
	var i := 0
	while i < items.size():
		var it: Dictionary = items[i]
		if it.d != d:
			return null
		var j := i + 1
		while j < items.size() and (items[j].d > d or items[j].d < 0):
			j += 1
		var sub := items.slice(i + 1, j)
		var b := block(it.raw, null, it.pre)
		b.at = d
		i = j
		var h := head(it.raw)
		if (
			sub
			and mask(h).ends_with(":")
			and (in_match or rx("^(if|elif|else|for|while|match)\\b").search(h))
		):
			b.kids = tree(sub, d + 1, h.begins_with("match "))
			if b.kids == null:
				return null
		elif sub:
			b.raw += "\n" + same(sub).trim_suffix("\n")
		if rx("^(elif|else)\\b").search(h) and not in_match:
			var k := out.size() - 1
			while k >= 0 and out[k].raw.begins_with("#"):
				k -= 1
			if k < 0 or not out[k].raw.begins_with("if "):
				return null
			var notes := write(out.slice(k + 1), d, items[0].ind.left(items[0].ind.length() / d))
			out.resize(k + 1)
			b.pre = notes + b.pre
			out[k].more.append(b)
		else:
			out.append(b)
	return out


# ---- Blocks to code ----
static func text(doc: Dictionary) -> String:
	var s: String = write(doc.tops, 0, doc.unit) + doc.end
	return s if doc.nl else s.trim_suffix("\n")


static func write(list: Array, d: int, unit: String) -> String:
	var st := {"t": PackedStringArray(), "n": 0}
	put(list, d, unit, st)
	return "".join(st.t)


static func put(list: Array, d: int, unit: String, st: Dictionary) -> void:
	for b in list:
		st.n += b.pre.count("\n")
		b.line = st.n
		var r: String = b.raw
		if not b.fixed:
			# moved: its other lines move along
			if "\n" in r and b.at != d and not '"""' in r and not "'''" in r:
				var ls := r.split("\n")
				for i in range(1, ls.size()):
					if ls[i].begins_with(unit.repeat(b.at)):
						ls[i] = unit.repeat(d) + ls[i].substr(unit.length() * b.at)
				r = "\n".join(ls)
			r = unit.repeat(d) + r
		st.t.append(b.pre + r + "\n")
		st.n += r.count("\n") + 1
		if b.kids != null:
			put(b.kids, d + 1, unit, st)
		put(b.more, d, unit, st)


static func hollow(b: Dictionary) -> bool:
	return b.raw == "pass"


# An empty body needs "pass"; a filled one does not.
static func tidy(kids: Array) -> void:
	for i in range(kids.size() - 1, -1, -1):
		if hollow(kids[i]):
			kids.remove_at(i)
	if kids.all(func(b): return b.raw.begins_with("#")):
		kids.append(block("pass"))


static func every(list: Array) -> Array:
	var out := []
	for b in list:
		out.append(b)
		if b.kids != null:
			out.append_array(every(b.kids))
		out.append_array(every(b.more))
	return out


# Swap one name for another, leaving text, comments and other objects' members alone.
static func rename(list: Array, a: String, b: String) -> void:
	for x in every(list):
		x.raw = swap_name(x.raw, a, b)


static func swap_name(t: String, a: String, b: String) -> String:
	var out := ""
	var i := 0
	while i < t.length():
		var c := t[i]
		var j := i + 1
		if c == "#":
			j = t.find("\n", i)
			j = t.length() if j < 0 else j
		elif c in "\"'":
			var q := c.repeat(3) if t.substr(i, 3) == c.repeat(3) else c
			j = i + q.length()
			while j < t.length() and t.substr(j, q.length()) != q:
				j += 2 if t[j] == "\\" else 1
			j = mini(j + q.length(), t.length())
		elif c == "$":
			while j < t.length() and (letter(t[j]) or t[j] == "/"):
				j += 1
		elif letter(c):
			while j < t.length() and letter(t[j]):
				j += 1
			var other := i > 0 and t[i - 1] == "." and not t.left(i).ends_with("self.")
			if (
				t.substr(i, j - i) == a
				and not other
				and not (i > 0 and t[i - 1] == "%" and not follows(t, i - 1))
			):
				out += b
				i = j
				continue
		out += t.substr(i, j - i)
		i = j
	return out


# ---- What a block shows ----
# Parts are {s: words} or slots {a, b: where in the line, type, tight, parts: a block inside the slot, group}.
static func say(s: String) -> Dictionary:
	return {"s": s}


static func slot(t: String, a: int, b: int, type := "val", tight := false, deep := 0) -> Dictionary:
	while a < b and t[a] in " \t":
		a += 1
	while b > a and t[b - 1] in " \t":
		b -= 1
	var out := {
		"a": a,
		"b": b,
		"type": type,
		"tight": tight,
		"text": t.substr(a, b - a),
		"parts": [],
		"group": ""
	}
	if type in ["val", "bool"] and deep < 5:
		var e := value(t, a, b, tight, deep)
		if e:
			out.parts = e.parts
			out.group = e.group
	return out


static func good(type: String, s: String, tight: bool) -> bool:
	match type:
		"axis":
			return s in ["x", "y", "z"]
		"name", "type":
			return s.is_valid_ascii_identifier()
		"text", "action", "scene":
			return (
				s.length() > 1
				and s[0] == '"'
				and s.ends_with('"')
				and not '"' in s.substr(1, s.length() - 2)
				and not "\\" in s
			)
	return whole(s) and not (tight and loose(s)) and not rx("(?<![=!<>])=(?!=)").search(mask(s))


# Does this need brackets when it sits next to an operator?
static func loose(s: String) -> bool:
	var m := mask(s.strip_edges())
	if m.is_valid_float():
		return false
	return rx("[+\\-*/%<>=&|^]|\\b(and|or|in|is|as|if|not|func|await)\\b").search(m) != null


static func snug(s: String) -> String:
	return "(%s)" % s if loose(s) else s


static func fit(entry: Array, t: String, a: int, b: int, deep := 0) -> Array:
	var ps := List.pattern(entry[2])
	var pos := a
	var got := {}
	for i in ps.size():
		if ps[i] is String:
			if pos + ps[i].length() > b or t.substr(pos, ps[i].length()) != ps[i]:
				return []
			pos += ps[i].length()
			continue
		var next: String = ps[i + 1] if i + 1 < ps.size() else ""
		var e := b
		var tight := next.begins_with(".")
		if next != "":
			if not next in t.substr(pos, b - pos):
				return []
			var m := mask(t.substr(pos, b - pos))
			e = m.find(next)
			while e >= 0 and not good(ps[i].type, t.substr(pos, e).strip_edges(), tight):
				e = m.find(next, e + 1)
			if e < 0:
				return []
			e += pos
		if not good(ps[i].type, t.substr(pos, e - pos).strip_edges(), tight):
			return []
		got[ps[i].id] = [pos, e, ps[i].type, tight]
		pos = e
	if pos != b:
		return []
	var out := []
	for p in List.pattern(entry[1]):
		if p is String:
			if p.strip_edges() != "":
				out.append(say(p.strip_edges()))
		else:
			var g: Array = got[p.id]
			out.append(slot(t, g[0], g[1], g[2], g[3], deep + 1))
	return out


# {} when it is a plain value
static func value(t: String, a: int, b: int, tight := false, deep := 0) -> Dictionary:
	var s := t.substr(a, b - a)
	var m := mask(s)
	if s.is_valid_float() or s.is_valid_ascii_identifier() or m == "" or "\n" in s:
		return {}
	# brackets around everything
	if m[0] == "(" and m.find(")") == m.length() - 1:
		var x := a + 1
		var y := b - 1
		while x < y and t[x] == " ":
			x += 1
		while y > x and t[y - 1] == " ":
			y -= 1
		return value(t, x, y, false, deep)
	for v in List.VALUES:
		if v[1] == "":
			continue
		var ps := fit(v, t, a, b, deep)
		if ps:
			return {"group": v[0], "parts": ps}
	if (
		rx(
			"<<|>>|&|\\||\\^|~|\\*\\*|!(?!=)|\\bif\\b|\\bas\\b|\\bfunc\\b|\\bawait\\b|\\bnot in\\b|\\bis not\\b|[:,]|(?<![=!<>])=(?!=)"
		)
		. search(m)
	):
		return {}
	for w in [" or ", " and "]:
		var i := m.rfind(w)
		if i > 0:
			return pair(t, a, b, a + i + 1, w.length() - 2, "logic", tight, deep)
	if m.begins_with("not "):
		return {"group": "Math", "parts": [say("not"), slot(t, a + 4, b, "bool", true, deep + 1)]}
	var k := m.rfind(" in ")
	if k > 0:
		return {
			"group": "Math",
			"parts":
			[
				slot(t, a, a + k, "val", true, deep + 1),
				say("is in"),
				slot(t, a + k + 4, b, "val", true, deep + 1)
			]
		}
	var cs := rx("==|!=|<=|>=|<|>").search_all(m)
	if cs:
		return pair(
			t, a, b, a + cs[-1].get_start(), cs[-1].get_string().length(), "compare", tight, deep
		)
	for group in ["+-", "*/%"]:
		for i in range(m.length() - 1, 0, -1):
			if m[i] in group and follows(m, i) and not rx("\\d\\.?e$").search(m.left(i)):
				return pair(t, a, b, a + i, 1, "math", tight, deep)
	k = m.rfind(" is ")
	if k > 0:
		return {
			"group": "Sensing",
			"parts":
			[slot(t, a, a + k, "val", true, deep + 1), say("is a"), slot(t, a + k + 4, b, "type")]
		}
	return call_of(t, a, b, deep)


static func pair(
	t: String, a: int, b: int, at: int, n: int, type: String, tight: bool, deep: int
) -> Dictionary:
	var kind := "bool" if type == "logic" else "val"
	var l := slot(t, a, at, kind, true, deep + 1)
	var r := slot(t, at + n, b, kind, true, deep + 1)
	var o := slot(t, at, at + n, type)
	if l.a == l.b or r.a == r.b:
		return {}
	o.merge({"left": l.text, "right": r.text, "from": a, "to": b, "tight": tight}, true)
	return {"group": "Math", "parts": [l, o, r]}


# name(value, value)
static func call_of(t: String, a: int, b: int, deep := 0) -> Dictionary:
	var m := mask(t.substr(a, b - a))
	var o := rx('^[\\w.$"]+(?:\\(\\)\\.[\\w.]+)*\\(').search(m)
	if not o or m.find(")", o.get_end()) != m.length() - 1:
		return {}
	var parts := [say(t.substr(a, o.get_end() - 1).trim_prefix("$"))]
	var x := a + o.get_end()
	var y := b - 1
	if t.substr(x, y - x).strip_edges() != "":
		var inner := mask(t.substr(x, y - x))
		var from := 0
		while true:
			var c := inner.find(",", from)
			var e := c if c >= 0 else inner.length()
			var p := slot(t, x + from, x + e, "val", false, deep + 1)
			if p.a == p.b:
				return {}
			parts.append(p)
			if c < 0:
				break
			from = c + 1
	return {"group": "Functions", "parts": parts}


# {group, parts}
static func show(b: Dictionary, top_level := false) -> Dictionary:
	var t := head(b.raw)
	var n := t.length()
	if b.raw.begins_with("#"):
		return {"group": "Note", "parts": [say(b.raw.trim_prefix("#").strip_edges())]}
	var lump := {
		"group": "Code",
		"parts": [say(b.raw.strip_edges().get_slice("\n", 0) + (" …" if "\n" in b.raw else ""))]
	}
	if b.fixed or "\n" in b.raw:
		return lump
	if top_level and b.kids != null:
		return hat(t)
	if b.kids != null:
		var h := func(words, from, type):
			return {"group": "Control", "parts": [say(words), slot(t, from, n - 1, type)]}
		if t.begins_with("if "):
			return h.call("if", 3, "bool")
		if t.begins_with("elif "):
			return h.call("or else if", 5, "bool")
		if t.begins_with("else"):
			return {"group": "Control", "parts": [say("else")]}
		if t.begins_with("while "):
			return h.call("while", 6, "bool")
		if t.begins_with("match "):
			return h.call("depending on", 6, "val")
		var f := rx("^for (\\w+)(\\s*:\\s*\\w+)? in ").search(t)
		if f:
			var from := f.get_end()
			var what := t.substr(from, n - 1 - from).strip_edges()
			var name := slot(t, 4, 4 + f.get_string(1).length(), "local")
			var r := rx("^range\\(([^,]*)\\)$").search(what)
			if r and whole(r.get_string(1)):
				return {
					"group": "Control",
					"parts":
					[
						say("repeat"),
						slot(t, t.find("range(", from) + 6, t.rfind(")")),
						say("times"),
						name
					]
				}
			if what.is_valid_int():
				return {
					"group": "Control",
					"parts": [say("repeat"), slot(t, from, n - 1), say("times"), name]
				}
			return {
				"group": "Control",
				"parts": [say("for each"), name, say("in"), slot(t, from, n - 1)]
			}
		return {"group": "Control", "parts": [say("when it is " + t.trim_suffix(":"))]}
	var v := (
		rx(
			"^((?:@\\w+(?:\\([^)]*\\))?\\s+)*)(?:static\\s+)?(var|const)\\s+(\\w+)(\\s*:\\s*[\\w.\\[\\], ]+?)?\\s*(?::?=\\s*|$)"
		)
		. search(t)
	)
	if v:
		var name := slot(t, v.get_start(3), v.get_end(3), "global" if top_level else "local")
		var word := (
			(
				"setting"
				if "@export" in v.get_string(1)
				else "always" if v.get_string(2) == "const" else "variable"
			)
			if top_level
			else "new variable"
		)
		if v.get_end() == n:
			return {
				"group": "Variables",
				"parts":
				(
					[say(word), name]
					+ (
						[say(v.get_string(4).strip_edges().trim_prefix(":").strip_edges())]
						if v.get_string(4)
						else []
					)
				)
			}
		if whole(t.substr(v.get_end())):
			return {
				"group": "Variables", "parts": [say(word), name, say("="), slot(t, v.get_end(), n)]
			}
		return lump
	if top_level:
		var e := rx("^(extends|class_name|signal)\\s+(.+)$").search(t)
		if e:
			return {
				"group": "Code",
				"parts":
				[
					say(
						(
							{"extends": "script for", "class_name": "called", "signal": "signal"}[
								e.get_string(1)
							]
							+ " "
							+ e.get_string(2)
						)
					)
				]
			}
		return lump
	for d in List.DO:
		var ps := fit(d, t, 0, n)
		if ps:
			return {"group": d[0], "parts": ps}
	var m := mask(t)
	var s := rx("(?<![=!<>+\\-*/%&|^:])([+\\-*/]?)=(?!=)").search(m)
	if (
		s
		and s.get_start() > 0
		and whole(t.left(s.get_start()))
		and whole(t.substr(s.get_end()))
		and not rx("\\bfunc\\b").search(m)
	):
		var w: Array = {
			"": ["set", "to"],
			"+": ["change", "by"],
			"-": ["lower", "by"],
			"*": ["multiply", "by"],
			"/": ["divide", "by"]
		}[s.get_string(1)]
		return {
			"group": "Variables",
			"parts":
			[say(w[0]), slot(t, 0, s.get_start(), "target"), say(w[1]), slot(t, s.get_end(), n)]
		}
	var c := call_of(t, 0, n)
	return c if c else lump


# {name, args}
static func signature(raw: String) -> Dictionary:
	var f := rx("^(?:static )?func (\\w+)\\s*\\(").search(raw)
	if not f:
		return {"name": "", "args": [], "at": 0}
	var m := mask(raw)
	var from := f.get_end()
	var inside := raw.substr(from, m.find(")") - from)
	var im := mask(inside)
	var args := []
	var i := 0
	while inside.strip_edges() != "":
		var c := im.find(",", i)
		var a := (
			inside
			. substr(i, (c if c >= 0 else inside.length()) - i)
			. strip_edges()
			. get_slice(":", 0)
			. get_slice("=", 0)
			. strip_edges()
		)
		if a != "":
			args.append(a)
		if c < 0:
			break
		i = c + 1
	return {"name": f.get_string(1), "args": args, "at": f.get_start(1)}


static func hat(t: String) -> Dictionary:
	var g := signature(t)
	var gives: Array = g.args.map(func(x): return {"s": x, "give": x})
	for e in List.EVENTS:
		if signature(e[1]).name == g.name:
			return {"group": "Events", "parts": [say(e[0])] + gives}
	if g.name.begins_with("_on_"):
		return {
			"group": "Events",
			"parts": [say("when"), slot(t, g.at, g.at + g.name.length(), "global")] + gives
		}
	if g.name.begins_with("_"):
		return {
			"group": "Events",
			"parts": [say("on " + g.name.trim_prefix("_").replace("_", " "))] + gives
		}
	return {
		"group": "Functions",
		"parts": [say("to do"), slot(t, g.at, g.at + g.name.length(), "global")] + gives
	}
