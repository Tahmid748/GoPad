@tool
extends EditorExportPlugin
## Reaches Godot's own exporters and keeps GoPad out of what they make.
##
## Godot has no way for a script to ask for its exporters, but it hands each of them to an export
## plugin like this one.

const ProjectStore := preload("res://addons/gopad/project_manager/project_store.gd")
const OWN := "res://addons/gopad/"
const HELPER := "autoload/GoPadPlay"
const COMPRESSION := "rendering/textures/vram_compression/import_"
const PLUGINS := "editor_plugins/enabled"

var platforms := {}
var include: Array = []
var exclude: Array = []
var features := PackedStringArray()
var notices := ""


## Plugins work in the order of their names, and Godot's own for scripts must not come first.
func _get_name() -> String:
	return "0 GoPad"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	platforms[platform.get_os_name()] = platform
	return true


func _get_export_options(platform: EditorExportPlatform) -> Array[Dictionary]:
	platforms[platform.get_os_name()] = platform
	return []


func _get_export_features(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	return features


func _export_begin(_f: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
	if notices:
		add_file("res://LICENSES.txt", notices.to_utf8_buffer(), false)
	if include:
		add_others("res://")


func _export_file(path: String, _type: String, _f: PackedStringArray) -> void:
	if path.begins_with(OWN) or matches(path, exclude):
		skip()


## Files that Godot doesn't know, such as .txt, are only exported when asked for.
func add_others(folder: String) -> void:
	for f in DirAccess.get_files_at(folder):
		var path := folder.path_join(f)
		if (
			matches(path, include)
			and not matches(path, exclude)
			and not ResourceLoader.exists(path)
		):
			add_file(path, FileAccess.get_file_as_bytes(path), false)
	for d in DirAccess.get_directories_at(folder):
		if not d.begins_with(".") and not (folder.path_join(d) + "/").begins_with(OWN):
			add_others(folder.path_join(d))


## Filters work as in Godot: *.txt or data/*
static func matches(path: String, filters: Array) -> bool:
	return filters.any(func(x): return path.matchn(x) or path.trim_prefix("res://").matchn(x))


static func filters_of(text: String) -> Array:
	var all := Array(text.split(",", false)).map(func(x): return x.strip_edges())
	return all.filter(func(x): return x != "")


func preset(system: String) -> EditorExportPreset:
	return platforms[system].create_preset() if platforms.has(system) else null


## Pictures on 3D models are stored the way a graphics chip wants them, and computers want something
## else than phones. Godot only makes what this device needs, so make the others too.
func prepare(formats: Array) -> void:
	var again := PackedStringArray()
	for format in formats:
		var long: String = {"s3tc": "s3tc_bptc", "etc2": "etc2_astc"}[format]
		var missing := without_format("res://", '"%s"' % long)
		if missing:
			ProjectSettings.set_setting(COMPRESSION + long, true)
			ProjectSettings.save()
			again.append_array(missing)
	if again:
		EditorInterface.get_resource_filesystem().reimport_files(again)


func without_format(folder: String, format: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(folder):
		if f.get_extension() == "import":
			var text := FileAccess.get_file_as_string(folder.path_join(f))
			if '"vram_texture": true' in text and not format in text:
				out.append(folder.path_join(f.get_basename()))
	for d in DirAccess.get_directories_at(folder):
		if not d.begins_with(".") and folder.path_join(d) + "/" != OWN:
			out.append_array(without_format(folder.path_join(d), format))
	return out


## Exports with the settings in values. Returns what went wrong, or "".
func export(system: String, values: Dictionary, file: String) -> String:
	var made := preset(system)
	if made == null:
		return "This version of GoPad Engine can't export for " + system
	for k in values:
		if made.has(k):
			made.set(k, values[k])
	include = filters_of(values.get("include_filter", ""))
	exclude = filters_of(values.get("exclude_filter", ""))
	if ProjectStore.is_source(ProjectStore.here()):
		exclude += ["tests/*", "tools/*"]
	features = PackedStringArray(filters_of(values.get("custom_features", "")))
	var platform: EditorExportPlatform = platforms[system]
	platform.clear_messages()
	var before := hide_gopad()
	var error: Error
	if file.get_extension() == "pck":
		error = platform.export_pack(made, false, file)
	else:
		error = platform.export_project(made, false, file, 0, false)
	show_gopad(before)
	var said := PackedStringArray()
	for i in platform.get_message_count():
		if platform.get_message_type(i) == EditorExportPlatform.EXPORT_MESSAGE_ERROR:
			said.append(platform.get_message_text(i))
	if error == OK and said.is_empty():
		return ""
	return "\n".join(said) if said else "Godot couldn't export it (%s)" % error_string(error)


## The project's settings go into the game, so GoPad's own are taken out of them meanwhile.
## Nothing is saved.
static func hide_gopad() -> Dictionary:
	var before := {}
	for k in [HELPER, PLUGINS]:
		if ProjectSettings.has_setting(k):
			before[k] = [ProjectSettings.get_setting(k), ProjectSettings.get_order(k)]
	ProjectSettings.set_setting(HELPER, null)
	ProjectSettings.set_setting(PLUGINS, null)
	return before


static func show_gopad(before: Dictionary) -> void:
	for k in before:
		ProjectSettings.set_setting(k, before[k][0])
		ProjectSettings.set_order(k, before[k][1])
