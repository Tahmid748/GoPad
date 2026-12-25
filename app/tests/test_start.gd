@tool
extends "res://tests/test_files.gd"
## GoPad opened with --gopad-projects starts on the Projects screen.
## Run with --gopad-ipad --start.

const ProjectStore := preload("res://addons/gopad/project_manager/project_store.gd")
const UI := preload("res://addons/gopad/gui/ui_theme.gd")


func card(name: String) -> Button:
	for b in g.sheet.find_children("*", "Button", true, false):
		if b.get_meta("name", "") == name:
			return b
	return null


func run_ipad() -> void:
	g.frame.index = 1
	g.frame.arrange()
	await wait(8)
	await shot("st_projects")
	var name: String = ProjectStore.name_of(ProjectStore.here())
	ok(
		"starts on Projects",
		g.choosing and g.sheet.visible and card(name) != null and card("New project") != null
	)
	ok("covers the level", g.sheet.color.a == 1.0)
	await click(px(Vector2(6, g.size.y / 2)))
	ok("a stray tap doesn't close it", g.sheet.visible)
	var matches := func(b): return b.text == "" and b.icon == UI.icon("x")
	ok("no close button", not g.sheet.find_children("*", "Button", true, false).any(matches))
	await tap(card("New project"))
	await wait(4)
	await shot("st_kinds")
	ok("new project page", card("3D game") != null)
	g.projects_ui.home()
	await wait(4)
	ok(
		"templates are on the first page",
		(
			["3D game", "2D game", "Island sample"].all(func(k): return card(k) != null)
			and card("Empty") == null
		)
	)
	await tap(card("2D game"))
	await wait(4)
	await shot("st_name")
	ok(
		"a template asks for a name",
		find("Make project", g.sheet) != null and card("2D game") == null
	)
	g.projects_ui.home()
	await wait(4)
	await tap(card(name))
	await wait(4)
	ok(
		"tapping one opens it",
		not g.sheet.visible and not g.choosing and g.root() != null and g.sheet.color.a < 1
	)
	await shot("st_open")
	await tap(g.pill)
	await tap(find("Projects", g.tray))
	await wait(4)
	await shot("st_ask")
	ok(
		"Projects asks before leaving",
		g.sheet.visible and not g.choosing and card("New project") == null
	)
	await b_in("Not now")
	await wait(4)
	ok("Not now stays here", not g.sheet.visible and not g.choosing and g.root() != null)
	await tap(g.pill)
	await tap(find("Projects", g.tray))
	await wait(4)
	await b_in("Save and close")
	await wait(6)
	await shot("st_left")
	ok(
		"then only the Projects screen is there",
		g.choosing and g.sheet.color.a == 1.0 and card("New project") != null
	)
	await tap(card(name))
	await wait(4)
	ok(
		"and the same project opens again",
		not g.sheet.visible and not g.choosing and g.root() != null
	)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
