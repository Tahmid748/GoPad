@tool
extends RefCounted
## Drives GoPad with simulated input and saves screenshots. Never touches the real mouse or
## keyboard.
##
## [codeblock]
## godot --editor --path app -- --gopad-window=x,y,w,h --gopad-test
## [/codeblock]

var limit := 55.0  # seconds a test may take
var g: Control
var w: Window
var log_lines := []
var fails := 0
const OUT := "user://shots/"


func ok(what: String, good: bool, info = "") -> void:
	if not good:
		fails += 1
	say("%s %s %s" % ["PASS" if good else "FAIL", what, info])


func say(t: String) -> void:
	var f := FileAccess.open(OUT + "log.txt", FileAccess.READ_WRITE)
	f.seek_end()
	f.store_line("%5.1f %s" % [Time.get_ticks_msec() / 1000.0, t])
	f.close()


func wait(n := 6) -> void:
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = 1000
	for i in n:
		await g.get_tree().process_frame


func shot(name: String) -> void:
	await wait(10)
	RenderingServer.force_draw()
	w.get_texture().get_image().save_png(OUT + name + ".png")


func mouse(p: Vector2, down: bool, b := MOUSE_BUTTON_LEFT) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	w.push_input(m, true)
	var e := InputEventMouseButton.new()
	e.position = p
	e.global_position = p
	e.button_index = b
	e.pressed = down
	e.button_mask = 1 if down else 0
	w.push_input(e, true)


func click(p: Vector2) -> void:
	mouse(p, true)
	await wait(2)
	mouse(p, false)
	await wait(3)


func drag(a: Vector2, b: Vector2) -> void:
	mouse(a, true)
	for i in range(1, 11):
		var m := InputEventMouseMotion.new()
		m.position = a.lerp(b, i / 10.0)
		m.global_position = m.position
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		w.push_input(m, true)
		await wait(1)
	mouse(b, false)
	await wait(3)


func touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	w.push_input(e, true)


func press(b: Button) -> void:
	await click(b.get_global_rect().get_center())


func find(text: String, under: Node) -> Button:
	for b in under.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			return b
	return null


func at(n: Node) -> Vector2:
	return g.viewport_3d.cam.unproject_position(g.viewport_3d.bounds(n).get_center())


# Waits until Godot has looked through the files and stays quiet. A tap before that can get lost.
# Ends on process_frame, not inside the timer's own signal: saving a scene there runs the main loop
# again, which frees the timer twice and crashes Godot.
func settle(quiet := .3) -> void:
	var files := EditorInterface.get_resource_filesystem()
	var give_up := Time.get_ticks_msec() + 10000
	var since := Time.get_ticks_msec()
	while Time.get_ticks_msec() < give_up:
		await wait(4)
		if files.is_scanning():
			since = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - since > quiet * 1000:
			return


