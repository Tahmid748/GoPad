@tool
extends "res://tests/test_frames.gd"
## Tile layers: making tiles from a picture and painting with them.
## Run with --gopad-ipad --tiles.


# 8 x 4 tiles of 16; the last three are empty
func tile_pictures() -> void:
	DirAccess.make_dir_recursive_absolute("res://pictures")
	var made := []
	for k in 2:
		var im := Image.create(128, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 128:
				if (y / 16) * 8 + x / 16 < 29:
					im.set_pixel(
						x,
						y,
						(
							Color
							. from_hsv(((y / 16) * 8 + x / 16) / 32.0, .6, .9 if k == 0 else .5)
							. darkened(.25 if (x % 16) * (y % 16) % 7 == 1 else 0.0)
						)
					)
		im.save_png("res://pictures/tiles_%d.png" % k)
		made.append("res://pictures/tiles_%d.png" % k)
	await Pick.import(made)


func on_level(c: Vector2i) -> Vector2:
	return px(e().to_screen() * e().node.map_to_local(c))


func on_pal(c: Vector2i) -> Vector2:
	return px(e().pal.global_position + e().pal.rect(c).get_center())


func steps() -> int:
	return g.hist().get_history_count()


func made_ok(what: String, n: TileMapLayer, cells: Array, tile: Vector2i) -> void:
	var matches := func(c): return n.get_cell_atlas_coords(c) == tile
	var convert := func(c): return n.get_cell_atlas_coords(c)
	ok(what, cells.all(matches), cells.map(convert))


func run_ipad() -> void:
	g.frame.index = 1
	g.frame.upright = false
	g.frame.arrange()
	await wait(6)
	await tile_pictures()
	var n: TileMapLayer = await level("2D scene", "TileMapLayer")
	ok("starts at the corner", n.position == Vector2.ZERO)
	g.close_side()
	await wait(3)
	await tap(find("Tiles", g.bar))
	await wait(8)
	ok("opens", e() != null)
	await fits("empty")
	await shot("ti_empty")
	await hit("Choose a tile picture", e())
	await pick(["res://pictures/tiles_0.png"], false)
	var cut: Control = g.sheet.get_child(0).get_child(0)
	ok("guesses the tile size", cut.tile == Vector2i(16, 16) and cut.gap == 0, [cut.tile, cut.gap])
	await shot("ti_size")
	await b_in("32")
	ok("size can be chosen", cut.grid == Vector2i(4, 2), cut.grid)
	await b_in("16")
	await b_in("Make tiles")
	await wait(6)
	var a: TileSetAtlasSource = n.tile_set.get_source(0)
	ok(
		"tiles made, empty ones left out",
		(
			a.get_tiles_count() == 29
			and n.tile_set.tile_size == Vector2i(16, 16)
			and n.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		),
		a.get_tiles_count()
	)
	await fits("tiles")
	g.undo()
	await wait(3)
	ok("undo", n.tile_set == null)
	g.redo()
	await wait(6)
	ok("redo", n.tile_set != null and e().src == 0)
	# Draw
	var row := range(10, 31).map(func(x): return Vector2i(x, 12))
	var h := steps()
	await click(on_pal(Vector2i(2, 1)))
	await wait(4)
	await drag(on_level(row[0]), on_level(row[-1]))
	made_ok("a fast stroke has no holes", n, row, Vector2i(2, 1))
	ok(
		"one step",
		steps() == h + 1 and n.get_used_cells().size() == 21,
		[h, steps(), n.get_used_cells().size()]
	)
	await shot("ti_draw")
	g.undo()
	await wait(2)
	ok("undo stroke", n.get_used_cells().is_empty())
	g.redo()
	await wait(2)
	ok("redo stroke", n.get_used_cells().size() == 21)
	await drag(on_pal(Vector2i(4, 0)), on_pal(Vector2i(5, 1)))
	await wait(4)
	ok("several tiles at once", e().wide == Vector2i(2, 2))
	await click(on_level(Vector2i(20, 20)))
	ok(
		"stamp",
		(
			n.get_used_cells().size() == 25
			and n.get_cell_atlas_coords(Vector2i(19, 19)) == Vector2i(4, 0)
			and n.get_cell_atlas_coords(Vector2i(20, 20)) == Vector2i(5, 1)
		),
		n.get_used_cells().size()
	)
	await click(on_pal(Vector2i(0, 0)))
	await wait(3)
	await in_panel("Rectangle")
	await drag(on_level(Vector2i(12, 14)), on_level(Vector2i(16, 17)))
	ok("rectangle", n.get_used_cells_by_id(0, Vector2i(0, 0)).size() == 20)
	await in_panel("Line")
	await drag(on_level(Vector2i(22, 14)), on_level(Vector2i(27, 17)))
	ok(
		"line",
		(
			n.get_used_cells_by_id(0, Vector2i(0, 0)).size() == 26
			and n.get_cell_source_id(Vector2i(27, 17)) == 0
		)
	)
	await in_panel("Erase")
	await drag(on_level(Vector2i(12, 14)), on_level(Vector2i(16, 14)))
	ok("erase", n.get_used_cells_by_id(0, Vector2i(0, 0)).size() == 21)
	await in_panel("Pick")
	await click(on_level(Vector2i(15, 12)))
	await wait(3)
	ok("pick", e().tool == "Draw" and e().stamp.values() == [[0, Vector2i(2, 1), 0]], e().stamp)
	await in_panel("Fill")
	await click(on_level(Vector2i(13, 16)))
	ok(
		"fill",
		(
			n.get_used_cells_by_id(0, Vector2i(0, 0)).size() == 6
			and n.get_cell_atlas_coords(Vector2i(16, 17)) == Vector2i(2, 1)
		)
	)
	h = steps()
	await click(on_level(Vector2i(2, 2)))
	ok(
		"fill the background",
		n.get_used_cells().size() > 3000 and steps() == h + 1,
		n.get_used_cells().size()
	)
	g.undo()
	await wait(3)
	# Two fingers move the view and draw nothing
	var before: PackedByteArray = n.tile_map_data
	var s0: Vector2 = g.viewport_2d.shift
	h = steps()
	await in_panel("Draw")
	touch2(0, Vector2(400, 300), true)
	await wait(1)
	touch2(1, Vector2(500, 300), true)
	await wait(1)
	for i in 6:
		slide2(0, Vector2(400 + i * 10, 300))
		slide2(1, Vector2(500 + i * 10, 300))
		await wait(1)
	touch2(0, Vector2(450, 300), false)
	touch2(1, Vector2(550, 300), false)
	await wait(3)
	ok(
		"two fingers only move the view",
		g.viewport_2d.shift != s0 and n.tile_map_data == before and steps() == h,
		[s0, g.viewport_2d.shift]
	)
	# Solid
	await in_panel("Solid")
	await drag(on_pal(Vector2i(1, 1)), on_pal(Vector2i(2, 1)))
	await wait(4)
	ok(
		"solid tiles",
		(
			e().is_solid(Vector2i(2, 1))
			and e().is_solid(Vector2i(1, 1))
			and not e().is_solid(Vector2i(0, 0))
		)
	)
	await shot("ti_solid")
	await click(on_pal(Vector2i(1, 1)))
	await wait(4)
	ok("tap again: not solid", not e().is_solid(Vector2i(1, 1)) and e().is_solid(Vector2i(2, 1)))
	g.undo()
	await wait(3)
	ok("undo solid", e().is_solid(Vector2i(1, 1)))
	await tap(find("Add picture", e()))
	await pick(["res://pictures/tiles_1.png"], false)
	await b_in("Make tiles")
	await wait(6)
	ok(
		"second picture, still solid",
		(
			n.tile_set.get_source_count() == 2
			and e().src == 1
			and n.tile_set.get_source(0).texture.resource_path == "res://pictures/tiles_0.png"
			and (
				(
					n
					. tile_set
					. get_source(0)
					. get_tile_data(Vector2i(2, 1), 0)
					. get_collision_polygons_count(0)
				)
				== 1
			)
		)
	)
	await click(on_pal(Vector2i(3, 0)))
	await wait(3)
	await click(on_level(Vector2i(25, 22)))
	ok("draws from it", n.get_cell_source_id(Vector2i(25, 22)) == 1)
	g.frame.index = 5
	g.frame.arrange()
	await wait(6)
	await fits("mini")
	await shot("ti_mini")
	g.frame.upright = true
	g.frame.arrange()
	await wait(6)
	await fits("upright")
	await shot("ti_upright")
	g.frame.upright = false
	g.frame.index = 1
	g.frame.arrange()
	await wait(6)
	await in_panel("Done")
	await wait(4)
	g.select(null)
	var spot := func(c: Vector2i) -> Vector2: return px(g.viewport_2d.xf() * n.map_to_local(c))
	await click(spot.call(Vector2i(13, 16)))
	ok("tapping a tile selects the layer", g.sel == n, g.sel)
	var r: Rect2 = g.viewport_2d.rect_of(n)
	ok(
		"outline fits the tiles",
		r.size.is_equal_approx(Vector2(n.get_used_rect().size) * 16 * g.viewport_2d.scl),
		r
	)
	g.select(null)
	await click(spot.call(Vector2i(14, 13)))
	ok("tapping a hole does not", g.sel == null, g.sel)
	await drag(spot.call(Vector2i(13, 16)), spot.call(Vector2i(16, 18)))
	ok("dragging over tiles looks around", n.position == Vector2.ZERO)
	EditorInterface.save_scene()
	await wait(4)
	var again: Node = load(LEVEL).instantiate()
	ok(
		"saved scene works",
		(
			again.get_node("TileMapLayer").tile_map_data == n.tile_map_data
			and again.get_node("TileMapLayer").tile_set.get_physics_layers_count() == 1
		)
	)
	again.free()
	# In the game: solid tiles stop a ray, others don't, and drawing reaches it
	var code := '\tvar n = $TileMapLayer; out.count = n.get_used_cells().size(); var q = PhysicsPointQueryParameters2D.new(); var sp = n.get_world_2d().direct_space_state\n\tfor k in [["solid", Vector2i(13, 16)], ["open", Vector2i(27, 17)]]: q.position = n.map_to_local(k[1]); out[k[0]] = sp.intersect_point(q).size()'
	var d := await in_game(code)
	ok(
		"solid in the game",
		d.get("solid") == 1 and d.get("open") == 0 and d.get("count") == n.get_used_cells().size(),
		d
	)
	g.show_game(false)
	g.select(n)
	await wait(6)
	var had := n.get_used_cells().size()
	await tap(find("Tiles", g.bar))
	await wait(8)
	ok("opens beside the game", e() != null)
	await shot("ti_game")
	await click(on_level(Vector2i(30, 5)))
	await in_panel("Done")
	g.show_game(true)
	d = await spied()
	d = await spied()
	ok(
		"drawing reaches the running game",
		d.get("count") == had + 1,
		[d, n.get_used_cells().size()]
	)
	EditorInterface.stop_playing_scene()
	await wait(20)
	say("DONE fails=%d" % fails)
	g.get_tree().quit()


func touch2(i: int, p: Vector2, down: bool) -> void:
	var x := InputEventScreenTouch.new()
	x.index = i
	x.position = p
	x.pressed = down
	g.frame.device.push_input(x, true)


func slide2(i: int, p: Vector2) -> void:
	var x := InputEventScreenDrag.new()
	x.index = i
	x.position = p
	g.frame.device.push_input(x, true)
