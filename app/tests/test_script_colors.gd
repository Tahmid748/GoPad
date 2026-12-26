@tool
extends "res://tests/test_files.gd"
## The script page colors every sample script as Godot's own script editor does.


func colors_of(code: TextEdit, line: int) -> Array:
	var map := code.syntax_highlighter.get_line_syntax_highlighting(line)
	var text := code.get_line(line)
	var plain := code.get_theme_color("font_color")
	var out := []
	var now := plain
	for i in text.length():
		now = map[i].color if map.has(i) else now
		if text[i] != " " and text[i] != "\t":
			out.append(now.to_html())
	return out


func run_ipad() -> void:
	var scripts := EditorInterface.get_script_editor()
	for file in DirAccess.get_files_at("res://scripts"):
		if file.get_extension() != "gd":
			continue
		var path := "res://scripts/" + file
		g.open_script(path)
		g.code.show_blocks(false)
		await wait(12)
		EditorInterface.edit_script(load(path))
		await wait(6)
		var theirs: TextEdit = scripts.get_current_editor().get_base_editor()
		var ours: TextEdit = g.code.code
		var wrong := []
		for i in ours.get_line_count():
			if ours.get_line(i) != theirs.get_line(i) or colors_of(ours, i) != colors_of(theirs, i):
				wrong.append("%d: %s" % [i + 1, ours.get_line(i).strip_edges()])
		ok("colors of " + file, wrong.is_empty(), wrong.slice(0, 6))
		if file == "player.gd":
			await shot("script_colors")
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
