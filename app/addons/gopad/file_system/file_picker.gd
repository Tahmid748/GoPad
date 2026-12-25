@tool
extends "res://addons/gopad/file_system/file_browser.gd"
## Choose a picture, sound, font, 3D model or scene: from the project, or bring one in from outside.
## pick(shell, "Picture", func(paths: Array): ...)          many = true lets you choose several, in
## the order tapped.

const FOLDER := {
	"Picture": "res://pictures",
	"Sound": "res://sounds",
	"Font": "res://fonts",
	"3D model": "res://models",
	"Scene": "res://scenes"
}
var kind := "Picture"
var many := false
var done := Callable()
var chosen := []


static func pick(s: Control, what: String, cb: Callable, several := false) -> void:
	var p: PanelContainer = load("res://addons/gopad/file_system/file_picker.gd").new()
	p.shell = s
	p.kind = what
	p.done = cb
	p.many = several
	s.show_sheet(p)
	p.list()


func list() -> void:
	var g := GridContainer.new()
	g.columns = maxi(2, int((wide() - 32 * UI.scale) / (126 * UI.scale)))
	for f in Ops.all_files():
		if TYPES.get(f.get_extension().to_lower(), [""])[0] == kind and ResourceLoader.exists(f):
			g.add_child(choice(f))
	var c: Control = UI.scroll(g)
	if g.get_child_count() == 0:
		var l := UI.label(
			"Nothing in this project yet. Bring one in with the button above.", 16, UI.SUB
		)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = wide() - 48 * UI.scale
		c = UI.scroll(l)
	var foot: Control = null
	if many:
		foot = UI.row(
			[
				UI.label(
					"  Tap them in order" if chosen.is_empty() else "  %d chosen" % chosen.size(),
					16,
					UI.SUB
				),
				UI.gap(),
				UI.button("Use these", "check", finish, "main" if chosen else "fill")
			]
		)
	page(
		(
			"Choose "
			+ (
				"pictures"
				if many and kind == "Picture"
				else "a " + kind.to_lower() if kind != "3D model" else "a 3D model"
			)
		),
		Callable(),
		(
			(
				[UI.button("Photos", "image", outside.bind(true), "fill")]
				if kind == "Picture" and Ops.on_device and not Ops.android
				else []
			)
			+ [
				UI.button(
					(
						"From this PC"
						if OS.get_name() == "Windows"
						else "Files" if UI.phone else "From Files"
					),
					"folder",
					outside,
					"fill"
				)
			]
		),
		c,
		foot
	)


func choice(f: String) -> Button:
	var b := tile(f, false)  # no "..." here
	b.get_child(b.get_child_count() - 1).queue_free()
	for c in b.pressed.get_connections():
		b.pressed.disconnect(c.callable)
	b.pressed.connect(
		func():
			if not many:
				chosen = [f]
				finish()
				return
			if f in chosen:
				chosen.erase(f)
			else:
				chosen.append(f)
			var y := body.scroll_vertical
			list()
			keep.call_deferred(y)
	)
	if f in chosen:
		UI.style(b, "on")
		b.custom_minimum_size = Vector2(120, 122) * UI.scale
		var n := UI.label(str(chosen.find(f) + 1), 18, UI.ACCENT, true)
		n.position = Vector2(96, 6) * UI.scale
		b.add_child(n)
	return b


func finish() -> void:
	if chosen.is_empty():
		return
	var cb := done
	var c := chosen.duplicate()
	shell.sheet.hide()
	cb.call(c)


func outside(photos := false) -> void:
	if Ops.on_device and not Ops.android:
		from_ios(photos)
		return
	var is_kind := func(k): return TYPES[k][0] == kind
	var to_pattern := func(k): return "*." + k
	var ext := TYPES.keys().filter(is_kind).map(to_pattern)
	var on_sound := func(good, paths, _i):
		if good:
			bring.call_deferred(Array(paths))
	DisplayServer.file_dialog_show(
		"Choose",
		(
			""
			if Ops.android
			else OS.get_system_dir(
				OS.SYSTEM_DIR_PICTURES if kind == "Picture" else OS.SYSTEM_DIR_DOCUMENTS
			)
		),
		"",
		false,
		(
			DisplayServer.FILE_DIALOG_MODE_OPEN_FILES
			if many
			else DisplayServer.FILE_DIALOG_MODE_OPEN_FILE
		),
		[] if Ops.android and not kind in ["Picture", "Sound"] else [",".join(ext) + ";" + kind],
		on_sound
	)


## Godot can't open Apple's own pages for choosing, so gopad_start.mm does: it looks for GOPAD_PICK,
## and answers with copies in GOPAD_PICKED.
func from_ios(photos: bool) -> void:
	var ext := TYPES.keys().filter(func(k): return TYPES[k][0] == kind)
	var from := "photos" if photos else "pictures" if kind == "Picture" else "files"
	var good: Array = await ask_ios(self, from, many, ext)
	if good:
		bring(good)


## Returns copies of the chosen files, or nothing. page must stay on the screen meanwhile.
static func ask_ios(page: Control, from: String, several: bool, endings: Array) -> Array:
	OS.unset_environment("GOPAD_PICKED")
	OS.set_environment("GOPAD_PICK", "%s|%d|%s" % [from, int(several), ",".join(endings)])
	var got := ""
	while got == "":
		await Engine.get_main_loop().process_frame
		if not is_instance_valid(page) or not page.is_inside_tree():
			return []
		got = OS.get_environment("GOPAD_PICKED")
	OS.unset_environment("GOPAD_PICKED")
	var is_wanted := func(p): return p.get_extension().to_lower() in endings
	var good := Array(got.split("\n", false)).filter(is_wanted)
	if good.is_empty() and got != "-":
		page.shell.toast("GoPad Engine can't use that file here")
	return good


## Copies files into the project and waits until Godot can use them.
func bring(paths: Array) -> void:
	var got := []
	var d: String = FOLDER[kind]
	DirAccess.make_dir_recursive_absolute(d)
	for p in paths:
		var to: String = Ops.free_path(
			d, Ops.clean(p.get_file().get_basename()), "." + p.get_extension().to_lower()
		)
		if DirAccess.copy_absolute(p, to) == OK:
			got.append(to)
	if got.is_empty():
		shell.toast("Couldn't copy it")
		return
	await get_tree().process_frame  # Godot can't show how far it is from inside a deferred call
	await import(got)
	if not is_instance_valid(shell) or not is_inside_tree():
		return
	got = got.filter(func(f): return ResourceLoader.exists(f))
	if got.is_empty():
		shell.toast("Godot can't use that file")
		return
	chosen.append_array(got)
	if many:
		list()
	else:
		finish()


static func import(files: Array) -> void:
	var fs := EditorInterface.get_resource_filesystem()
	while fs.is_scanning():
		await fs.get_tree().process_frame
	for f in files:
		fs.update_file(f)
	var needs_import := func(f): return not f.get_extension() in ["tscn", "tres", "res", "gd"]
	fs.reimport_files(PackedStringArray(files.filter(needs_import)))
	await fs.get_tree().process_frame
