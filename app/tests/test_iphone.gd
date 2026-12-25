@tool
extends "res://tests/test_files.gd"
## The phone layout, on every iPhone, both ways up.
## Run with --gopad-iphone --iphone.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")


func card_of(c: Control) -> Control:
	return c.get_parent().get_parent()


# Everything you can tap must be on the screen, clear of the island, unless it is in something that scrolls.
func fits(what: String, under: Control) -> void:
	await wait(5)
	var e: Array = UI.edges
	var free := Rect2(e[0], e[1], g.size.x - e[0] - e[2], g.size.y - e[1]).grow(1)
	var out := []
	var tiny := []
	for c: Control in under.find_children("*", "Control", true, false):
		if not (c is BaseButton or c is LineEdit) or not c.is_visible_in_tree():
			continue
		var p := c.get_parent()
		var slides := false
		while p and p != g:
			slides = slides or p is ScrollContainer
			p = p.get_parent()
		var r := c.get_global_rect()
		var named: String = c.text if c.text != "" else c.tooltip_text
		if not slides and not free.encloses(r):
			out.append([named, r])
		if c is BaseButton and minf(r.size.x, r.size.y) < 36:
			tiny.append([named, r.size])
	for s: ScrollContainer in under.find_children("*", "ScrollContainer", true, false):
		if (
			s.is_visible_in_tree()
			and (not free.encloses(s.get_global_rect()) or s.size.x < 40 or s.size.y < 40)
		):
			out.append(["scroller", s.get_global_rect()])
	ok(what + " is on the screen", out.is_empty(), out.slice(0, 4))
	if tiny:
		ok(what + " is big enough to tap", false, tiny.slice(0, 4))


func apart(what: String) -> void:
	await wait(5)
	var keep := func(c): return c.is_visible_in_tree()
	var all := (
		[card_of(g.pill), g.undo_card, card_of(g.play_button), card_of(g.add_button), g.bar]
		. filter(keep)
	)
	var bad := []
	for i in all.size():
		for j in i:
			if all[i].get_global_rect().intersects(all[j].get_global_rect()):
				bad.append([all[i].get_global_rect(), all[j].get_global_rect()])
	ok(what + ": nothing overlaps", bad.is_empty(), bad)


func turn(up: bool) -> void:
	g.frame.upright = up
	g.frame.arrange()
	await wait(8)


func run_ipad() -> void:
	var f: Control = g.frame
	var r: Node = g.root()
	f.scale_pick = 4
	if "--play" in OS.get_cmdline_user_args():
		f.index = 1
		await turn(not "--sideways" in OS.get_cmdline_user_args())
		await run_game(true)
		say("DONE fails=%d" % fails)
		g.get_tree().quit()
		return
	say("screen %d %s" % [f.screen, DisplayServer.screen_get_usable_rect(f.screen)])
	for i in f.list.size():
		f.index = i
		for up in [true, false]:
			g.select(null)
			await turn(up)
			var n: String = "%s %s" % [f.list[i].name, "upright" if up else "sideways"]
			ok(
				n,
				(
					g.size.is_equal_approx(f.points())
					and UI.phone
					and UI.wide != up
					and DisplayServer.screen_get_usable_rect(f.screen).encloses(
						Rect2i(w.position, w.size)
					)
				),
				[g.size, w.size]
			)
			g.select(r.get_node("Crate 3"))
			await fits(n, g.hud)
			await apart(n)
	f.index = 1
	for up in [true, false]:
		var t := "up_" if up else "side_"
		await turn(up)
		g.select(null)
		await wait(4)
		await shot("ph_%smain" % t)
		g.select(r.get_node("Crate 3"))
		await wait(5)
		await shot("ph_%sbar" % t)
		await tap(g.pill)
		await fits(t + "drop-down", g.tray)
		await shot("ph_%smenu" % t)
		g.tray.hide()
		await tap(find("Settings", g.bar))
		await wait(8)
		await fits(t + "settings", g.settings)
		await shot("ph_%ssettings" % t)
		var box: LineEdit = g.settings.find_children("*", "LineEdit", true, false)[0]
		await tap(box)
		await g.get_tree().create_timer(.5).timeout
		ok(
			t + "keyboard opens, field stays in sight",
			f.keyboard.visible and box.get_global_rect().end.y < g.size.y - f.keyboard.height,
			[box.get_global_rect(), f.keyboard.height]
		)
		await shot("ph_%skeyboard" % t)
		var was: String = r.get_node("Crate 3").name
		box.select_all()
		for k in ["b", "o", "x"]:
			await tap(find(k, f.keyboard))
		await tap(find("return", f.keyboard))
		await wait(4)
		ok(t + "typing renames", g.sel.name == "box", g.sel.name)
		g.undo()
		await g.get_tree().create_timer(.4).timeout
		ok("keyboard closes", not f.keyboard.visible and g.sel.name == was)
		g.settings.closed.emit()
		await tap(g.side_tab)
		await g.get_tree().create_timer(.4).timeout
		await fits(t + "nodes", g.side)
		await shot("ph_%snodes" % t)
		await tap(g.side_tab)
		await g.get_tree().create_timer(.4).timeout
		ok(t + "nodes tuck away", not g.side.visible)
		await tap(g.add_button)
		await fits(t + "add", g.sheet)
		await shot("ph_%sadd" % t)
		await tap(find("Ready-made", g.sheet))
		await wait(12)
		await fits(t + "ready-made", g.sheet)
		await shot("ph_%sready" % t)
		g.sheet.hide()
		g.open_files()
		await wait(6)
		await fits(t + "files", g.sheet)
		await shot("ph_%sfiles" % t)
		g.files_ui.scene_page("3D")
		await g.get_tree().create_timer(.5).timeout
		await fits(t + "asking a name", g.sheet)
		ok(
			t + "name page is above the keyboard",
			(
				g.files_ui.get_global_rect().end.y <= g.size.y - f.keyboard.height + 1
				and g.files_ui.get_global_rect().position.y >= UI.edges[1] - 1
			),
			[g.files_ui.get_global_rect(), f.keyboard.height]
		)
		await shot("ph_%sname" % t)
		g.sheet.hide()
		await wait(4)
		g.open_projects()
		await wait(6)
		await fits(t + "projects", g.sheet)
		await shot("ph_%sprojects" % t)
		g.sheet.hide()
		g.open_script("res://scripts/player.gd")
		g.code.show_blocks(false)
		await wait(6)
		await fits(t + "script", g.code)
		await shot("ph_%sscript" % t)
		await click(px(g.code.code.global_position + Vector2(150, 40)))
		await g.get_tree().create_timer(.5).timeout
		await fits(t + "typing code", g.code)
		ok(t + "room left for code", g.code.code.size.y > 90, g.code.code.size)
		await shot("ph_%styping" % t)
		await tap(find("hide", f.keyboard))
		await g.get_tree().create_timer(.4).timeout
		g.code.show_blocks(true)
		await wait(6)
		await fits(t + "blocks", g.code)
		await shot("ph_%sblocks" % t)
		g.code.show_blocks(false)
		g.code.leave()
	await turn(true)
	g.open_add("ready")
	await wait(8)
	await turn(false)
	await fits("turning with Add open", g.sheet)
	await turn(true)
	await fits("and back", g.sheet)
	g.sheet.hide()
	g.open_files()
	await wait(4)
	await turn(false)
	await turn(true)
	await fits("turning with Files open", g.sheet)
	g.sheet.hide()
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
