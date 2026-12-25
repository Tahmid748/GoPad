@tool
extends "res://addons/gopad/gui/page.gd"
## Lists every project and creates, imports, duplicates and removes them.

const Archive := preload("res://addons/gopad/export/project_archive.gd")
const Picker := preload("res://addons/gopad/file_system/file_picker.gd")
const Loading := preload("res://addons/gopad/gui/loading_screen.gd")
const ProjectStore := preload("res://addons/gopad/project_manager/project_store.gd")
var big := false  # the list fills the screen, its other pages don't


func wide() -> float:
	return shell.area().x - (16 if UI.phone else 48) * UI.scale if big else super()


func fit() -> void:
	super()
	if big and is_instance_valid(body):
		body.custom_minimum_size.y = (
			shell.room_y(0, 90)
			if UI.phone
			else shell.size.y - 120 * UI.scale - UI.safe_bottom(shell)
		)


func page(
	title: String, back: Callable, tools: Array, content: Control, foot: Control = null
) -> void:
	big = title == "Projects"
	super(title, back, tools, content, foot)
	# The front page carries the name.
	if big:
		var head := get_child(0).get_child(0)
		var name_l: Label = head.get_child(0)
		name_l.text = "GoPad Engine"
		var word := TextureRect.new()
		word.texture = UI.art("name", 27 if UI.phone else 34)
		word.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		# As it is drawn in the logo.
		if word.texture:
			name_l.text = ""
			head.add_child(word)
			head.move_child(word, 0)
		var pic := TextureRect.new()
		pic.texture = UI.logo(44)
		pic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		head.add_child(pic)
		head.move_child(pic, 0)


func columns() -> int:
	return maxi(
		2,
		int(
			(
				(shell.area().x - (36 if UI.phone else 90) * UI.scale)
				/ ((CARD.x + 12 if not UI.phone else 166.0) * UI.scale)
			)
		)
	)


const CARD := Vector2(226, 206)


func card_size() -> Vector2:
	return Vector2(154, 158) if UI.phone else CARD


func home() -> void:
	var g := GridContainer.new()
	g.columns = columns()
	g.set_meta("cell", true)
	for x in ["h_separation", "v_separation"]:
		g.add_theme_constant_override(x, int(12 * UI.scale))
	var fresh := card("New project", "", UI.icon("plus", 54), kinds, true)
	fresh.get_child(0).modulate = UI.ACCENT
	g.add_child(fresh)
	# The templates, one tap away. An empty project is under New project.
	for k in ProjectStore.KINDS:
		var pic := picture_of(k[1])
		if pic:
			g.add_child(card(k[0], "Template", pic, name_page.bind(k[0], home), false))
	for p in ProjectStore.list():
		g.add_child(project(p[0], p[1]))
	page(
		"Projects",
		Callable(),
		[
			UI.button(
				(
					""
					if UI.phone
					else "Open from this PC" if OS.get_name() == "Windows" else "Open from Files"
				),
				"folder",
				pick_source,
				"fill"
			)
		],
		UI.scroll(g)
	)


func project(d: String, at: int) -> Button:
	var here := d == ProjectStore.here()
	var now: bool = here and not shell.choosing
	var pic: Texture2D = null
	var f := d.path_join(".godot/gopad.png")
	if FileAccess.file_exists(f):
		var im := Image.load_from_file(f)
		if im:
			pic = ImageTexture.create_from_image(im)
	var b := card(
		ProjectStore.name_of(d),
		"Open now" if now else when(at),
		pic if pic else UI.icon("cube", 54),
		shell.open_project.bind(d),
		pic == null
	)
	b.set_meta("path", d)
	if now:
		b.add_theme_stylebox_override("normal", UI.box(UI.TINT))
	var m := UI.button("", "more", project_menu.bind(d), "fill")
	m.size = Vector2(46, 42) * UI.scale
	m.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	m.offset_left = -52 * UI.scale
	m.offset_right = -6 * UI.scale
	m.offset_top = 6 * UI.scale
	m.offset_bottom = 48 * UI.scale
	b.add_child(m)
	return b


static func when(t: int) -> String:
	if t == 0:
		return "Not opened yet"
	var zone: int = Time.get_time_zone_from_system().bias * 60
	var days := int((Time.get_unix_time_from_system() + zone) / 86400) - int((t + zone) / 86400.0)
	return (
		"Today"
		if days <= 0
		else (
			"Yesterday"
			if days == 1
			else "%d days ago" % days if days < 30 else Time.get_date_string_from_unix_time(t)
		)
	)


