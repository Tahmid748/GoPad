@tool
extends "res://tests/test_fingers.gd"
## Lists, two fingers, slow drags, Scenes, blocks and the game's own stick.
## Run with --fingers2, for iPad or iPhone Mode.


func run_ipad() -> void:
	await wait(20)
	for up in [true, false]:
		var t := "up " if up else "side "
		g.frame.upright = up
		g.frame.arrange()
		await wait(10)
		g.select(null)
		var r: Node = g.root()
		await nodes_list(t)
		await others(t, r)
		await scenes_page(t)
		await blocks(t)
		await flat(t)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()
