@tool
extends Control
## Root of the GoPad interface. Covers Godot's editor and operates on the scene that is open in it.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Ops := preload("res://addons/gopad/file_system/file_operations.gd")
const ProjectStore := preload("res://addons/gopad/project_manager/project_store.gd")
const NodeList := preload("res://addons/gopad/scene/create_node_panel.gd")
const Editors := preload("res://addons/gopad/scene/editors/node_editor_registry.gd")
const PAINT := "res://addons/gopad/modeler/paint/paint_editor.gd"
const CollisionGenerator := preload("res://addons/gopad/scene/editors/collision_generator.gd")
const CollisionBuilder := preload("res://addons/gopad/modeler/collision_builder.gd")
const ObjectLibrary := preload("res://addons/gopad/modeler/object_library.gd")
const UI_ITEMS := [
	["Text", "text", "Label"],
	["Button", "button", "Button"],
	["Panel", "panel", "Panel"],
	["Picture", "image", "TextureRect"],
	["Progress bar", "bar", "ProgressBar"],
	["Slider", "sliders", "HSlider"],
	["Text field", "input", "LineEdit"],
	["Color block", "panel", "ColorRect"]
]

var exporters := preload("res://addons/gopad/export/exporters.gd").new()
var plugin: EditorPlugin
var frame: Control  # Set in iPad Mode.
var viewport_3d: Control
var viewport_2d: Control
var model_viewport: Control  # Reshape: changing one object's shape
var code: Control
var pill: Button
var tray: PanelContainer
var play_button: Button
var add_button: Button
var undo_button: Button
var redo_button: Button
var bar: PanelContainer
var side: PanelContainer
var settings: PanelContainer
var sheet: Control
var toast_panel: PanelContainer
var find_button: PanelContainer  # Shows up when nothing is in sight.
var next_look := 0
var level_view := []  # Where you were looking in the level before ObjectLibrary.
var playing: Control
var back_button: Button
var stage: Control
var hud: Control  # the buttons and panels over the level, clear of a phone's island
var layout := ""  # which arrangement is up: "" for iPads and PCs, "tall" or "wide" for phones
var add_page := []  # What Add last showed, to lay it out again when the phone turns.
var hidden_ui := []
var flat := false
var side_kind := ""
var side_tab: Button  # The button on the left edge.
var side_open := false
var side_offset := 0.0  # 0 hidden, 1 fully out.
var side_move: Tween
var sel: Node
var add_at := Vector2(-1, -1)
var tree: Tree
var toast_time := 0
var was_playing := false
var live := preload("res://addons/gopad/debugger/live_session.gd").new()
var game_box: Control = preload("res://addons/gopad/run/game_embed.gd").new()
var in_game := false  # Looking at the running game, not the level.
var undo_card: Control
var console: PanelContainer = preload("res://addons/gopad/debugger/console.gd").new()
var console_button: Button  # Beside Stop while a game plays; counts its problems.
var sent_shape := []
var own: PanelContainer  # Copy, Lock and Delete, below Play.
var shown_sel: Node  # Last node the list scrolled to.
var last_scene := "?"
var scene_cameras := {}  # Where you were looking in each scene.
var busy_files := false
var empty_label: Label
var files_ui: PanelContainer = preload("res://addons/gopad/file_system/file_browser.gd").new()
var choosing := false  # GoPad just started and no project is picked yet.
const ExportPage := preload("res://addons/gopad/export/export_page.gd")
const ProjectPage := preload("res://addons/gopad/project_manager/project_settings_page.gd")
const TouchControls := preload("res://addons/gopad/scene/touch_controls_factory.gd")
var project_wait := Timer.new()  # Saves the project settings a moment after the last change.
var projects_ui: PanelContainer = (
	preload("res://addons/gopad/project_manager/project_manager.gd").new()
)
var leaving := false
var make_ui: PanelContainer = ObjectLibrary.new()
var editor: Control
var made := ""  # The object being made, while its scene is open.
var made_new := false  # It was never saved by name.
var saved_at := -1  # Where its undo history was when it was last saved.
var made_from := ""  # The scene to go back to.
var noted: Variant = null  # What the project remembers about Make, for the next start.
## Plays the game in GoPad itself, where a second program can't run.
var inside: CanvasLayer = preload("res://addons/gopad/run/in_process_player.gd").new()
const Loading := preload("res://addons/gopad/gui/loading_screen.gd")
## Your object as you last saved it, while GoPad has kept later changes for you.
const BEFORE := "res://.godot/gopad_before.tscn"
signal edited(node: Node, props: Array)


func root() -> Node:
	return EditorInterface.get_edited_scene_root()


func _ready() -> void:
	live.shell = self
	if not frame:
		add_child(game_box)
		game_box.set_anchors_preset(PRESET_FULL_RECT)
	# Godot guesses 1 for an iPhone, which makes everything tiny.
	UI.scale = (
		1.0
		if frame
		else (
			DisplayServer.screen_get_dpi() / 160.0
			if Ops.android
			else (
				DisplayServer.screen_get_scale()
				if Ops.on_device
				else EditorInterface.get_editor_scale()
			)
		)
	)
	UI.cache.clear()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = UI.theme()
	z_index = 50
	stage = Control.new()
	stage.set_anchors_preset(PRESET_FULL_RECT)
	add_child(stage)
	var bg := ColorRect.new()
	bg.color = UI.PANEL
	bg.set_anchors_preset(PRESET_FULL_RECT)
	stage.add_child(bg)
	viewport_3d = preload("res://addons/gopad/scene/scene_viewport_3d.gd").new()
	viewport_2d = preload("res://addons/gopad/scene/scene_viewport_2d.gd").new()
	model_viewport = preload("res://addons/gopad/modeler/model_viewport.gd").new()
	for v in [viewport_3d, viewport_2d, model_viewport]:
		stage.add_child(v)
		if v != model_viewport:
			v.picked.connect(select)
			v.add_wanted.connect(
				func(p):
					add_at = p
					open_add()
			)
		v.committed.connect(commit_shape if v == model_viewport else commit)
		v.undo_wanted.connect(undo)
		v.redo_wanted.connect(redo)
		v.touched.connect(
			func():
				tray.hide()
				toast_panel.hide()
				grab_focus()
		)
	hud = Control.new()
	hud.set_anchors_preset(PRESET_FULL_RECT)
	hud.mouse_filter = MOUSE_FILTER_IGNORE
	stage.add_child(hud)
	model_viewport.hide()
	model_viewport.changed.connect(refresh)
	model_viewport.refused.connect(toast)
	model_viewport.other_wanted.connect(
		func(n):
			select(viewport_3d.top_object(n))
			reshape(n)
	)
	model_viewport.paint_wanted.connect(
		func():
			var n: Node = model_viewport.sel if model_viewport.sel else sel
			end_reshape()
			select(viewport_3d.top_object(n))
			if load(PAINT).can(sel, root()):
				open_editor(PAINT, sel)
	)
	model_viewport.snapped.connect(
		func(on):
			viewport_3d.snap = on
			viewport_2d.snap = on
	)
	focus_mode = FOCUS_ALL
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	build()
	set_flat(false)
	inside.setup(self)
	get_tree().root.add_child.call_deferred(inside, false, Node.INTERNAL_MODE_BACK)
	take_over.call_deferred()


func take_over() -> void:
	# Godot is still putting its own windows in order.
	for i in 30:
		await get_tree().process_frame
		# There every picture of it takes long.
		if i > 5 and Ops.on_device and root() != null:
			break
	cover(true)
	var es := EditorInterface.get_editor_settings()
	if frame:
		frame.start()
	elif es.get_project_metadata("gopad", "was_ipad", false):
		es.set_project_metadata("gopad", "was_ipad", false)
		get_window().mode = Window.MODE_MAXIMIZED
	if root() == null:
		var main: String = ProjectSettings.get_setting("application/run/main_scene", "")
		if main != "":
			EditorInterface.open_scene_from_path(ResourceUID.ensure_path(main))
	var was: Array = es.get_project_metadata("gopad", "making", ["", false, ""])
	on_scene_changed(root())
	noted = was
	pick_up(was)
	ProjectStore.opened()
	# Asked to start here: pick a project first.
	if "--gopad-projects" in OS.get_cmdline_user_args():
		choosing = true
		sheet.color = UI.BACK
		show_sheet(projects_ui)
		projects_ui.home()
	var finish_start := func():
		# On an iPad its loading screen stays until now.
		await get_tree().process_frame
		# Godot only draws when something changed, and in an empty scene nothing does.
		queue_redraw()
		await RenderingServer.frame_post_draw
		OS.set_environment("GOPAD_READY", "1")
		if Ops.on_device:
			keep_picture()
		if "--gopad-autoplay" in OS.get_cmdline_user_args():
			await get_tree().create_timer(15).timeout
			await get_tree().process_frame  # Godot 4.8 can crash if a timer saves.
			play()
	(finish_start).call()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gopad-window="):
			var n := a.get_slice("=", 1).split_floats(",")
			var w := get_window()
			w.mode = Window.MODE_WINDOWED
			w.min_size = Vector2i.ZERO
			w.position = Vector2i(n[0], n[1])
			w.size = Vector2i(n[2], n[3])
		if a == "--gopad-test":
			var which := "gopad"  # "--files" runs tools/test_files.gd, and so on
			for x in OS.get_cmdline_user_args():
				if ResourceLoader.exists("res://tests/test_%s.gd" % x.trim_prefix("--")):
					which = x.trim_prefix("--")
			if "--blocks" in OS.get_cmdline_user_args():
				which = "block_view"
			load("res://tests/test_%s.gd" % which).new().run(self)


func cover(on: bool) -> void:
	if on:
		game_box.take()
		live.shut_scripts(true)
		for c in EditorInterface.get_base_control().get_children():
			if c != self and c != frame and c is Control and c.visible:
				c.hide()
				hidden_ui.append(c)
	else:
		if in_game:
			show_game(false)
		end_reshape()
		close_editor()
		game_box.give_back()
		for c in hidden_ui:
			if is_instance_valid(c):
				c.show()
		hidden_ui.clear()
		settings.give_back()
		settings.full = false
		settings.hide()
	stage.visible = on
	back_button.visible = not on
	mouse_filter = MOUSE_FILTER_STOP if on else MOUSE_FILTER_IGNORE


func close() -> void:
	cover(false)
	inside.queue_free()


func on_scene_changed(r: Node) -> void:
	end_reshape()
	close_editor()
	# Files are moving; one update follows at the end.
	if busy_files:
		return
	sel = null
	viewport_3d.sel = null
	viewport_2d.sel = null
	viewport_3d.set_root(r)
	viewport_2d.set_root(r)
	if r and not choosing:
		TouchControls.renew.call_deferred(self, r)
	var now := r.scene_file_path if r else ""
	# Come back to where you were looking in this scene.
	if now != last_scene:
		scene_cameras[last_scene] = [
			viewport_3d.target, viewport_3d.dist, viewport_3d.yaw, viewport_3d.tilt
		]
		if scene_cameras.has(now):
			var c: Array = scene_cameras[now]
			viewport_3d.target = c[0]
			viewport_3d.dist = c[1]
			viewport_3d.yaw = c[2]
			viewport_3d.tilt = c[3]
		elif last_scene != "?":
			viewport_3d.target = Vector3.ZERO
			viewport_3d.dist = 26 if r and Ops.scene_kind(now)[1] else 14
			viewport_3d.yaw = .5
			viewport_3d.tilt = .5
		viewport_3d.aim()
		last_scene = now
		# One object: start where you can see it.
		if r is Node3D and not Ops.scene_kind(now)[1] and viewport_3d.bad_view(r):
			viewport_3d.find()
		if r:
			var was := in_game
			set_flat(r is CanvasItem)
			if was:
				show_game(true)
	if made != "" and r and now != made:
		made = ""
		forget_before()
	if r is Node3D and now != "" and not is_object(now):
		EditorInterface.get_editor_settings().set_project_metadata("gopad", "level", now)
	refresh()


