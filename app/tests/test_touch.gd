@tool
extends "res://tests/test_gopad.gd"
## Two fingers, and pulling the parts of the code page to size.
## Run with --touch, for iPad or iPhone Mode.

const List := preload("res://addons/gopad/script/blocks/block_library.gd")
var v: Control


func pt(p: Vector2) -> Vector2:
	return px(p)


func pause(s: float) -> void:
	await g.get_tree().create_timer(s).timeout


func touch2(i: int, p: Vector2, down: bool) -> void:
	var x := InputEventScreenTouch.new()
	x.index = i
	x.position = p
	x.pressed = down
	g.frame.device.push_input(x, true)


func slide2(i: int, p: Vector2) -> void:
	var x := InputEventScreenDrag.new()
	x.index = i
	x.position = p
	g.frame.device.push_input(x, true)


func both(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2, n := 20) -> void:
	touch2(0, a0, true)
	touch2(1, b0, true)
	await wait(1)
	for i in range(1, n + 1):
		slide2(0, a0.lerp(a1, i / float(n)))
		slide2(1, b0.lerp(b1, i / float(n)))
		await wait(1)
	touch2(0, a1, false)
	touch2(1, b1, false)
	await wait(3)


# a real finger, in points
func pull_from(a: Vector2, b: Vector2) -> void:
	touch2(0, a, true)
	await wait(1)
	for i in range(1, 9):
		slide2(0, a.lerp(b, i / 8.0))
		await wait(1)
	touch2(0, b, false)
	await wait(3)


func inside(p: Dictionary) -> bool:
	var matches := func(h): return h.r.end.x <= v.tray_w() - 8 and h.r.position.x >= v.strip_w()
	return p.hits.all(matches)


