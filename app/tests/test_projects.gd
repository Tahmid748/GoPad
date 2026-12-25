@tool
extends "res://tests/test_files.gd"
## The project screen. Makes a project, opens it in a new Godot, and carries on there.
## Run with --gopad-ipad --projects.

const ProjectStore := preload("res://addons/gopad/project_manager/project_store.gd")
const KID := "GoPad test kid"


func card(name: String) -> Button:
	for b in g.sheet.find_children("*", "Button", true, false):
		if b.get_meta("name", "") == name:
			return b
	return null


func menu(name: String) -> void:
	await tap(card(name).get_children().filter(func(c): return c is Button)[0])
	await wait(4)


func run_ipad() -> void:
	if ProjectSettings.get_setting("application/config/name") == KID:
		await second()
		return
	g.frame.index = 3
	g.frame.arrange()
	await settle()
	var home: String = ProjectStore.home()
	ok(
		"test uses its own folder",
		ProjectStore.arg("--gopad-home") != "" and home == ProjectStore.arg("--gopad-home"),
		home
	)
	await tap(g.pill)
	await wait(3)
	await shot("p_menu")
	await tap(find("Projects", g.tray))
	await wait(6)
	await shot("p_ask")
	ok("asks before closing", not g.choosing and card("New project") == null)
	await b_in("Save and close")
	await wait(6)
	await shot("p_empty")
	ok("nothing behind it", g.choosing and g.sheet.color.a == 1.0)
	ok(
		"this project is listed",
		(
			g.sheet.visible
			and ProjectStore.list().size() == 1
			and ProjectStore.list()[0][0] == ProjectStore.here()
		),
		ProjectStore.list()
	)
	for k in ProjectStore.KINDS:
		var d: String = ProjectStore.create(k[0], "Try " + k[0])
		var c: ConfigFile = ProjectStore.read(d)
		var main: String = c.get_value("application", "run/main_scene", "")
		ok(
			"make " + k[0],
			(
				d != ""
				and ProjectStore.trouble(d) == ""
				and (main == "" or FileAccess.file_exists(d + "/" + main.trim_prefix("res://")))
				and FileAccess.file_exists(d + "/addons/gopad/plugin.gd")
				and "res://addons/gopad/plugin.cfg" in c.get_value("editor_plugins", "enabled", [])
			),
			main
		)
	var t := FileAccess.get_file_as_string(home + "/Try 3D game/project.godot")
	ok(
		"3D game has controls",
		"jump={" in t and t.count("[input]") == 1 and t.count("[rendering]") == 1
	)
	ok(
		"only scripts it needs",
		(
			FileAccess.file_exists(home + "/Try 3D game/scripts/alligator.gd")
			and not FileAccess.file_exists(home + "/Try 3D game/scripts/cube.gd")
		)
	)
	# Rename, copy, delete
	g.projects_ui.home()
	await wait(4)
	await shot("p_list")
	await menu("Try 2D game")
	await shot("p_menu2")
	await b_in("Rename")
	await name_it('My "2D" one', "Rename")
	ok(
		"rename",
		(
			ProjectStore.name_of(home + "/Try 2D game") == 'My "2D" one'
			and card('My "2D" one') != null
		),
		ProjectStore.name_of(home + "/Try 2D game")
	)
	await menu('My "2D" one')
	await b_in("Make a copy")
	await name_it("Twin", "Make a copy")
	ok(
		"copy",
		(
			ProjectStore.name_of(home + "/Twin") == "Twin"
			and FileAccess.file_exists(home + "/Twin/game.tscn")
		)
	)
	await menu("Twin")
	await b_in("Delete")
	await shot("p_delete")
	await b_in("Delete")
	await wait(6)
	ok("delete", not DirAccess.dir_exists_absolute(home + "/Twin") and card("Twin") == null)
	# A plain Godot project from elsewhere
	var far := home.get_base_dir() + "/elsewhere/Old game"
	DirAccess.make_dir_recursive_absolute(far)
	(
		ProjectStore
		. write(
			far + "/project.godot",
			'config_version=5\n\n[application]\n\nconfig/name="Old game"\nconfig/features=PackedStringArray("4.3")\n\n[editor_plugins]\n\nenabled=PackedStringArray("res://addons/other/plugin.cfg")\n'
		)
	)
	var plain := FileAccess.get_file_as_string(far + "/project.godot")
	g.projects_ui.bring_in(far)
	await wait(6)
	await shot("p_bring")
	ok(
		"asks before touching it",
		(
			find("Open a copy", g.sheet) != null
			and FileAccess.get_file_as_string(far + "/project.godot") == plain
		)
	)
	var to: String = ProjectStore.make_copy(far, "Old game")
	ProjectStore.prepare(to)
	ok(
		"copy keeps its other plugins, original untouched",
		(
			ProjectStore.read(to).get_value("editor_plugins", "enabled", []).size() == 2
			and FileAccess.get_file_as_string(far + "/project.godot") == plain
			and not DirAccess.dir_exists_absolute(far + "/addons")
		)
	)
	ok("explains what it can't open", ProjectStore.trouble(home) != "")
	ProjectStore.write(far + "/project.godot", "config_version=4\n")
	ok("refuses Godot 3", "Godot 3" in ProjectStore.trouble(far))
	# Make one through the screen; GoPad moves over to it
	g.projects_ui.home()
	await wait(3)
	await tap(card("New project"))
	await wait(4)
	await shot("p_kinds")
	await tap(card("3D game"))
	await wait(4)
	await g.get_tree().create_timer(.4).timeout
	await shot("p_name")
	say("DONE fails=%d (first half)" % fails)
	await name_it(KID, "Make project")
	await shot("p_opening")


# in the new project
func second() -> void:
	var r: Node = g.root()
	ok(
		"new project opens in its level",
		r != null and r.name == "Platformer 3D" and r.get_node_or_null("Alligator") != null,
		r
	)
	ok("same iPad as before", g.frame.index == 3, g.frame.index)
	ok("remembered", ProjectStore.cfg().get_value("gopad", "last", "") == ProjectStore.here())
	await shot("k_level")
	await tap(g.add_button)
	await wait(4)
	await tap(find("Ready-made", g.sheet))
	await wait(20)
	ok("sample objects are there", find_tile("Crate") != null and find_tile("Coin") != null)
	await shot("k_add")
	g.sheet.hide()
	await tap(g.play_button)
	for i in 24:
		if g.live.linked:
			break
		await g.get_tree().create_timer(.5).timeout
	await g.get_tree().create_timer(1.0).timeout
	ok("game runs in it", g.live.linked and g.in_game)
	snap("k_game")
	EditorInterface.stop_playing_scene()
	await wait(20)
	g.open_projects()
	await wait(4)
	await b_in("Save and close")
	await wait(10)
	await shot("k_projects")
	ok(
		"both projects listed",
		(
			card(KID) != null
			and ProjectStore.list().size() >= 6
			and ProjectStore.list()[0][0] == ProjectStore.here()
		),
		ProjectStore.list().size()
	)
	ok("has a picture", FileAccess.file_exists("res://.godot/gopad.png"))
	g.projects_ui.project_menu(ProjectStore.here())
	await wait(3)
	ok("no Delete for the open one", find("Delete", g.sheet) == null)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