func build() -> void:
	var on_down := func():
		tray.visible = not tray.visible
		if tray.visible:
			fill_tray()
	pill = UI.button("", "down", on_down)
	pill.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pill.add_theme_font_override("font", UI.font(true))
	hud.add_child(place(card([pill]), PRESET_CENTER_TOP, Vector2(0, 12)))
	var on_play := func():
		if made != "":
			finish_making()
		elif EditorInterface.is_playing_scene():
			EditorInterface.stop_playing_scene()
		else:
			play()
	play_button = UI.button("Play", "play", on_play, "main")
	console_button = UI.button("", "console", open_console, "fill")
	console_button.tooltip_text = "Console"
	console_button.hide()
	hud.add_child(place(card([console_button, play_button]), PRESET_TOP_RIGHT, Vector2(-12, 12)))
	undo_button = UI.button("", "undo", undo)
	undo_button.tooltip_text = "Undo"
	redo_button = UI.button("", "redo", redo)
	redo_button.tooltip_text = "Redo"
	for b in [undo_button, redo_button]:
		b.custom_minimum_size = Vector2(46, 44) * UI.scale
	undo_card = place(card([undo_button, redo_button]), PRESET_TOP_LEFT, Vector2(12, 12))
	hud.add_child(undo_card)
	var on_plus := func():
		add_at = Vector2(-1, -1)
		open_add()
	add_button = UI.button("", "plus", on_plus, "main")
	add_button.custom_minimum_size = Vector2(56, 56) * UI.scale
	hud.add_child(place(card([add_button]), PRESET_BOTTOM_RIGHT, Vector2(-12, -12)))
	bar = place(PanelContainer.new(), PRESET_CENTER_BOTTOM, Vector2(0, -12))
	hud.add_child(bar)
	own = place(PanelContainer.new(), PRESET_TOP_RIGHT, Vector2(-12, 80))
	own.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 18, 6, 6))
	hud.add_child(own)
	own.hide()
	side = PanelContainer.new()
	hud.add_child(side)
	side.hide()
	var on_nodes := func():
		if side_open:
			close_side()
		else:
			open_side("nodes")
	side_tab = UI.button("", "nodes", on_nodes)
	side_tab.tooltip_text = "Nodes"
	hud.add_child(side_tab)
	var edge := UI.box(UI.PANEL, 16, 4, 4)
	edge.corner_radius_top_left = 0
	edge.corner_radius_bottom_left = 0
	for s in ["normal", "hover", "pressed"]:
		side_tab.add_theme_stylebox_override(s, edge)
	side_tab.size = Vector2(46, 76) * UI.scale
	settings = preload("res://addons/gopad/inspector/inspector_panel.gd").new()
	settings.shell = self
	hud.add_child(settings)
	settings.hide()
	settings.closed.connect(
		func():
			settings.hide()
			settings.full = false
			settings.give_back()
			refresh()
	)
	var on_fit := func():
		sight().find()
		find_button.hide()
	find_button = place(
		card([UI.button("Back to the object", "fit", on_fit, "main")]),
		PRESET_CENTER_TOP,
		Vector2(0, 200)
	)
	hud.add_child(find_button)
	find_button.hide()
	tray = place(PanelContainer.new(), PRESET_CENTER_TOP, Vector2(0, 80))
	hud.add_child(tray)
	tray.hide()
	code = preload("res://addons/gopad/script/script_editor.gd").new()
	stage.add_child(code)
	code.hide()
	code.closed.connect(
		func():
			code.hide()
			refresh()
	)
	code.play_wanted.connect(play)
	code.saved.connect(live.script)
	code.pause.shell = self
	code.stops_changed.connect(live.set_stops)
	code.stops_of = func(p): return live.stops().get(p, [])
	console.setup(self)
	stage.add_child(console)
	sheet = ColorRect.new()
	sheet.color = Color(0, 0, 0, .5)
	sheet.set_anchors_preset(PRESET_FULL_RECT)
	stage.add_child(sheet)
	sheet.hide()
	sheet.gui_input.connect(
		func(e):
			if e is InputEventMouseButton and e.pressed and not leaving and not choosing:
				sheet.hide()
	)
	sheet.visibility_changed.connect(
		func():
			if choosing and not sheet.visible:
				choosing = false
				sheet.color = Color(0, 0, 0, .5)
	)
	sheet.visibility_changed.connect(
		func():
			if not sheet.visible:
				clear_sheet()
	)
	edited.connect(
		func(n, props):
			if editor:
				editor.edited(n, props)
	)
	project_wait.one_shot = true
	project_wait.wait_time = .4
	project_wait.timeout.connect(func(): ProjectSettings.save())
	add_child(project_wait)
	files_ui.shell = self
	make_ui.shell = self
	projects_ui.shell = self
	empty_label = UI.label("", 18, UI.SUB)
	empty_label.set_anchors_and_offsets_preset(PRESET_CENTER)
	empty_label.grow_horizontal = GROW_DIRECTION_BOTH
	empty_label.mouse_filter = MOUSE_FILTER_IGNORE
	stage.add_child(empty_label)
	stage.move_child(empty_label, viewport_2d.get_index() + 1)
	playing = ColorRect.new()
	playing.color = UI.BACK
	playing.set_anchors_preset(PRESET_FULL_RECT)
	stage.add_child(playing)
	stage.move_child(playing, viewport_2d.get_index() + 1)
	playing.hide()
	var c := CenterContainer.new()
	c.set_anchors_preset(PRESET_FULL_RECT)
	playing.add_child(c)
	c.add_child(UI.label("Starting your game...", 22, UI.SUB))
	toast_panel = place(card([UI.label("")]), PRESET_CENTER_TOP, Vector2(0, 82))
	toast_panel.mouse_filter = MOUSE_FILTER_IGNORE
	toast_panel.get_child(0).mouse_filter = MOUSE_FILTER_IGNORE
	hud.add_child(toast_panel)
	toast_panel.hide()
	var on_back := func():
		cover(true)
		on_scene_changed(root())
	back_button = UI.button("GoPad Engine", "back", on_back, "main")
	add_child(place(back_button, PRESET_BOTTOM_RIGHT, Vector2(-16, -40)))
	back_button.hide()
	resized.connect(arrange)
	arrange()


func card(kids: Array) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 18, 6, 6))
	p.add_child(UI.row(kids))
	return p


func place(c: Control, preset: int, off: Vector2) -> Control:
	c.set_anchors_preset(preset)
	off *= UI.scale
	c.grow_horizontal = (
		{
			PRESET_CENTER_TOP: GROW_DIRECTION_BOTH,
			PRESET_CENTER_BOTTOM: GROW_DIRECTION_BOTH,
			PRESET_TOP_RIGHT: GROW_DIRECTION_BEGIN,
			PRESET_BOTTOM_RIGHT: GROW_DIRECTION_BEGIN
		}
		. get(preset, GROW_DIRECTION_END)
	)
	c.grow_vertical = (
		GROW_DIRECTION_BEGIN
		if preset in [PRESET_CENTER_BOTTOM, PRESET_BOTTOM_RIGHT, PRESET_BOTTOM_LEFT]
		else GROW_DIRECTION_END
	)
	c.offset_left = off.x
	c.offset_right = off.x
	c.offset_top = off.y
	c.offset_bottom = off.y
	return c


## The screen without a phone's island, in the same points as everything on it.
func area() -> Vector2:
	return Vector2(size.x - (hud.offset_left - hud.offset_right), size.y - hud.offset_top)


## How tall a pop-up page's content may be. gap is what stays free on iPads and PCs, less on a
## phone.
func room_y(gap: float, tight := 84.0) -> float:
	return (
		area().y - maxf(UI.keyboard_height(self), UI.safe_bottom(self)) - tight * UI.scale
		if UI.phone
		else size.y - UI.keyboard_height(self) - gap * UI.scale
	)


## Phones are told apart by the space there is, so an iPhone, a narrow window and iPhone Mode all
## get the same layout.
func shape_now() -> String:
	return "" if minf(size.x, size.y) >= 600 * UI.scale else "wide" if size.x > size.y else "tall"


func look_at_screen() -> void:
	var now := shape_now()
	UI.phone = now != ""
	UI.wide = now == "wide"
	var e := UI.safe_edges(self)
	hud.offset_left = e[0]
	hud.offset_top = e[1]
	hud.offset_right = -e[2]
	if now == layout:
		return
	layout = now
	var tall := now == "tall"
	tray.hide()
	if model_viewport and UI.phone:
		var fit_object := func():
			# turned: show the object whole again
			if model_viewport.visible:
				model_viewport.show_kinds()
				share_top()
				model_viewport.look_at_it()
			elif made != "" and root() is Node3D:
				viewport_3d.find()
		(fit_object).call_deferred()
	for c in [pill.get_parent().get_parent(), undo_card, tray]:
		c.set_anchors_and_offsets_preset(PRESET_TOP_LEFT)
	place(
		pill.get_parent().get_parent(),
		PRESET_TOP_LEFT if tall else PRESET_CENTER_TOP,
		Vector2(12 if tall else 0, 12)
	)
	place(
		undo_card, PRESET_BOTTOM_LEFT if tall else PRESET_TOP_LEFT, Vector2(12, -12 if tall else 12)
	)
	place(tray, PRESET_CENTER_TOP, Vector2(0, 72 if UI.phone else 80))
	pill.clip_text = tall
	pill.text_overrun_behavior = (
		TextServer.OVERRUN_TRIM_ELLIPSIS if tall else TextServer.OVERRUN_NO_TRIMMING
	)
	pill.custom_minimum_size.x = (200 if tall else 46) * UI.scale
	for c in [pill.get_parent().get_parent(), undo_card]:
		c.reset_size()
	var edge := UI.box(UI.PANEL, 16, 4, 4)
	if not UI.wide:
		edge.corner_radius_top_left = 0
		edge.corner_radius_bottom_left = 0
	for s in ["normal", "hover", "pressed"]:
		side_tab.add_theme_stylebox_override(s, edge)
	if code:
		code.fit_bar()
	refresh.call_deferred()
	if sheet.visible and add_page:
		open_add.callv.call_deferred(add_page)


## Making on a phone held sideways: Undo, the drop-down, the switch and Save share one row, so the
## object gets the height.
func share_top() -> void:
	var p: Control = pill.get_parent().get_parent()
	if not UI.wide:
		if model_viewport.kinds:
			model_viewport.kinds.offset_left = 0
			model_viewport.kinds.offset_right = 0
			model_viewport.kinds.reset_size()
		# A shorter name needs less room.
		if layout != "tall":
			place(p, PRESET_CENTER_TOP, Vector2(0, 12))
			p.reset_size()
		return
	var on := made != ""
	place(
		p,
		PRESET_TOP_LEFT if on else PRESET_CENTER_TOP,
		Vector2(undo_card.get_combined_minimum_size().x / UI.scale + 20 if on else 0.0, 12)
	)
	p.reset_size()
	if model_viewport.kinds == null:
		return
	var shift := 0.0
	if on:
		var left := p.get_global_rect().end.x
		var right: float = play_button.get_parent().get_parent().get_global_rect().position.x
		shift = (left + right) / 2 - get_global_rect().get_center().x
	model_viewport.kinds.offset_left = shift
	model_viewport.kinds.offset_right = shift
	model_viewport.kinds.reset_size()


