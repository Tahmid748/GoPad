@tool
extends "res://addons/gopad/scene/editors/docked_editor.gd"
# Tiles: choose tiles from a picture and paint them into a TileMapLayer with a finger.

const Pick := preload("res://addons/gopad/file_system/file_picker.gd")
const Cut := preload("res://addons/gopad/scene/editors/sprite_sheet_slicer.gd")
const Sheet := preload("res://addons/gopad/scene/editors/sprite_sheet_view.gd")
const TOOLS := [
	["Draw", "brush"],
	["Line", "edge"],
	["Rectangle", "panel"],
	["Fill", "color"],
	["Erase", "x"],
	["Pick", "point"],
	["Solid", "cube"]
]
const EMPTY := [-1, Vector2i(-1, -1), 0]
var tool := "Draw"
var src := -1  # the picture on show, as an id in the tile set
var pal: Sheet = Sheet.new()
var picked := Rect2i()  # chosen tiles in the picture
var from := Vector2i.ZERO
var stamp := {}  # place in the stamp -> [picture, tile, variant]
var wide := Vector2i.ONE  # size of the stamp
var before := PackedByteArray()
var old := {}  # what this stroke replaced
var drawing := false
var began := Vector2i.ZERO
var last := Vector2i.ZERO
var marks := {}  # tiles being made solid, or not, by this finger
var hard := true
var built := []


func start() -> String:
	pal.big = 44
	pal.custom_minimum_size = Vector2(200, 168) * UI.S
	pal.size_flags_horizontal = SIZE_EXPAND_FILL
	pal.over = draw_palette
	pal.pressed.connect(press)
	pal.slid.connect(slide)
	pal.lifted.connect(lift)
	open_panel()
	refresh()
	return ""


func stop() -> void:
	if drawing:
		finish(false)
	if pal.get_parent() == null:
		pal.queue_free()


# a new layer starts at the top left of the game screen, filling the width
func bring_in() -> void:
	for i in 3:
		await get_tree().process_frame
	if (
		not is_inside_tree()
		or shell.editor != self
		or not is_instance_valid(node)
		or not node.is_inside_tree()
	):
		return
	var v: Control = shell.v2
	var room := Rect2(
		Vector2(20, 80) * UI.S, Vector2(size.x - 40 * UI.S, panel.position.y - 96 * UI.S)
	)
	var r: Rect2 = v.rect_of(node)
	if not node.get_used_rect().has_area():
		v.scl = room.size.x / v.screen().x
		v.shift = room.position
		v.apply()
	elif not r.intersects(room.grow(-40 * UI.S)):
		v.pan(room.get_center() - r.get_center())


func sources() -> Array:
	var out := []
	var ts: TileSet = node.tile_set
	if ts:
		for i in ts.get_source_count():
			var s := ts.get_source(ts.get_source_id(i))
			if s is TileSetAtlasSource and s.texture:
				out.append(ts.get_source_id(i))
	return out


func source() -> TileSetAtlasSource:
	return (
		node.tile_set.get_source(src) as TileSetAtlasSource
		if node.tile_set and node.tile_set.has_source(src)
		else null
	)


# ---- The panel ----
func refresh() -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var all := sources()
	if not src in all:
		src = all[0] if all else -1
		stamp = {}
		picked = Rect2i()
	var s := source()
	if s:
		pal.show_picture(
			s.texture, s.texture_region_size, s.get_atlas_grid_size(), s.margins, s.separation
		)
		if stamp.is_empty() and s.get_tiles_count():
			var c := s.get_tile_id(0)
			take(Rect2i(c, Vector2i.ONE))
	var now := [node.tile_set, src, tool, node.texture_filter, node.name]
	if now != built:
		built = now
		build()
	pal.queue_redraw()
	shell.v2.overlay.queue_redraw()


