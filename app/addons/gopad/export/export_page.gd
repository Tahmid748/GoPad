@tool
extends "res://addons/gopad/gui/page.gd"
## Turns the project into something to share: pick a target, wait, then share or save the result.

const Archive := preload("res://addons/gopad/export/project_archive.gd")
const Share := preload("res://addons/gopad/export/file_share.gd")
const ProjectStore := preload("res://addons/gopad/project_manager/project_store.gd")
const Loading := preload("res://addons/gopad/gui/loading_screen.gd")

var working := false


static func open(for_shell: Control) -> void:
	var p: PanelContainer = load("res://addons/gopad/export/export_page.gd").new()
	p.shell = for_shell
	for_shell.show_sheet(p)
	p.home()


func home() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * UI.scale))
	v.add_child(detail_line("Project ZIP", "folder", "For GoPad or Godot", pack_project))
	page("Export", Callable(), [], UI.scroll(v))


func pack_project() -> void:
	if working:
		return
	shell.keep_all()
	EditorInterface.save_all_scenes()
	Share.clear()
	var project: String = ProjectStore.here()
	var name: String = ProjectStore.name_of(project).validate_filename().strip_edges()
	var file := Share.folder().path_join((name if name != "" else "Project") + ".zip")
	var job := func(progress): return Archive.pack(project, file, progress)
	var why: String = await run("Packing " + name, job)
	if why == "":
		finished(file)
	else:
		shell.toast(why)


## Runs a slow job in a thread behind a loading screen. The job gets a function to report progress
## to, and returns what went wrong, or "".
func run(title: String, job: Callable) -> Variant:
	working = true
	var over := Loading.over(shell, title)
	await over.seen()
	var part := [0.0]
	var report := func(p: float) -> bool:
		part[0] = p
		return true
	var thread := Thread.new()
	thread.start(job.bind(report))
	while thread.is_alive():
		over.to(part[0])
		await shell.get_tree().process_frame
	var out: Variant = thread.wait_to_finish()
	over.done()
	working = false
	return out


func finished(file: String) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * UI.scale))
	var size := String.humanize_size(FileAccess.get_size(file))
	v.add_child(UI.label("%s, %s" % [file.get_file(), size], 16, UI.SUB))
	if Ops.on_device:
		v.add_child(line("Share", "export", send.bind("share", file), "main"))
	# On iPhone and iPad, the share sheet can also save.
	if Ops.android or not Ops.on_device:
		v.add_child(line("Save", "save", send.bind("save", file)))
	page("Ready", home, [], v)


func send(action: String, file: String) -> void:
	var answer: String = await Share.send(shell, action, file)
	if answer == "failed":
		shell.toast(
			"Couldn't save it. Is this device full?" if action == "save" else "Couldn't share it"
		)
	elif answer == "done" and action == "save":
		shell.toast("Saved")