func run_ipad() -> void:
	await wait(20)
	v = g.code.blocks
	var editor_settings := EditorInterface.get_editor_settings()
	var was_w = editor_settings.get_project_metadata("gopad", "tray_w", 0.0)
	var was_p = editor_settings.get_project_metadata("gopad", "pause_size", [340.0, .42])
	var was_f = editor_settings.get_project_metadata("gopad", "tray_folded", false)
	var m: Vector2 = g.size / 2
	var d: float = g.viewport_3d.dist
	var t0: Vector3 = g.viewport_3d.target
	await both(m + Vector2(-60, 0), m + Vector2(60, 50), m + Vector2(60, 0), m + Vector2(205, 52))
	ok(
		"sliding two fingers only moves",
		is_equal_approx(g.viewport_3d.dist, d) and g.viewport_3d.target != t0,
		[d, g.viewport_3d.dist]
	)
	await both(m + Vector2(-60, 0), m + Vector2(-68, 90), m + Vector2(60, 0), m + Vector2(74, 96))
	ok(
		"also when they part a little",
		is_equal_approx(g.viewport_3d.dist, d),
		[d, g.viewport_3d.dist]
	)
	await both(m + Vector2(-40, 0), m + Vector2(-140, 5), m + Vector2(40, 0), m + Vector2(140, -5))
	ok("pinching zooms", g.viewport_3d.dist < d * .7, [d, g.viewport_3d.dist])
	d = g.viewport_3d.dist
	touch2(0, m + Vector2(-50, 0), true)
	touch2(1, m + Vector2(50, 0), true)
	await wait(1)
	for i in 10:
		slide2(0, m + Vector2(-50 + i * 8, 0))
		slide2(1, m + Vector2(50 + i * 8, 0))
		await wait(1)
	for i in 15:
		slide2(0, m + Vector2(22 - i * 8, 0))
		slide2(1, m + Vector2(122 + i * 8, 0))
		await wait(1)
	touch2(0, m, false)
	touch2(1, m, false)
	await wait(3)
	ok("a slide can turn into a pinch", g.viewport_3d.dist < d * .8, [d, g.viewport_3d.dist])
	for up in [false, true]:
		var t := "up" if up else "side"
		g.frame.upright = up
		g.frame.arrange()
		await wait(8)
		v.want_w = 0
		v.folded = false
		g.open_script("res://scripts/player.gd")
		await wait(6)
		g.code.show_blocks(true)
		await wait(5)
		v.tray_open = true
		v.lay()
		for i in List.GROUPS.size():
			v.group = i
			v.lay()
			var keep := func(h): return h.r.end.x > v.tray_w() - 8
			ok(
				"%s: %s fits in the tray" % [t, List.GROUPS[i][0]],
				inside(v.tray_pic),
				[v.tray_w(), v.tray_pic.hits.filter(keep).map(func(h): return h.r)]
			)
		v.group = 1
		v.lay()
		await wait(2)
		await shot("to_%s_usual" % t)
		var o: Vector2 = v.global_position
		var w0: float = v.tray_w()
		var mid := o + Vector2(w0, v.size.y / 2)
		await pull_from(mid, mid + Vector2(90, 0))
		var most: float = v.size.x - (24 if v.narrow() else 320)
		ok(
			t + ": the tray grows",
			absf(v.tray_w() - minf(w0 + 90, most)) < 2,
			[w0, v.tray_w(), most]
		)
		await shot("to_%s_wide" % t)
		mid.x = o.x + v.tray_w()
		await pull_from(mid, o + Vector2(v.size.x - 5, 300))
		ok(t + ": the script keeps its room", absf(v.tray_w() - most) < 2, [v.tray_w(), most])
		mid.x = o.x + v.tray_w()
		await pull_from(mid, Vector2(o.x + v.strip_w() + 180, mid.y))
		ok(t + ": thin", absf(v.tray_w() - v.strip_w() - v.LEAST) < 2, v.tray_w())
		for i in List.GROUPS.size():
			v.group = i
			v.lay()
			var keep_2 := func(h): return h.r.end.x > v.tray_w() - 8
			var convert := func(h):
				return [h.r.end.x - v.tray_w(), h.r.size.x, h.what, h.get("raw", "")]
			ok(
				"%s: %s fits in a thin tray" % [t, List.GROUPS[i][0]],
				inside(v.tray_pic),
				v.tray_pic.hits.filter(keep_2).map(convert)
			)
		v.group = 1
		v.lay()
		await wait(2)
		await shot("to_%s_thin" % t)
		mid.x = o.x + v.tray_w()
		await pull_from(mid, Vector2(o.x + 20, mid.y))
		ok(
			t + ": pulled shut",
			not v.tray_shown() and v.board.position.x == v.strip_w(),
			v.tray_w()
		)
		await shot("to_%s_shut" % t)
		await click(pt(o + v.strip_rect(3).get_center()))
		await wait(3)
		ok(t + ": a group opens it again", v.tray_shown() and v.group == 3)
		v.want_w = 0
		v.folded = false
		v.lay()
		# the panel beside the code
		var c: Control = g.code
		c.show_blocks(false)
		await wait(4)
		var p: Control = c.pause
		p.show()
		await wait(4)
		await shot("to_%s_pause" % t)
		var s0: Vector2 = p.size
		var gp: Vector2 = c.grip.get_global_rect().get_center()
		var by := Vector2(0, 80) if c.split.vertical else Vector2(50, 0)
		await pull_from(gp, gp + by)
		ok(
			t + ": the panel shrinks",
			absf((s0 - p.size).dot(by.normalized()) - by.length()) < 3,
			[s0, p.size]
		)
		gp = c.grip.get_global_rect().get_center()
		await pull_from(gp, gp - by * 20)
		ok(
			t + ": the code keeps its room",
			(
				c.code.size.x > 300
				and c.code.size.y > 140
				and p.get_global_rect().end.x <= g.size.x + 1
				and p.get_global_rect().end.y <= g.size.y + 1
			),
			[c.code.size, p.get_global_rect(), g.size]
		)
		await shot("to_%s_pause_big" % t)
		c.side_w = 340
		c.low_h = .42
		p.hide()
		await wait(3)
		ok(t + ": no handle without it", not c.grip.visible)
		c.code.grab_focus()
		c.set_typing(true)
		await pause(.5)
		var keep_3 := func(b): return b.is_visible_in_tree()
		ok(
			t + ": keys are wide enough",
			c.rows.find_children("*", "Button", true, false).filter(keep_3).all(
				func(b): return b.size.x >= 36
			),
			c.rows.find_children("*", "Button", true, false).map(func(b): return [b.text, b.size.x])
		)
		await shot("to_%s_keys" % t)
		c.close_keyboard()
		c.leave()
		await wait(4)
	editor_settings.set_project_metadata("gopad", "tray_w", was_w)
	editor_settings.set_project_metadata("gopad", "pause_size", was_p)
	editor_settings.set_project_metadata("gopad", "tray_folded", was_f)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
