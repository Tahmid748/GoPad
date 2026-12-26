@tool
extends RefCounted
## Makes every kind of game inside the real iPad app. run_simulator.sh puts this into the project's
## tests folder and starts it with --gopad-test --exports.

const ExportPage := preload("res://addons/gopad/export/export_page.gd")
const Share := preload("res://addons/gopad/export/file_share.gd")
const Targets := preload("res://addons/gopad/export/export_targets.gd")


func run(shell: Control) -> void:
	var tree := shell.get_tree()
	tree.create_timer(1500).timeout.connect(func(): print("EXPORT took too long ", self))
	await tree.create_timer(12).timeout
	for k in Targets.LIST:
		if k == "ios":  # try_player.sh does this one
			continue
		var at := Time.get_ticks_msec()
		var page: Control = ExportPage.show_in(shell)
		await page.make(k)
		var made := DirAccess.get_files_at(Share.folder())
		var good: bool = made.size() == 1 and shell.sheet.visible
		var size: int = FileAccess.get_size(Share.folder().path_join(made[0])) if good else 0
		print(
			(
				"EXPORT %s %s %s, %.1f s"
				% [
					k,
					"made" if good else "FAILED",
					String.humanize_size(size),
					(Time.get_ticks_msec() - at) / 1000.0
				]
			)
		)
	print("EXPORTS DONE")
