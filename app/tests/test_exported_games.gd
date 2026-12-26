@tool
extends "res://tests/test_export.gd"
## Export: making games. Downloads what is missing, up to 260 MB, the first time.
## Run with --gopad-ipad --exported_games.

const IosApp := preload("res://addons/gopad/export/ios_app.gd")
const Key := preload("res://addons/gopad/export/signing_key.gd")
const Store := preload("res://addons/gopad/export/template_store.gd")


func _init() -> void:
	limit = 170  # the downloads


func run_ipad() -> void:
	ProjectStore.write("res://notes.txt", "extra")
	Key.folder = ProjectStore.home()
	textures()
	ipa()
	Store.remove(Targets.LIST.web.template)  # the smallest, so that a download is always tried
	for k in ["web", "android", "linux", "mac"]:
		await make_game(k)
	ok("the key is one to sign with", Key.read(Key.file()).size() == 2)
	var other := ProjectStore.home().path_join("other.pem")
	ProjectStore.write(other, "not a key")
	ok("refuses what isn't a key", not Key.bring_in(other))
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func make_game(target: String) -> void:
	var t: Dictionary = Targets.LIST[target]
	Share.clear()
	Presets.save_value(t.preset, "include_filter", "*.txt")
	var before := FileAccess.get_file_as_string("res://project.godot")
	ExportPage.show_in(g).target_page(target)
	await wait(4)
	await b_in("Export")
	for i in 400:
		if find("Save", g.sheet) or find("Try again", g.sheet):
			break
		await g.get_tree().create_timer(.1).timeout
	await shot("e_made_" + target)
	var made := Array(DirAccess.get_files_at(Share.folder()))
	ok("makes a game for " + t.title, made.size() == 1, made)
	if made.is_empty():
		return
	var reader := ZIPReader.new()
	reader.open(Share.folder().path_join(made[0]))
	var files := Array(reader.get_files())
	reader.close()
	var has := func(end): return files.any(func(f): return f.ends_with(end))
	ok("with the license notices", has.call("LICENSES.txt"))
	if target == "web":
		ok("the web page is at the top", "index.html" in files)
	if target == "android":
		ok("with extra files, without GoPad", has.call("notes.txt") and not has.call("shell.gdc"))
	ok(
		"the project itself is not changed",
		(
			FileAccess.get_file_as_string("res://project.godot") == before
			and ProjectSettings.has_setting("autoload/GoPadPlay")
		)
	)


func textures() -> void:
	var setting := "rendering/textures/vram_compression/import_etc2_astc"
	ProjectSettings.set_setting(setting, false)
	Image.create_empty(64, 64, false, Image.FORMAT_RGB8).save_png("res://wall.png")
	ProjectStore.write(
		"res://wall.png.import",
		'[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\n'
	)
	EditorInterface.get_resource_filesystem().update_file("res://wall.png")
	EditorInterface.get_resource_filesystem().reimport_files(["res://wall.png"])
	var missing: PackedStringArray = g.exporters.without_format("res://", '"etc2_astc"')
	ok("finds textures phones can't use", "res://wall.png" in missing, missing)
	g.exporters.prepare(["etc2"])
	missing = g.exporters.without_format("res://", '"etc2_astc"')
	ok("and makes them", missing.is_empty() and ProjectSettings.get_setting(setting), missing)


# With a stand-in for the player. platform/ios/try_player.sh runs the real one in the simulator.
func ipa() -> void:
	var home: String = ProjectStore.home()
	var writer := ZIPPacker.new()
	writer.open(home.path_join("player.zip"))
	var plist := (
		"<plist><dict><key>CFBundleName</key><string>Player</string>"
		+ "<key>UISupportedInterfaceOrientations</key><array><string>A</string></array>"
		+ "<key>Deep</key><dict><key>Kept</key><true/></dict></dict></plist>"
	)
	IosApp.add(writer, IosApp.APP + "Info.plist", plist.to_utf8_buffer())
	IosApp.add(writer, IosApp.APP + "Player", "program".to_utf8_buffer())
	IosApp.add(writer, IosApp.APP + "AppIcon60x60@2x.png", "old icon".to_utf8_buffer())
	writer.close()
	ProjectStore.write(home.path_join("game.pck"), "game")
	var about := {
		"name": "Tom & Jo", "id": "org.x.y", "version": "1.2", "build": "3", "turn": 4, "more": ""
	}
	var icon := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	var why: String = IosApp.make(
		home.path_join("player.zip"),
		home.path_join("game.pck"),
		about,
		icon,
		"x",
		home.path_join("game.ipa")
	)
	var reader := ZIPReader.new()
	reader.open(home.path_join("game.ipa"))
	var made := reader.read_file(IosApp.APP + "Info.plist").get_string_from_utf8()
	ok(
		"puts a game into the iOS player",
		(
			why == ""
			and "<string>Tom &amp; Jo</string>" in made
			and not "<string>A</string>" in made
			and made.count("<key>CFBundleName</key>") == 1
			and "<key>Kept</key>" in made
			and XMLParser.new().open_buffer(made.to_utf8_buffer()) == OK
			and reader.read_file(IosApp.APP + "Player.pck").get_string_from_utf8() == "game"
			and reader.file_exists(IosApp.APP + "AppIcon60x60@2x.png")
		),
		[why, made]
	)
	ok(
		"with one icon of each size",
		reader.get_files().count(IosApp.APP + "AppIcon60x60@2x.png") == 1
	)
	reader.close()
