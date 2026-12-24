@tool
extends "res://addons/gopad/files_panel.gd"
# The game stopped on a mistake. Godot explains it in a panel that GoPad hides, so say it here and lead to the line.

static func say(s: Control, reason: String, steps: Array) -> void:
	var p: PanelContainer = load("res://addons/gopad/mistake.gd").new(); p.shell = s
	var mine := steps.filter(func(f): return String(f.file).begins_with("res://") and not Ops.inside(f.file, "res://addons") and FileAccess.file_exists(f.file)); p.tell(reason, mine[0] if mine else {}); s.show_sheet(p)

func tell(reason: String, at: Dictionary) -> void:
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", int(8 * UI.S))
	if at: v.add_child(UI.label("%s, line %d" % [Ops.title(at.file), at.line], 16, UI.ACCENT, true))
	var l := UI.label(reason.strip_edges().trim_prefix("Parser Error: ").trim_prefix("Parse Error: "), 16); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(l)
	if at: v.add_child(line("Show me the line", "code", func(): EditorInterface.stop_playing_scene(); shell.sheet.hide(); shell.open_script(at.file); shell.code.show_line(int(at.line) - 1), "main"))
	v.add_child(line("Keep playing", "play", func(): shell.sheet.hide(); shell.live.go_on(); shell.show_game(true)))
	v.add_child(line("Stop the game", "stop", func(): EditorInterface.stop_playing_scene(); shell.sheet.hide()))
	page("Your game hit a mistake", Callable(), [], v)