func build() -> void:
	if pal.get_parent():
		pal.get_parent().remove_child(pal)
	if src == -1:
		fill(
			[
				UI.row([title(node.name), UI.gap(), done_button()]),
				UI.row(
					[
						choice(
							"Choose a tile picture",
							"One picture with all the tiles in it, side by side",
							"grid",
							add_picture
						)
					]
				)
			]
		)
		return
	var sharp: bool = node.texture_filter == TEXTURE_FILTER_NEAREST
	var top := [title(node.name)]
	var all := sources()
	if all.size() > 1:
		for id in all:
			var callback := func():
				src = id
				stamp = {}
				picked = Rect2i()
				refresh()
			var b := UI.button("", "", callback, "on" if id == src else "fill")
			b.icon = node.tile_set.get_source(id).texture
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.custom_minimum_size = Vector2(56, 46) * UI.S
			b.tooltip_text = "Tile picture %d" % (all.find(id) + 1)
			b.texture_filter = TEXTURE_FILTER_NEAREST
			top.append(b)
			for k in ["normal", "hover", "pressed"]:
				b.add_theme_color_override("icon_%s_color" % k, Color.WHITE)
	var on_sharp_pixels := func(on):
		shell.set_prop(
			"Sharp pixels",
			node,
			{"texture_filter": TEXTURE_FILTER_NEAREST if on else TEXTURE_FILTER_PARENT_NODE}
		)
	top.append_array(
		[
			UI.button("Add picture", "plus", add_picture),
			UI.gap(),
			toggle("Sharp pixels", sharp, on_sharp_pixels),
			done_button()
		]
	)
	var tools := TOOLS.map(
		func(t):
			var callback_3 := func():
				tool = t[0]
				refresh()
			return UI.button(t[0], t[1], callback_3, "on" if tool == t[0] else "fill")
	)
	var say: String = (
		{
			"Solid":
			"Tap tiles in the picture to make them solid. Players can't walk through solid tiles.",
			"Pick": "Tap a tile in the level to use it",
			"Erase": "Drag over tiles in the level to remove them",
			"Fill": "Tap a space in the level to fill it"
		}
		. get(
			tool,
			"Tap a tile, or drag over several, then paint in the level. Two fingers move the view."
		)
	)
	var note := UI.label("  " + say, 14, UI.SUB)
	note.clip_text = true
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var closer := UI.button("", "plus", func(): pal.scale_by(1.4, pal.size / 2), "fill")
	closer.tooltip_text = "Bigger"
	var away := UI.button("−", "", func(): pal.scale_by(1 / 1.4, pal.size / 2), "fill")
	away.tooltip_text = "Smaller"
	fill(
		(
			[UI.row(top)]
			+ file_note(node.tile_set)
			+ [flow(tools), UI.row([pal, UI.row([closer, away], true)]), note]
		)
	)


# ---- The picture of tiles ----
func press(c: Vector2i) -> void:
	from = c
	if tool == "Solid":
		hard = not is_solid(c)
		marks = {}
	slide(c)


func slide(c: Vector2i) -> void:
	if tool != "Solid":
		picked = Rect2i(from, Vector2i.ZERO).expand(c)
		picked.size += Vector2i.ONE
		return
	for x in line(from, c):
		var t := source().get_tile_at_coords(x)
		if t != Sheet.NONE:
			marks[t] = true
	from = c


func lift(cancel: bool) -> void:
	if tool == "Solid":
		if not cancel and marks:
			set_solid.call_deferred(marks.keys(), hard)
		marks = {}
		return
	if cancel:
		return
	if not take(picked):
		shell.toast("There is no tile there")
	elif tool in ["Erase", "Pick"]:
		tool = "Draw"
	refresh.call_deferred()


# these tiles become the stamp
func take(r: Rect2i) -> bool:
	var s := source()
	var got := {}
	for y in r.size.y:
		for x in r.size.x:
			var t := s.get_tile_at_coords(r.position + Vector2i(x, y))
			if t == r.position + Vector2i(x, y):
				got[Vector2i(x, y)] = [src, t, 0]
	if got.is_empty():
		return false
	stamp = got
	wide = r.size
	picked = r
	return true


func draw_palette(v: Control) -> void:
	var s := source()
	if s == null:
		return
	for y in s.get_atlas_grid_size().y:
		for x in s.get_atlas_grid_size().x:
			var c := Vector2i(x, y)
			var r: Rect2 = v.rect(c)
			if not r.intersects(Rect2(Vector2.ZERO, v.size)):
				continue
			var t := s.get_tile_at_coords(c)
			if t == Sheet.NONE:
				v.draw_rect(r, Color(UI.FIELD, .75))
			elif tool == "Solid" and (hard if marks.has(t) else is_solid(t)):
				solid_mark(v, r)
	if tool != "Solid" and picked.has_area():
		v.draw_rect(
			v.rect(picked.position).merge(v.rect(picked.end - Vector2i.ONE)).grow(UI.S),
			UI.ACCENT,
			false,
			3 * UI.S
		)


func solid_mark(on: CanvasItem, r: Rect2) -> void:
	on.draw_rect(r, Color(UI.ACCENT, .45))
	on.draw_rect(r.grow(-UI.S), UI.ACCENT, false, 2 * UI.S)
	on.draw_line(r.position, r.end, UI.ACCENT, 1.5 * UI.S)


