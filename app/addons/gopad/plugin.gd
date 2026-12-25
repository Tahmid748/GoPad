@tool
extends EditorPlugin

const HELPER := "GoPadPlay"
const HELPER_PATH := "res://addons/gopad/run/game_helper.gd"

var shell: Control
var frame: Control


func _enter_tree() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if ProjectSettings.get_setting("autoload/" + HELPER, "") != "*" + HELPER_PATH:
		add_autoload_singleton(HELPER, HELPER_PATH)
	shell = preload("res://addons/gopad/editor_shell.gd").new()
	shell.plugin = self
	var is_device_mode := func(a):
		return a.begins_with("--gopad-ipad") or a.begins_with("--gopad-iphone")
	if Array(OS.get_cmdline_user_args()).any(is_device_mode):
		frame = preload("res://addons/gopad/simulator/device_frame.gd").new()
		EditorInterface.get_base_control().add_child(frame)
		frame.host(shell)
	else:
		EditorInterface.get_base_control().add_child(shell)
	scene_changed.connect(shell.on_scene_changed)
	add_debugger_plugin(shell.live)
	add_export_plugin(shell.exporters)
	get_undo_redo().version_changed.connect(shell.count_change)
	for s in ["history_changed", "version_changed"]:
		get_undo_redo().connect(s, shell.live.sync, CONNECT_DEFERRED)


func _run_scene(_scene: String, args: PackedStringArray) -> PackedStringArray:
	if not is_instance_valid(shell) or not shell.stage.visible:
		return args
	# Tests are silent.
	if "--gopad-test" in OS.get_cmdline_user_args():
		args.append_array(["--audio-driver", "Dummy"])
	var level: Node = shell.root()
	args.append_array(
		[
			"--",
			"--gopad-game=" + (frame.key if is_instance_valid(frame) else "window"),
			"--gopad-level=" + (level.scene_file_path if level else "")
		]
	)
	if "--gopad-test" in OS.get_cmdline_user_args():
		args.append("--gopad-test")
	return args


func _get_breakpoints() -> PackedStringArray:
	return shell.live.stop_list() if is_instance_valid(shell) else PackedStringArray()


func _exit_tree() -> void:
	if is_instance_valid(shell):
		remove_debugger_plugin(shell.live)
		remove_export_plugin(shell.exporters)
		shell.close()
		(frame if is_instance_valid(frame) else shell).queue_free()
