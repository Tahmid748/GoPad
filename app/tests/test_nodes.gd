extends SceneTree
## Makes every kind of node, and tries every setting GoPad shows for it.
##
## [codeblock]
## godot --headless --path app -s res://tests/test_nodes.gd
## [/codeblock]

const List := preload("res://addons/gopad/scene/create_node_panel.gd")
const Notes := preload("res://addons/gopad/scene/node_descriptions.gd")
const Props := preload("res://addons/gopad/inspector/property_catalog.gd")
const Start := preload("res://addons/gopad/scene/node_presets.gd")
var fails := 0
var tried := 0


func ok(what: String, good: bool, info: Variant = "") -> void:
	if not good:
		fails += 1
	print("%s %s %s" % ["PASS" if good else "FAIL", what, info])


func _initialize() -> void:
	go.call_deferred()


func go() -> void:
	var all := List.kinds()
	var home := Node.new()
	root.add_child(home)
	var bad := []
	var quiet := []
	var none := []
	var thin := []
	ok("all kinds", all.size() > 230, all.size())
	var keep := func(t): return Notes.note(t) == ""
	var keep_2 := func(t): return Notes.note(t) == ""
	ok("every class has a note", all.filter(keep).is_empty(), all.filter(keep_2))
	var named := []
	for g in Notes.ALL:
		for t in Notes.ALL[g]:
			named.append(t[0])
	var matches := func(t):
		return (
			named.count(t) == 1 and (t in all or not ClassDB.class_exists(t) or t in Notes.HIDDEN)
		)
	var keep_3 := func(t): return named.count(t) > 1 or not t in all
	ok("notes are for real classes, once each", named.all(matches), named.filter(keep_3))
	for g in Notes.COMMON:
		for t in Notes.COMMON[g]:
			if not t in all:
				none.append(t)
	ok("common ones exist", none.is_empty(), none)
	var matches_2 := func(k): return ClassDB.class_exists(k)
	var keep_4 := func(k): return not ClassDB.class_exists(k)
	ok(
		"table is for real classes",
		Props.ROWS.keys().all(matches_2),
		Props.ROWS.keys().filter(keep_4)
	)
	var slow := 0
	var worst := ""
	var seen := {}
	for t in all:
		var n: Node = List.make(t)
		if n == null or not n.is_class(t):
			bad.append(t + " not made")
			continue
		if n is PathFollow3D or n is PathFollow2D:
			var line := List.make("Path3D" if n is PathFollow3D else "Path2D")
			home.add_child(line)
			line.add_child(n)
		elif not n is Window:
			home.add_child(n)
		if "hframes" in n:
			n.hframes = 4
		var t0 := Time.get_ticks_usec()
		var p := Props.page(n)
		var took := Time.get_ticks_usec() - t0
		if took > slow:
			slow = took
			worst = t
		var rows: Array = p.need.duplicate()
		for s in p.main + p.late:
			rows.append_array(s[1])
		rows += hidden_rows(n, rows)
		if rows.size() < 3:
			thin.append("%s %d" % [t, rows.size()])
		for r in rows:
			seen[r[0]] = true
			try(n, r, bad, quiet, is_ours(n, r))
		# Rows that only show in some cases still have to be about something real
		var c: String = t
		while c != "" and c != "Object":
			for r in Props.ROWS.get(c, []):
				r = Props.whole(r)
				if (
					r[0] != ""
					and not Props.has(n, r[0])
					and not ":" in r[0]
					and not r[0] == Props.MAT
				):
					bad.append("%s has no %s" % [t, r[0]])
			c = ClassDB.get_parent_class(c)
		n.queue_free()
	for r in Props.ROWS:
		for x in Props.ROWS[r]:
			if ":" in x[0] and not seen.has(x[0]):
				none.append(r + " " + x[0])
	ok("every setting in the table works", bad.is_empty(), "\n  " + "\n  ".join(bad))
	ok("inner settings were all reached", none.is_empty(), none)
	print(
		(
			"tried %d settings. Automatic ones that keep their own mind (%d): %s"
			% [tried, quiet.size(), ", ".join(quiet)]
		)
	)
	print("few settings: ", ", ".join(thin))
	print("slowest page: %.1f ms %s" % [slow / 1000.0, worst])
	# Inside others
	var inner := List.make("PathFollow3D", home)
	ok(
		"a follower brings its path",
		inner is Path3D and inner.get_child(0) is PathFollow3D and Start.kids(inner).size() == 1
	)
	inner.free()
	var body := List.make("RigidBody3D")
	ok(
		"a body is solid and seen",
		body.get_node("Collision").shape != null and body.get_node("Main").mesh != null
	)
	body.free()
	# Choices
	for k in Start.SETS:
		for s in Start.SETS[k]:
			if k != "effect" and Start.start(k, s) == null:
				ok("%s %s" % [k, s], false)
	for t in ["GPUParticles3D", "CPUParticles3D", "GPUParticles2D", "CPUParticles2D"]:
		for s in Start.SETS.effect:
			var n := List.make(t)
			var e := Start.effect(n, s)
			for k in e:
				n.set(k, e[k])
				if not k in n or not same(n.get(k), e[k]):
					ok("%s %s %s" % [t, s, k], false, [n.get(k), e[k]])
			n.free()
	# Search
	for q in [
		["jump", "CharacterBody3D"],
		["coin", "Area3D"],
		["light", "OmniLight3D"],
		["sound", "AudioStreamPlayer"],
		["music", "AudioStreamPlayer"],
		["button", "Button"],
		["camera", "Camera3D"],
		["text", "Label"],
		["path3d", "Path3D"],
		["sprite 2d", "Sprite2D"],
		["fire", "GPUParticles3D"],
		["player", "CharacterBody3D"],
		["wait", "Timer"]
	]:
		var hits := List.search(q[0], false, all)
		ok("search " + q[0], q[1] in hits.slice(0, 4), hits.slice(0, 5))
	ok(
		"search picture in 2D",
		List.search("picture", true, all).slice(0, 3).has("Sprite2D"),
		List.search("picture", true, all).slice(0, 5)
	)
	ok("nonsense finds nothing", List.search("zzqq", false, all).is_empty())
	print("DONE fails=%d" % fails)
	quit(1 if fails else 0)