func arrange() -> void:
	if tray == null or sheet == null:
		return
	# The keyboard going away moves things.
	if pressing() and layout == shape_now():
		late.arrange = true
		return
	look_at_screen()
	share_top.call_deferred()
	console.fit()
	var held: float = editor.dock() * UI.scale if editor else 0.0
	var low := maxf(12 * UI.scale, UI.safe_bottom(self)) + held
	for c in (
		[bar, add_button.get_parent().get_parent()] + ([undo_card] if layout == "tall" else [])
	):
		c.offset_bottom = -low
		c.offset_top = -low
	fit_bar()
	place_side(side_offset)
	var m := 12 * UI.scale
	var narrow := size.x < 700 * UI.scale
	var h := minf(size.y - 180 * UI.scale - held, size.y - 92 * UI.scale - UI.keyboard_height(self))
	if UI.phone:
		h = (
			area().y
			- (8 if UI.wide else 150) * UI.scale
			- maxf(UI.safe_bottom(self), UI.keyboard_height(self))
		)
	side.size = Vector2(310 * UI.scale, h)
	place_side(side_offset)
	var w := 360 * UI.scale
	settings.size = Vector2(minf(w, size.x - m * 2), h if not narrow else size.y * .5)
	settings.position = Vector2(
		size.x - settings.size.x - m, 80 * UI.scale if not narrow else size.y * .5 - 84 * UI.scale
	)
	# Settings: a sheet from below, or a panel on the right when the phone lies sideways.
	if UI.phone:
		var all := area()
		var gap := 8 * UI.scale
		var kb := UI.keyboard_height(self)
		var floor_y := all.y - (kb + gap if kb > 0 else maxf(gap, UI.safe_bottom(self)))
		settings.size = (
			Vector2(340 * UI.scale, floor_y - gap)
			if UI.wide
			else Vector2(all.x - gap * 2, minf(all.y * .48, floor_y - 76 * UI.scale))
		)
		settings.position = Vector2(all.x - settings.size.x - gap, floor_y - settings.size.y)
	if own.visible:
		place_own()
	if viewport_2d and not viewport_2d.fitted:
		viewport_2d.fit()
	if sheet and sheet.get_child_count():
		var in_c: Control = sheet.get_child(0)
		in_c.offset_bottom = -UI.keyboard_height(self)
		if UI.phone:
			in_c.offset_bottom = -maxf(UI.keyboard_height(self), UI.safe_bottom(self))
			in_c.offset_left = hud.offset_left
			in_c.offset_top = hud.offset_top
			in_c.offset_right = hud.offset_right
		for c in sheet.get_child(0).get_children():
			if c.has_method("fit"):
				c.fit()


