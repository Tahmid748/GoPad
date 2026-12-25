@tool
extends "res://tests/test_files.gd"
## Closing GoPad while making something, then starting it again. run_test.sh starts it twice for
## --restart.

const ProjectStore := preload("res://addons/gopad/project_manager/project_store.gd")
const LEVEL := "res://island.tscn"


func run_ipad() -> void:
	await wait(20)
	if not FileAccess.file_exists("res://restart_half"):
		FileAccess.open("res://restart_half", FileAccess.WRITE).close()
		await tap(g.pill)
		await tap(find("Make", g.tray))
		await wait(20)
		await tap(find_tile("Cube"))
		await settle()
		await wait(20)
		ok("making", g.made != "" and g.model_viewport.visible)
		g.save()
		await settle()
		say("HALF fails=%d" % fails)
		g.get_tree().quit()
		return
	ok("Projects stays in front", g.choosing and g.sheet.visible)  # as with --gopad-projects
	for b in g.sheet.find_children("*", "Button", true, false):
		if b.get_meta("name", "") == ProjectStore.name_of(ProjectStore.here()):
			await tap(b)
			break
	await wait(6)
	ok(
		"still making after a restart",
		(
			g.made != ""
			and g.made_new
			and g.model_viewport.visible
			and g.play_button.text == "Save"
			and g.root().scene_file_path == g.made
		),
		[g.made, g.made_new, g.root().scene_file_path]
	)
	await shot("r_back")
	await tap(g.pill)
	await wait(3)
	await tap(find("3D level", g.tray))
	await wait(4)
	await b_in("Save to Ready-made")
	await wait(6)
	await name_it("Kept", "Save")
	await settle()
	await wait(10)
	ok(
		"and 3D level goes to the level",
		(
			g.root().scene_file_path == LEVEL
			and g.made == ""
			and FileAccess.file_exists("res://objects/kept.tscn")
		),
		[g.root().scene_file_path, g.made]
	)
	await shot("r_level")
	ok("nothing left to go on with", g.noted[0] == "", g.noted)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