func card(text: String, note: String, tex: Texture2D, cb: Callable, small: bool) -> Button:
	var b := UI.button("", "", cb, "fill")
	b.custom_minimum_size = card_size() * UI.scale
	b.size_flags_horizontal = SIZE_EXPAND_FILL if UI.phone else SIZE_FILL
	b.set_meta("name", text)
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = (
		TextureRect.STRETCH_KEEP_CENTERED if small else TextureRect.STRETCH_KEEP_ASPECT_COVERED
	)
	t.clip_contents = true
	t.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	t.offset_left = 8 * UI.scale
	t.offset_top = 8 * UI.scale
	t.offset_right = -8 * UI.scale
	t.offset_bottom = -64 * UI.scale
	t.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(t)
	for l in [[text, 17, UI.INK, true, -60, -34], [note, 14, UI.SUB, false, -35, -12]]:
		var x := UI.label(l[0], l[1], l[2], l[3])
		x.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
		x.offset_left = 12 * UI.scale
		x.offset_right = -12 * UI.scale
		x.offset_top = l[4] * UI.scale
		x.offset_bottom = l[5] * UI.scale
		x.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.add_child(x)
	return b


func picture_of(kind: String) -> Texture2D:
	var f: String = ProjectSettings.globalize_path("res://addons/gopad/icons/%s.webp" % kind)
	var im := Image.load_from_file(f) if FileAccess.file_exists(f) else null
	return ImageTexture.create_from_image(im) if im else null


func kinds() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * UI.scale))
	var g := GridContainer.new()
	g.columns = 1 if UI.phone and not UI.wide else 2
	for x in ["h_separation", "v_separation"]:
		g.add_theme_constant_override(x, int(10 * UI.scale))
	# The ones with a picture first, big enough to see what is in them.
	for k in ProjectStore.KINDS:
		var pic := picture_of(k[1])
		if pic == null:
			v.add_child(detail_line(k[0], k[1], k[2], name_page.bind(k[0])))
			continue
		var b := card(k[0], k[2], pic, name_page.bind(k[0]), false)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(150, 206) * UI.scale
		g.add_child(b)
	v.add_child(g)
	v.move_child(g, 0)
	page("New project", home, [], UI.scroll(v))


func name_page(kind: String, back := kinds) -> void:
	var on_make_project := func(n):
		var d: String = ProjectStore.create(kind, n)
		if d == "":
			return (
				"Couldn't make it. Is this device full?"
				if Ops.on_device
				else "Couldn't make it in " + ProjectStore.home()
			)
		ProjectStore.remember(d)
		shell.open_project(d)
		return ""
	ask(
		"New " + (kind if kind != "Empty" else "empty project"),
		"",
		"Make project",
		back,
		on_make_project
	)


func project_menu(d: String) -> void:
	var v := VBoxContainer.new()
	var now := d == ProjectStore.here()
	var mine := Ops.inside(d, ProjectStore.home())
	var where := UI.label(
		"  " + ("In GoPad Engine's folder: " + d.get_file() if Ops.on_device else d), 14, UI.SUB
	)
	where.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(where)
	if not now:
		v.add_child(line("Open", "folder", shell.open_project.bind(d)))
	var on_text := func():
		var rename := func(n):
			ProjectStore.rename(d, n)
			home()
			return ""
		ask("Rename project", ProjectStore.name_of(d), "Rename", project_menu.bind(d), rename)
	v.add_child(line("Rename", "text", on_text))
	var on_copy := func():
		ask(
			"Copy project",
			ProjectStore.name_of(d) + " copy",
			"Make a copy",
			project_menu.bind(d),
			func(n): return copied(d, n)
		)
	v.add_child(line("Make a copy", "copy", on_copy))
	if not now and mine:
		v.add_child(line("Delete", "trash", drop_page.bind(d)))
	elif not now and d != ProjectStore.master():
		var on_take_off_this := func():
			ProjectStore.forget(d)
			home()
			shell.toast("Off the list. Its files are still there")
		v.add_child(line("Take off this list", "x", on_take_off_this))
	page(ProjectStore.name_of(d), home, [], UI.scroll(v))


