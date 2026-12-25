@tool
extends "res://addons/gopad/gui/page.gd"
## Turns the project into something to share: pick a target, wait, then share or save the result.

const Apk := preload("res://addons/gopad/export/apk_signer.gd")
const Archive := preload("res://addons/gopad/export/project_archive.gd")
const Choices := preload("res://addons/gopad/export/export_options_page.gd")
const Presets := preload("res://addons/gopad/export/export_presets.gd")
const IosApp := preload("res://addons/gopad/export/ios_app.gd")
const Key := preload("res://addons/gopad/export/signing_key.gd")
const Picker := preload("res://addons/gopad/file_system/file_picker.gd")
const Share := preload("res://addons/gopad/export/file_share.gd")
const Store := preload("res://addons/gopad/export/template_store.gd")
const Targets := preload("res://addons/gopad/export/export_targets.gd")
const ProjectStore := preload("res://addons/gopad/project_manager/project_store.gd")
const Loading := preload("res://addons/gopad/gui/loading_screen.gd")
const Row := preload("res://addons/gopad/inspector/property_row.gd")
const BIG_ICON := "icons/icon_1024x1024"
const ICON := "application/config/icon"
const VERSION := "application/config/version"

var working := false


static func open(for_shell: Control) -> void:
	show_in(for_shell).home()


static func show_in(for_shell: Control) -> PanelContainer:
	var p: PanelContainer = load("res://addons/gopad/export/export_page.gd").new()
	p.shell = for_shell
	for_shell.show_sheet(p)
	return p


func column() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * UI.scale))
	return v


func words(text: String, color := UI.SUB) -> Label:
	var l := UI.label(text, 15, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = wide() - 56 * UI.scale  # Its height follows from its width.
	return l


func home() -> void:
	var v := column()
	for k in Targets.LIST:
		var t: Dictionary = Targets.LIST[k]
		v.add_child(detail_line(t.title, t.icon, t.note, target_page.bind(k)))
	v.add_child(detail_line("Project ZIP", "folder", "For GoPad or Godot", pack_project))
	var kept := Store.list()
	if kept:
		var bytes := 0
		for t in kept:
			bytes += t[1]
		v.add_child(detail_line("Downloads", "save", String.humanize_size(bytes), downloads_page))
	page("Export", Callable(), [], UI.scroll(v))


func target_page(target: String) -> void:
	var t: Dictionary = Targets.LIST[target]
	var values := Presets.load_values(t.preset)
	var v := column()
	v.add_child(words(t.help))
	v.add_child(icon_row(target))
	var version := Row.Words.new()
	version.setup("Version", false)
	version.show_value(ProjectSettings.get_setting(VERSION, ""))
	version.edit.placeholder_text = "1.0"
	version.changed.connect(
		func(x):
			ProjectSettings.set_setting(VERSION, x.strip_edges())
			shell.project_wait.start()
	)
	v.add_child(version)
	var others := Row.Words.new()
	others.setup("Other files to put in, such as *.txt or data/*", false)
	others.show_value(values.include_filter)
	others.changed.connect(func(x): Presets.save_value(t.preset, "include_filter", x))
	v.add_child(others)
	v.add_child(detail_line("All settings", "sliders", "", Choices.open.bind(shell, target)))
	if target == "android":
		v.add_child(permission("Can use the internet", "permissions/internet", values))
		v.add_child(permission("Can vibrate", "permissions/vibrate", values))
		v.add_child(detail_line("Signing key", "key", "Needed for updates", key_page))
	if not Store.has(t.template):
		v.add_child(words("Needs a download of %d MB, once." % t.size))
	page(t.title, home, [], UI.scroll(v), line("Export", "export", make.bind(target), "main"))


## The project's icon, for every target.
func icon_row(target: String) -> Control:
	var again := func(paths: Array):
		if paths:
			ProjectSettings.set_setting(ICON, paths[0])
			shell.project_wait.start()
		show_in(shell).target_page(target)
	var row := Row.Thing.new()
	row.setup("Icon", Picker.pick.bind(shell, "Picture", again), again.bind([""]), "image")
	var now: String = ProjectSettings.get_setting(ICON, "")
	row.show_value(load(now) if now != "" and ResourceLoader.exists(now) else null)
	return row


func permission(label: String, key: String, values: Dictionary) -> Control:
	var row := Row.Switch.new()
	row.setup(label)
	row.show_value(values.get(key, false))
	row.changed.connect(func(on): Presets.save_value("Android", key, on))
	return row


func key_page() -> void:
	var v := column()
	(
		v
		. add_child(
			words(
				(
					"Android only updates a game with one that is signed by the same key. GoPad Engine"
					+ " makes one key for all your games. Keep a copy somewhere safe and don't share it:"
					+ " without it, people have to delete your game before they can install a new version."
				)
			)
		)
	)
	if Key.exists():
		v.add_child(line("Save a copy", "save", save_key))
	else:
		v.add_child(words("It is made with your first Android export."))
	v.add_child(line("Use a key I saved", "folder", bring_key))
	page("Signing key", target_page.bind("android"), [], v)


func save_key() -> void:
	Share.clear()
	Ops.make_dirs(Share.folder())
	var copy := Share.folder().path_join("GoPad signing key.pem")
	if DirAccess.copy_absolute(Key.file(), copy) == OK:
		await send("save" if Ops.android or not Ops.on_device else "share", copy)
	DirAccess.remove_absolute(copy)


func bring_key() -> void:
	if Ops.on_device and not Ops.android:
		var got: Array = await Picker.ask_ios(self, "files", false, ["pem"])
		if got:
			use_key(got[0])
		return
	var on_chosen := func(good, paths, _i):
		if good and paths.size():
			use_key.call_deferred(paths[0])
	DisplayServer.file_dialog_show(
		"Choose the signing key",
		"" if Ops.android else OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS),
		"",
		false,
		DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
		[] if Ops.android else ["*.pem"],
		on_chosen
	)