# ---- Changing the tile set. Every layer in this scene that shares it follows. ----
func set_tiles(what: String, ts: TileSet, more := {}) -> void:
	var was: TileSet = node.tile_set
	var u: EditorUndoRedoManager = shell.ur()
	u.create_action(what, UndoRedo.MERGE_DISABLE, shell.root())
	var keep := func(x):
		return (
			x is TileMapLayer
			and (x == node or (was != null and x.tile_set == was and x.owner == shell.root()))
		)
	for n in ([shell.root()] + shell.root().find_children("*", "TileMapLayer", true, false)).filter(
		keep
	):
		u.add_do_property(n, "tile_set", ts)
		u.add_undo_property(n, "tile_set", was)
	for k in more:
		u.add_do_property(node, k, more[k])
		u.add_undo_property(node, k, node.get(k))
	u.commit_action()
	shell.edited.emit(node, ["tile_set"])
	shell.refresh()


func copy_set() -> TileSet:
	return node.tile_set.duplicate(true) if node.tile_set else TileSet.new()


func add_picture() -> void:
	var on_picture := func(p):
		var t: Texture2D = load(p[0])
		Cut.tile_size(
			shell,
			t,
			(
				node.tile_set.tile_size
				if node.tile_set and node.tile_set.get_source_count()
				else Vector2i.ZERO
			),
			make.bind(t)
		)
	Pick.pick(shell, "Picture", on_picture)


func make(s: Vector2i, gap: int, tex: Texture2D) -> void:
	var a := TileSetAtlasSource.new()
	a.texture = tex
	a.texture_region_size = s
	a.separation = Vector2i(gap, gap)
	var im := Sheet.image_of(tex)
	var n := a.get_atlas_grid_size()
	for y in n.y:
		for x in n.x:
			if not Sheet.empty(im, Rect2i(Vector2i(x, y) * (s + Vector2i(gap, gap)), s)):
				a.create_tile(Vector2i(x, y))
	if a.get_tiles_count() == 0:
		shell.toast("That picture is empty")
		return
	var ts := copy_set()
	var more := {}
	if ts.get_source_count() == 0:
		ts.tile_size = s
		if maxi(s.x, s.y) <= 32:
			more.texture_filter = TEXTURE_FILTER_NEAREST
	src = ts.add_source(a)
	stamp = {}
	tool = "Draw"
	set_tiles("Add tiles", ts, more)


func is_solid(c: Vector2i) -> bool:
	var s := source()
	var ts: TileSet = node.tile_set
	c = s.get_tile_at_coords(c)
	return (
		c != Sheet.NONE
		and ts.get_physics_layers_count() > 0
		and s.get_tile_data(c, 0).get_collision_polygons_count(0) > 0
	)


func set_solid(list: Array, on: bool) -> void:
	var ts := copy_set()
	if ts.get_physics_layers_count() == 0:
		ts.add_physics_layer()
	var s: TileSetAtlasSource = ts.get_source(src)
	var h := Vector2(ts.tile_size) / 2
	var edge := PackedVector2Array(
		(
			[Vector2(0, -h.y), Vector2(h.x, 0), Vector2(0, h.y), Vector2(-h.x, 0)]
			if ts.tile_shape == TileSet.TILE_SHAPE_ISOMETRIC
			else [-h, Vector2(h.x, -h.y), h, Vector2(-h.x, h.y)]
		)
	)
	for c in list:
		var d := s.get_tile_data(c, 0)
		d.set_collision_polygons_count(0, 1 if on else 0)
		if on:
			d.set_collision_polygon_points(0, 0, edge)
	set_tiles("Make solid" if on else "Make not solid", ts)


# ---- Painting in the level ----
# from the layer's own space to the view
func to_screen() -> Transform2D:
	var l: CanvasLayer = node.get_canvas_layer_node()
	return (
		shell.v2.xf()
		* (l.get_final_transform() if l else Transform2D())
		* node.get_global_transform()
	)


func cell(p: Vector2) -> Vector2i:
	return node.local_to_map(to_screen().affine_inverse() * p)


func read(c: Vector2i) -> Array:
	return [
		node.get_cell_source_id(c), node.get_cell_atlas_coords(c), node.get_cell_alternative_tile(c)
	]


func put(c: Vector2i, t: Array) -> void:
	if not old.has(c):
		old[c] = read(c)
	node.set_cell(c, t[0], t[1], t[2])


# the stamp repeats from origin on
func put_stamp(c: Vector2i, origin: Vector2i) -> void:
	var t = stamp.get(Vector2i(posmod(c.x - origin.x, wide.x), posmod(c.y - origin.y, wide.y)))
	if t:
		put(c, t)


func back() -> void:
	for c in old:
		node.set_cell(c, old[c][0], old[c][1], old[c][2])
	old = {}


static func line(a: Vector2i, b: Vector2i) -> Array:
	var out := [a]
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in range(1, n + 1):
		out.append(Vector2i(Vector2(a).lerp(b, i / float(n)).round()))
	return out


