extends SceneTree
## Checks that turning code into blocks and back never changes it, and that editing a block does
## what it says.
##
## [codeblock]
## godot --headless --path app -s res://tests/test_blocks.gd
## [/codeblock]

const B := preload("res://addons/gopad/script/blocks/block_parser.gd")
const List := preload("res://addons/gopad/script/blocks/block_library.gd")
var fails := 0


func ok(what: String, good: bool, info = "") -> void:
	if not good:
		fails += 1
	if not good or info is String and info == "":
		print("%s %s %s" % ["PASS" if good else "FAIL", what, info])


func files(d: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(d):
		if f.ends_with(".gd"):
			out.append(d.path_join(f))
	for s in DirAccess.get_directories_at(d):
		if not s.begins_with("."):
			out.append_array(files(d.path_join(s)))
	return out


func slots(parts: Array) -> Array:
	var out := []
	for p in parts:
		if p.has("a"):
			out.append(p)
			out.append_array(slots(p.parts))
	return out


func compiles(t: String) -> bool:
	var g := GDScript.new()
	g.source_code = t
	return g.reload() == OK


func _init() -> void:
	# Every script here, and awkward ones, must survive unchanged.
	var odd := [
		"",
		"\n",
		"extends Node",
		"extends Node\n\n\n",
		"# note\n",
		"func a():\n\tpass\n\n\n# later\n\n@rpc\nfunc b(): pass\n",
		"func a():\n\tif x: # why\n\t\tb()\n\t# before else\n\telif y:\n\t\tpass\n\telse:\n\n\t\tc()\n\t# end\nvar z = 1\n",
		"func a():\n  if x:\n    b()\n  c()\n",
		"func a():\n\tb()\n# in the middle\n\tc()\n",
		'var a = [\n\t1, # one\n\t2]\nvar b = """x\n  # not a note\n\ty"""\nvar c:\n\tset(v):\n\t\tc = v\n',
		"func a():\n\tmatch x:\n\t\t1, 2:\n\t\t\tb()\n\t\t_:\n\t\t\tpass\n\tx.connect(func():\n\t\tb()\n\t\tc())\n\tvar f = func():\n\t\tpass\n\tf.call()\n",
		'func a(:\n\tb("\n\tc\n',
		"func a():\n\t\tdeep()\n\tless()\n",
		"class X:\n\tvar y = 1\n\tfunc z():\n\t\tpass\n",
		"func a():   \n\tb()   \n   \n\tc() \\\n\t\t+ 1\n"
	]
	var all := {}
	for i in odd.size():
		all["odd %d" % i] = odd[i]
	for f in files("res://"):
		all[f] = FileAccess.get_file_as_string(f)
	var lumps := 0
	var lines := 0
	for k in all:
		var d := B.parse(all[k])
		var back := B.text(d)
		ok("unchanged: " + k, back == all[k], 0)
		for t in d.tops:
			B.show(t, true)
			for b in B.every([t]).slice(1):
				B.show(b)
	ok("%d scripts come back unchanged" % all.size(), fails == 0)
	for f in files("res://scripts"):
		var d := B.parse(all[f])
		var code := []
		var ls: PackedStringArray = all[f].split("\n")
		for t in d.tops:
			for b in B.every([t]).slice(1):
				lines += 1
				ok(
					"line number " + f,
					ls[b.line].strip_edges() == b.raw.split("\n")[0].strip_edges(),
					[b.line, b.raw]
				)
				if B.show(b).group == "Code":
					lumps += 1
					code.append(b.raw)
				# Swap every value for the same value in brackets: it must still compile.
				for s in slots(B.show(b).parts):
					if s.type in ["val", "bool"]:
						var was: String = b.raw
						b.raw = was.left(s.a) + "(" + s.text + ")" + was.substr(s.b)
						ok("value is whole: " + b.raw, compiles(B.text(d)), 0)
						b.raw = was
		print("  %s: %d lines kept as code %s" % [f.get_file(), code.size(), code])
	print("  %d of %d lines in the sample scripts became real blocks" % [lines - lumps, lines])
	# Blocks group a sum the way Godot does.
	for x in [
		"1 + 2 * 3 - 4",
		"10 - 3 - 2",
		"2 * -3 + 1",
		"8 / 2 / 2.0",
		"7 % 4 * 2",
		"1 < 2 and 3 > 4 or 5 == 5",
		"not 1 > 2 and true",
		"(1 + 2) * 3",
		"maxf(1.0, 2.0 + 3) * 2",
		"-2 - -3",
		"1e-2 + 1",
		"2 in [1, 2] and true",
		"not (true or false)",
		"3*2+1",
		'"a - b".length() - 1',
		"1 + 2 == 3",
		"true or false and false",
		"1 - (2 - 3) - 4"
	]:
		var e := Expression.new()
		e.parse(x)
		var want = e.execute()
		var parts: Array = B.value(x, 0, x.length()).parts
		for s in slots(parts):
			if not s.type in ["val", "bool"]:
				continue
			var e2 := Expression.new()
			e2.parse(x.left(s.a) + "(" + s.text + ")" + x.substr(s.b))
			ok("same answer: " + x, e2.execute() == want, [s.text])
	ok("sums keep their meaning", fails == 0)
	# Everything in the tray is recognised as the block it came from, and compiles where it belongs.
	for e in List.DO:
		var c := List.fresh(e[2]).replace("null.connect(null)", "a.connect(b)")
		var got := B.show(B.block(c))
		ok("tray: " + c, got.group == e[0], [got.group, e[0]])
		if e[3] == "-":
			continue
		var base: String = "Node" if e[3] == "" else e[3].get_slice("|", 0)
		if base == "CanvasItem":
			base = "Node2D"
		ok(
			"compiles: " + c,
			compiles("extends %s\nfunc a():\n\tfor i in 3:\n\t\t%s\n" % [base, c]),
			base
		)
	for e in List.VALUES:
		var c := List.fresh(e[2])
		var got := B.value(c, 0, c.length())
		ok("tray value: " + c, not got.is_empty() and got.group == e[0], got.get("group"))
		var base: String = "Node" if e[3] == "" else e[3].get_slice("|", 0)
		if base == "CanvasItem":
			base = "Node2D"
		ok("compiles: " + c, compiles("extends %s\nfunc a():\n\tvar v = %s\n" % [base, c]), base)
	ok("tray blocks work", fails == 0)
	# Moving blocks around.
	var d := B.parse(
		"func a():\n\tif x:\n\t\tb()\n\telse:\n\t\tc(func():\n\t\t\td()\n\t\t)\n\te()\n"
	)
	var kids: Array = d.tops[0].kids
	var inner: Array = kids[0].more[0].kids
	var c = inner.pop_at(0)
	B.tidy(inner)
	kids.append(c)
	B.tidy(kids)
	ok(
		"moved block keeps its shape",
		(
			B.text(d)
			== "func a():\n\tif x:\n\t\tb()\n\telse:\n\t\tpass\n\te()\n\tc(func():\n\t\td()\n\t)\n"
		),
		"" if B.text(d).ends_with("\td()\n\t)\n") else B.text(d)
	)
	ok(
		"rename",
		(
			B.swap_name('speed = x.speed + self.speed * speedy # speed "speed"', "speed", "pace")
			== 'pace = x.speed + self.pace * speedy # speed "speed"'
		)
	)
	ok(
		"rename skips text",
		B.swap_name('a("speed", $speed, speed)', "speed", "pace") == 'a("speed", $speed, pace)'
	)
	print("DONE fails=%d" % fails)
	quit(1 if fails else 0)
