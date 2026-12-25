@tool
extends "res://tests/test_model.gd"
## Takes the screenshots in docs/images. Run with --gopad-ipad or --gopad-iphone --screenshots.


## Saves the device alone, with see-through corners.
func snap_device(name: String) -> void:
	await wait(12)
	RenderingServer.force_draw()
	var image := w.get_texture().get_image()
	var body := Rect2i(g.frame.body.intersection(Rect2(Vector2.ZERO, w.size)))
	image = image.get_region(body)
	image.convert(Image.FORMAT_RGBA8)
	var corner := int(g.frame.outer_corner()) + 1
	var middle := Vector2(body.size) / 2
	var half := middle
	var radius: float = g.frame.outer_corner()
	for y in body.size.y:
		for x in body.size.x:
			var from_edge := Vector2i(mini(x, body.size.x - 1 - x), mini(y, body.size.y - 1 - y))
			if from_edge.x > corner or from_edge.y > corner:
				continue
			var p := (Vector2(x + .5, y + .5) - middle).abs() - half + Vector2.ONE * radius
			var outside := p.max(Vector2.ZERO).length() - radius
			var color := image.get_pixel(x, y)
			color.a = clampf(.5 - outside, 0, 1)
			image.set_pixel(x, y, color)
	image.save_png(OUT + name + ".png")


func open_level(name: String) -> void:
	g.open_scene("res://templates/%s.tscn" % name)
	for i in 100:
		await g.get_tree().create_timer(.1).timeout
		if g.root() and name in g.root().scene_file_path and g.opening == "":
			break
	await wait(20)


func look(at: Vector3, distance: float, turn: float, tilt: float) -> void:
	var v: Control = g.viewport_3d
	v.target = at
	v.dist = distance
	v.yaw = turn
	v.tilt = tilt
	v.aim()


func run(shell: Control) -> void:
	g = shell
	w = g.get_window()
	DirAccess.make_dir_recursive_absolute(OUT)
	FileAccess.open(OUT + "log.txt", FileAccess.WRITE).close()
	g.get_tree().create_timer(55).timeout.connect(
		func():
			say("TIMED OUT")
			g.get_tree().quit()
	)
	await wait(60)
	w.gui_embed_subwindows = true
	await take()
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func take() -> void:
	await wait(20)
	var phone: bool = g.UI.phone
	var prefix := "phone_" if phone else ""
	await open_level("platformer_3d")
	g.set_flat(false)
	g.select(null)
	look(Vector3(.6, .8, 5) if phone else Vector3(.6, .6, 1.2), 11 if phone else 13, .45, .42)
	await wait(10)
	g.select(g.root().get_node("Alligator"))
	await wait(8)
	await snap_device(prefix + "level")
	g.open_script("res://scripts/alligator.gd")
	await wait(12)
	g.code.show_blocks(true)
	await wait(12)
	await snap_device(prefix + "blocks")
	g.code.leave()
	await wait(6)
	if phone:
		return
	await open_level("platformer_2d")
	g.set_flat(true)
	g.select(null)
	await wait(12)
	g.select(g.root().get_node("Alligator"))
	await wait(6)
	await snap_device("level_2d")
	await open_level("island")
	g.set_flat(false)
	g.add_at = g.viewport_3d.cam.unproject_position(Vector3(4, 0, 3))
	g.add_object("res://objects/cube.tscn")
	await wait(6)
	g.reshape(g.sel)
	await wait(12)
	var top := face_to(Vector3.UP)
	await click(on_face(top))
	await pull(g.model_viewport.arrows().keys()[0], .6)
	await wait(12)
	await snap_device("reshape")
