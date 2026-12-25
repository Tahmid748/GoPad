@tool
extends Control
## A texture divided into cells. One finger is forwarded to the owner; two fingers zoom and pan.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
signal pressed(cell: Vector2i)
signal slid(cell: Vector2i)
signal lifted(cancel: bool)
const NONE := Vector2i(-1, -1)
var tex: Texture2D
var cell := Vector2(16, 16)
var first := Vector2.ZERO  # Where the first cell starts.
var gap := Vector2.ZERO
var count := Vector2i.ONE
var zoom := 0.0  # 0: not looked at yet.
var shift := Vector2.ZERO
var big := 0.0  # Smallest size of a cell on the screen when it opens, in points.
var over := Callable()  # Draws on top.
var pts := {}
var one := -1
var mid := Vector2.ZERO
var spread := 1.0


func _init() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	resized.connect(
		func():
			keep_in()
			queue_redraw()
	)


func show_picture(
	t: Texture2D, c: Vector2, n: Vector2i, f := Vector2.ZERO, g := Vector2.ZERO
) -> void:
	if t != tex:
		zoom = 0.0
	tex = t
	cell = c.max(Vector2.ONE)
	count = n
	first = f
	gap = g
	queue_redraw()


func fit_zoom() -> float:
	var s := (size - Vector2(12, 12) * UI.scale).max(Vector2.ONE) / tex.get_size()
	return minf(s.x, s.y)


func keep_in() -> void:
	if tex == null or size.x < 2:
		return
	var f := fit_zoom()
	if zoom == 0.0:
		zoom = maxf(f, big * UI.scale / minf(cell.x, cell.y))
		shift = Vector2(6, 6) * UI.scale
	zoom = clampf(zoom, minf(f, 1.0), maxf(f, 24.0))
	var s := tex.get_size() * zoom
	var m := 6 * UI.scale
	for i in 2:
		shift[i] = (
			(size[i] - s[i]) / 2
			if s[i] <= size[i] - 2 * m
			else clampf(shift[i], size[i] - s[i] - m, m)
		)


func scale_by(f: float, at: Vector2) -> void:
	var old := zoom
	zoom *= f
	zoom = clampf(zoom, minf(fit_zoom(), 1.0), maxf(fit_zoom(), 24.0))
	shift = at - (at - shift) * zoom / old
	keep_in()
	queue_redraw()


func rect(c: Vector2i) -> Rect2:
	return Rect2(shift + (first + Vector2(c) * (cell + gap)) * zoom, cell * zoom)


func at(p: Vector2, clamped := false) -> Vector2i:
	var c := Vector2i((((p - shift) / zoom - first) / (cell + gap)).floor())
	if clamped:
		return c.clamp(Vector2i.ZERO, count - Vector2i.ONE)
	return c if Rect2i(Vector2i.ZERO, count).has_point(c) else NONE


func _gui_input(e: InputEvent) -> void:
	if tex == null:
		return
	if e is InputEventScreenTouch:
		finger(e.index, e.position, e.pressed, e.canceled)
	elif e is InputEventScreenDrag:
		move(e.index, e.position)
	elif e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		pass
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			finger(100, e.position, e.pressed, false)
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			scale_by(1.1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.1, e.position)
	elif e is InputEventMouseMotion:
		move(100, e.position)
	elif e is InputEventMagnifyGesture:
		scale_by(e.factor, e.position)
	elif e is InputEventPanGesture:
		shift -= e.delta * 12
		keep_in()
		queue_redraw()
	accept_event()


func finger(id: int, p: Vector2, down: bool, cancel: bool) -> void:
	if down:
		pts[id] = p
		if pts.size() == 1:
			if at(p) != NONE:
				one = id
				pressed.emit(at(p))
		else:
			if one != -1:
				one = -1
				lifted.emit(true)
			look_two()
	elif pts.erase(id):
		if one == id:
			one = -1
			lifted.emit(cancel)
		elif pts.size() > 1:
			look_two()
	queue_redraw()


func look_two() -> void:
	var v := pts.values()
	mid = (v[0] + v[1]) / 2
	spread = maxf(v[0].distance_to(v[1]), 1.0)


func move(id: int, p: Vector2) -> void:
	if not pts.has(id):
		return
	pts[id] = p
	if one == id:
		slid.emit(at(p, true))
		queue_redraw()
	elif pts.size() > 1:
		var m := mid
		var s := spread
		look_two()
		shift += mid - m
		scale_by(spread / s, mid)


func _draw() -> void:
	draw_style_box(UI.box(UI.FIELD, 12), Rect2(Vector2.ZERO, size))
	if tex == null:
		return
	keep_in()
	texture_filter = TEXTURE_FILTER_NEAREST if zoom > 1 else TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var all := Rect2(shift, tex.get_size() * zoom)
	draw_rect(all, UI.FIELD2)
	draw_texture_rect(tex, all, false)
	if minf(cell.x, cell.y) * zoom > 5:
		for i in 2:
			# A line at each side of a gap.
			for k in count[i] + 1:
				for edge in [0.0] if gap[i] == 0 else [0.0, -gap[i]]:
					var a := shift
					a[i] += (first[i] + k * (cell[i] + gap[i]) + edge) * zoom
					if a[i] < all.position[i] - 1 or a[i] > all.end[i] + 1:
						continue
					var b := a
					b[1 - i] = all.end[1 - i]
					draw_line(a, b, Color(0, 0, 0, .55), 3 * UI.scale)
					draw_line(a, b, Color(1, 1, 1, .6), UI.scale)
	if over.is_valid():
		over.call(self)


