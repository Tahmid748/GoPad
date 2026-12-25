extends SceneTree
## Puts a game into the player outside GoPad, for try_player.sh:
## godot --headless --path app --script <this file> -- player.zip game.pck icon.png out.ipa

const IosApp := preload("res://addons/gopad/export/ios_app.gd")


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var about := {
		"name": "Tom & Jo's <game>",
		"id": "org.gopad.trygame",
		"version": "1.2",
		"build": "3",
		"turn": DisplayServer.SCREEN_SENSOR_LANDSCAPE,
		"more": "<key>GoPadTest</key><true/>"
	}
	var why := IosApp.make(a[0], a[1], about, Image.load_from_file(a[2]), "Licenses", a[3])
	print("Packed: ", why)
	quit(1 if why else 0)