func run(shell: Control) -> void:
	g = shell
	w = g.get_window()
	DirAccess.make_dir_recursive_absolute(OUT)
	FileAccess.open(OUT + "log.txt", FileAccess.WRITE).close()
	say("start")
	g.get_tree().create_timer(limit).timeout.connect(
		func():
			say("TIMED OUT")
			g.get_tree().quit()
	)
	OS.low_processor_usage_mode = false
	await wait(60)
	await settle(1.0)
	w.gui_embed_subwindows = true  # with separate windows, Godot ignores simulated hovering
	if g.frame:
		await run_ipad()
		return
	var r: Node = g.root()
	ok("level open", r != null and r.name == "Island")
	await shot("1_main")
	var c: Node3D = r.get_node("Crate")
	var c3: Node3D = r.get_node("Crate 3")
	await click(at(c3))
	ok("tap selects", g.sel == c3, g.sel)
	await shot("2_selected")
	var was := c3.position
	await drag(at(c3), at(c3) + Vector2(150, 60))
	ok("drag moves", c3.position != was, [was, c3.position])
	ok(
		"lands on what is below",
		is_equal_approx(c3.position.y, 0.0) or c3.position.y >= 1.0,
		c3.position.y
	)
	var hs: Dictionary = g.viewport_3d.handles()
	var y := c3.position.y
	mouse(hs.lift, true)
	await wait(2)
	for i in range(1, 11):
		var m := InputEventMouseMotion.new()
		m.position = hs.lift - Vector2(0, 9 * i)
		m.button_mask = 1
		w.push_input(m, true)
		await wait(1)
	await shot("3_lifting")
	mouse(hs.lift - Vector2(0, 90), false)
	await wait(3)
	ok("arrow lifts", c3.position.y > y + .5, c3.position.y)
	touch(0, Vector2(500, 600), true)
	touch(1, Vector2(560, 600), true)
	await wait(2)
	touch(0, Vector2(500, 600), false)
	touch(1, Vector2(560, 600), false)
	await wait(3)
	ok("two-finger tap undoes", is_equal_approx(c3.position.y, y), c3.position.y)
	for i in 3:
		touch(i, Vector2(500 + i * 50, 600), true)
	await wait(2)
	for i in 3:
		touch(i, Vector2(500 + i * 50, 600), false)
	await wait(3)
	ok("three-finger tap redoes", c3.position.y > y + .5)
	g.undo()
	g.undo()
	ok("undo back to start", c3.position.is_equal_approx(was), c3.position)
	var yaw: float = g.viewport_3d.yaw
	await drag(Vector2(w.size.x - 150, 300), Vector2(w.size.x - 60, 320))
	ok("drag empty looks", g.viewport_3d.yaw != yaw)
	g.viewport_3d.yaw = yaw
	g.viewport_3d.aim()
	await click(at(c))
	var matches := func(b): return "Paint" in [b.text, b.tooltip_text]
	ok(
		"crates can be painted, the player not",
		(
			g.bar.find_children("*", "Button", true, false).any(matches)
			and not preload("res://addons/gopad/modeler/paint/paint_editor.gd").can(
				r.get_node("Player"), r
			)
		)
	)
	ok(
		"bar is clear of +",
		(
			not g.bar.get_global_rect().intersects(g.add_button.get_global_rect())
			and g.get_global_rect().encloses(g.bar.get_global_rect())
		),
		[g.bar.get_global_rect(), g.add_button.get_global_rect()]
	)
	await press(find("Settings", g.bar))
	await shot("4_settings")
	ok("settings open", g.settings.visible)
	g.settings.paint(Color("4fa8d8"))
	await wait()
	ok(
		"color",
		c.get_node("Main").get_active_material(0).albedo_color.is_equal_approx(Color("4fa8d8"))
	)
	g.undo()
	await press(find("All settings", g.settings))
	await wait(20)
	await shot("5_all_settings")
	g.settings.closed.emit()
	await press(g.pill)
	await shot("6_dropdown")
	ok("drop-down", g.tray.visible)
	await press(g.side_tab)
	await wait(30)
	await shot("7_nodes")
	ok("side button opens nodes", g.side.visible and g.side.position.x > 0)
	await press(g.side_tab)
	await wait(30)
	ok("side button hides nodes", not g.side.visible and g.side_tab.position.x == 0)
	var n0 := r.get_child_count()
	await press(g.add_button)
	await wait(4)
	await press(find("Ready-made", g.sheet))
	await wait(20)
	await shot("8_add")
	await press(find_tile("Pine"))
	await wait()
	ok(
		"add tree",
		r.get_child_count() == n0 + 1 and g.sel.name.begins_with("Pine"),
		g.sel.name if g.sel else ""
	)
	var kids: int = g.sel.get_child_count()
	g.copy()
	ok(
		"copy",
		(
			r.get_child_count() == n0 + 2
			and g.sel.get_child_count() == kids
			and g.sel.get_child(0).owner == r
		)
	)
	g.remove()
	ok("delete", r.get_child_count() == n0 + 1)
	g.undo()
	ok("undo delete", r.get_child_count() == n0 + 2)
	g.undo()
	g.undo()
	ok("undo adds", r.get_child_count() == n0)
	await press(g.pill)
	await press(find("2D", g.tray))
	g.tray.hide()
	await wait(10)
	var l: Label = r.get_node("Screen/Coin counter")
	await click(g.viewport_2d.rect_of(l).get_center())
	ok("2D select", g.sel == l, g.sel)
	var lp := l.position
	await drag(
		g.viewport_2d.rect_of(l).get_center(),
		g.viewport_2d.rect_of(l).get_center() + Vector2(120, 40)
	)
	ok("2D drag", l.position != lp, l.position)
	await press(find("Settings", g.bar))
	await shot("9_2d")
	g.settings.closed.emit()
	g.undo()
	ok("2D undo", l.position == lp)
	var s0 := r.get_node("Screen").get_child_count()
	g.add_ui("Button", "Button")
	await wait()
	ok("add UI button", r.get_node("Screen").get_child_count() == s0 + 1)
	await shot("10_2d_button")
	g.undo()
	g.set_flat(false)
	g.select(r.get_node("Player"))
	await wait()
	await press(find("Script", g.bar))
	await wait(20)
	await shot("11_script_reading")
	ok("script opens", g.code.visible and not g.code.typing)
	var ed: CodeEdit = g.code.code
	await click(ed.get_global_rect().position + Vector2(300, 200))
	await wait(5)
	ok("typing focus", g.code.typing and not g.code.bar.visible and g.code.keys.visible)
	await shot("12_script_typing")
	var before := ed.text
	var at_line := 0
	while not ed.get_line(at_line).begins_with("@export"):
		at_line += 1
	ed.set_caret_line(at_line)
	ed.set_caret_column(ed.get_line(at_line).length())
	var key := find("return", g.code.keys)
	var over: Node = key
	while not over is ScrollContainer:
		over = over.get_parent()
	over.ensure_control_visible(key)
	await wait(3)
	await press(key)
	ok(
		"symbol row types",
		"return" in ed.get_line(at_line),
		[
			at_line,
			ed.get_caret_line(),
			ed.text == before,
			find("return", g.code.keys).get_global_rect()
		]
	)
	await g.get_tree().create_timer(.8).timeout
	ok("finds mistake", g.code.bad >= 0, g.code.status.text)
	ed.text = before
	g.code.dirty = false
	g.code.close_keyboard()
	await wait(5)
	ok("closing keyboard brings tools back", g.code.bar.visible and not g.code.keys.visible)
	await shot("14_after")
	g.code.leave()
	g.select(null)
	g.cover(false)
	await wait(20)
	await shot("15_full_godot")
	g.cover(true)
	await wait(5)
	ok("back to GoPad", g.stage.visible)
	if not OS.get_cmdline_user_args().has("--no-play"):
		await run_game(false)
	say("DONE fails=%d" % fails)
	await wait(10)
	g.get_tree().quit()


