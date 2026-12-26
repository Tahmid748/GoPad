@tool
extends SyntaxHighlighter
## Colors code exactly as Godot's own script editor does, with its highlighter and its settings.
##
## Godot tells its highlighter which script is open, but add-ons can't. So the names that the
## script gets from its class, such as position, are colored here.

const FROM := "text_editor/theme/highlighting/"
const EDITOR_COLORS := {
	"font_color": "text_color",
	"font_selected_color": "text_selected_color",
	"caret_color": "caret_color",
	"line_number_color": "line_number_color",
	"current_line_color": "current_line_color",
	"selection_color": "selection_color",
	"brace_mismatch_color": "brace_mismatch_color",
	"word_highlighted_color": "word_highlighted_color",
	"search_result_color": "search_result_color",
	"search_result_border_color": "search_result_border_color",
}

var godot := GDScriptSyntaxHighlighter.new()
var names := {}  # name: its color
var word := RegEx.create_from_string("(?<![\\w.$%&^])[A-Za-z_]\\w*")


static func setting(name: String) -> Color:
	return EditorInterface.get_editor_settings().get_setting(FROM + name)


func use_on(code: CodeEdit) -> void:
	for k in EDITOR_COLORS:
		code.add_theme_color_override(k, setting(EDITOR_COLORS[k]))
	code.syntax_highlighter = godot  # It stays connected to the text after the next line.
	code.syntax_highlighter = self


## Reads the names from a script without mistakes in it.
func learn(script: Script) -> void:
	var member := setting("member_variable_color")
	var base := script.get_instance_base_type()
	names.clear()
	for list: Array in [
		ClassDB.class_get_property_list(base),
		ClassDB.class_get_signal_list(base),
		ClassDB.class_get_method_list(base),
		script.get_script_property_list(),
		script.get_script_signal_list(),
		script.get_script_method_list(),
	]:
		for x: Dictionary in list:
			if not x.get("usage", 0) & (PROPERTY_USAGE_CATEGORY | PROPERTY_USAGE_GROUP):
				names[x.name] = member
	for x in ClassDB.class_get_integer_constant_list(base):
		names[x] = member
	for x in ClassDB.class_get_enum_list(base):
		names[x] = setting("engine_type_color")
	var from := script
	while from:
		for x in from.get_script_constant_map():
			names[String(x)] = member
		from = from.get_base_script()
	update_cache()


func _update_cache() -> void:
	godot.update_cache()


func _get_line_syntax_highlighting(line: int) -> Dictionary:
	var had := godot.get_line_syntax_highlighting(line)
	var plain := get_text_edit().get_theme_color("font_color")
	var text := get_text_edit().get_line(line)
	var out := had.duplicate()
	for m in word.search_all(text):
		if not names.has(m.get_string()):
			continue
		var now := plain
		for at: int in had:
			if at <= m.get_start():
				now = had[at].color
		if now == plain:
			out[m.get_start()] = {"color": names[m.get_string()]}
			if not out.has(m.get_end()):
				out[m.get_end()] = {"color": plain}
	out.sort()
	return out
