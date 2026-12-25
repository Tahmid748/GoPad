@tool
extends PanelContainer
## Slices a texture into animation frames, in the order they are tapped, or into tiles of one size.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Sheet := preload("res://addons/gopad/scene/editors/sprite_sheet_view.gd")
const NumberField := preload("res://addons/gopad/inspector/inspector_panel.gd").NumberField
var shell: Control
var tex: Texture2D
var tiles := false
var fixed := false  # The tile size is already decided.
var grid := Vector2i.ONE
var tile := Vector2i(16, 16)
var gap := 0
var chosen: Array[Vector2i] = []
var was: Array[Vector2i] = []
var adding := true
var last := Vector2i.ZERO
var done := Callable()
var view := Sheet.new()
var foot := HFlowContainer.new()


## Done gets the frames, as AtlasTextures.
static func frames(s: Control, t: Texture2D, cb: Callable) -> void:
	var p := new()
	p.tex = t
	p.done = cb
	p.grid = Sheet.guess_grid(t)
	p.open(s, "Tap the frames in order")
	if p.grid.y == 1 and p.grid.x > 1:
		p.all()


## Done gets the tile size and the gap between tiles.
static func tile_size(s: Control, t: Texture2D, size_now: Vector2i, cb: Callable) -> void:
	var p := new()
	p.tex = t
	p.done = cb
	p.tiles = true
	var g := Sheet.guess_tile(t)
	p.tile = g[0]
	p.gap = g[1]
	if size_now != Vector2i.ZERO:
		p.fixed = true
		p.tile = size_now
	p.open(s, "How big is one tile?" if not p.fixed else "Add this picture")


func open(s: Control, text: String) -> void:
	shell = s
	add_theme_stylebox_override("panel", UI.box(UI.PANEL, 24, 16, 14))
	view.size_flags_vertical = SIZE_EXPAND_FILL
	view.pressed.connect(press)
	view.slid.connect(slide)
	view.lifted.connect(lift)
	view.over = draw_over
	for k in ["h_separation", "v_separation"]:
		foot.add_theme_constant_override(k, int(8 * UI.scale))
	var t := UI.label(text, 22, UI.INK, true)
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(UI.row([UI.row([t, UI.button("", "x", shell.sheet.hide)]), view, foot], true))
	fit()
	shell.show_sheet(self)
	update()


func fit() -> void:
	custom_minimum_size = Vector2(
		minf(shell.area().x - (16 if UI.phone else 40) * UI.scale, 1000 * UI.scale),
		maxf(260 * UI.scale, minf(shell.room_y(70, 12), 760 * UI.scale))
	)
	reset_size.call_deferred()


func update(rebuild := true) -> void:
	if tiles:
		grid = ((Vector2i(tex.get_size()) + Vector2i(gap, gap)) / (tile + Vector2i(gap, gap))).max(
			Vector2i.ZERO
		)
		view.show_picture(tex, tile, grid, Vector2.ZERO, Vector2(gap, gap))
	else:
		view.show_picture(tex, cell(), grid)
	if not rebuild:
		return
	for c in foot.get_children():
		foot.remove_child(c)
		c.queue_free()
	if tiles:
		if not fixed:
			for n in [16, 32, 64]:
				var set_tile_size := func():
					tile = Vector2i(n, n)
					update()
				foot.add_child(
					UI.button(
						"%d" % n, "", set_tile_size, "on" if tile == Vector2i(n, n) else "fill"
					)
				)
			var on_width := func(v):
				tile.x = int(v)
				update(false)
			foot.add_child(num("Width", tile.x, 1, on_width))
			var on_height := func(v):
				tile.y = int(v)
				update(false)
			foot.add_child(num("Height", tile.y, 1, on_height))
		var on_gap := func(v):
			gap = int(v)
			update(false)
		foot.add_child(num("Gap", gap, 0, on_gap))
	else:
		foot.add_child(step("Columns", 0))
		foot.add_child(step("Rows", 1))
		foot.add_child(UI.button("All", "", all, "fill"))
		var on_clear := func():
			chosen.clear()
			update()
		foot.add_child(UI.button("Clear", "", on_clear, "fill"))
		var c := cell()
		foot.add_child(
			UI.label("  %d chosen  •  %d x %d each" % [chosen.size(), c.x, c.y], 15, UI.SUB)
		)
		foot.get_child(-1).size_flags_vertical = SIZE_SHRINK_CENTER
	var g := UI.gap()
	foot.add_child(g)
	foot.add_child(
		UI.button(
			"Make tiles" if tiles else "Use these",
			"check",
			finish,
			"main" if tiles or chosen else "fill"
		)
	)


func num(text: String, v: float, low: float, cb: Callable) -> Control:
	var n := NumberField.new()
	n.step = 1
	n.low = low
	n.setup(text)
	n.show_value(v)
	n.changed.connect(cb)
	n.custom_minimum_size = Vector2(84, 46) * UI.scale
	n.size_flags_horizontal = SIZE_FILL
	return n


func step(text: String, i: int) -> Control:
	var go := func(by: int):
		grid[i] = clampi(grid[i] + by, 1, 64)
		chosen.clear()
		update()
	var l := UI.label(str(grid[i]), 18, UI.INK, true)
	l.custom_minimum_size.x = 28 * UI.scale
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var a := UI.button("−", "", go.bind(-1), "fill")
	var b := UI.button("+", "", go.bind(1), "fill")
	a.tooltip_text = "Fewer " + text.to_lower()
	b.tooltip_text = "More " + text.to_lower()
	return UI.row([UI.label(" " + text, 16), a, l, b])


func cell() -> Vector2i:
	return (Vector2i(tex.get_size()) / grid).max(Vector2i.ONE)


func region(c: Vector2i) -> Rect2i:
	return Rect2i(c * cell(), cell())


func all() -> void:
	var im := Sheet.image_of(tex)
	chosen.clear()
	for y in grid.y:
		for x in grid.x:
			if not Sheet.empty(im, region(Vector2i(x, y))):
				chosen.append(Vector2i(x, y))
	update()


func press(c: Vector2i) -> void:
	if tiles:
		return
	was = chosen.duplicate()
	adding = not c in chosen
	last = c
	mark(c)


func mark(c: Vector2i) -> void:
	if not adding:
		chosen.erase(c)
	elif not c in chosen:
		chosen.append(c)


func slide(c: Vector2i) -> void:
	if tiles:
		return
	var n := maxi(absi(c.x - last.x), absi(c.y - last.y))
	for i in range(1, n + 1):
		mark(Vector2i(Vector2(last).lerp(c, i / float(n)).round()))
	last = c


func lift(cancel: bool) -> void:
	if tiles:
		return
	if cancel:
		chosen = was
	update()


func draw_over(v: Control) -> void:
	for i in chosen.size():
		var r: Rect2 = v.rect(chosen[i])
		v.draw_rect(r, Color(UI.ACCENT, .25))
		v.draw_rect(r, UI.ACCENT, false, 2 * UI.scale)
		v.badge(r, str(i + 1))


func finish() -> void:
	var cb := done
	if tiles:
		if grid.x < 1 or grid.y < 1:
			shell.toast("That is bigger than the picture")
			return
		shell.sheet.hide()
		cb.call(tile, gap)
		return
	if chosen.is_empty():
		shell.toast("Tap some frames first")
		return
	var out := []
	for c in chosen:
		var a := AtlasTexture.new()
		a.atlas = tex
		a.region = region(c)
		a.filter_clip = true
		out.append(a)
	shell.sheet.hide()
	cb.call(out)