func px(p: Vector2) -> Vector2:
	return g.frame.glass.position + p * g.frame.k


func tap(c: Control) -> void:
	await click(px(c.get_global_rect().get_center()))


func run_ipad() -> void:
	var f: Control = g.frame
	var r: Node = g.root()
	for i in f.list.size():
		f.index = i
		f.arrange()
		await wait(4)
		ok(
			f.list[i].name,
			(
				g.size.is_equal_approx(f.points())
				and (
					Vector2(w.size).x
					<= DisplayServer.screen_get_usable_rect(w.current_screen).size.x
				)
			),
			[g.size, w.size, snappedf(f.k, .01)]
		)
		if i in [1, 6]:
			await shot("ipad_%d" % i)
	ok("opens on main monitor", f.first_screen([]) == DisplayServer.get_primary_screen())
	var sizes := []
	for z in f.SIZES.size():
		f.index = 1
		f.scale_pick = z
		f.arrange()
		await wait(4)
		sizes.append(w.size.x)
		if z == 0:
			ok(
				"real size",
				absf(f.k - DisplayServer.screen_get_dpi(f.screen) / 132.0) < .01,
				[f.k, w.size]
			)
			await shot("ipad_real")
	ok("sizes grow", sizes[0] < sizes[1] and sizes[-1] == sizes.max(), sizes)
	var home: int = f.screen
	for i in DisplayServer.get_screen_count():
		if i == DisplayServer.get_primary_screen() or i == home:
			continue
		w.position = DisplayServer.screen_get_usable_rect(i).get_center() - w.size / 2
		await g.get_tree().create_timer(.6).timeout
		var room := DisplayServer.screen_get_usable_rect(i)
		ok(
			"moves to monitor %d" % i,
			(
				f.screen == i
				and room.encloses(Rect2i(w.position, w.size))
				and Vector2(w.size) == f.total
			),
			[f.k, w.position, w.size, room]
		)
	f.scale_pick = 0
	f.center = DisplayServer.screen_get_usable_rect(home).get_center()
	f.arrange()
	await wait(4)
	w.position = DisplayServer.screen_get_usable_rect(home).position + Vector2i(-90, 500)
	await g.get_tree().create_timer(.6).timeout
	ok(
		"pulled fully on screen",
		DisplayServer.screen_get_usable_rect(f.screen).encloses(Rect2i(w.position, w.size)),
		[f.screen, w.position, w.size]
	)
	f.center = DisplayServer.screen_get_usable_rect(home).get_center()
	f.scale_pick = 0
	f.arrange()
	await wait(4)
	f.index = 1
	f.upright = true
	f.arrange()
	await wait(4)
	ok("rotates", g.size.is_equal_approx(f.points()), g.size)
	await shot("ipad_upright")
	# every iPad, upright
	for i in f.list.size():
		f.index = i
		f.arrange()
		g.select(null)
		await wait(3)
		g.select(r.get_node("Crate 3"))
		await wait(4)
		var br: Rect2 = g.bar.get_global_rect()
		ok(
			"bar fits upright on " + f.list[i].name,
			(
				not br.intersects(g.add_button.get_global_rect())
				and br.position.x >= 0
				and br.end.x <= g.size.x
			),
			[br, g.add_button.get_global_rect(), g.size]
		)
		if i == f.list.size() - 1:
			await shot("ipad_bar")
	g.select(null)
	f.index = 1
	f.arrange()
	await wait(4)
	f.upright = false
	f.arrange()
	await wait(4)
	var c: Node3D = r.get_node("Crate 3")
	var was := c.position
	await drag(px(at(c)), px(at(c) + Vector2(160, 60)))
	ok("finger drag moves", c.position != was, c.position)
	var e := InputEventMouseButton.new()
	e.position = px(Vector2(500, 700))
	e.button_index = MOUSE_BUTTON_LEFT
	e.alt_pressed = true
	for d in [true, false]:
		e.pressed = d
		w.push_input(e.duplicate(), true)
		await wait(2)
	ok("Alt-click undoes", c.position.is_equal_approx(was))
	var z: float = g.viewport_3d.dist
	e.position = px(Vector2(700, 500))
	e.pressed = true
	w.push_input(e.duplicate(), true)
	await wait(2)
	for i in 8:
		var m := InputEventMouseMotion.new()
		m.position = px(Vector2(700 + i * 15, 500 + i * 8))
		m.alt_pressed = true
		w.push_input(m, true)
		await wait(1)
	e.position = px(Vector2(805, 556))
	e.pressed = false
	w.push_input(e.duplicate(), true)
	await wait(3)
	ok("Alt-drag pinches", g.viewport_3d.dist < z and f.fingers.is_empty(), [z, g.viewport_3d.dist])
	g.viewport_3d.dist = z
	g.viewport_3d.aim()
	g.select(c)
	await wait(3)
	var from := c.position
	var hs: Dictionary = g.viewport_3d.handles()
	await shot("ipad_handles")
	mouse(px(hs.slide), true)
	await wait(2)
	for i in range(1, 9):
		var m := InputEventMouseMotion.new()
		m.position = px(hs.slide - Vector2(12 * i, 0))
		m.button_mask = 1
		w.push_input(m, true)
		await wait(1)
	await shot("ipad_slide")
	mouse(px(hs.slide - Vector2(96, 0)), false)
	await wait(3)
	ok(
		"sideways handle",
		(
			c.position.x < from.x - .4
			and is_equal_approx(c.position.y, from.y)
			and is_equal_approx(c.position.z, from.z)
		),
		[from, c.position]
	)
	var yaw0: float = g.viewport_3d.yaw
	g.viewport_3d.yaw = PI / 2
	g.viewport_3d.aim()
	ok("sideways follows the view", g.viewport_3d.side_axis() == Vector3.BACK)
	g.viewport_3d.yaw = yaw0
	g.viewport_3d.aim()
	await tap(g.undo_button)
	ok("undo button", c.position.is_equal_approx(from) and g.redo_button.visible, c.position)
	await shot("ipad_undo")
	e.position = px(Vector2(500, 700))
	e.shift_pressed = true
	for d in [true, false]:
		e.pressed = d
		w.push_input(e.duplicate(), true)
		await wait(2)
	e.shift_pressed = false
	ok(
		"Alt-Shift-click redoes",
		not c.position.is_equal_approx(from),
		[
			f.third,
			f.began,
			g.toast_panel.get_child(0).get_child(0).text,
			g.viewport_3d.pts,
			c.position
		]
	)
	await tap(g.undo_button)
	ok("undone again", c.position.is_equal_approx(from))
	g.select(null)
	await tap(g.side_tab)
	await g.get_tree().create_timer(.4).timeout
	ok("nodes slide out", g.side_open and g.side_offset == 1.0 and not g.settings.visible)
	for want in ["Player", "Sky", "Slime", "Slime"]:
		# tapping it again brings settings back
		if want == "Slime" and g.sel == r.get_node("Slime"):
			g.settings.closed.emit()
			await wait(2)
		var it: TreeItem = g.tree.get_root().get_first_child()
		while it.get_text(0) != want:
			it = it.get_next()
		g.tree.scroll_to_item(it, true)
		await wait(3)
		var y0: float = g.tree.get_scroll().y
		await click(px(g.tree.global_position + g.tree.get_item_area_rect(it, 0).get_center()))
		await wait(4)
		ok(
			"tapping %s picks it, without opening settings" % want,
			g.sel == r.get_node(want) and not g.settings.visible,
			g.sel
		)
		ok("list stays put", absf(g.tree.get_scroll().y - y0) < 2, [y0, g.tree.get_scroll().y])
	await shot("ipad_nodes")
	var held: Node = g.sel
	g.settings.closed.emit()
	await wait(2)
	var mid := px(g.tree.global_position + g.tree.size / 2)
	await drag(mid, mid - Vector2(0, 90))
	await wait(3)
	ok("scrolling the list picks nothing", g.sel == held and not g.settings.visible)
	await tap(g.side_tab)
	await g.get_tree().create_timer(.4).timeout
	ok("nodes tuck away", not g.side.visible)
	await shot("ipad_tucked")
	await wait(2)
	g.select(null)
	mouse(px(Vector2(1000, 650)), true, MOUSE_BUTTON_RIGHT)
	await g.get_tree().create_timer(.7).timeout
	ok("right button does nothing", f.fingers.is_empty() and not g.sheet.visible)
	mouse(px(Vector2(1000, 650)), false, MOUSE_BUTTON_RIGHT)
	mouse(px(Vector2(1000, 650)), true)
	await g.get_tree().create_timer(.7).timeout
	mouse(px(Vector2(1000, 650)), false)
	await wait(3)
	ok("holding left opens Add", g.sheet.visible)
	await shot("ipad_add")
	g.sheet.hide()
	await click(px(at(c)))
	await tap(find("Settings", g.bar))
	await wait(10)
	var name_box: LineEdit = g.settings.find_children("*", "LineEdit", true, false)[0]
	await tap(name_box)
	await g.get_tree().create_timer(.4).timeout
	ok("text field opens keyboard", f.keyboard.visible and UI_height() > 100, UI_height())
	await shot("ipad_keyboard_field")
	name_box.select_all()
	for k in ["B", "o", "x"]:
		await tap(find(k if k != "B" else "b", f.keyboard))
	await tap(find("return", f.keyboard))
	await wait(4)
	ok("typed new name", c.name == "box", c.name)
	await g.get_tree().create_timer(.4).timeout
	ok("keyboard closes", not f.keyboard.visible)
	g.undo()
	g.settings.closed.emit()
	g.select(r.get_node("Player"))
	await wait(4)
	await tap(find("Script", g.bar))
	await wait(8)
	var ed: CodeEdit = g.code.code
	var before := ed.text
	await click(px(ed.global_position + Vector2(330, 95)))
	await g.get_tree().create_timer(.4).timeout
	ok("script focus mode", g.code.typing and f.keyboard.visible and not g.code.bar.visible)
	ok(
		"keyboard does not cover tools",
		g.code.keys.get_global_rect().end.y <= g.size.y - UI_height() + 1
	)
	await shot("ipad_script")
	var blank := Array(before.split("\n")).find("")
	ed.set_caret_line(blank)
	ed.set_caret_column(0)
	await tap(find("func", g.code.keys))
	await tap(find("a", f.keyboard))
	await tap(find("space", f.keyboard))
	await tap(find("delete", f.keyboard))
	ok("keyboard types code", ed.get_line(blank) == "func a", ed.get_line(blank))
	ed.text = before
	g.code.dirty = false
	await tap(find("hide", f.keyboard))
	await g.get_tree().create_timer(.4).timeout
	ok("tools return", g.code.bar.visible and not f.keyboard.visible)
	await shot("ipad_script_after")
	g.code.leave()
	g.select(null)
	await run_game(true)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func game() -> Dictionary:
	await g.get_tree().create_timer(.4).timeout
	DirAccess.remove_absolute(OUT + "game.json")
	g.live.send("report", [])
	for i in 40:
		await g.get_tree().create_timer(.05).timeout
		if FileAccess.file_exists(OUT + "game.json"):
			return JSON.parse_string(FileAccess.get_file_as_string(OUT + "game.json"))
	return {}


