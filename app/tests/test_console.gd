@tool
extends "res://tests/test_files.gd"
## The console, and pausing the game at a line.
## Run with --console, for iPad or iPhone Mode. --upright or --sideways runs one half.

const COIN := 'extends Area3D\n\nvar worth := 5\n\nfunc _ready():\n\tif name != "Coin": return\n\tprint("hello from the coin")\n\tprint_rich("[b]bold[/b] coin")\n\tpush_warning("careful now")\n\tpush_error("that is bad")\n\tfor i in 3: print("again")\n\nfunc _process(_d):\n\tif name != "Coin": return\n\tvar sum := add(2, 3)\n\tworth = sum\n\nfunc add(a: int, b: int) -> int:\n\tvar both := a + b\n\treturn both\n'


func run_ipad() -> void:
	await wait(20)
	var f := "res://scripts/coin.gd"
	var c: Control = g.console
	var p: Control = g.code.pause
	var keep := func(u):
		return not ("--sideways" if u else "--upright") in OS.get_cmdline_user_args()
	for up in [true, false].filter(keep):
		var t := "up" if up else "side"
		g.frame.upright = up
		g.frame.arrange()
		await wait(6)
		put(f, COIN)
		await tap(g.pill)
		await shot("con_%s_menu" % t)
		await tap(find("Console", g.tray))
		await wait(6)
		ok("opens from the drop-down", c.visible and on_screen(c), c.get_global_rect())
		await shot("con_%s_empty" % t)
		c.hide()
		g.play()
		await until(func(): return g.live.linked and c.said.size() >= 5)
		await pause(.5)
		ok(
			"button beside Stop counts problems",
			(
				g.console_button.is_visible_in_tree()
				and g.console_button.text == "2"
				and on_screen(g.console_button)
			),
			[g.console_button.text, g.console_button.get_global_rect()]
		)
		ok(
			"buttons keep apart",
			not g.console_button.get_parent().get_parent().get_global_rect().intersects(
				g.pill.get_parent().get_parent().get_global_rect()
			)
		)
		await shot("con_%s_play" % t)
		await tap(g.console_button)
		await wait(8)
		ok(
			"opens over the game, which plays on",
			c.visible and g.in_game and on_screen(c),
			c.get_global_rect()
		)
		await wait(4)
		var matches := func(s):
			return (
				absf(s[1] - c.global_position.y * g.frame.k) < 1
				and absf(s[3] - c.size.y * g.frame.k) < 1
			)
		ok("the game leaves room for it", g.sent_shape[1].any(matches), g.sent_shape)
		var s: Array = c.said.map(func(x): return [x.kind, x.text, x.line, x.times])
		ok(
			"prints, warnings and errors",
			(
				["print", "hello from the coin", 0, 1] in s
				and ["print", "bold coin", 0, 1] in s
				and ["warn", "careful now", 9, 1] in s
				and ["bad", "that is bad", 10, 1] in s
				and ["print", "again", 0, 3] in s
			),
			s
		)
		await look("Player.speed", "Player.speed = ")
		await look("Player.speed = 9", "Player.speed = 9 = 9")
		await look('$"Crate 3".position.x + 1', "position.x + 1 = ")
		await look("nothing_here + 1", "can't work that out")
		await shot("con_%s_list" % t)
		await tap(c.ask)
		await pause(.5)
		ok(
			"keyboard leaves the console in sight",
			(
				c.get_global_rect().end.y <= g.size.y - g.frame.keyboard.height + 1
				and c.slide.size.y > 40
			),
			[c.get_global_rect(), c.slide.size]
		)
		await shot("con_%s_keys" % t)
		c.ask.release_focus()
		await pause(.4)
		await tap(c.tabs[1])
		await wait(4)
		ok("only problems", c.list.get_child_count() == 2, c.list.get_child_count())
		await tap(c.list.get_child(1))
		await wait(8)
		ok(
			"tapping one leads to its line",
			g.code.visible and g.code.code.get_caret_line() == 9 and not g.in_game,
			g.code.code.get_caret_line()
		)
		c.filter(false)
		# pause at a line
		await number(14)
		ok(
			"tapping a number sets a stop",
			Array(g.live.stops().get(f, [])) == [14] and g.code.code.is_line_breakpointed(14),
			[
				g.live.stops(),
				g.code.code.is_line_breakpointed(14),
				g.code.code.get_breakpointed_lines()
			]
		)
		ok("and opens no keyboard", not g.code.typing)
		await until(func(): return EditorInterface.is_playing_scene())
		g.show_game(true)
		await until(func(): return p.visible)
		await pause(.4)
		ok(
			"the game pauses there",
			(
				p.visible
				and g.code.visible
				and g.code.held == 14
				and vals(p).get("worth") == "5"
				and vals(p).has("_d")
			),
			[g.code.held, vals(p)]
		)
		ok(
			"all of it fits",
			on_screen(p) and g.code.code.size.y > 90,
			[p.get_global_rect(), g.code.code.size]
		)
		await shot("con_%s_pause" % t)
		await hit("Go inside")
		ok(
			"goes inside",
			g.code.held == 18 and vals(p).get("a") == "2" and p.steps.size() == 2,
			[g.code.held, vals(p), p.steps.size()]
		)
		await shot("con_%s_inside" % t)
		await hit("Next line")
		ok("next line", g.code.held == 19 and vals(p).get("both") == "5", [g.code.held, vals(p)])
		p.ask.text = "both * 10 + worth"
		p.send()
		await pause(.4)
		ok(
			"works things out here",
			p.answers.get_child_count() == 1 and p.answers.get_child(0).get_child(1).text == "55",
			c.said[-1]
		)
		await shot("con_%s_ask" % t)
		await tap(find("_process, line 15", p))
		await pause(.4)
		ok(
			"who called this",
			g.code.held == 14 and vals(p).get("worth") == "5" and not vals(p).has("a"),
			[g.code.held, vals(p)]
		)
		await hit("Go out")
		ok("goes out", g.code.held in [14, 15], g.code.held)
		g.show_game(true)
		await wait(6)
		ok("Game leads back to the paused line", p.visible and not g.in_game)
		await number(14)
		ok("the stop goes away", g.live.stops().is_empty(), g.live.stops())
		await hit("Continue")
		await pause(.5)
		ok("plays on", g.in_game and not p.visible and not g.live.stuck and g.code.held < 0)
		# a stop that was there before the game started, reached at once
		EditorInterface.stop_playing_scene()
		await pause(.8)
		ok("lines are kept after the game", c.said.size() > 0)
		g.open_script(f)
		await wait(4)
		await number(5)
		g.play()
		await until(func(): return p.visible)
		ok("a stop from before works too", g.code.held == 5, g.code.held)
		await hit("Stop")
		await pause(.6)
		ok(
			"Stop stops",
			(
				not EditorInterface.is_playing_scene()
				and not p.visible
				and not g.console_button.visible
			),
			[EditorInterface.is_playing_scene(), p.visible, g.console_button.visible]
		)
		await number(5)
		g.code.leave()
		await wait(4)
		c.clear()
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func look(t: String, want: String) -> void:
	g.console.ask.text = t
	g.console.send()
	await pause(.4)
	ok("look up " + t, want in g.console.said[-1].text, g.console.said[-1].text)


func hit(t: String) -> void:
	await tap(find(t, g.code.pause))
	await pause(.8)


func number(line: int) -> void:
	var e: CodeEdit = g.code.code
	e.set_caret_line(line)
	e.center_viewport_to_caret()
	await wait(4)
	var r := e.get_rect_at_line_column(line, 0)
	await click(px(e.global_position + Vector2(e.get_total_gutter_width() * .6, r.get_center().y)))
	await wait(4)


func vals(p: Control) -> Dictionary:
	var out := {}
	for k in p.rows:
		out[k] = p.rows[k].text
	return out


func on_screen(c: Control) -> bool:
	return Rect2(Vector2.ZERO, g.size).grow(1).encloses(c.get_global_rect())


func put(f: String, t: String) -> void:
	var s := FileAccess.open(f, FileAccess.WRITE)
	s.store_string(t)
	s.close()
	var r: GDScript = load(f)
	r.source_code = t
	r.reload(true)


func until(what: Callable) -> void:
	for i in 60:
		if what.call():
			return
		await pause(.2)


func pause(s: float) -> void:
	await g.get_tree().create_timer(s).timeout