# Turn on whatever hides a row, and hand over the rows that then appear.
func hidden_rows(n: Node, have: Array) -> Array:
	var c := n.get_class()
	var out := []
	while c != "" and c != "Object":
		for x in Props.ROWS.get(c, []):
			var r := Props.whole(x)
			if r[4] == null or have.any(func(h): return h[0] == r[0]):
				continue
			var at: String = r[4].get_slice("!=", 0).get_slice("=", 0)
			var now: Variant = Props.read(n, at)
			var to: Variant = (
				int(r[4].get_slice("=", 1))
				if "=" in r[4] and not "!=" in r[4]
				else (
					Start.dot(8)
					if at.ends_with("texture") or at == "icon"
					else 1 if now is int else true
				)
			)
			if Props.has(n, at):
				var vals := Props.write(n, {at: to})
				for k in vals:
					n.set(k, vals[k])
			if Props.good(n, r):
				out.append(r)
		c = ClassDB.get_parent_class(c)
	if n is MeshInstance3D and not n is SoftBody3D:
		n.mesh = TextMesh.new()
		out.append(["mesh:text", "Text", "text", null, null])
	return out


func is_ours(n: Node, r: Array) -> bool:
	var c := n.get_class()
	while c != "" and c != "Object":
		for x in Props.ROWS.get(c, []):
			if x[0] == r[0]:
				return true
		c = ClassDB.get_parent_class(c)
	return false


# Show it, change it the way a widget would, and see it come back.
func try(n: Node, r: Array, bad: Array, quiet: Array, ours: bool) -> void:
	if r[2] in ["effect", "do", "items"]:
		return
	var v: Variant = Props.shown(n, r)
	var to: Variant = other(n, r, v)
	if to == null:
		return
	tried += 1
	var vals := Props.write(n, Props.stored(n, r, to))
	var was := {}
	for k in vals:
		was[k] = n.get(k)
		n.set(k, vals[k])
	var got: Variant = Props.shown(n, r)
	if not same(got, to):
		(bad if ours else quiet).append(
			(
				"%s.%s wanted %s got %s" % [n.get_class(), r[0], to, got]
				if ours
				else n.get_class() + "." + r[0]
			)
		)
	for k in was:
		n.set(k, was[k])
	if ours and not same(Props.shown(n, r), v):
		bad.append("%s.%s doesn't go back" % [n.get_class(), r[0]])


func other(n: Node, r: Array, v: Variant) -> Variant:
	match r[2]:
		"num":
			return clampf(
				float(v) + r[3][0], -1e6, r[3][2] if r[3].size() > 2 and r[3][2] != null else 1e6
			)
		"slide":
			var k: Variant = r[3][3] if r[3].size() > 3 else null
			var m: float = k if k is int or k is float else 1.0
			var a: float = r[3][0] * m
			var b: float = r[3][1] * m
			if k is String and k == "inv":
				a = 0
				b = 100
			var mid: float = roundf((a + b) / 2) if b - a > 4 else (a + b) / 2
			return (
				mid
				if not is_equal_approx(mid, v)
				else a + (b - a) * .75 if b - a <= 4 else roundf(a + (b - a) * .75)
			)
		"switch":
			return not v
		"choice":
			for c in Props.choices(n, r[3]):
				if str(c[1]) != str(v):
					return c[1]
		"layers":
			return v ^ 4
		"text", "long":
			return "Hello"
		"color":
			return Color(.2, .4, .6, 1)
		"vec":
			return (
				v * 2 + (v / v if false else Vector2(1, 1))
				if v is Vector2
				else v + Vector3(1, 1, 1) if v is Vector3 else null
			)
		"res":
			if r[3] is String and Start.SETS.has(r[3]):
				return Start.start(r[3], Start.SETS[r[3]][1])
		"need", "file":
			if r[3] == "Picture":
				return Start.dot(16)
	return null


func same(a: Variant, b: Variant) -> bool:
	if a is Object or b is Object or a == null or b == null:
		return a == b
	if a is float or b is float:
		return absf(float(a) - float(b)) < .01 + absf(float(b)) * .001
	if a is Vector2 or a is Vector3 or a is Color:
		return a.is_equal_approx(b)
	return str(a) == str(b)
