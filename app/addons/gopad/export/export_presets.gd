@tool
extends RefCounted
## Export settings, kept in export_presets.cfg the way Godot does, so a computer can go on with them.

const FILE := "res://export_presets.cfg"
## What Godot keeps next to a preset's options.
const GENERAL := {"include_filter": "", "exclude_filter": "", "custom_features": ""}


## Only what differs from Godot's own defaults.
static func load_values(system: String) -> Dictionary:
	var file := ConfigFile.new()
	var section := find(file, system)
	var out := GENERAL.duplicate()
	if section == "":
		return out
	for k in GENERAL:
		out[k] = file.get_value(section, k, GENERAL[k])
	if file.has_section(section + ".options"):
		for k in file.get_section_keys(section + ".options"):
			out[k] = file.get_value(section + ".options", k)
	return out


static func save_value(system: String, key: String, value: Variant) -> void:
	var file := ConfigFile.new()
	var section := find(file, system)
	if section == "":
		var i := 0
		while file.has_section("preset.%d" % i):
			i += 1
		section = "preset.%d" % i
		file.set_value(section, "name", system)
		file.set_value(section, "platform", system)
		file.set_value(section, "runnable", true)
		file.set_value(section, "export_filter", "all_resources")
		for k in GENERAL:
			file.set_value(section, k, GENERAL[k])
	file.set_value(section if GENERAL.has(key) else section + ".options", key, value)
	file.save(FILE)


## The first preset for that system, or "".
static func find(file: ConfigFile, system: String) -> String:
	file.load(FILE)
	var i := 0
	while file.has_section("preset.%d" % i):
		if file.get_value("preset.%d" % i, "platform", "") == system:
			return "preset.%d" % i
		i += 1
	return ""