func use_key(path: String) -> void:
	if Key.read(path).is_empty():
		shell.toast("That file isn't a signing key from GoPad Engine")
		return
	if not Key.exists():
		change_key(path)
		return
	var v := column()
	v.add_child(
		words(
			(
				"The key on this device is replaced. Games you signed with it can't be updated"
				+ " any more, unless you saved a copy."
			)
		)
	)
	v.add_child(line("Replace it", "loop", change_key.bind(path)))
	page("Replace the key?", key_page, [], v)


func change_key(path: String) -> void:
	shell.toast("The key is in use now" if Key.bring_in(path) else "Couldn't copy the key")
	key_page()


## Returns what went wrong, or "".
static func sign_app(apk: String) -> String:
	if not Key.exists() and not Key.make():
		return "Couldn't make a signing key. Is this device full?"
	var key := Key.read(Key.file())
	if key.is_empty():
		return "The signing key on this device is damaged. Bring back your copy with Signing key"
	return Apk.sign_apk(apk, key[0], key[1])


func downloads_page() -> void:
	var v := column()
	v.add_child(
		words("Parts of Godot that go into exported games. They download again when needed.")
	)
	for t in Store.list():
		var on_delete := func():
			Store.remove(t[0])
			if Store.list():
				downloads_page()
			else:
				home()
		var title: String = t[0]
		for k in Targets.LIST.values():
			if k.template == t[0]:
				title = k.title
		var row := UI.row(
			[
				UI.label("  %s, %s" % [title, String.humanize_size(t[1])]),
				UI.gap(),
				UI.button("Delete", "trash", on_delete, "fill")
			]
		)
		v.add_child(row)
	page("Downloads", home, [], UI.scroll(v))


## The project's name as a file name.
func file_name() -> String:
	var name: String = ProjectStore.name_of(ProjectStore.here()).validate_filename().strip_edges()
	return name if name != "" else "Game"


func keep_work() -> void:
	shell.keep_all()
	EditorInterface.save_all_scenes()
	if not shell.project_wait.is_stopped():
		shell.project_wait.stop()
		ProjectSettings.save()
	Share.clear()


