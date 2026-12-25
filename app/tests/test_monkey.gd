@tool
extends "res://tests/test_iphone.gd"
## Taps, drags, types and turns at random, and writes down every error it causes. --seed=N picks
## the run, so a bad one can be repeated.
## Stays away from what reaches outside the test copy: file pickers, other projects, and
## deleting files.


class Ear:
	extends Logger
	var heard := []

	func _log_error(
		fn: String,
		file: String,
		line: int,
		what: String,
		why: String,
		_n: bool,
		type: int,
		back: Array[ScriptBacktrace]
	) -> void:
		var at := "%s:%d %s" % [file.get_file(), line, fn]
		for b in back:
			if b.get_frame_count() > 0:
				var convert := func(i):
					return (
						"%s:%d %s"
						% [
							b.get_frame_file(i).get_file(),
							b.get_frame_line(i),
							b.get_frame_function(i)
						]
					)
				at = " < ".join(range(mini(b.get_frame_count(), 4)).map(convert))
		heard.append([type, why if why != "" else what, at])


const AWAY := [
	"Projects",
	"Play",
	"Stop",
	"Game",
	"Open",
	"Export",
	"Delete",
	"From this PC",
	"From Files",
	"All settings",
	"Rename"
]
var rng := RandomNumberGenerator.new()
var ear := Ear.new()
var past := []


func run_ipad() -> void:
	var f: Control = g.frame
	var many := 0
	var told := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			rng.seed = int(a.get_slice("=", 1))
	f.scale_pick = 4
	f.index = rng.randi_range(0, f.list.size() - 1)
	await turn(rng.randf() < .5)
	say("on %s, upright %s, seed %d" % [f.list[f.index].name, f.upright, rng.seed])
	OS.add_logger(ear)
	var until := Time.get_ticks_msec() + 42000
	while Time.get_ticks_msec() < until:
		var what: String = await act()
		many += 1
		past.append(what)
		await wait(rng.randi_range(2, 8))
		if g.sheet.visible and g.projects_ui.is_visible_in_tree():
			g.sheet.hide()
		for h in ear.heard:
			if (
				h[1].contains("Parse Error")
				or h[1].contains("not declared in the current scope")
				or told.has(h[1] + h[2])
			):
				continue
			told[h[1] + h[2]] = true
			ok(
				"no error",
				false,
				"%s | at %s | after: %s" % [h[1], h[2], " > ".join(past.slice(-6))]
			)
		ear.heard.clear()
	OS.remove_logger(ear)
	ok("%d random things done" % many, many > 60, many)
	await shot("monkey")
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func buttons() -> Array:
	var box: Rect2 = Rect2(Vector2.ZERO, g.size)
	var out := []
	for b: BaseButton in g.find_children("*", "BaseButton", true, false):
		if (
			not b.is_visible_in_tree()
			or b.disabled
			or not box.has_point(b.get_global_rect().get_center())
		):
			continue
		var t: String = (b.text if "text" in b else "") + "|" + b.tooltip_text
		var matches := func(a):
			return t.split("|")[0].begins_with(a) or t.split("|")[1].begins_with(a)
		if AWAY.any(matches) or (b is Button and b.icon == UI.icon("trash") and g.sheet.visible):
			continue
		out.append(b)
	return out


func act() -> String:
	var r := rng.randf()
	var spot := Vector2(rng.randf_range(20, g.size.x - 20), rng.randf_range(60, g.size.y - 60))
	var focus: Control = g.get_viewport().gui_get_focus_owner()
	if (focus is LineEdit or focus is TextEdit) and r < .4:
		var word: String = ["Box 2", "a/b", "", "7", "speed", "x = 5"][rng.randi_range(0, 5)]
		for c in word:
			letter(c)
		if rng.randf() < .5:
			hit_key(KEY_ENTER)
		if rng.randf() < .3:
			hit_key(KEY_BACKSPACE)
		return "type '%s'" % word
	if r < .72:
		var all := buttons()
		if all.is_empty():
			return "nothing to tap"
		var b: BaseButton = all[rng.randi_range(0, all.size() - 1)]
		var n: String = (
			b.text
			if "text" in b and b.text != ""
			else b.tooltip_text if b.tooltip_text != "" else str(b.get_parent().name)
		)
		await click(px(b.get_global_rect().get_center()))
		return "tap [%s]" % n
	if r < .84:
		await click(px(spot))
		return "tap %s" % spot.round()
	if r < .95:
		await drag(
			px(spot),
			px(
				(
					spot
					+ Vector2(rng.randf_range(-200, 200), rng.randf_range(-200, 200)).clampf(
						-300, 300
					)
				)
			)
		)
		return "drag %s" % spot.round()
	if r < .975:
		g.undo() if rng.randf() < .6 else g.redo()
		return "undo or redo"
	await turn(not g.frame.upright)
	return "turn"


func letter(c: String) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.unicode = c.unicode_at(0)
		e.keycode = OS.find_keycode_from_string(c.to_upper())
		e.pressed = down
		g.get_viewport().push_input(e, true)


func hit_key(k: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.pressed = down
		g.get_viewport().push_input(e, true)