func toast(t: String) -> void:
	# Clear of the switch in ObjectLibrary.
	var low := (
		(142 if model_viewport.visible and (made != "" or layout == "tall") else 82) * UI.scale
	)
	toast_panel.offset_bottom += low - toast_panel.offset_top
	toast_panel.offset_top = low
	var l: Label = toast_panel.get_child(0).get_child(0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.custom_minimum_size.x = 0
	l.text = t
	# Its height follows from its width.
	if UI.phone and l.get_combined_minimum_size().x > area().x - 40 * UI.scale:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = area().x - 40 * UI.scale
		l.size = Vector2(area().x - 40 * UI.scale, 0)
		l.get_line_count()
		l.update_minimum_size()
	toast_panel.reset_size()
	toast_panel.show()
	toast_time = Time.get_ticks_msec() + 1700


func _exit_tree() -> void:
	if is_instance_valid(godot_bar):
		godot_bar.modulate.a = 1


func sight() -> Control:
	return model_viewport if model_viewport.visible else viewport_3d


func _process(_d: float) -> void:
	mirror()
	if not late.is_empty() and not pressing():
		catch_up()
	if find_button and Time.get_ticks_msec() > next_look:
		next_look = Time.get_ticks_msec() + 300
		var lost: bool = (
			sight().is_visible_in_tree()
			and not in_game
			and not code.visible
			and sight().one.is_empty()
			and sight().multi.is_empty()
			and sight().lost()
		)
		if lost != find_button.visible:
			find_button.visible = lost
			find_button.get_child(0).get_child(0).text = (
				"Back to the object"
				if made != "" or model_viewport.visible
				else "Back to the level"
			)
	if toast_panel and toast_panel.visible and Time.get_ticks_msec() > toast_time:
		toast_panel.hide()
	if undo_button and root():
		var h := hist()  # Redo only shows when there is something to redo.
		undo_button.modulate.a = 1.0 if h and h.has_undo() else .35
		if redo_button.visible != (h and h.has_redo()):
			redo_button.visible = not redo_button.visible
			redo_button.get_parent().get_parent().reset_size()
			share_top.call_deferred()
	var p := EditorInterface.is_playing_scene()
	if p != was_playing:
		was_playing = p
		look_play()
		fit_play.call_deferred()
		if not p:
			live.finish()
			game_box.after_play()
		show_game(p)
	if p and in_game:
		send_shape()
	if (
		p
		and not model_viewport.visible
		and view().one.get("kind") == "edit"
		and is_instance_valid(sel)
	):
		live.follow(sel)


func show_game(on: bool) -> void:
	# It waits at a line: show that.
	if on and live.stuck:
		live.tell(live.steps)
		return
	in_game = on
	live.hold(not on)
	playing.visible = on
	game_box.visible = on
	tray.hide()
	toast_panel.hide()
	if on:
		end_reshape()
		close_editor()
		code.hide()
		sheet.hide()
		close_side()
		if settings.visible:
			settings.closed.emit()
	for c in [undo_card, add_button.get_parent().get_parent(), side_tab]:
		c.visible = not on
	refresh()
	if not on and EditorInterface.is_playing_scene():
		toast("Game paused")


func go_on() -> void:
	sheet.hide()
	code.unmark()
	live.go_on()
	show_game(true)


func after_inside() -> void:
	look_play()
	on_scene_changed(root())
	refresh()


func open_console() -> void:
	tray.hide()
	console.visible = not console.visible


func show_trouble() -> void:
	console_button.text = str(mini(console.trouble, 99)) if console.trouble else ""
	console_button.icon_alignment = (
		HORIZONTAL_ALIGNMENT_LEFT if console.trouble else HORIZONTAL_ALIGNMENT_CENTER
	)
	UI.style(console_button, "on" if console.trouble else "fill")
	fit_play.call_deferred()


func fit_play() -> void:
	var on := EditorInterface.is_playing_scene()
	console_button.visible = on and made == ""
	pill.custom_minimum_size.x = ((130 if on else 200) if layout == "tall" else 46) * UI.scale
	for c in [play_button, pill]:
		c.get_parent().get_parent().reset_size()
	share_top()


func go_to_line(f: String, line: int) -> void:
	if not FileAccess.file_exists(f):
		return
	if inside.on:
		await inside.stop()
	if in_game:
		show_game(false)
	console.hide()
	open_script(f)
	code.show_line(line - 1)


## Tell the game where GoPad's own buttons are, so it leaves openings for them.
func send_shape() -> void:
	if not live.linked:
		return
	var k: float = frame.k if frame else 1.0
	var spots := []
	for c in [
		pill.get_parent().get_parent(),
		play_button.get_parent().get_parent(),
		tray,
		toast_panel,
		console
	]:
		if c.is_visible_in_tree():
			var r: Rect2 = c.get_global_rect()
			spots.append(
				[
					r.position.x * k,
					r.position.y * k,
					r.size.x * k,
					r.size.y * k,
					(22 if c == tray else 18) * UI.scale * k
				]
			)
	if frame and console.visible and UI.keyboard_height(self) > 0:
		spots.append(
			[
				0.0,
				(size.y - UI.keyboard_height(self)) * k,
				size.x * k,
				UI.keyboard_height(self) * k,
				0.0
			]
		)
	if frame and frame.island().size.x > 0:
		var i: Rect2 = frame.island()
		spots.append(
			[
				i.position.x * k,
				i.position.y * k,
				i.size.x * k,
				i.size.y * k,
				minf(i.size.x, i.size.y) / 2 * k
			]
		)
	var now := [frame.list[frame.index].corner * k if frame else 0.0, spots]
	if now != sent_shape:
		sent_shape = now
		live.send("shape", now)


func fill_tray() -> void:
	toast_panel.hide()
	for c in tray.get_children():
		tray.remove_child(c)
		c.queue_free()
	var making := made != ""
	var a := UI.button(
		"3D level",
		"cube",
		leave_making.bind(to_level),
		"fill" if flat or making or (root() and is_object(root().scene_file_path)) else "on"
	)
	var b := UI.button(
		"2D",
		"screen",
		leave_making.bind(set_flat.bind(true)),
		"on" if flat and not making else "fill"
	)
	var m := UI.button(
		"Make",
		"shape",
		use_tool.bind("Make", leave_making.bind(open_make)),
		"on" if making else "fill"
	)
	m.tooltip_text = "Make a 3D object"
	var tabs := [a, b, m]
	if EditorInterface.is_playing_scene():
		tabs.push_front(
			UI.button("Game", "play", show_game.bind(true), "on" if in_game else "fill")
		)
		if in_game:
			UI.style(a, "fill")
			UI.style(b, "fill")
			UI.style(m, "fill")
	for x in tabs:
		x.size_flags_horizontal = SIZE_EXPAND_FILL
		# Four with pictures are too wide.
		if UI.phone and tabs.size() > 3:
			x.icon = null
	var g := GridContainer.new()
	g.columns = 3 if layout == "tall" else 6
	for t in [
		["Scenes", "scene", open_scenes],
		["New scene", "plus", open_files.bind(true)],
		["Files", "folder", open_files],
		["Scripts", "code", open_side.bind("scripts")],
		["Console", "console", open_console],
		["Save", "save", save_now]
	]:
		var tile := UI.button(t[0], t[1], use_tool.bind(t[0], t[2]), "tile")
		tile.size_flags_horizontal = SIZE_EXPAND_FILL
		g.add_child(tile)
	var sn := CheckButton.new()
	sn.text = "Snap to grid"
	sn.button_pressed = viewport_3d.snap
	sn.focus_mode = FOCUS_NONE
	sn.custom_minimum_size.y = 46 * UI.scale
	sn.toggled.connect(
		func(on):
			viewport_3d.snap = on
			viewport_2d.snap = on
	)
	var home := UI.button("Projects", "back", use_tool.bind("Projects", open_projects))
	var name_l := UI.label(
		ProjectSettings.get_setting("application/config/name", "") + "  ", 15, UI.SUB
	)
	name_l.size_flags_horizontal = SIZE_EXPAND_FILL
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sn.size_flags_horizontal = SIZE_EXPAND_FILL
	var set_b := UI.button(
		"Project settings",
		"sliders",
		use_tool.bind("Project settings", ProjectPage.open.bind(self)),
		"fill"
	)
	set_b.size_flags_horizontal = SIZE_EXPAND_FILL
	set_b.custom_minimum_size.y = 46 * UI.scale
	var out_b := UI.button(
		"Export", "export", use_tool.bind("Export", ExportPage.open.bind(self)), "fill"
	)
	out_b.custom_minimum_size.y = 46 * UI.scale
	var turns := UI.row([UI.label("  Game", 15, UI.SUB)])
	var now := game_turn()
	for t in [
		["Sideways", DisplayServer.SCREEN_SENSOR_LANDSCAPE],
		["Upright", DisplayServer.SCREEN_PORTRAIT],
		["Both", DisplayServer.SCREEN_SENSOR]
	]:
		var turn_b := UI.button(t[0], "", turn_game.bind(t[1]), "on" if now == t[1] else "fill")
		turn_b.size_flags_horizontal = SIZE_EXPAND_FILL
		turn_b.tooltip_text = "How a phone is held for this game"
		turns.add_child(turn_b)
	var rows := [UI.row([home, name_l]), UI.row(tabs), g, turns]
	# A phone held sideways has no height to spare, and upright no width.
	rows.append_array(
		[UI.row([sn]), UI.row([set_b, out_b])] if layout == "tall" else [UI.row([sn, set_b, out_b])]
	)
	tray.add_child(UI.row(rows, true))
	tray.reset_size()


## How a phone or tablet is held for the game.
func game_turn() -> int:
	var way: int = ProjectSettings.get_setting("display/window/handheld/orientation", 0)
	return (
		DisplayServer.SCREEN_PORTRAIT
		if way in [1, 3, 5]
		else DisplayServer.SCREEN_SENSOR if way == 6 else DisplayServer.SCREEN_SENSOR_LANDSCAPE
	)


func turn_game(way: int) -> void:
	ProjectSettings.set_setting("display/window/handheld/orientation", way)
	var w := "display/window/size/viewport_width"
	var h := "display/window/size/viewport_height"
	var a: int = ProjectSettings.get_setting(w, 1152)
	var b: int = ProjectSettings.get_setting(h, 648)
	# The game's screen turns along.
	if way != DisplayServer.SCREEN_SENSOR and (a < b) != (way == DisplayServer.SCREEN_PORTRAIT):
		ProjectSettings.set_setting(w, b)
		ProjectSettings.set_setting(h, a)
	ProjectSettings.save()
	fill_tray()
	if flat:
		viewport_2d.fit()
	viewport_2d.overlay.queue_redraw()


func use_tool(name: String, what: Callable) -> void:
	if in_game and not name in ["Save", "Console"]:
		show_game(false)
	what.call()


func set_flat(on: bool) -> void:
	if in_game:
		show_game(false)
	end_reshape()
	if editor and not editor.both_views():
		close_editor()
	flat = on
	viewport_3d.visible = not on
	viewport_2d.visible = on
	if on:
		viewport_2d.set_root(root())
		viewport_2d.fit()
		viewport_2d.fitted = true
	if sel and ((on and not sel is CanvasItem) or (not on and not sel is Node3D)):
		select(null)
	if tray.visible:
		fill_tray()
	refresh()


func view() -> Control:
	return viewport_2d if flat else viewport_3d


func reshape(what: Node = null) -> void:
	model_viewport.making = made != ""
	var why: String = model_viewport.start(
		what if what else sel, model_viewport if model_viewport.visible else viewport_3d
	)
	if why != "":
		toast(why)
		return
	close_editor()
	if settings.visible:
		settings.closed.emit()
	close_side()
	tray.hide()
	own.hide()
	show_reshape(true)


func end_reshape() -> void:
	if model_viewport.visible:
		# Keep looking from the same side.
		if (
			made != ""
			or (
				is_instance_valid(model_viewport.object)
				and model_viewport.object.is_inside_tree()
				and viewport_3d.bad_view(model_viewport.object)
			)
		):
			viewport_3d.yaw = model_viewport.yaw
			viewport_3d.tilt = model_viewport.tilt
			viewport_3d.target = model_viewport.target
			viewport_3d.dist = model_viewport.dist
			viewport_3d.aim()
		model_viewport.stop()
		show_reshape(false)


## A new shape and the collision that goes with it are one step in the history.
func commit_shape(what: String, n: Node, before: Dictionary) -> void:
	live.sync.call_deferred()
	if n.mesh == before.mesh:
		return
	ur().create_action(what, UndoRedo.MERGE_DISABLE, root())
	for k in before:
		ur().add_do_property(n, k, n.get(k))
		ur().add_undo_property(n, k, before[k])
	# The kind the person picked.
	var fit: Dictionary = (
		CollisionBuilder.again(model_viewport.collider, model_viewport.solids)
		if is_instance_valid(model_viewport.collider) and n in model_viewport.solids
		else {}
	)
	for k in fit:
		ur().add_do_property(model_viewport.collider, k, fit[k])
		ur().add_undo_property(model_viewport.collider, k, model_viewport.collider.get(k))
		model_viewport.collider.set(k, fit[k])
	var hard: Shape3D = (
		model_viewport.new_solid()
		if (
			fit.is_empty()
			and not (
				is_instance_valid(model_viewport.collider)
				and model_viewport.collider.has_meta(CollisionBuilder.KIND)
			)
		)
		else null
	)
	if hard:
		ur().add_do_property(model_viewport.collider, "shape", hard)
		ur().add_undo_property(model_viewport.collider, "shape", model_viewport.collider.shape)
		model_viewport.collider.shape = hard
	ur().commit_action(false)
	refresh()


func show_reshape(on: bool) -> void:
	model_viewport.visible = on
	viewport_3d.visible = not on and not flat
	# Making is all about shapes, so adding more stays at hand.
	for c in [pill.get_parent().get_parent(), add_button.get_parent().get_parent()]:
		c.visible = not on or made != ""
	side_tab.visible = not on
	refresh()


func open_editor(path: String, n: Node) -> void:
	close_editor()
	end_reshape()
	tray.hide()
	if settings.visible:
		settings.closed.emit()
	var e: Control = load(path).new()
	e.shell = self
	e.node = n
	e.set_anchors_preset(PRESET_FULL_RECT)
	e.mouse_filter = MOUSE_FILTER_IGNORE
	hud.add_child(e)
	hud.move_child(e, bar.get_index())
	var why: String = e.start()
	if why != "":
		e.queue_free()
		toast(why)
		return
	close_side()
	editor = e
	viewport_3d.guest = e
	viewport_2d.guest = e
	arrange()
	refresh()


func close_editor() -> void:
	if editor == null:
		return
	var e := editor
	editor = null
	viewport_3d.guest = null
	viewport_2d.guest = null
	e.stop()
	hud.remove_child(e)
	e.queue_free()
	arrange()
	refresh()


func open_make() -> void:
	show_sheet(make_ui)
	make_ui.home()


func start_making(shape: String) -> void:
	save()
	var f: String = ObjectLibrary.create(shape)
	if f == "":
		toast("Couldn't make it")
	else:
		edit_made(f, true)


## GoPad was closed while making something: go on with it.
func pick_up(was: Array) -> void:
	if was[0] == "" or not FileAccess.file_exists(was[0]):
		forget_before()
		note_making()
		return
	edit_made(was[0], was[1])
	made_from = was[2]
	level_view = []
	note_making()


func note_making() -> void:
	var now := [made, made_new, made_from]
	if noted == null or noted == now:
		return
	noted = now
	EditorInterface.get_editor_settings().set_project_metadata("gopad", "making", now)


func is_object(f: String) -> bool:
	return f.begins_with(ObjectLibrary.DIR + "/") and f != Ops.main_scene()


## The level you were in last, or the one the game starts with.
func level_file() -> String:
	var f: String = EditorInterface.get_editor_settings().get_project_metadata("gopad", "level", "")
	if f == "" or not FileAccess.file_exists(f) or is_object(f):
		f = Ops.main_scene()
	return f if f != "" and FileAccess.file_exists(f) else ""


func to_level() -> void:
	set_flat(false)
	if root() == null or not is_object(root().scene_file_path):
		return
	var f := level_file()
	tray.hide()
	if f == "":
		toast("There is no level yet. Tap New scene to make one")
	else:
		open_scene(f)


func edit_made(f: String, fresh := false) -> void:
	if made == "":
		made_from = (
			root().scene_file_path
			if root() and not is_object(root().scene_file_path)
			else level_file()
		)
		level_view = [viewport_3d.yaw, viewport_3d.tilt, viewport_3d.target, viewport_3d.dist]
	sheet.hide()
	save()
	made = f
	made_new = fresh
	if root() and root().scene_file_path == f:
		on_scene_changed(root())
	else:
		go_into(f)
	for i in 3:
		await get_tree().process_frame
	if made != f or root() == null or root().scene_file_path != f:
		return
	saved_at = hist().get_version()
	var parts := root().find_children("*", "MeshInstance3D", true, false)
	if parts.is_empty():
		return
	viewport_3d.focus_on(root())  # Straight to shaping it.
	select(viewport_3d.top_object(parts[0]))
	reshape(root() if parts.size() > 1 else null)


func finish_making() -> void:
	tray.hide()
	end_reshape()
	close_editor()
	show_sheet(make_ui)
	make_ui.save_page(back_to_level)


func leave_making(then: Callable) -> void:
	if made == "":
		then.call()
		return
	tray.hide()
	end_reshape()
	close_editor()
	var go := func():
		await back_to_level()
		then.call()
	if unsaved():
		show_sheet(make_ui)
		make_ui.leave_page(go)
	else:
		go.call()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and Ops.on_device:
		keep_all()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


## Android's Back closes what is on top, one thing at a time. With nothing open it does nothing, so
## a stray swipe never closes GoPad.
func go_back() -> void:
	if leaving or stage == null:
		return
	if inside.on:
		if console.visible:
			console.hide()
		else:
			inside.stop()
	elif not stage.visible:
		cover(true)
		on_scene_changed(root())
	elif sheet.visible:
		sheet.visible = choosing
	elif console.visible:
		console.hide()
	elif tray.visible:
		tray.hide()
	elif code.visible:
		code.leave()
	elif settings.visible:
		settings.closed.emit()
	elif editor:
		close_editor()
	elif side_open:
		close_side()
	elif model_viewport.visible and made == "":
		end_reshape()
	elif sel:
		select(null)


## An iPad may close an app in the background without telling it, so everything is saved each time
## you leave.
func keep_all() -> void:
	if stage == null or not stage.visible or leaving:
		return
	down.clear()
	for v in [viewport_3d, viewport_2d, model_viewport]:
		if v.is_visible_in_tree():
			v.let_go()
	if model_viewport.visible:
		model_viewport.keep_color()
	if code.visible:
		code.save()
	# Leave without saving still has to work.
	if made != "" and not made_new and unsaved() and not FileAccess.file_exists(BEFORE):
		DirAccess.copy_absolute(made, BEFORE)
	keeping = true
	save()
	keeping = false


func forget_before() -> void:
	if FileAccess.file_exists(BEFORE):
		DirAccess.remove_absolute(BEFORE)


func unsaved() -> bool:
	return (
		made != ""
		and (
			made_new
			or FileAccess.file_exists(BEFORE)
			or hist() == null
			or hist().get_version() != saved_at
		)
	)


## Undone past the last save: the same number may now stand for something else.
func count_change() -> void:
	if made != "" and hist() and hist().get_version() < saved_at:
		saved_at = -1


func save_now() -> void:
	if made == "":
		save()
		toast("Saved")
		return
	tray.hide()
	end_reshape()
	close_editor()
	# It needs a name first.
	if made_new:
		show_sheet(make_ui)
		make_ui.save_page(
			func():
				sheet.hide()
				refresh()
		)
	else:
		save_made(String(root().name))
		refresh()


## Returns what went wrong, or ""
func save_made(title: String) -> String:
	var r := root()
	var f := made
	if title != String(r.name) or made_new:
		f = ObjectLibrary.DIR.path_join(Ops.clean(title) + ".tscn")
		if f != made and Ops.exists(f):
			return "That name is taken"
	ObjectLibrary.make_solid(r)
	r.name = title.validate_node_name()
	if f == made:
		EditorInterface.save_scene()
	else:
		EditorInterface.save_scene_as(f)
		if made_new:
			DirAccess.remove_absolute(made)
			EditorInterface.get_resource_filesystem().update_file(made)
	forget_before()
	made = f
	made_new = false
	saved_at = hist().get_version()
	toast("%s is in Add > Ready-made" % title)
	return ""


## A new one never had a name, so its file goes too.
func drop_made() -> void:
	var f := made
	var was := made_new
	var before := (
		FileAccess.get_file_as_bytes(BEFORE)
		if FileAccess.file_exists(BEFORE)
		else PackedByteArray()
	)
	EditorInterface.close_scene()
	made = ""
	if was:
		DirAccess.remove_absolute(f)
		EditorInterface.get_resource_filesystem().update_file(f)
	elif before:
		var w := FileAccess.open(f, FileAccess.WRITE)
		w.store_buffer(before)
		w.close()
		forget_before()
		EditorInterface.get_resource_filesystem().update_file(f)
		ResourceLoader.load(f, "", ResourceLoader.CACHE_MODE_REPLACE)


func back_to_level() -> void:
	sheet.hide()
	var f := made
	made = ""
	made_new = false
	busy_files = true
	if level_view:
		viewport_3d.yaw = level_view[0]
		viewport_3d.tilt = level_view[1]
		viewport_3d.target = level_view[2]
		viewport_3d.dist = level_view[3]
		level_view = []
		viewport_3d.aim()
	# Not by its path: Godot keeps the draft's after a new name.
	if f != "" and root() and root().scene_file_path == f:
		EditorInterface.close_scene()
	busy_files = false
	var to := (
		made_from if made_from != "" and FileAccess.file_exists(made_from) else Ops.main_scene()
	)
	if to != "":
		await go_into(to)
	for i in 3:
		await get_tree().process_frame
	on_scene_changed(root())


## Another part, on top of what is there.
func add_shape(shape: String) -> void:
	var n: Node3D = ObjectLibrary.part(shape)
	var half := n.position.y
	if add_at.x >= 0:
		n.position = viewport_3d.ground(add_at)
		n.position.y += half
	else:
		var b: AABB = viewport_3d.bounds(root())
		n.position = (
			Vector3(b.get_center().x, b.end.y + half, b.get_center().z)
			if b.size != Vector3.ZERO
			else n.position
		)
	insert("Add " + shape, n, root(), [])


func look_play() -> void:
	var p := was_playing
	play_button.text = "Save" if made != "" else "Stop" if p else "Play"
	play_button.icon = UI.icon("keep" if made != "" else "stop" if p else "play")
	play_button.get_parent().get_parent().reset_size()


func select(n: Node) -> void:
	if editor and n != editor.node and not editor.stays(n):
		close_editor()
	sel = n
	viewport_3d.sel = n
	viewport_2d.sel = n
	var es := EditorInterface.get_selection()
	es.clear()
	if n:
		es.add_node(n)
	if n == null and settings.visible:
		settings.hide()
		settings.full = false
		settings.give_back()
	refresh()


## Keeps the bar on the screen and off the + button: icons only when it is too wide, and + moves up
## when they would touch.
func fit_bar() -> void:
	var plus: Control = add_button.get_parent().get_parent()
	var room := size.x - 24 * UI.scale
	var w := bar.get_combined_minimum_size().x
	if UI.phone:
		bar.reset_size()
	elif bar.visible and not model_viewport.visible:
		var all := bar.find_children("*", "Button", true, false)
		all.reverse()
		for b: Button in all:
			if w <= room:
				break
			# The bar itself only knows next frame.
			if b.text != "" and b.icon:
				var had := b.get_minimum_size().x
				b.tooltip_text = b.text
				b.text = ""
				w -= had - b.get_minimum_size().x
		bar.reset_size()
	var touching: bool = (
		bar.visible
		and area().x / 2 + w / 2 > area().x - plus.get_combined_minimum_size().x - 24 * UI.scale
	)
	var low: float = (
		-bar.offset_bottom
		+ (bar.get_combined_minimum_size().y + 10 * UI.scale if touching else 0.0)
	)
	plus.offset_bottom = -low
	plus.offset_top = -low
	if layout == "tall":
		undo_card.offset_bottom = -low
		undo_card.offset_top = -low


## A phone's bar: a small word under every picture. It slides when there are more than fit, and Done
## stays put.
func phone_bar(kids: Array) -> Control:
	# Rows of colors above the tools.
	if kids.size() == 1 and kids[0] is BoxContainer and kids[0].vertical:
		var rows: Array = kids[0].get_children()
		for r in rows:
			kids[0].remove_child(r)
		kids[0].queue_free()
		var colors := UI.slide(rows[0])
		for b in rows[0].get_children():
			b.custom_minimum_size = Vector2(44, 40) * UI.scale
			if b.text != "":
				b.text = ""
				b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var under: Array = rows[1].get_children()
		for k in under:
			rows[1].remove_child(k)
		rows[1].queue_free()
		return UI.row([colors, phone_bar(under)], true)
	var title: Label = null
	var tools := HBoxContainer.new()
	var last: Button = null
	tools.add_theme_constant_override("separation", int(2 * UI.scale))
	tools.alignment = BoxContainer.ALIGNMENT_CENTER
	for k in kids:
		if k is Label:
			title = k
			continue
		if k == kids[-1] and model_viewport.visible:
			last = k
			continue
		tools.add_child(UI.small(k))
	var line := UI.row([UI.slide(tools)])
	line.get_child(0).visible = tools.get_child_count() > 0
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	if last:
		UI.small(last).custom_minimum_size.x = 58 * UI.scale
		line.add_child(last)
	if title:
		line.set_meta(
			"title",
			(
				title.get_combined_minimum_size().x
				if UI.wide
				else (
					(
						UI
						. font(true)
						. get_string_size(
							title.text.strip_edges(),
							HORIZONTAL_ALIGNMENT_LEFT,
							-1,
							int(14 * UI.scale)
						)
						. x
					)
					+ 8 * UI.scale
				)
			)
		)
	var out: Control = line
	if title and UI.wide:
		line.add_child(title)
		line.move_child(title, 0)
	elif title:
		title.text = title.text.strip_edges()
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size", int(14 * UI.scale))
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		out = UI.row([title, line], true)
		out.add_theme_constant_override("separation", 0)
	line.set_meta("tools", tools)
	line.ready.connect(func(): fit_phone_bar(line))
	return out


## As wide as its tools, up to the screen.
func fit_phone_bar(line: Control) -> void:
	if not is_instance_valid(line) or not line.is_inside_tree():
		return
	var rest := 0.0
	for c in line.get_children():
		if not c is ScrollContainer:
			rest += c.get_combined_minimum_size().x + 6 * UI.scale
	# All of them side by side if there is room. If not, one is cut in half at the edge, so it shows
	# that there is more.
	var tools: Control = line.get_meta("tools")
	var room := area().x - 40 * UI.scale - rest
	var n := tools.get_child_count()
	var least := 42 * UI.scale
	tools.add_theme_constant_override("separation", 0)
	var each := (
		clampf(room / maxi(n, 1), least, 60 * UI.scale)
		if n * least <= room
		else room / (floorf(room / (50 * UI.scale) - .5) + .5)
	)
	for b in tools.get_children():
		b.custom_minimum_size.x = floorf(each)
	line.custom_minimum_size.x = minf(
		maxf(tools.get_combined_minimum_size().x + rest, line.get_meta("title", 0.0)),
		area().x - 32 * UI.scale
	)
	bar.reset_size()
	fit_bar()


## While a finger is on a button, the page must not change under it, or the tap is lost. It catches
## up when the finger lifts.
var down := {}  # finger -> when it landed
var late := {}  # What waits for it.


func on_finger(e: InputEventScreenTouch) -> void:
	# iOS says again that a finger is down after half a second, which would start every drag anew.
	if e.pressed and e.long_press:
		get_viewport().set_input_as_handled()
		return
	if e.pressed:
		down[e.index] = Time.get_ticks_msec()
	else:
		down.erase(e.index)
		if down.is_empty():
			catch_up.call_deferred()


func pressing() -> bool:
	if (
		down.is_empty()
		or not viewport_3d.pts.is_empty()
		or not viewport_2d.pts.is_empty()
		or not model_viewport.pts.is_empty()
	):
		return false
	var now := Time.get_ticks_msec()  # A lift can get lost.
	return down.values().any(func(t): return now - t < 1500)


func catch_up() -> void:
	var l := late
	late = {}
	if l.has("arrange"):
		arrange()
	if l.has("refresh"):
		refresh()


func refresh() -> void:
	if bar == null:
		return
	if pressing():
		late.refresh = true
		return
	var r := root()
	viewport_3d.preview_light()
	viewport_3d.making = made != ""
	note_making()
	share_top.call_deferred()
	empty_label.text = (
		"No scene open. Tap + to make one."
		if r == null
		else "Nothing here yet. Tap + to add something." if r.get_child_count() == 0 else ""
	)
	empty_label.visible = not in_game
	pill.text = "Make" if made != "" else String(r.name) if r else "No level open"
	look_play()
	if editor:
		editor.refresh()
	for c in bar.get_children():
		bar.remove_child(c)
		c.queue_free()
	if model_viewport.visible:
		bar.show()
		var tools: Array = preload("res://addons/gopad/modeler/model_toolbar.gd").tools(
			model_viewport, end_reshape
		)
		bar.add_child(phone_bar(tools) if UI.phone else UI.row(tools))
		bar.reset_size()
		model_viewport.overlay.queue_redraw()
		fit_bar()
		return
	bar.visible = (
		is_instance_valid(sel)
		and sel.is_inside_tree()
		and r != null
		and not in_game
		and editor == null
	)
	if bar.visible:
		var kids: Array = [UI.label("  " + String(sel.name) + "  ", 16, UI.INK, true)]
		if not viewport_3d.locked(sel):
			for e in Editors.for_node(sel):
				kids.append(UI.button(e[0], e[1], open_editor.bind(e[2], sel)))
			if (
				sel is Node3D
				and sel != r
				and viewport_3d.bounds(sel).size != Vector3.ZERO
				and not (sel is Light3D or sel is Camera3D)
			):
				kids.append(UI.button("Reshape", "shape", reshape))
				if CollisionGenerator.can(sel, r):
					kids.append(
						UI.button(
							"Collision",
							"wrap",
							open_editor.bind(
								"res://addons/gopad/scene/editors/collision_generator.gd", sel
							)
						)
					)
				if ResourceLoader.exists(PAINT) and load(PAINT).can(sel, r):
					kids.append(UI.button("Paint", "brush", open_editor.bind(PAINT, sel)))
			if made == "":
				kids.append(UI.button("Script", "code", edit_script))
		kids.insert(
			1 + (kids.size() - 1) / 2,
			UI.button("Settings", "sliders", open_settings, "on" if settings.visible else "fill")
		)
		bar.add_child(phone_bar(kids) if UI.phone else UI.row(kids))
		bar.reset_size()
		fit_bar()
		if settings.visible and settings.node != sel:
			settings.show_node(sel)
		else:
			settings.refresh()
	# A panel beside the level needs the room of what it would half cover.
	if UI.phone:
		var beside: bool = UI.wide and settings.visible
		pill.get_parent().get_parent().visible = not beside
		if beside or (UI.wide and side_open):
			bar.hide()
	if not bar.visible:
		fit_bar()
	fill_own()
	if side.visible and side_kind == "nodes":
		fill_nodes()
	viewport_3d.overlay.queue_redraw()
	viewport_2d.overlay.queue_redraw()


## What you do to the object as a whole sits below Play, so the bar keeps to what is about its looks
## and behavior.
func fill_own() -> void:
	var r := root()
	own.visible = (
		is_instance_valid(sel)
		and sel.is_inside_tree()
		and r != null
		and sel != r
		and not in_game
		and editor == null
		and not model_viewport.visible
		and not (UI.wide and (settings.visible or side_open))
	)
	for c in own.get_children():
		own.remove_child(c)
		c.queue_free()
	if not own.visible:
		return
	var kids := (
		[UI.button("Unlock", "unlock", lock)]
		if viewport_3d.locked(sel)
		else [
			UI.button("Copy", "copy", copy),
			UI.button("Lock", "lock", lock),
			UI.button("Delete", "trash", remove)
		]
	)
	for b in kids:
		UI.small(b)
		b.custom_minimum_size = Vector2(52, 52) * UI.scale
	own.add_child(UI.row(kids, true))
	own.reset_size()
	place_own()


## Beside Settings where that opens at the right.
func place_own() -> void:
	var x := -(
		settings.size.x + 24 * UI.scale if settings.visible and not UI.phone else 12 * UI.scale
	)
	own.offset_left = x - own.get_combined_minimum_size().x
	own.offset_right = x


func ur() -> EditorUndoRedoManager:
	return plugin.get_undo_redo()


func hist() -> UndoRedo:
	return ur().get_history_undo_redo(ur().get_object_history_id(root())) if root() else null


## The view already changed the node; record how to go back.
func commit(what: String, n: Node, before: Dictionary) -> void:
	live.sync.call_deferred()
	var same := true
	for k in before:
		if n.get(k) != before[k]:
			same = false
	if same:
		return
	edited.emit.call_deferred(n, before.keys())
	ur().create_action(what, UndoRedo.MERGE_DISABLE, root())
	for k in before:
		ur().add_do_property(n, k, n.get(k))
		ur().add_undo_property(n, k, before[k])
	ur().commit_action(false)
	refresh()


func set_prop(what: String, n: Node, vals: Dictionary, merge := false) -> void:
	ur().create_action(what, UndoRedo.MERGE_ENDS if merge else UndoRedo.MERGE_DISABLE, root())
	if vals.has("name"):
		keep_tracks(n, vals.name)
	for k in vals:
		ur().add_do_property(n, k, vals[k])
		ur().add_undo_property(n, k, n.get(k))
	# A shape with fewer parts drops the materials of the others, so Undo has to bring them back.
	if vals.has("mesh") and n is MeshInstance3D and n.mesh:
		for i in n.get_surface_override_material_count():
			ur().add_undo_property(
				n, "surface_material_override/%d" % i, n.get_surface_override_material(i)
			)
	ur().commit_action()
	edited.emit(n, vals.keys())
	if merge:
		viewport_3d.overlay.queue_redraw()
		viewport_2d.overlay.queue_redraw()
	else:
		refresh()


## Animations find things by name, so a new name goes into them too. Part of the same undo step.
func keep_tracks(n: Node, to: String) -> void:
	var was := n.name  # Godot may change a name that is taken.
	n.name = to
	var now := String(n.name)
	n.name = was
	for p: AnimationPlayer in root().find_children("*", "AnimationPlayer", true, false):
		var base := p.get_node_or_null(p.root_node)
		if p.owner != root() or base == null or not base.is_ancestor_of(n):
			continue
		var old := String(base.get_path_to(n))
		for l in p.get_animation_library_list():
			var from := p.get_animation_library(l)
			var lib: AnimationLibrary = from.duplicate()
			var hit := false
			for a in from.get_animation_list():
				var c: Animation = from.get_animation(a).duplicate()
				var fixed := false
				for i in c.get_track_count():
					var t := String(c.track_get_path(i))
					var who := t.get_slice(":", 0)
					if who == old or who.begins_with(old + "/"):
						c.track_set_path(
							i, old.get_base_dir().path_join(now) + t.substr(old.length())
						)
						fixed = true
				if fixed:
					hit = true
					lib.remove_animation(a)
					lib.add_animation(a, c)
			if hit:
				ur().add_do_property(p, "libraries/" + l, lib)
				ur().add_undo_property(p, "libraries/" + l, from)


func undo() -> void:
	if model_viewport.visible:
		model_viewport.keep_color()
	# A line you are still drawing.
	if model_viewport.visible and model_viewport.take_back():
		return
	var h := hist()
	if h and h.has_undo():
		if editor:
			editor.rest()
		toast("Undone")
		h.undo()
		after_history()
	else:
		toast("Nothing to undo")


func redo() -> void:
	if model_viewport.visible:
		model_viewport.keep_color()
	var h := hist()
	if h and h.has_redo():
		if editor:
			editor.rest()
		h.redo()
		toast("Redone")
		after_history()
	else:
		toast("Nothing to redo")


func after_history() -> void:
	# Godot keeps its own count, which going back through the history directly leaves behind.
	EditorInterface.mark_scene_as_unsaved()
	live.sync.call_deferred()
	if model_viewport.visible and not model_viewport.reload():
		end_reshape()
	if not is_instance_valid(sel) or not sel.is_inside_tree():
		select(null)
	else:
		refresh()


func insert(what: String, n: Node, parent: Node, kids: Array) -> void:
	end_reshape()
	ur().create_action(what, UndoRedo.MERGE_DISABLE, root())
	ur().add_do_method(parent, "add_child", n, true)
	ur().add_do_property(n, "owner", root())
	for k in kids:
		ur().add_do_property(k, "owner", root())
	ur().add_do_reference(n)
	ur().add_undo_method(parent, "remove_child", n)
	ur().commit_action()
	jump_to(n)
	clear_tris()


func clear_tris() -> void:
	viewport_3d.tris.clear()


func copy() -> void:
	var n := sel.duplicate()
	var kids := []
	for k in sel.find_children("*", "", true, false):
		if k.owner == root():
			kids.append(n.get_node(sel.get_path_to(k)))
	if n is Node3D:
		n.position.x += maxf(1, snappedf(viewport_3d.bounds(sel).size.x, .5))
	elif n is Control or n is Node2D:
		n.position += Vector2(24, 24)
	insert("Copy " + sel.name, n, sel.get_parent(), kids)


func remove() -> void:
	var n := sel
	var p := n.get_parent()
	var kids := []
	for k in n.find_children("*", "", true, false):
		if k.owner == root():
			kids.append(k)
	var at := n.get_index()
	select(null)
	ur().create_action("Delete " + n.name, UndoRedo.MERGE_DISABLE, root())
	ur().add_do_method(p, "remove_child", n)
	ur().add_undo_method(p, "add_child", n, true)
	ur().add_undo_method(p, "move_child", n, at)
	ur().add_undo_property(n, "owner", root())
	for k in kids:
		ur().add_undo_property(k, "owner", root())
	ur().add_undo_reference(n)
	ur().commit_action()
	refresh()
	toast("Deleted. Undo brings it back")


func lock() -> void:
	ur().create_action("Lock", UndoRedo.MERGE_DISABLE, root())
	if viewport_3d.locked(sel):
		ur().add_do_method(sel, "remove_meta", "_edit_lock_")
		ur().add_undo_method(sel, "set_meta", "_edit_lock_", true)
	else:
		ur().add_do_method(sel, "set_meta", "_edit_lock_", true)
		ur().add_undo_method(sel, "remove_meta", "_edit_lock_")
	ur().commit_action()
	refresh()


func open_settings() -> void:
	tray.hide()
	if sel == null:
		toast("Select something first")
		return
	if settings.visible:
		settings.closed.emit()
		return
	if UI.phone:
		close_side()
	settings.show()
	arrange()
	settings.show_node(sel)
	refresh()
	if UI.phone:
		bring_in()


## Settings covers part of a phone, so slide the object into the part you can still see.
func bring_in() -> void:
	var v := view()
	var p: Vector2
	var top := hud.offset_top + 70 * UI.scale
	var free := (
		Rect2(hud.offset_left, top, settings.position.x, area().y - 90 * UI.scale)
		if UI.wide
		else Rect2(0, top, size.x, settings.position.y - 70 * UI.scale)
	)
	if flat and sel is CanvasItem:
		p = viewport_2d.rect_of(sel).get_center()
	elif (
		not flat
		and sel is Node3D
		and not viewport_3d.cam.is_position_behind(viewport_3d.bounds(sel).get_center())
	):
		p = viewport_3d.cam.unproject_position(viewport_3d.bounds(sel).get_center())
	else:
		return
	if not free.grow(-24 * UI.scale).has_point(p):
		v.pan(free.get_center() - p)


func open_side(kind: String) -> void:
	tray.hide()
	if side_open and side_kind == kind:
		close_side()
		return
	side_kind = kind
	arrange()
	slide_side(true)
	for c in side.get_children():
		side.remove_child(c)
		c.queue_free()
	var tabs := []
	for k in ["nodes", "scripts"]:
		var switch_side := func():
			if side_kind != k:
				open_side(k)
		tabs.append(UI.button(k.capitalize(), "", switch_side, "on" if k == kind else "fill"))
	var top := UI.row(tabs + [UI.gap(), UI.button("", "x", close_side)])
	shown_sel = null
	if kind == "nodes":
		tree = Tree.new()
		tree.columns = 2
		tree.set_column_expand(1, false)
		tree.set_column_custom_minimum_width(1, int(76 * UI.scale))
		tree.size_flags_vertical = SIZE_EXPAND_FILL
		tree.focus_mode = FOCUS_NONE
		tree.gui_input.connect(tap_tree)
		var more := UI.button("Add node", "plus", open_nodes, "fill")
		side.add_child(UI.row([top, tree, more], true))
		fill_nodes()
	else:
		var v := VBoxContainer.new()
		for f in files("res://", "gd"):
			var b := UI.button(
				f.get_file().get_basename().capitalize(), "code", open_script.bind(f)
			)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			v.add_child(b)
		side.add_child(UI.row([top, UI.scroll(v)], true))


## The panel waits off the left edge. Its button rides along and closes it again.
func slide_side(out: bool) -> void:
	side_open = out
	side.show()
	side_tab.icon = UI.icon("back" if out else "nodes")
	if side_move:
		side_move.kill()
	side_move = create_tween()
	(
		side_move
		. tween_method(place_side, side_offset, 1.0 if out else 0.0, .18)
		. set_ease(Tween.EASE_OUT)
		. set_trans(Tween.TRANS_CUBIC)
	)
	if not out:
		side_move.tween_callback(side.hide)
	if UI.wide:
		refresh.call_deferred()


func close_side() -> void:
	if side_open:
		slide_side(false)


func place_side(t: float) -> void:
	side_offset = t
	var m := 12 * UI.scale
	side.position = Vector2(
		lerpf(-side.size.x - m - hud.offset_left, m, t),
		(8 if UI.wide else 72 if UI.phone else 80) * UI.scale
	)
	side_tab.position = Vector2(
		maxf(0, side.position.x + side.size.x),
		minf(area().y * .5, side.position.y + side.size.y * .5) - side_tab.size.y / 2
	)
	# Clear of Undo, which moves up for the editor.
	if layout == "tall" and editor:
		side_tab.position.y = minf(
			side_tab.position.y, area().y + undo_card.offset_top - 160 * UI.scale
		)
	if UI.phone:
		side_tab.visible = not in_game and not model_viewport.visible and not (UI.wide and editor)


## A tap picks a node. Scrolling the list or opening a branch does not.
var press := {}


func tap_tree(e: InputEvent) -> void:
	if not e is InputEventMouseButton or e.button_index != MOUSE_BUTTON_LEFT:
		return
	var i := tree.get_item_at_position(e.position)
	if e.pressed:
		press = {"at": e.position, "item": i, "shut": i.collapsed if i else false}
		return
	if (
		press.is_empty()
		or i == null
		or i != press.item
		or e.position.distance_to(press.at) > 10 * UI.scale
		or i.collapsed != press.shut
	):
		mark_node.call_deferred()
		return
	var n = i.get_metadata(0)
	# Godot's own row buttons check the real mouse, which a finger isn't.
	if tree.get_column_at_position(e.position) != 0:
		match tree.get_button_id_at_position(e.position):
			1:
				open_script.call_deferred(n.get_script().resource_path)
			0:
				set_prop.call_deferred("Show or hide", n, {"visible": not n.visible})
			_:
				mark_node.call_deferred()
		return
	if is_instance_valid(n):
		pick_node.call_deferred(n)


## Godot marks the row a finger lands on. Mark the selected one again, and let the list glide on.
func mark_node() -> void:
	if not is_instance_valid(tree):
		return
	tree.deselect_all()
	var i := tree.get_root()
	while i:
		if is_instance_valid(sel) and i.get_metadata(0) == sel:
			i.select(0)
			return
		i = i.get_next_in_tree()


func pick_node(n: Node) -> void:
	if n != sel:
		jump_to(n)


func files(dir: String, ext: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == ext:
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d in ["addons", "tests", "tools"] and not d.begins_with("."):
			out.append_array(files(dir.path_join(d), ext))
	return out


func jump_to(n: Node) -> void:
	if n is CanvasItem and not flat:
		set_flat(true)
	elif n is Node3D and flat:
		set_flat(false)
	select(n)


func fill_nodes() -> void:
	if not is_instance_valid(tree) or root() == null:
		return
	var y := tree.get_scroll().y
	var closed := {}
	var it := tree.get_root()
	while it:
		closed[it.get_metadata(0)] = it.collapsed
		it = it.get_next_in_tree()
	var fresh := sel != shown_sel
	tree.clear()
	add_item(root(), null, closed)
	shown_sel = sel
	settle_list.call_deferred(y, fresh)


## Keep the list where it was. Only a newly picked node that is out of sight moves it.
func settle_list(y: float, fresh: bool) -> void:
	# The list may only just have got its size.
	if fresh:
		await get_tree().process_frame
	if not is_instance_valid(tree):
		return
	for c in tree.get_children(true):
		if c is VScrollBar:
			c.value = y
	var i := tree.get_selected()
	if i == null or i == tree.get_root() or not fresh:
		return
	# Godot pins the parent row at the top, so the first row's space is covered.
	var r := tree.get_item_area_rect(i)
	if r.position.y < r.size.y or r.end.y > tree.size.y:
		tree.scroll_to_item(i, true)


func add_item(n: Node, parent: TreeItem, closed: Dictionary) -> void:
	var i := tree.create_item(parent)
	i.set_text(0, n.name)
	i.set_metadata(0, n)
	i.set_icon(0, node_icon(n.get_class()))
	var s: Script = n.get_script()
	if s and s.resource_path.get_extension() == "gd" and not "::" in s.resource_path:
		i.add_button(1, UI.icon("code", 18), 1, false, "Open script")
	if "visible" in n and n != root():
		i.add_button(1, UI.icon("eye" if n.visible else "eye_off", 18), 0)
	for c in n.get_children():
		if c.owner == root():
			add_item(c, i, closed)
	var around_new := sel != shown_sel and is_instance_valid(sel) and n.is_ancestor_of(sel)
	i.collapsed = not around_new and closed.get(n, n != root() and not n is CanvasLayer)
	if n == sel:
		i.select(0)


func node_icon(type: String) -> Texture2D:
	var base := EditorInterface.get_base_control()
	return base.get_theme_icon(
		type if base.has_theme_icon(type, "EditorIcons") else "Node", "EditorIcons"
	)


## One project at a time: leave this one first, then pick the next on the Projects screen.
func open_projects() -> void:
	ask_first(
		"Close %s?" % ProjectStore.name_of(ProjectStore.here()),
		"GoPad Engine saves it and goes to your projects.",
		sheet.hide,
		"Save and close",
		leave_project
	)


func leave_project() -> void:
	if made != "":
		leave_making(leave_project)
		return
	if EditorInterface.is_playing_scene():
		EditorInterface.stop_playing_scene()
	keep_all()
	EditorInterface.save_all_scenes()
	keep_picture()
	if not Ops.android:
		choosing = true
		sheet.color = UI.BACK
		show_projects()
		return
	leaving = true  # the app's own first screen shows them all
	DirAccess.remove_absolute(ProjectStore.home().path_join(".gopad_next"))
	var over := Loading.over(self, "Closing")
	await over.seen()
	OS.set_environment("GOPAD_CLOSE", "1")


func show_projects() -> void:
	show_sheet(projects_ui)
	projects_ui.home()


func ask_first(title: String, more: String, no: Callable, yes: String, then: Callable) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 24, 22, 20))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(14 * UI.scale))
	p.add_child(v)
	for l in [UI.label(title, 22, UI.INK, true), UI.label(more, 16, UI.SUB)]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = minf(420 * UI.scale, area().x - 80 * UI.scale)
		v.add_child(l)
	v.add_child(
		UI.row(
			[
				UI.button("Not now", "back", no, "fill"),
				UI.gap(),
				UI.button(yes, "check", then, "main")
			]
		)
	)
	show_sheet(p)