func pack_project() -> void:
	if working:
		return
	keep_work()
	var file := Share.folder().path_join(file_name() + ".zip")
	var job := func(progress): return Archive.pack(ProjectStore.here(), file, progress)
	var why: String = await run("Packing " + file_name(), job)
	if why == "":
		finished(file, home)
	else:
		shell.toast(why)


func make(target: String) -> void:
	if working:
		return
	var t: Dictionary = Targets.LIST[target]
	if not Store.has(t.template) and not await download(t):
		return
	keep_work()
	working = true
	var over := Loading.over(shell, "Making " + file_name())
	await over.seen()
	var name := file_name()
	var folder := Share.folder().path_join("files")
	Archive.remove(folder)
	Ops.make_dirs(folder)
	var made: String = folder.path_join(t.file % name if "%s" in t.file else t.file)
	shell.exporters.prepare(t.textures)
	var values := Presets.load_values(t.preset)
	values.merge(Targets.options(target), true)
	values["custom_template/release"] = Store.path_of(t.template)
	if values.get("application/bundle_identifier", "") == "":
		values["application/bundle_identifier"] = Targets.app_id(name)
	if values.get("package/unique_name", "") == "":
		values["package/unique_name"] = Targets.app_id(name)
	if values.get("application/app_store_team_id", "") == "":
		values["application/app_store_team_id"] = "ABCDE12345"  # Chosen in Xcode, but Godot wants one.
	var no_icon: bool = ProjectSettings.get_setting(ICON, "") == ""
	if target == "xcode" and no_icon and values.get(BIG_ICON, "") == "":
		values[BIG_ICON] = Share.folder().path_join("icon.png")  # Xcode has to have one.
		app_icon().save_png(values[BIG_ICON])
	shell.exporters.notices = Targets.licenses() if target == "android" else ""
	var why: String = shell.exporters.export(t.system, values, made)
	over.done()
	working = false
	var out := Share.folder().path_join("%s %s.zip" % [name, t.title])
	if why == "" and target == "android":
		out = Share.folder().path_join(name + ".apk")
		why = await run("Signing " + name, func(_progress): return sign_app(made))
		if why == "" and DirAccess.rename_absolute(made, out) != OK:
			why = "Couldn't save the app"
	elif why == "" and target == "ios":
		out = Share.folder().path_join(name + ".ipa")
		var about := about_app(name, values)
		var icon := app_icon()
		var job := func(_progress):
			return IosApp.make(
				Store.path_of(t.template), made, about, icon, Targets.licenses(), out
			)
		why = await run("Packing " + name, job)
	elif why == "":
		var notes := FileAccess.open(folder.path_join("LICENSES.txt"), FileAccess.WRITE)
		if notes:
			notes.store_string(Targets.licenses())
			notes.close()
		# Godot already packs a Mac app, and a website has to be at the top of its ZIP.
		var job := func(_progress):
			if target == "mac":
				return add_to(made, folder.path_join("LICENSES.txt"), out)
			return Targets.bundle(folder, out, "" if target == "web" else name)
		why = await run("Packing " + name, job)
	Archive.remove(folder)
	DirAccess.remove_absolute(Share.folder().path_join("icon.png"))
	if why == "":
		finished(out, target_page.bind(target))
	else:
		failed(why, target)


func about_app(name: String, values: Dictionary) -> Dictionary:
	var version: String = ProjectSettings.get_setting(VERSION, "")
	var short: String = values.get("application/short_version", "")
	var build: String = values.get("application/version", "")
	version = version if version != "" else "1.0"
	return {
		"name": name,
		"id": values["application/bundle_identifier"],
		"version": short if short != "" else version,
		"build": build if build != "" else version,
		"turn": ProjectSettings.get_setting("display/window/handheld/orientation", 0),
		"more": values.get("application/additional_plist_content", "")
	}


func app_icon() -> Image:
	var path: String = ProjectSettings.get_setting(ICON, "")
	if path != "" and ResourceLoader.exists(path):
		var own := load(path) as Texture2D
		if own:
			return own.get_image()
	return get_theme_icon("DefaultProjectIcon", "EditorIcons").get_image()