func badge(r: Rect2, text: String) -> void:
	var f := UI.font(true)
	var fs := int(clampf(r.size.y * .36, 11 * UI.scale, 18 * UI.scale))
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	draw_style_box(
		UI.box(UI.ACCENT, 7), Rect2(r.position + Vector2(2, 2), w + Vector2(8, 0) * UI.scale)
	)
	draw_string(
		f,
		r.position + Vector2(2 + 4 * UI.scale, 2 + f.get_ascent(fs)),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		fs,
		UI.ON
	)


static func image_of(t: Texture2D) -> Image:
	var im := t.get_image()
	if im == null:
		return Image.create(
			maxi(1, t.get_width()), maxi(1, t.get_height()), false, Image.FORMAT_RGBA8
		)
	if im.is_compressed():
		im.decompress()
	im.clear_mipmaps()
	im.convert(Image.FORMAT_RGBA8)
	return im


static func empty(im: Image, r: Rect2i) -> bool:
	return im.get_region(r).is_invisible()


## "walk_32x32.png" tells the size of a cell
static func from_name(path: String, s: Vector2i) -> Vector2i:
	var m := RegEx.create_from_string("(\\d+)x(\\d+)").search(path.get_file())
	if m == null:
		return Vector2i.ZERO
	var c := Vector2i(int(m.get_string(1)), int(m.get_string(2)))
	return (
		c if c.x > 7 and c.y > 7 and c != s and s.x % c.x == 0 and s.y % c.y == 0 else Vector2i.ZERO
	)


## How many columns and rows of drawings: the most even cuts that don't go through a drawing.
static func guess_grid(t: Texture2D) -> Vector2i:
	var im := image_of(t)
	var s := im.get_size()
	var named := from_name(t.resource_path, s)
	if named != Vector2i.ZERO:
		return s / named
	var see := im.detect_alpha() != Image.ALPHA_NONE
	var d := im.get_data().to_int32_array()
	var back := d[0]
	var out := Vector2i.ONE
	var there := func(x: int, y: int) -> bool:
		var c := d[y * s.x + x]
		return ((c >> 24) & 255) > 20 if see else c != back
	for i in 2:
		var cut := {}
		for n in range(2, 33):
			if s[i] % n or s[i] / n < 8:
				continue
			var part := s[i] / n
			var good := true
			for k in range(1, n):
				var a := k * part
				if not cut.has(a):
					cut[a] = false
					for b in s[1 - i]:
						if (
							(there.call(a, b) and there.call(a - 1, b))
							if i == 0
							else (there.call(b, a) and there.call(b, a - 1))
						):
							cut[a] = true
							break
				if cut[a]:
					good = false
					break
			if good and see:
				var bare := 0
				for k in n:
					if empty(
						im,
						Rect2i(k * part, 0, part, s.y) if i == 0 else Rect2i(0, k * part, s.x, part)
					):
						bare += 1
				good = bare * 2 < n  # Half of them empty means it was cut too fine.
			if good:
				out[i] = n
	if out == Vector2i.ONE:
		if s.x > s.y and s.x % s.y == 0:
			out.x = s.x / s.y
		elif s.y > s.x and s.y % s.x == 0:
			out.y = s.y / s.x
	return out


## The size of a tile, and the gap between tiles: colors change most where one tile ends and the
## next begins.
static func guess_tile(t: Texture2D) -> Array:
	var im := image_of(t)
	var s := im.get_size()
	var named := from_name(t.resource_path, s)
	if named != Vector2i.ZERO:
		return [named, 0]
	var divides_evenly := func(n): return s.x % n == 0 and s.y % n == 0
	var sizes := [8, 16, 24, 32, 48, 64, 96, 128].filter(divides_evenly)
	for n in [16, 32, 64, 8, 48, 128]:
		if not n in sizes and s.x > n and (s.x + 1) % (n + 1) == 0 and (s.y + 1) % (n + 1) == 0:
			return [Vector2i(n, n), 1]
	var d := im.get_data()
	var jump := PackedFloat32Array()
	jump.resize(s.x)
	var total := 0.0
	var skip := maxi(1, s.y / 48)
	for x in range(1, mini(s.x, 768)):
		for y in range(0, s.y, skip):
			var o := (y * s.x + x) * 4
			for c in 4:
				jump[x] += absi(d[o + c] - d[o + c - 4])
		total += jump[x]
	var usual := total / maxi(1, mini(s.x, 768) - 1)
	var score := {}
	for n in sizes:
		var sum := 0.0
		var k := 0
		for x in range(n, mini(s.x, 768), n):
			sum += jump[x]
			k += 1
		if k:
			score[n] = sum / k
	if score and score.values().max() > usual * 1.25:
		for n in score:
			if score[n] >= score.values().max() * .8:
				return [Vector2i(n, n), 0]
	for n in (
		[16, 32, 8, 64] if s.x <= 256 else [32, 16, 64, 48] if s.x <= 1024 else [64, 128, 32, 16]
	):
		if n in sizes:
			return [Vector2i(n, n), 0]
	return [Vector2i.ONE * clampi(mini(s.x, s.y), 8, 32), 0]