## What the project screen shows for this project.
func keep_picture() -> void:
	if root() == null:
		return
	var im: Image = (
		(viewport_2d if root() is CanvasItem else viewport_3d).port.get_texture().get_image()
	)
	if im and not im.is_empty():
		im.resize(480, int(480.0 * im.get_height() / im.get_width()))
		im.save_png("res://.godot/gopad.png")


## An iPad app can't start itself again, so there the next start opens the other project.
func next_page(d: String) -> void:
	ask_first(
		"Open " + ProjectStore.name_of(d),
		"GoPad Engine has to close first. Tap its icon, and it opens %s." % ProjectStore.name_of(d),
		show_projects,
		"Close GoPad",
		hand_over.bind(d)
	)


## The app closes this Godot. On Android it opens the other project straight away.
func hand_over(d: String) -> void:
	leaving = true
	EditorInterface.save_all_scenes()
	keep_picture()
	if not ProjectStore.write(ProjectStore.home().path_join(".gopad_next"), d.get_file()):
		leaving = false
		toast("Couldn't do that. Is this device full?")
		return
	var over := Loading.over(
		self, "Opening " + ProjectStore.name_of(d) if Ops.android else "Closing"
	)
	await over.seen()
	OS.set_environment("GOPAD_CLOSE", "1")


