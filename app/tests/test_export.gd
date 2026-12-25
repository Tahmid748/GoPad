@tool
extends "res://tests/test_files.gd"
## Export: packing a project, and opening one again.
## Run with --gopad-ipad --export.

const Archive := preload("res://addons/gopad/export/project_archive.gd")
const ExportPage := preload("res://addons/gopad/export/export_page.gd")
const ProjectStore := preload("res://addons/gopad/project_manager/project_store.gd")
const Presets := preload("res://addons/gopad/export/export_presets.gd")
const Targets := preload("res://addons/gopad/export/export_targets.gd")
const Share := preload("res://addons/gopad/export/file_share.gd")


func run_ipad() -> void:
	var home: String = ProjectStore.home()
	ok("test uses its own folder", home == ProjectStore.arg("--gopad-home"), home)
	project_zip(home)
	unsafe_zips(home)
	await wait(4)
	await tap(g.pill)
	await wait(3)
	await shot("e_menu")
	await tap(find("Export", g.tray))
	await wait(4)
	await shot("e_page")
	await b_in("Project ZIP")
	for i in 200:
		if find("Save", g.sheet):
			break
		await wait(2)
	await shot("e_ready")
	var made := DirAccess.get_files_at(Share.folder())
	ok("makes a ZIP of the open project", made.size() == 1 and made[0].ends_with(".zip"), made)
	await check_settings()
	Share.clear()
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func check_settings() -> void:
	ok("finds Godot's exporters", g.exporters.platforms.size() >= 6, g.exporters.platforms.keys())
	for k in Targets.LIST:
		var t: Dictionary = Targets.LIST[k]
		ExportPage.show_in(g).target_page(k)
		await wait(4)
		ok(t.title + " has a page", find("Export", g.sheet) != null)
		if k == "web":
			await shot("e_target")
		await b_in("All settings")
		await shot("e_all_" + k)
	Presets.save_value("Web", "html/canvas_resize_policy", 1)
	Presets.save_value("Web", "include_filter", "*.txt")
	var kept := Presets.load_values("Web")
	ok(
		"settings are kept as Godot keeps them",
		(
			kept["html/canvas_resize_policy"] == 1
			and kept.include_filter == "*.txt"
			and 'platform="Web"' in FileAccess.get_file_as_string("res://export_presets.cfg")
		)
	)


func project_zip(home: String) -> void:
	var from: String = ProjectStore.create("3D game", 'Swamp "1"')
	var text := FileAccess.get_file_as_string(from + "/project.godot")
	text = text.replace(
		"enabled=PackedStringArray(", 'enabled=PackedStringArray("res://addons/other/plugin.cfg", '
	)
	text += '\n[autoload]\n\nGoPadPlay="*res://addons/gopad/run/game_helper.gd"\nScore="*res://score.gd"\n'
	ProjectStore.write(from + "/project.godot", text)
	DirAccess.make_dir_recursive_absolute(from + "/.godot")
	ProjectStore.write(from + "/.godot/export_credentials.cfg", "secret")
	var zip := home + "/out/Swamp.zip"
	var seen := []
	var progress := func(p):
		seen.append(p)
		return true
	ok("pack", Archive.pack(from, zip, progress) == "" and seen.size() > 20, seen.size())
	var reader := ZIPReader.new()
	reader.open(zip)
	var files := Array(reader.get_files())
	var top: String = files[0].get_slice("/", 0)
	var project := reader.read_file(top + "/project.godot").get_string_from_utf8()
	reader.close()
	ok(
		"leaves the cache and GoPad out",
		not files.any(func(f): return "/.godot/" in f or "/addons/gopad/" in f),
		files.slice(0, 5)
	)
	ok(
		"keeps other plugins and autoloads",
		(
			'enabled=PackedStringArray("res://addons/other/plugin.cfg")' in project
			and "Score=" in project
			and not "GoPad" in project
		),
		project.right(300)
	)
	ok(
		"the project itself is not changed",
		"GoPadPlay" in FileAccess.get_file_as_string(from + "/project.godot")
	)
	var got := Archive.unpack(zip)
	ok(
		"unpack",
		got[1] == "" and got[0] != from and ProjectStore.name_of(got[0]) == 'Swamp "1"',
		got
	)
	var plain := func(f): return f != "project.godot"
	var before := Array(Archive.list_files(from, "", Archive.SKIP)).filter(plain)
	var after := Array(Archive.list_files(got[0], "", [])).filter(plain)
	var is_same := func(f):
		return FileAccess.get_md5(from.path_join(f)) == FileAccess.get_md5(got[0].path_join(f))
	ok("every file comes back the same", before == after and before.all(is_same), before.size())
	ok("GoPad can open it", ProjectStore.prepare(got[0]) and ProjectStore.trouble(got[0]) == "")
	var stopped := Archive.pack(from, zip, func(_p): return false)
	ok("stopping leaves nothing", stopped != "" and not FileAccess.file_exists(zip), stopped)


func unsafe_zips(home: String) -> void:
	var before := DirAccess.get_directories_at(home)
	var project := "config_version=5\n"
	for bad in ["../evil.gd", "/evil.gd", "C:/evil.gd", "a/../../evil.gd", "a\\..\\evil.gd"]:
		var why: String = Archive.unpack(zip_of(home, {"project.godot": project, bad: "x"}))[1]
		ok("refuses " + bad, "outside" in why, why)
	ok(
		"refuses a ZIP without a project",
		"no Godot project" in Archive.unpack(zip_of(home, {"a.txt": "x"}))[1]
	)
	ok(
		"refuses Godot 3",
		"Godot 3" in Archive.unpack(zip_of(home, {"project.godot": "config_version=4\n"}))[1]
	)
	ProjectStore.write(home + "/out/broken.zip", "not a zip")
	ok("refuses a broken file", Archive.unpack(home + "/out/broken.zip")[1] != "")
	ok("refused ones leave nothing", DirAccess.get_directories_at(home) == before)
	var deep: Array = Archive.unpack(
		zip_of(
			home,
			{
				"my game/project.godot": project,
				"my game/addons/x/project.godot": project,
				"readme.txt": "x"
			}
		)
	)
	ok(
		"finds a project in a folder",
		deep[0].get_file() == "my game" and not FileAccess.file_exists(deep[0] + "/readme.txt"),
		deep
	)


func zip_of(home: String, files: Dictionary) -> String:
	var zip := home + "/out/try.zip"
	DirAccess.make_dir_recursive_absolute(home + "/out")
	var writer := ZIPPacker.new()
	writer.open(zip)
	for f in files:
		writer.start_file(f)
		writer.write_file(files[f].to_utf8_buffer())
		writer.close_file()
	writer.close()
	return zip
