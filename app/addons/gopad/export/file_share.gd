@tool
extends RefCounted
## Hands a finished file to the device: the share sheet, a place to save it, or the installer.
##
## Godot can't open those pages itself, so the app around it does. It looks for GOPAD_SHARE, which
## holds "action|path", and answers in GOPAD_SHARED: "done", "cancelled" or "failed".

const Ops := preload("res://addons/gopad/file_system/file_operations.gd")


## Where finished files wait until they are shared. Android only shares what is in the app's own
## files folder.
static func folder() -> String:
	if not Ops.on_device:
		return OS.get_user_data_dir().path_join("export")
	var home := OS.get_environment("GOPAD_HOME") if Ops.android else ""
	return (home.get_base_dir() if home != "" else OS.get_cache_dir()).path_join("gopad_export")


static func clear() -> void:
	for f in DirAccess.get_files_at(folder()) if DirAccess.dir_exists_absolute(folder()) else []:
		DirAccess.remove_absolute(folder().path_join(f))


## action is "share", "save" or "install". Returns "done", "cancelled" or "failed".
static func send(shell: Control, action: String, file: String) -> String:
	if not Ops.on_device:
		return await save_on_computer(shell, file)
	OS.unset_environment("GOPAD_SHARED")
	OS.set_environment("GOPAD_SHARE", "%s|%s" % [action, file])
	var answer := ""
	while answer == "":
		await shell.get_tree().process_frame
		answer = OS.get_environment("GOPAD_SHARED")
	OS.unset_environment("GOPAD_SHARED")
	return answer


static func save_on_computer(shell: Control, file: String) -> String:
	var answer := [""]
	var on_chosen := func(good: bool, paths: PackedStringArray, _filter: int):
		answer[0] = (
			"cancelled"
			if not good or paths.is_empty()
			else "done" if DirAccess.copy_absolute(file, paths[0]) == OK else "failed"
		)
	DisplayServer.file_dialog_show(
		"Save",
		OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS),
		file.get_file(),
		false,
		DisplayServer.FILE_DIALOG_MODE_SAVE_FILE,
		["*." + file.get_extension()],
		on_chosen
	)
	while answer[0] == "":
		await shell.get_tree().process_frame
	return answer[0]