## Godot opens one project at a time, so another project means starting it again. This one waits
## until the new one is ready.
func open_project(d: String) -> void:
	if leaving:
		return
	if d == ProjectStore.here():
		sheet.hide()
		return
	var why := ProjectStore.trouble(d)
	if why != "":
		toast(why)
		return
	if made != "":
		leave_making(open_project.bind(d))
		return
	if Ops.android:
		hand_over(d)
		return
	if Ops.on_device:
		next_page(d)
		return
	leaving = true
	EditorInterface.stop_playing_scene()
	EditorInterface.save_all_scenes()
	keep_picture()
	show_sheet(UI.label("Opening %s..." % ProjectStore.name_of(d), 24, UI.INK, true))
	sheet.color = UI.BACK
	await get_tree().create_timer(.1).timeout
	var c := ProjectStore.cfg()
	c.set_value("gopad", "last", "")
	c.save(ProjectStore.cfg_path())
	var good := ProjectStore.prepare(d)
	var pid := -1
	if good:
		var args := ["--editor", "--path", d, "--screen", str(get_window().current_screen)]
		if "--gopad-test" in OS.get_cmdline_user_args():
			args.append_array(["--audio-driver", "Dummy"])
		var is_own_arg := func(a):
			return not ["--gopad-window=", "--gopad-ipad", "--gopad-iphone", "--gopad-setup=", "--gopad-screen=", "--gopad-projects"].any(
				func(x): return a.begins_with(x)
			)
		var own := Array(OS.get_cmdline_user_args()).filter(is_own_arg)
		if frame:
			own.append_array(
				[
					"--gopad-iphone" if frame.phones else "--gopad-ipad",
					"--gopad-setup=%d,%d,%d" % [frame.index, frame.scale_pick, int(frame.upright)],
					"--gopad-screen=%d" % frame.screen
				]
			)
		pid = OS.create_process(OS.get_executable_path(), args + ["--"] + own)
	var until := Time.get_ticks_msec() + 180000
	while pid > 0 and OS.is_process_running(pid) and Time.get_ticks_msec() < until:
		await get_tree().create_timer(.3).timeout
		if ProjectStore.cfg().get_value("gopad", "last", "") == d:
			get_tree().quit()
			return
	leaving = false
	sheet.color = UI.BACK if choosing else Color(0, 0, 0, .5)
	ProjectStore.opened()
	show_projects()
	toast("Couldn't open that project")


