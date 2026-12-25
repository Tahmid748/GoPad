@tool
extends RefCounted
## Packs a project into a ZIP that any Godot can open, and unpacks one into a new project.

const ProjectStore := preload("res://addons/gopad/project_manager/project_store.gd")
const Ops := preload("res://addons/gopad/file_system/file_operations.gd")
## The cache also holds saved signing passwords.
const SKIP := [".godot", ".git", "addons/gopad"]
const SKIP_IN_SOURCE := ["tests", "tools"]


## Returns what went wrong, or "". progress is called with 0 to 1, possibly from a thread, and
## returns false to stop.
static func pack(project: String, zip: String, progress := Callable()) -> String:
	var skip := SKIP + (SKIP_IN_SOURCE if ProjectStore.is_source(project) else [])
	var files := list_files(project, "", skip)
	Ops.make_dirs(zip.get_base_dir())
	var writer := ZIPPacker.new()
	if writer.open(zip) != OK:
		return "Couldn't make the ZIP file"
	var folder: String = ProjectStore.name_of(project).validate_filename().strip_edges()
	var why := ""
	for i in files.size():
		if progress.is_valid() and not progress.call(float(i) / files.size()):
			why = "Stopped"
			break
		var bytes := read_file(project, files[i])
		if (
			writer.start_file(folder.path_join(files[i])) != OK
			or writer.write_file(bytes) != OK
			or writer.close_file() != OK
		):
			why = "Couldn't write the ZIP file. Is this device full?"
			break
	if writer.close() != OK and why == "":
		why = "Couldn't write the ZIP file. Is this device full?"
	if why != "":
		DirAccess.remove_absolute(zip)
	return why


static func read_file(project: String, file: String) -> PackedByteArray:
	if file == "project.godot":
		return (
			without_gopad(FileAccess.get_file_as_string(project.path_join(file))).to_utf8_buffer()
		)
	return FileAccess.get_file_as_bytes(project.path_join(file))


## Relative paths of every file in the project.
static func list_files(project: String, folder: String, skip: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(project.path_join(folder))
	if d == null:
		return out
	d.include_hidden = true
	for f in d.get_files():
		if not d.is_link(f):
			out.append(folder.path_join(f))
	for s in d.get_directories():
		if not folder.path_join(s) in skip and not d.is_link(s):
			out.append_array(list_files(project, folder.path_join(s), skip))
	return out


## project.godot without GoPad's plugin and helper. GoPad adds them back when it opens the project.
static func without_gopad(text: String) -> String:
	text = RegEx.create_from_string("(?m)^GoPadPlay=.*\\n?").sub(text, "")
	var enabled := RegEx.create_from_string("(?m)^enabled=PackedStringArray\\((.*)\\)$").search(
		text
	)
	if enabled == null:
		return text
	var others := Array(enabled.get_string(1).split(",")).map(func(p): return p.strip_edges())
	others = others.filter(func(p): return p != "" and not "addons/gopad/" in p)
	return (
		text.left(enabled.get_start())
		+ "enabled=PackedStringArray(%s)" % ", ".join(others)
		+ text.substr(enabled.get_end())
	)


## Returns [the new project's folder, what went wrong].
static func unpack(zip: String, progress := Callable()) -> Array:
	var reader := ZIPReader.new()
	if reader.open(zip) != OK:
		return ["", "That isn't a ZIP file, or it is damaged"]
	var root: Variant = project_root(reader.get_files())
	if root == null:
		return ["", "There is no Godot project in that ZIP file"]
	var top: String = root
	var in_project := func(f): return f.begins_with(top) and not f.ends_with("/")
	var files := Array(reader.get_files()).filter(in_project)
	files = files.map(func(f): return f.trim_prefix(top))
	if not files.all(is_safe):
		return ["", "That ZIP file would put files outside the project, so it wasn't opened"]
	var name: String = top.trim_suffix("/").get_file()
	var to: String = ProjectStore.free_folder(name if name != "" else zip.get_file().get_basename())
	var half := to + ".new"
	var why := ""
	for i in files.size():
		if progress.is_valid():
			progress.call(float(i) / files.size())
		if files[i].begins_with(".godot/") or files[i].begins_with(".git/"):
			continue
		var target: String = half.path_join(files[i])
		Ops.make_dirs(target.get_base_dir())
		var out := FileAccess.open(target, FileAccess.WRITE)
		if out == null or not out.store_buffer(reader.read_file(top + files[i])):
			why = "Couldn't unpack it. Is this device full?"
			break
	reader.close()
	if why == "":
		why = ProjectStore.trouble(half)
	if why == "" and DirAccess.rename_absolute(half, to) != OK:
		why = "Couldn't unpack it"
	if why != "":
		remove(half)
		return ["", why]
	return [to, ""]


## The folder in the ZIP that holds project.godot, ending in "/", "" for the top, or null.
static func project_root(files: PackedStringArray) -> Variant:
	var found: Variant = null
	for f in files:
		if f.get_file() == "project.godot" and not "addons/" in f:
			var folder := f.trim_suffix("project.godot")
			if found == null or folder.count("/") < found.count("/"):
				found = folder
	return found


static func is_safe(file: String) -> bool:
	return not (file.begins_with("/") or "\\" in file or ":" in file or ".." in file.split("/"))


static func remove(folder: String) -> void:
	var d := DirAccess.open(folder)
	if d == null:
		return
	d.include_hidden = true
	for f in d.get_files():
		d.remove(f)
	for s in d.get_directories():
		remove(folder.path_join(s))
	DirAccess.remove_absolute(folder)
