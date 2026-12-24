@tool
extends "res://tools/test_files.gd"
# GoPad opened with --gopad-projects starts on the Projects screen. Run with --gopad-ipad --start.

const Pro := preload("res://addons/gopad/project_ops.gd")
const UI := preload("res://addons/gopad/ui.gd")
func card(name: String) -> Button:
	for b in g.sheet.find_children("*", "Button", true, false): if b.get_meta("name", "") == name: return b
	return null
func run_ipad() -> void:
	g.frame.index = 1; g.frame.arrange(); await wait(8); await shot("st_projects")
	var name: String = Pro.name_of(Pro.here()); ok("starts on Projects", g.choosing and g.sheet.visible and card(name) != null and card("New project") != null); ok("covers the level", g.sheet.color.a == 1.0)
	await click(px(Vector2(6, g.size.y / 2))); ok("a stray tap doesn't close it", g.sheet.visible); ok("no close button", not g.sheet.find_children("*", "Button", true, false).any(func(b): return b.text == "" and b.icon == UI.icon("x")))
	await tap(card("New project")); await wait(4); await shot("st_kinds"); ok("new project page", card("3D game") != null); g.projects_ui.home(); await wait(4)
	await tap(card(name)); await wait(4); ok("tapping one opens it", not g.sheet.visible and not g.choosing and g.root() != null and g.sheet.color.a < 1); await shot("st_open")
	await tap(g.pill); await tap(find("Projects", g.tray)); await wait(4); ok("Projects from the menu can be closed", g.sheet.visible and not g.choosing and g.sheet.find_children("*", "Button", true, false).any(func(b): return b.text == "" and b.icon == UI.icon("x")))
	say("DONE fails=%d" % fails); g.get_tree().quit()