func open_files(new := false) -> void:
	show_sheet(files_ui)
	if new:
		files_ui.new_page()
	else:
		files_ui.home()


func open_scenes() -> void:
	show_sheet(files_ui)
	files_ui.home_scenes()


func open_scene(f: String) -> void:
	if made != "" and f != made:
		leave_making(open_scene.bind(f))
		return
	sheet.hide()
	save()
	go_into(f)


## Open a level or object. What it needs is read first, off to the side, so a big one shows how far
## along it is instead of freezing.
var opening := ""


func go_into(f: String) -> void:
	if not FileAccess.file_exists(f):
		return
	opening = f
	var from := Time.get_ticks_msec()
	var wait: ColorRect
	var kept: Resource
	var ask := ResourceLoader.load_threaded_request(f)
	while ask == OK:
		var far := []
		var s := ResourceLoader.load_threaded_get_status(f, far)
		if s == ResourceLoader.THREAD_LOAD_LOADED:
			kept = ResourceLoader.load_threaded_get(f)
		if s != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			break
		if wait == null and Time.get_ticks_msec() - from > 60:
			wait = Loading.over(self, "Opening " + Ops.title(f))
		if wait:
			wait.to(far[0])
		if Time.get_ticks_msec() - from < 60:
			OS.delay_msec(1)
		else:
			await get_tree().process_frame
	if wait:
		wait.to(1)
		await wait.seen()
	if opening == f:
		opening = ""
		EditorInterface.open_scene_from_path(f)
	kept = null
	if wait:
		await get_tree().process_frame
		wait.done()


## Godot's own bar, for importing pictures and models, lies hidden under GoPad. Show how far it is
## here.
var godot_bar: Control
var busy: ColorRect
var busy_from := 0
## Saving because you left: nobody is looking, and nothing can be added to GoPad just then.
var keeping := false


func mirror() -> void:
	if godot_bar == null:
		var found := get_tree().root.find_children("*", "ProgressDialog", true, false)
		if found.is_empty():
			return
		else:
			godot_bar = found[0]
	var on := godot_bar.visible and stage.visible
	if on:
		godot_bar.modulate.a = 0
		if busy_from == 0:
			busy_from = Time.get_ticks_msec()
		# One small picture needs no screen.
		if busy == null and not keeping and Time.get_ticks_msec() - busy_from > 200:
			busy = Loading.over(self, "Getting files ready")
		if busy:
			for b: ProgressBar in godot_bar.find_children("*", "ProgressBar", true, false):
				busy.to(b.value / maxf(b.max_value, 1), "")
	elif busy_from > 0:
		godot_bar.modulate.a = 1
		busy_from = 0
		if busy:
			busy.done()
			busy = null


## Do something to files that may close and reopen scenes, then show the result once.
func with_files(what: Callable) -> String:
	if settings.visible:
		settings.closed.emit()
	var was := String(root().name) if root() else ""
	select(null)
	code.dirty = false
	busy_files = true
	var e: String = what.call()
	busy_files = false
	if root() == null and Ops.main_scene() != "" and FileAccess.file_exists(Ops.main_scene()):
		EditorInterface.open_scene_from_path(Ops.main_scene())
	# Same scene at a new address: keep the view.
	if root() and root().name == was:
		last_scene = root().scene_file_path
	on_scene_changed(root())
	return e


func can_place(f: String) -> bool:
	if root() == null or not ResourceLoader.exists(f) or Ops.contains(f, root().scene_file_path):
		return false
	return not flat or not Ops.is_3d(f)


func clear_sheet() -> void:
	for c in sheet.get_children():
		for p in [files_ui, projects_ui, make_ui]:
			if p.get_parent() == c:
				c.remove_child(p)
		sheet.remove_child(c)
		c.queue_free()


func show_sheet(p: Control) -> void:
	tray.hide()
	toast_panel.hide()
	clear_sheet()
	add_page = []
	var c := CenterContainer.new()
	c.set_anchors_preset(PRESET_FULL_RECT)
	c.mouse_filter = MOUSE_FILTER_IGNORE
	sheet.add_child(c)
	c.add_child(p)
	sheet.show()
	arrange()


func open_nodes() -> void:
	add_at = Vector2(-1, -1)
	open_add("nodes", sel if is_instance_valid(sel) else root())