# what is really on the monitor, game window included
func snap(name: String) -> void:
	RenderingServer.force_draw()
	var im := DisplayServer.screen_get_image_rect(Rect2i(w.position, w.size))
	if im:
		im.save_png(OUT + name + ".png")


func hit_b(c: Control) -> void:
	if g.frame:
		await tap(c)
	else:
		await press(c)


func run_game(ipad: bool) -> void:
	var r: Node = g.root()
	var c: Node3D = r.get_node("Crate 3")
	g.select(null)
	DirAccess.remove_absolute(OUT + "game.json")
	await hit_b(g.play_button)
	for i in 24:
		if g.live.linked:
			break
		await g.get_tree().create_timer(.5).timeout
	var s := await game()
	s = await game()
	if s.is_empty():
		ok("game starts", false)
		return
	# an iPhone's island shows through too
	var own := 1 if g.frame and g.frame.island().size.x > 0 else 0
	var box := Rect2i(Vector2i(g.game_box.global_position) + w.position, g.game_box.size)
	ok(
		"game is embedded in place",
		s.embedded and Rect2i(s.rect[0], s.rect[1], s.rect[2], s.rect[3]) == box,
		[s.rect, box]
	)
	ok("touch in game", s.touch == ipad)
	snap("game_playing")
	# already embedded; back to a mode where simulated hovering counts
	w.gui_embed_subwindows = true
	ok("button says Stop", g.play_button.text == "Stop")
	await hit_b(g.pill)
	s = await game()
	ok("openings for buttons", s.holes == 3 + own, s.holes)
	snap("game_menu")
	await hit_b(find("3D level", g.tray))
	s = await game()
	var slime: String = s.slime
	s = await game()
	ok(
		"3D pauses the game",
		not g.in_game and g.viewport_3d.visible and s.slime == slime and slime != "",
		[slime, s.slime]
	)
	snap("game_3d")
	var was := c.position
	g.select(c)
	await wait(3)
	var a := px(at(c)) if ipad else at(c)
	mouse(a, true)
	for i in range(1, 9):
		var m := InputEventMouseMotion.new()
		m.position = a + Vector2(14 * i, 4 * i)
		m.button_mask = 1
		w.push_input(m, true)
		await wait(1)
	s = await game()
	ok(
		"game follows while dragging",
		c.position != was and near(s.crate, c.position),
		[s.crate, c.position]
	)
	mouse(a + Vector2(112, 32), false)
	await wait(5)
	await hit_b(g.undo_button)
	s = await game()
	ok("undo reaches game", near(s.crate, was), s.crate)
	g.select(c)
	g.copy()
	await wait(3)
	s = await game()
	var twin := String(g.sel.name)
	ok("added object appears in game", twin in s.names, twin)
	g.remove()
	s = await game()
	ok("deleted object leaves game", not twin in s.names)
	g.undo()
	s = await game()
	ok("undo brings it back in game", twin in s.names)
	g.undo()
	var mesh: MeshInstance3D = c.get_node("Main")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("3366ff")
	g.set_prop("Color", mesh, {"surface_material_override/0": mat})
	s = await game()
	ok("color reaches game", s.color == "3366ff", s.color)
	g.undo()
	g.set_prop("Speed", r.get_node("Player"), {"speed": 8.0})
	s = await game()
	ok("script value reaches game", s.speed == 8.0, s.speed)
	g.undo()
	g.open_script("res://scripts/player.gd")
	await wait(4)
	g.code.code.text += "\nvar gopad_mark = 7\n"
	g.code.code.text = g.code.code.text.replace("22.0 * delta", "11.0 * delta")
	g.code.dirty = true
	g.code.check()
	g.code.leave()
	s = await game()
	ok("script change keeps game running", s.speed == 5.0 and s.slime == slime, s.slime)
	await hit_b(g.pill)
	await hit_b(find("Game", g.tray))
	s = await game()
	ok("back to the game", g.in_game and s.holes == 2 + own, s.holes)
	ok("game resumes", s.slime != slime, [slime, s.slime])
	snap("game_back")
	if ipad:
		g.frame.index = 5
		g.frame.arrange()
		s = await game()
		s = await game()
		box = Rect2i(Vector2i(g.game_box.global_position) + w.position, g.game_box.size)
		ok(
			"game follows iPad size",
			Rect2i(s.rect[0], s.rect[1], s.rect[2], s.rect[3]) == box,
			[s.rect, box]
		)
		snap("game_mini")
	await hit_b(g.play_button)
	await wait(30)
	ok(
		"stop returns to level",
		(
			not EditorInterface.is_playing_scene()
			and not g.in_game
			and g.undo_card.visible
			and g.play_button.text == "Play"
		)
	)


func near(a: Array, p: Vector3) -> bool:
	return a.size() == 3 and Vector3(a[0], a[1], a[2]).distance_to(p) < .02


func UI_height() -> float:
	return g.frame.keyboard.height


func find_tile(text: String) -> Button:
	for l in g.sheet.find_children("*", "Label", true, false):
		if l.text == text:
			return l.get_parent()
	return null