func view_down(v: Control, p: Vector2) -> bool:
	if v != shell.v2 or src == -1:
		return false
	if tool == "Solid":
		shell.toast("Tap tiles in the picture below")
		return true
	drawing = true
	before = node.tile_map_data
	old = {}
	began = cell(p)
	last = began
	if tool == "Pick":
		return true
	if tool == "Fill":
		flood(began)
	else:
		stroke(began)
	return true


func view_move(_v: Control, p: Vector2) -> void:
	if not drawing:
		return
	var c := cell(p)
	if c != last and tool != "Fill":
		stroke(c)
	last = c


func stroke(c: Vector2i) -> void:
	match tool:
		"Draw":
			var half := wide / 2
			for x in line(last, c):
				for j in wide.y:
					for i in wide.x:
						put_stamp(x - half + Vector2i(i, j), began - half)
		"Erase":
			for x in line(last, c):
				put(x, EMPTY)
		"Line":
			back()
			for x in line(began, c):
				put_stamp(x, began)
		"Rectangle":
			back()
			var r := Rect2i(began, Vector2i.ZERO).expand(c)
			for y in r.size.y + 1:
				for x in r.size.x + 1:
					put_stamp(r.position + Vector2i(x, y), r.position)


func view_up(_v: Control, _p: Vector2, cancel: bool) -> void:
	if drawing:
		finish(cancel)


func finish(cancel: bool) -> void:
	drawing = false
	if cancel:
		back()
		return
	if tool == "Pick":
		pick_up(last)
	elif old:
		shell.commit(
			{"Erase": "Erase tiles", "Fill": "Fill"}.get(tool, "Draw tiles"),
			node,
			{"tile_map_data": before}
		)
	old = {}


func pick_up(c: Vector2i) -> void:
	var t := read(c)
	if t[0] == -1:
		shell.toast("No tile there")
		return
	src = t[0]
	stamp = {Vector2i.ZERO: t}
	wide = Vector2i.ONE
	picked = Rect2i(t[1], Vector2i.ONE)
	tool = "Draw"
	refresh()


# the cells under a part of the layer
func map_rect(r: Rect2) -> Rect2i:
	var a: Vector2i = node.local_to_map(r.position)
	var out := Rect2i(a, Vector2i.ZERO)
	for p in [r.end, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y)]:
		out = out.expand(node.local_to_map(p))
	out.size += Vector2i.ONE
	return out


# stays inside the game screen and the tiles already there
func flood(c: Vector2i) -> void:
	var room := map_rect(
		to_screen().affine_inverse() * (shell.v2.xf() * Rect2(Vector2.ZERO, shell.v2.screen()))
	)
	var used: Rect2i = node.get_used_rect()
	if used.has_area():
		room = room.merge(used)
	if not room.has_point(c):
		shell.toast("Fill works inside the game screen")
		return
	var what := read(c)
	var todo := [c]
	var seen := {c: true}
	while todo and seen.size() < 60000:
		var x: Vector2i = todo.pop_back()
		put_stamp(x, c)
		for n in node.get_surrounding_cells(x):
			if not seen.has(n) and room.has_point(n) and read(n) == what:
				seen[n] = true
				todo.append(n)


func view_paint(v: Control) -> void:
	if v != shell.v2 or src == -1 or not is_instance_valid(node) or not node.is_inside_tree():
		return
	var o: Control = v.overlay
	var x := to_screen()
	var ts: TileSet = node.tile_set
	var s := Vector2(ts.tile_size)
	var small: float = minf(s.x * x.get_scale().x, s.y * x.get_scale().y)
	var see := map_rect(x.affine_inverse() * Rect2(Vector2.ZERO, v.size))
	if ts.tile_shape == TileSet.TILE_SHAPE_SQUARE and small > 9 * UI.S:
		for i in range(see.position.x, see.end.x + 1):
			o.draw_line(
				x * Vector2(i * s.x, see.position.y * s.y),
				x * Vector2(i * s.x, see.end.y * s.y),
				Color(1, 1, 1, .1),
				1
			)
		for i in range(see.position.y, see.end.y + 1):
			o.draw_line(
				x * Vector2(see.position.x * s.x, i * s.y),
				x * Vector2(see.end.x * s.x, i * s.y),
				Color(1, 1, 1, .1),
				1
			)
	if tool == "Solid":
		for c in node.get_used_cells():
			if not see.has_point(c):
				continue
			var d: TileData = node.get_cell_tile_data(c)
			if d and ts.get_physics_layers_count() and d.get_collision_polygons_count(0):
				solid_mark(o, x * Rect2(node.map_to_local(c) - s / 2, s))
	if drawing:
		o.draw_rect(x * Rect2(node.map_to_local(last) - s / 2, s), UI.ACCENT, false, 2 * UI.S)
