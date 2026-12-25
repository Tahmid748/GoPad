@tool
extends "res://tests/test_coding.gd"
## Real scripts of many kinds: they open, become blocks and come back unchanged, get typed in
## key by key the way a person does, and keep working.
## Run with --scripts.

const TRY := "res://tests/samples/"
const B := preload("res://addons/gopad/script/blocks/block_parser.gd")


func key(k: int, letter := "") -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.unicode = letter.unicode_at(0) if letter != "" else 0
		e.pressed = down
		g.frame.device.push_input(e, true)


func compiles(t: String) -> bool:
	var x := GDScript.new()
	x.source_code = t
	return x.reload() == OK


# Types a script as people do: no tabs where the editor already put them, brackets and quotes as they come, brackets that are already there typed over.
func type_in(t: String, quick: bool) -> int:
	var ed: CodeEdit = c.code
	ed.text = ""
	ed.set_caret_line(0)
	ed.set_caret_column(0)
	ed.grab_focus()
	var lines := t.trim_suffix("\n").split("\n")
	var extra := 0
	for i in lines.size():
		var l := lines[i]
		var deep := l.length() - l.lstrip("\t").length()
		var now := ed.get_line(ed.get_caret_line())
		var has := now.length() - now.lstrip("\t").length()
		if l != "":
			while has > deep:
				key(KEY_BACKSPACE)
				has -= 1
				extra += 1
			while has < deep:
				key(KEY_TAB)
				has += 1
				extra += 1
			for ch in l.lstrip("\t"):
				if quick and ch in "()[]{}\"'":
					c.put(ch)
				else:
					key(ch.to_upper().unicode_at(0), ch)
		if i % 4 == 0 or l.strip_edges() in [")", "]", "}"]:
			await wait(1)
		if i < lines.size() - 1:
			key(KEY_ENTER)
	return extra


func clean(t: String) -> String:
	return "\n".join(Array(t.split("\n")).map(func(l): return l.rstrip("\t "))).strip_edges()


func run_ipad() -> void:
	await wait(20)
	v = g.code.blocks
	c = g.code
	var keep := func(f): return f.ends_with(".txt")
	var all := Array(DirAccess.get_files_at(ProjectSettings.globalize_path(TRY))).filter(keep)
	ok("scripts to try", all.size() > 15, all.size())
	var args := OS.get_cmdline_user_args()
	var half := 0 if "--half1" in args else 1 if "--half2" in args else -1
	for i in all.size():
		if half >= 0 and i % 2 != half:
			continue
		var name: String = all[i].get_basename()
		var t := FileAccess.get_file_as_string(TRY + all[i])
		var path := "res://scripts/try_%s.gd" % name
		var works := compiles(t.replace("class_name", "# "))
		ok(name + ": is right to begin with", works)
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string("extends Node\n")
		f.close()
		EditorInterface.get_resource_filesystem().update_file(path)
		g.open_script(path)
		await wait(4)
		c.code.text = t
		await wait(2)
		c.check()
		ok(name + ": no mistakes found", c.bad < 0, c.status.text)
		# Blocks
		c.show_blocks(true)
		await wait(3)
		ok(name + ": blocks keep it as it is", B.text(v.doc) == t and c.code.text == t)
		ok(name + ": blocks are drawn", v.pic.hits.size() > 3)
		var lumps := []
		var n := 0
		for top in v.doc.tops:
			for b in B.every([top]):
				n += 1
				if B.show(b, is_same(b, top)).group == "Code" and not is_same(b, top):
					lumps.append(b.raw.get_slice("\n", 0))
		say("  %s: %d of %d as plain code %s" % [name, lumps.size(), n, lumps])
		if name in ["player2d", "door", "enemy"]:
			await shot("sc_" + name)
		# Typed in, once with GoPad's keys and once with a real keyboard
		c.show_blocks(false)
		await wait(3)
		c.set_typing(true)
		await wait(2)
		for quick in [true, false]:
			var t0 := Time.get_ticks_msec()
			var extra: int = await type_in(t, quick)
			await wait(2)
			var how := "GoPad's keys" if quick else "a keyboard"
			var got := clean(c.code.text)
			var want := clean(t)
			if got == want:
				ok(
					"%s: typed with %s" % [name, how],
					true,
					(
						"%d ms a key, %d tabs by hand"
						% [(Time.get_ticks_msec() - t0) / t.length(), extra]
					)
				)
			else:
				var a := got.split("\n")
				var b := want.split("\n")
				var k := 0
				while k < mini(a.size(), b.size()) and a[k] == b[k]:
					k += 1
				ok(
					"%s: typed with %s" % [name, how],
					false,
					[
						"line %d" % (k + 1),
						a[k] if k < a.size() else "",
						b[k] if k < b.size() else ""
					]
				)
		c.code.select_all()
		c.code.insert_text_at_caret(t)
		await wait(2)
		c.set_typing(false)
		c.leave()
		await wait(3)
		ok(name + ": saved", FileAccess.get_file_as_string(path) == t)
		DirAccess.remove_absolute(path)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