func copied(d: String, name: String) -> String:
	if d == ProjectStore.here():
		EditorInterface.save_all_scenes()
	var to: String = ProjectStore.make_copy(d, name)
	if to == "":
		return "Couldn't copy it"
	ProjectStore.remember(to)
	home()
	shell.toast("Copied")
	return ""


func drop_page(d: String) -> void:
	var v := VBoxContainer.new()
	v.add_child(UI.label("The whole project goes, with everything in it.", 16, UI.BAD))
	if Ops.bin_note() != "":
		v.add_child(UI.label(Ops.bin_note(), 16, UI.SUB))
	v.add_child(
		UI.row(
			[
				line("Keep", "back", project_menu.bind(d)),
				line("Delete", "trash", drop.bind(d), "main")
			]
		)
	)
	page("Delete %s?" % ProjectStore.name_of(d), project_menu.bind(d), [], v)


func drop(d: String) -> void:
	var good := (
		Ops.inside(d, ProjectStore.home())
		and d != ProjectStore.home()
		and d != ProjectStore.here()
		and Ops.throw(d) == OK
	)
	if good:
		ProjectStore.forget(d)
	home()
	shell.toast("Deleted" if good else "Couldn't delete it. Is it open somewhere else?")


func pick_source() -> void:
	var v := VBoxContainer.new()
	v.add_child(detail_line("Project ZIP", "export", "Made with Export, or any ZIP", pick_zip))
	v.add_child(detail_line("Folder", "folder", "The one with project.godot in it", pick_folder))
	page("Open a project", home, [], v)


func pick_zip() -> void:
	if Ops.on_device and not Ops.android:
		var got: Array = await Picker.ask_ios(self, "files", false, ["zip"])
		if got:
			unpack(got[0])
		return
	var on_chosen := func(good, paths, _i):
		if good and paths.size():
			unpack.call_deferred(paths[0])
	DisplayServer.file_dialog_show(
		"Choose a project ZIP",
		"" if Ops.android else OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS),
		"",
		false,
		DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
		[] if Ops.android else ["*.zip"],
		on_chosen
	)


func unpack(zip: String) -> void:
	var over := Loading.over(shell, "Unpacking")
	await over.seen()
	var part := [0.0]
	var thread := Thread.new()
	thread.start(Archive.unpack.bind(zip, func(p): part[0] = p))
	while thread.is_alive():
		over.to(part[0])
		await get_tree().process_frame
	var out: Array = thread.wait_to_finish()
	over.done()
	if out[1] != "":
		shell.toast(out[1])
		return
	ProjectStore.remember(out[0])
	shell.open_project(out[0])


func pick_folder() -> void:
	if Ops.on_device and not Ops.android:
		shell.toast(
			"In the Files app, put the project in GoPad Engine's folder. It then shows up here"
		)
		return
	var on_choose_a_godot := func(good, paths, _i):
		if good and paths.size():
			(shell.open_project if Ops.android else bring_in).call_deferred(paths[0])
	# The Android app has already made a copy.
	DisplayServer.file_dialog_show(
		"Choose a Godot project's folder",
		ProjectStore.home().get_base_dir(),
		"",
		false,
		DisplayServer.FILE_DIALOG_MODE_OPEN_DIR,
		[],
		on_choose_a_godot
	)


func bring_in(d: String) -> void:
	d = d.replace("\\", "/").trim_suffix("/")
	var why: String = ProjectStore.trouble(d)
	if why != "":
		home()
		shell.toast(why)
		return
	if DirAccess.dir_exists_absolute(d + ProjectStore.ADDON):
		ProjectStore.remember(d)
		shell.open_project(d)
		return
	var name: String = ProjectStore.name_of(d)
	var v := VBoxContainer.new()
	var l := (
		UI
		. label(
			(
				"GoPad Engine adds its own folder, addons/gopad, to a project and switches itself on there. A project from an older Godot is also updated to %s. A copy keeps the original as it is."
				% Engine.get_version_info().string.get_slice("-", 0)
			),
			16,
			UI.SUB
		)
	)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var open_copy := func():
		var to: String = ProjectStore.make_copy(d, name)
		if to == "":
			shell.toast("Couldn't copy it")
		else:
			ProjectStore.remember(to)
			shell.open_project(to)
	v.add_child(line("Open a copy", "copy", open_copy, "main"))
	var on_folder := func():
		ProjectStore.remember(d)
		shell.open_project(d)
	v.add_child(line("Open the original", "folder", on_folder))
	page("Open " + name, home, [], v)
