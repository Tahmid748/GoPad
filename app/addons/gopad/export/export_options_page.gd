@tool
extends RefCounted
## Every option Godot has for a target, by section. What GoPad can't use says why.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Row := preload("res://addons/gopad/inspector/property_row.gd")
const Presets := preload("res://addons/gopad/export/export_presets.gd")
const Targets := preload("res://addons/gopad/export/export_targets.gd")
const FilePicker := preload("res://addons/gopad/file_system/file_picker.gd")
const NAMES := {
	"vram_texture_compression": "Textures",
	"texture_format": "Textures",
	"html": "Web page",
	"progressive_web_app": "Install as an app",
	"application": "Game",
	"variant": "Threads and extensions",
	"codesign": "Signing",
	"custom_template": ""
}
const LABELS := {
	"exclude_filter": "Files to leave out, such as sketches/*",
	"custom_features": "Feature tags, for scripts that ask for them",
	"texture_format/s3tc_bptc": "For computers",
	"texture_format/etc2_astc": "For phones and tablets",
	"vram_texture_compression/for_desktop": "For computers",
	"vram_texture_compression/for_mobile": "For phones and tablets",
	"html/custom_html_shell": "Page around the game",
	"html/head_include": "Extra HTML for the head",
	"application/short_version": "Version, if not the project's",
	"application/version": "Build number",
	"application/bundle_identifier": "App ID, such as org.example.game"
}


static func open(shell: Control, target: String) -> void:
	var t: Dictionary = Targets.LIST[target]
	var preset: EditorExportPreset = shell.exporters.preset(t.system)
	var values := Presets.load_values(t.preset)
	var fixed := Targets.options(target)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * UI.scale))
	var page: PanelContainer = load("res://addons/gopad/gui/page.gd").new()
	page.shell = shell
	var section := ""
	var closed := {}
	add_row(v, shell, target, {"name": "exclude_filter", "type": TYPE_STRING}, values, "")
	add_row(v, shell, target, {"name": "custom_features", "type": TYPE_STRING}, values, "")
	for p in preset.get_property_list() if preset else []:
		if not p.usage & PROPERTY_USAGE_EDITOR or not "/" in p.name:
			continue
		var group: String = p.name.get_slice("/", 0)
		if NAMES.get(group, "x") == "":
			continue
		var why := Targets.why_not(p.name)
		if why != "" or fixed.has(p.name):
			var title: String = NAMES.get(group, group.capitalize())
			if why != "" and not closed.has(title):
				closed[title] = why
			continue
		if group != section:
			section = group
			v.add_child(UI.label(NAMES.get(group, group.capitalize()), 17, UI.INK, true))
		var now: Variant = values.get(p.name, preset.get(p.name))
		add_row(v, shell, target, p, values, now)
	if closed:
		v.add_child(UI.label("Not possible here", 17, UI.INK, true))
		for k in closed:
			var l := UI.label(
				"%s: %s" % [k, closed[k].left(1).to_lower() + closed[k].substr(1)], 15, UI.SUB
			)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = page.wide() - 64 * UI.scale
			v.add_child(l)
	shell.show_sheet(page)
	var back := func():
		load("res://addons/gopad/export/export_page.gd").show_in(shell).target_page(target)
	page.page(t.title + " settings", back, [], UI.scroll(v))


static func add_row(
	v: Control, shell: Control, target: String, p: Dictionary, values: Dictionary, now: Variant
) -> void:
	var last: String = p.name.get_slice("/", p.name.get_slice_count("/") - 1)
	var label: String = LABELS.get(p.name, last.capitalize())
	if not "/" in p.name:
		now = values[p.name]
	var keep := func(x: Variant): Presets.save_value(Targets.LIST[target].preset, p.name, x)
	var hint: int = p.get("hint", 0)
	var row: Control
	if p.type == TYPE_BOOL:
		row = Row.Switch.new()
		row.setup(label)
	elif hint == PROPERTY_HINT_ENUM:
		row = Row.Choice.new()
		row.setup(Shown.new(shell), label, choices(p))
		var choice: Control = row
		row.changed.connect(func(x): choice.show_value(x))
	elif p.type == TYPE_COLOR:
		row = Row.Tint.new()
		row.setup(label)
	elif p.type in [TYPE_INT, TYPE_FLOAT]:
		row = Row.NumberField.new()
		row.step = 1.0 if p.type == TYPE_INT else .1
		row.bar = true
		row.setup(label)
	elif hint in [PROPERTY_HINT_FILE, PROPERTY_HINT_GLOBAL_FILE, PROPERTY_HINT_FILE_PATH]:
		row = picture_row(shell, target, p, now, label, keep)
		v.add_child(row)
		return
	elif p.type == TYPE_STRING:
		row = Row.Words.new()
		row.setup(label, hint == PROPERTY_HINT_MULTILINE_TEXT)
	else:
		return
	row.show_value(now)
	row.changed.connect(func(x): keep.call(int(x) if p.type == TYPE_INT else x))
	v.add_child(row)


## [label, value] of a hint such as "Small,Large:5"
static func choices(p: Dictionary) -> Array:
	var out := []
	var next := 0
	for c in p.hint_string.split(","):
		var name: String = c.get_slice(":", 0)
		if ":" in c:
			next = c.get_slice(":", 1).to_int()
		out.append([name, name if p.type == TYPE_STRING else next])
		next += 1
	return out


static func picture_row(
	shell: Control, target: String, p: Dictionary, now: Variant, label: String, keep: Callable
) -> Control:
	var again := open.bind(shell, target)
	if not ("png" in p.hint_string or "svg" in p.hint_string or "webp" in p.hint_string):
		var words := Row.Words.new()
		words.setup(label + ", a file in res://", false)
		words.show_value(now)
		words.changed.connect(keep)
		return words
	var chosen := func(paths: Array):
		if paths:
			keep.call(paths[0])
		again.call()
	var none := func():
		keep.call("")
		again.call()
	var row := Row.Thing.new()
	row.setup(label, func(): FilePicker.pick(shell, "Picture", chosen), none, "image")
	row.show_value(
		load(now) if now is String and now != "" and ResourceLoader.exists(now) else null
	)
	return row


## What a Choice asks for its page.
class Shown:
	extends Control
	var shell: Control

	func _init(s: Control = null) -> void:
		shell = s