static func add_to(zip: String, file: String, out: String) -> String:
	var writer := ZIPPacker.new()
	var good := (
		writer.open(zip, ZIPPacker.APPEND_ADDINZIP) == OK
		and writer.start_file(file.get_file()) == OK
		and writer.write_file(FileAccess.get_file_as_bytes(file)) == OK
		and writer.close_file() == OK
	)
	good = writer.close() == OK and good and DirAccess.rename_absolute(zip, out) == OK
	return "" if good else "Couldn't make the ZIP file. Is this device full?"


func failed(why: String, target: String) -> void:
	var v := column()
	v.add_child(words(why, UI.BAD))
	v.add_child(line("Try again", "loop", make.bind(target)))
	page("Couldn't export it", target_page.bind(target), [], v)


## Gets what the export needs. Returns whether it is there.
func download(t: Dictionary) -> bool:
	working = true
	var store := Store.new()
	# Not here: the page is about to be cleared for the next one.
	shell.add_child(store)
	shell.sheet.hidden.connect(store.stop)
	tree_exiting.connect(store.queue_free)
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 14 * UI.scale
	bar.show_percentage = false
	bar.max_value = 1
	bar.step = 0
	bar.add_theme_stylebox_override("background", UI.box(UI.FIELD))
	bar.add_theme_stylebox_override("fill", UI.box(UI.ACCENT))
	var note := words("Starting the download for %s" % t.title)
	store.moved.connect(
		func(p):
			if is_instance_valid(bar):
				bar.value = p
				note.text = "%d of %d MB" % [roundi(p * t.size), t.size]
	)
	var v := column()
	v.add_child(note)
	v.add_child(bar)
	v.add_child(line("Stop", "x", store.stop))
	page("Downloading", store.stop, [], v)
	var awake := DisplayServer.screen_is_kept_on()
	DisplayServer.screen_set_keep_on(true)
	var why := await store.fetch(t.template)
	DisplayServer.screen_set_keep_on(awake)
	shell.sheet.hidden.disconnect(store.stop)
	tree_exiting.disconnect(store.queue_free)
	store.queue_free()
	working = false
	if why == "":
		return true
	target_page(Targets.LIST.find_key(t))
	shell.toast("It goes on from here next time" if why == Store.STOPPED else why)
	return false


## Runs a slow job in a thread behind a loading screen. The job gets a function to report progress
## to, and returns what went wrong, or "".
func run(title: String, job: Callable) -> Variant:
	working = true
	var over := Loading.over(shell, title)
	await over.seen()
	var part := [-1.0]
	var report := func(p: float) -> bool:
		part[0] = p
		return true
	var thread := Thread.new()
	thread.start(job.bind(report))
	while thread.is_alive():
		if part[0] >= 0:
			over.to(part[0])
		await shell.get_tree().process_frame
	var out: Variant = thread.wait_to_finish()
	over.done()
	working = false
	return out


func finished(file: String, back: Callable) -> void:
	var v := column()
	var size := String.humanize_size(FileAccess.get_size(file))
	v.add_child(words("%s, %s" % [file.get_file(), size]))
	var app := Ops.android and file.get_extension() == "apk"
	if app:
		v.add_child(line("Install", "into", send.bind("install", file), "main"))
	if Ops.on_device:
		v.add_child(line("Share", "export", send.bind("share", file), "fill" if app else "main"))
	# On iPhone and iPad, the share sheet can also save.
	if Ops.android or not Ops.on_device:
		v.add_child(line("Save", "save", send.bind("save", file)))
	page("Ready", back, [], v)


func send(action: String, file: String) -> void:
	var answer: String = await Share.send(shell, action, file)
	if answer == "failed":
		shell.toast(
			{
				"save": "Couldn't save it. Is this device full?",
				"share": "Couldn't share it",
				"install": "Couldn't open the installer"
			}[action]
		)
	elif answer == "done" and action == "save":
		shell.toast("Saved")