func open_add(tab := "", into: Node = null) -> void:
	if tab == "":
		tab = "shapes" if made != "" else "nodes"
	if root() == null:
		open_files(true)
		return
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 24, 16, 14))
	var g := GridContainer.new()
	g.columns = (
		UI.columns(area().x - 48 * UI.scale, 2, 6)
		if UI.phone
		else clampi(int((size.x - 90 * UI.scale) / (126 * UI.scale)), 2, 5)
	)
	var wide := area().x - 48 * UI.scale if UI.phone else g.columns * 126 * UI.scale + 14 * UI.scale
	var tabs := []
	for t in (
		([["Shapes", "shapes"]] if made != "" else [])
		+ [["Nodes", "nodes"], ["Ready-made", "ready"]]
	):
		tabs.append(UI.button(t[0], "", open_add.bind(t[1], into), "on" if tab == t[1] else "fill"))
	var top := UI.row(
		(
			([] if UI.phone else [UI.label("Add", 22, UI.INK, true), UI.gap()])
			+ tabs
			+ [UI.gap(), UI.button("", "x", sheet.hide)]
		)
	)
	var body: Control
	if tab == "nodes":
		body = NodeList.new()
		body.setup(self, into if into else root())
		body.custom_minimum_size = Vector2(wide, minf(room_y(190), 620 * UI.scale))
		p.set_script(preload("res://addons/gopad/gui/keyboard_aware_sheet.gd"))
		p.body = body
		p.shell = self
	else:
		if tab == "shapes":
			for s in ObjectLibrary.SHAPES:
				g.add_child(tile(s, shape_picture(s), add_shape.bind(s)))
		elif flat:
			for t in UI_ITEMS:
				g.add_child(tile(t[0], UI.icon(t[1], 44), add_ui.bind(t[2], t[0])))
		else:
			for f in files("res://", "tscn"):
				var k := Ops.scene_kind(f)
				if ClassDB.is_parent_class(k[0], "Node3D") and not k[1] and can_place(f):
					g.add_child(
						tile(
							f.get_file().get_basename().capitalize(), picture(f), add_object.bind(f)
						)
					)
		body = UI.scroll(g)
		body.custom_minimum_size = Vector2(
			wide, minf(room_y(190), ceilf(g.get_child_count() / float(g.columns)) * 130 * UI.scale)
		)
	p.add_child(UI.row([top, body], true))
	show_sheet(p)
	add_page = [tab, into]


func tile(text: String, tex: Texture2D, cb: Callable) -> Button:
	var on_tap := func():
		sheet.hide()
		cb.call()
	var b := UI.button("", "", on_tap, "tile")
	b.custom_minimum_size = UI.tile_size() * UI.scale
	b.size_flags_horizontal = SIZE_EXPAND_FILL if UI.phone else SIZE_FILL
	var t := TextureRect.new()
	t.texture = tex
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.set_anchors_preset(PRESET_FULL_RECT)
	t.offset_bottom = -30 * UI.scale
	t.offset_top = 6 * UI.scale
	t.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(t)
	var l := UI.label(text, 14)
	l.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	l.offset_top = -30 * UI.scale
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(l)
	return b


func picture(f: String) -> Texture2D:
	var key := f + str(FileAccess.get_modified_time(f))  # A changed scene gets a new picture.
	return UI.cache[key] if UI.cache.has(key) else picture_of(load(f).instantiate(), key)


func shape_picture(s: String) -> Texture2D:
	return (
		UI.cache["shape " + s]
		if UI.cache.has("shape " + s)
		else picture_of(ObjectLibrary.part(s), "shape " + s)
	)


## Takes n over.
func picture_of(n: Node3D, key: String) -> Texture2D:
	var vp := SubViewport.new()
	vp.size = Vector2(220, 170) * UI.scale
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	vp.add_child(n)
	for x in n.find_children("*", "CanvasLayer", true, false):
		x.hide()
	var c := Camera3D.new()
	c.fov = 30
	c.environment = viewport_3d.studio_air(UI.FIELD)
	c.cull_mask = (1 << 20) - 1
	vp.add_child(c)
	for l in viewport_3d.studio():
		vp.add_child(l)
	var b := AABB()
	var first := true
	# Leave out huge things like the sea.
	for x in n.get_children() if n.get_child_count() else [n]:
		var a: AABB = (
			viewport_3d.bounds(x) if x is Node3D and not (x is Light3D or x is Camera3D) else AABB()
		)
		if a.size != Vector3.ZERO and a.size.length() < 60:
			b = a if first else b.merge(a)
			first = false
	if first:
		b = AABB(-Vector3.ONE, Vector3.ONE * 2)
	c.look_at_from_position(
		b.get_center() + Vector3(.55, .45, 1).normalized() * b.size.length() * 2.05, b.get_center()
	)
	c.current = true
	UI.cache[key] = vp.get_texture()
	return UI.cache[key]


## linked: stays tied to its scene file, so changing that file changes it everywhere.
func add_object(f: String, linked := false) -> void:
	if root() == null:
		return
	var any: Node = load(f).instantiate()
	var kids := []
	if not any is Node3D:
		insert("Add " + any.name, any, root(), [])
		return
	var n: Node3D = any
	if not linked and n.get_script() == null:
		n.scene_file_path = ""
		kids = n.find_children("*", "", true, false)
		for k in kids:
			k.owner = null
	var p: Vector3 = viewport_3d.ground(add_at if add_at.x >= 0 else viewport_3d.size / 2)
	n.position = p.snapped(Vector3(.5, .01, .5)) if viewport_3d.snap else p
	insert("Add " + n.name, n, root(), kids)


func add_ui(type: String, title: String) -> void:
	if root() == null:
		return
	var parent: Node = root()
	if not parent is Control:
		var layers := root().find_children("*", "CanvasLayer", false, false)
		if layers:
			parent = layers[0]
		else:
			parent = CanvasLayer.new()
			parent.name = "Screen"
			insert("Add screen", parent, root(), [])
	var n: Control = ClassDB.instantiate(type)
	n.name = title
	var s: Vector2 = {
		"Label": Vector2(220, 52),
		"Button": Vector2(220, 72),
		"Panel": Vector2(320, 220),
		"TextureRect": Vector2(200, 200),
		"ProgressBar": Vector2(300, 36),
		"HSlider": Vector2(300, 40),
		"LineEdit": Vector2(300, 60),
		"ColorRect": Vector2(200, 200)
	}[type]
	if "text" in n:
		n.text = "Text" if type == "Label" else "Button" if type == "Button" else ""
	if type in ["Label", "Button"]:
		n.add_theme_font_size_override("font_size", 30)
	if n is TextureRect:
		n.texture = NodeList.Start.blank(200)
		n.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if n is ProgressBar:
		n.value = 60
	var at: Vector2 = (
		viewport_2d.xf().affine_inverse() * add_at if add_at.x >= 0 else viewport_2d.screen() / 2
	)
	n.position = (at - s / 2).snapped(Vector2(4, 4))
	n.size = s
	insert("Add " + title, n, parent, [])


func add_node(type: String, parent: Node) -> void:
	if root() == null or not is_instance_valid(parent):
		return
	if parent == root() and UI_ITEMS.any(func(t): return t[2] == type):
		add_ui(type, type)
		return
	var n: Node = NodeList.make(type, parent)
	if n == null:
		toast("Couldn't add " + type)
		return
	if n is Node3D and parent == root():
		var p: Vector3 = viewport_3d.ground(add_at if add_at.x >= 0 else viewport_3d.size / 2)
		n.position = p.snapped(Vector3(.5, .01, .5)) if viewport_3d.snap else p
		n.position += NodeList.Start.lift(n)
	elif n is Node2D and parent == root() and not n is TileMapLayer:
		n.position = (
			(
				viewport_2d.xf().affine_inverse() * add_at
				if add_at.x >= 0
				else viewport_2d.screen() / 2
			)
			. snapped(Vector2(4, 4))
		)
	elif n is Control and not parent is Container:
		if n.size.length() < 8:
			n.size = Vector2(200, 200)
		n.position = viewport_2d.screen() / 2 - n.size / 2 if parent == root() else Vector2.ZERO
	insert("Add " + type, n, parent, NodeList.Start.kids(n))
	toast("%s added to %s" % [n.name, parent.name])


func edit_script() -> void:
	var s: Script = sel.get_script()
	if s and s.resource_path.get_extension() == "gd" and not "::" in s.resource_path:
		open_script(s.resource_path)
		return
	var base := "res://scripts/" + String(sel.name).to_snake_case().validate_filename()
	var f := base + ".gd"
	var i := 2
	while FileAccess.file_exists(f):
		f = base + "_%d.gd" % i
		i += 1
	DirAccess.make_dir_recursive_absolute("res://scripts")
	var w := FileAccess.open(f, FileAccess.WRITE)
	w.store_string(
		"extends %s\n\nfunc _ready():\n\tpass\n\nfunc _process(delta):\n\tpass\n" % sel.get_class()
	)
	w.close()
	EditorInterface.get_resource_filesystem().update_file(f)
	set_prop("Add script", sel, {"script": load(f)})
	open_script(f)


func open_script(f: String) -> void:
	tray.hide()
	close_side()
	toast_panel.hide()
	code.show()
	code.open(f)


func save() -> void:
	# A game waiting at a mistake can keep the level's file locked.
	if live.stuck:
		live.stuck = false
		EditorInterface.stop_playing_scene()
	if root() and root().scene_file_path != "":
		EditorInterface.save_scene()


func play() -> void:
	end_reshape()
	close_editor()
	tray.hide()
	save()
	if EditorInterface.is_playing_scene():
		show_game(true)
		return
	if root() == null and Ops.main_scene() == "":
		toast("Make a scene first")
		return
	# An object on its own is not a game, so then the main scene plays.
	var here := root().scene_file_path if root() else ""
	var this: bool = here != "" and (flat or Ops.scene_kind(here)[1] or Ops.main_scene() == "")
	if Ops.play_inside:
		code.hide()
		sheet.hide()
		close_side()
		inside.start(here if this else Ops.main_scene())
		return
	game_box.before_play()
	live.begin()
	if this:
		EditorInterface.play_current_scene()
	else:
		EditorInterface.play_main_scene()


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		on_finger(e)
		return
	if not stage.visible or not e is InputEventKey or not e.pressed or code.visible:
		return
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit or f is TextEdit:
		return
	if sheet.visible and e.keycode != KEY_ESCAPE:
		return
	var cmd: bool = e.is_command_or_control_pressed()
	if cmd and e.keycode == KEY_Z:
		if e.shift_pressed:
			redo()
		else:
			undo()
	elif cmd and e.keycode == KEY_Y:
		redo()
	elif model_viewport.visible and not cmd:
		# Other keys stop here, or Godot's own Delete would answer.
		if e.keycode == KEY_ESCAPE:
			end_reshape()
		elif (
			e.keycode in [KEY_DELETE, KEY_BACKSPACE]
			and model_viewport.shape
			and model_viewport.picks
		):
			model_viewport.delete()
		elif e.keycode == KEY_F:
			model_viewport.find()
	elif cmd and e.keycode == KEY_S:
		save_now()
	elif cmd and e.keycode == KEY_D and not model_viewport.visible and sel and sel != root():
		copy()
	elif (
		e.keycode in [KEY_DELETE, KEY_BACKSPACE]
		and sel
		and sel != root()
		and not viewport_3d.locked(sel)
	):
		remove()
	elif e.keycode == KEY_F and not flat and root() is Node3D:
		viewport_3d.find()
	elif e.keycode == KEY_ESCAPE:
		if leaving:
			pass
		elif editor:
			close_editor()
		elif sheet.visible:
			sheet.hide()
		elif tray.visible:
			tray.hide()
		else:
			select(null)
	else:
		return
	get_viewport().set_input_as_handled()
