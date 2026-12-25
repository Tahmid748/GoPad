@tool
extends "res://addons/gopad/gui/page.gd"
## Shown when the game stops on an error. Replaces Godot's debugger panel, which the shell covers,
## and links to the failing line.


static func say(s: Control, reason: String, steps: Array) -> void:
	var p: PanelContainer = load("res://addons/gopad/debugger/error_report.gd").new()
	p.shell = s
	p.tell(reason, steps)
	s.show_sheet(p)


func tell(reason: String, steps: Array) -> void:
	var at: Dictionary = steps[0] if steps else {}
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(8 * UI.scale))
	if at:
		v.add_child(UI.label("%s, line %d" % [Ops.title(at.file), at.line], 16, UI.BAD, true))
	var l := UI.label(reason, 16)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	if at:
		var on_code := func():
			shell.sheet.hide()
			shell.code.pause.show_steps(steps, reason)
		v.add_child(line("Show me the line", "code", on_code, "main"))
	v.add_child(line("Keep playing", "play", shell.go_on))
	var on_stop := func():
		EditorInterface.stop_playing_scene()
		shell.sheet.hide()
	v.add_child(line("Stop the game", "stop", on_stop))
	page("Your game hit a mistake", Callable(), [], v)
