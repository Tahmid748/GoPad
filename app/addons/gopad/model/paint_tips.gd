@tool
extends RefCounted
# What the brush puts down: a color, a pattern made here in code, or the original look (the eraser).

const FAINT := .34  # soft patterns and the soft eraser build up in thin layers
const PATTERNS := ["Wood", "Bricks", "Grass", "Stone", "Sand", "Spots", "Stripes", "Checks"]
const TINTED := ["Spots", "Stripes", "Checks"]  # these use your color and leave gaps
const SIZE := 128
static var made := {}  # name -> tile
static var round_one: Image
static var discs := {}

var kind := "color"  # color, pattern or erase
var color := Color.RED
var pattern := ""
var soft := false
var width := 1.0  # how wide a pattern's tile is, in the shape's units
var stamps := {}
var stamps_of := ""


func name() -> String:
	return (
		kind + str(soft)
		if kind != "pattern"
		else "%s %s" % [pattern, color.to_html() if pattern in TINTED else ""]
	)


static func fade(t: float) -> float:
	var a := maxf(1 - t * t, 0)
	return a * a * .55


# ---- Round stamps ----
static func disc(size: int) -> Image:
	if round_one == null:
		round_one = Image.create_empty(256, 256, false, Image.FORMAT_RGBA8)
		for y in 256:
			var half := sqrt(maxf(128.0 * 128.0 - (y - 127.5) * (y - 127.5), 0))
			round_one.fill_rect(Rect2i(roundi(128 - half), y, roundi(half * 2), 1), Color.WHITE)
	if not discs.has(size):
		if discs.size() > 300:
			discs.clear()
		var d: Image = round_one.duplicate()
		d.resize(size, size, Image.INTERPOLATE_NEAREST)
		discs[size] = d
	return discs[size]


# A dab of color. d is how far the patch is from the middle of the brush, 0 to 1.
func stamp(flat: float, d: float) -> Image:
	var now := color.to_html() + str(soft)
	if now != stamps_of:
		stamps_of = now
		stamps.clear()
	var size := maxi(roundi(flat * 2) + 2, 3)
	var level := int(d * 12) if soft else 0
	var key := level * 4096 + size
	if stamps.has(key):
		return stamps[key]
	if stamps.size() > 300:
		stamps.clear()
	var whole := -1 - level
	if not stamps.has(whole):
		stamps[whole] = master(level / 12.0 + .04 if soft and level else 0.0)
	var s: Image = stamps[whole].duplicate()
	s.resize(size, size, Image.INTERPOLATE_BILINEAR)
	stamps[key] = s
	return s


# one quarter is worked out, the rest mirrors it
func master(d: float) -> Image:
	var half := 48 if soft else 96
	var b := PackedByteArray()
	b.resize(half * half * 4)
	var r := color.r8
	var g := color.g8
	var l := color.b8
	var i := 0
	for y in half:
		for x in half:
			var t := Vector2(x + .5, y + .5).length() / (half - .5)
			b[i] = r
			b[i + 1] = g
			b[i + 2] = l
			b[i + 3] = roundi(
				(
					255
					* (
						fade(sqrt(t * t * (1 - d * d) + d * d))
						if soft and t < 1
						else 0.0 if soft else clampf((1 - t) * half, 0, 1)
					)
				)
			)
			i += 4
	var q := Image.create_from_data(half, half, false, Image.FORMAT_RGBA8, b)
	var out := Image.create_empty(half * 2, half * 2, false, Image.FORMAT_RGBA8)
	var a := Rect2i(0, 0, half, half)
	out.blit_rect(q, a, Vector2i(half, half))
	q.flip_x()
	out.blit_rect(q, a, Vector2i(0, half))
	q.flip_y()
	out.blit_rect(q, a, Vector2i.ZERO)
	q.flip_x()
	out.blit_rect(q, a, Vector2i(half, 0))
	return out


# ---- Patterns ----
static func faint(i: Image) -> Image:
	var b := i.get_data()
	for x in range(3, b.size(), 4):
		b[x] = int(b[x] * FAINT)
	return Image.create_from_data(i.get_width(), i.get_height(), false, Image.FORMAT_RGBA8, b)


# [tile, the same but faint] at the right size for k pixels per unit
func tiles(k: float, sharp: bool) -> Array:
	var t: Image = tile(pattern, color).duplicate()
	var size := clampi(roundi(width * k), 4, 512)
	t.resize(
		size,
		size,
		(
			Image.INTERPOLATE_NEAREST
			if sharp
			else Image.INTERPOLATE_BILINEAR if size > SIZE else Image.INTERPOLATE_LANCZOS
		)
	)
	return [t, null if sharp else faint(t)]


# repeats without a seam
static func noise(seed: int, often: float, cells := false) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = often
	n.noise_type = FastNoiseLite.TYPE_CELLULAR if cells else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	if cells:
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var i := n.get_seamless_image(SIZE, SIZE, false, false, .25)
	i.convert(Image.FORMAT_L8)
	return i.get_data()


static func tile(what: String, c := Color.WHITE) -> Image:
	var key := what + (c.to_html() if what in TINTED else "")
	if made.has(key):
		return made[key]
	if made.size() > 40:
		made.clear()
	var out := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var a := noise(3, .03) if not what in TINTED else PackedByteArray()
	var b := noise(8, .2) if not what in TINTED else PackedByteArray()
	var cells := noise(5, .035, true) if what == "Stone" else PackedByteArray()
	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			var p := Color(0, 0, 0, 0)
			match what:
				"Wood":
					var plank := y / 32
					var grain := b[y * SIZE + (x / 6 + plank * 37) % SIZE] / 255.0
					var wave := sin((y + a[i] / 255.0 * 16) * 1.1 + plank * 2) * .5 + .5
					p = Color("8a5a34").lerp(
						Color("c08a55"), grain * .55 + wave * .35 + (plank % 3) * .08
					)
					if y % 32 < 2 or (x + plank * 47) % SIZE < 2:
						p = Color("5a3820")
				"Bricks":
					var row := y / 32
					var bx := (x + (row % 2) * 32) % SIZE
					var one := (bx / 64 + row * 5) * 7 % 5 / 5.0
					p = (
						Color("d5cbbd").darkened(b[i] / 255.0 * .15)
						if y % 32 < 4 or bx % 64 < 4
						else Color("a4452f").lerp(Color("c96a48"), one * .6 + b[i] / 255.0 * .4)
					)
				"Grass":
					p = Color("3f7d2c").lerp(
						Color("7cbf4a"), clampf(b[i] / 255.0 * .8 + (a[i] / 255.0 - .5) * .5, 0, 1)
					)
				"Stone":
					var edge := clampf(cells[i] / 255.0 * 4.5, 0, 1)
					p = Color("55565c").lerp(
						Color("9b9ca3").lerp(Color("85868e"), b[i] / 255.0), edge
					)
				"Sand":
					p = Color("d9bd82").lerp(Color("f0dba6"), a[i] / 255.0 * .5 + b[i] / 255.0 * .5)
				"Spots":
					var d := INF
					for s: Vector2 in [Vector2(32, 32), Vector2(96, 96)]:
						d = minf(d, Vector2(x + .5, y + .5).distance_to(s))
					p = Color(c, clampf(20.5 - d, 0, 1))
				"Stripes":
					p = Color(c, 1.0 if x % 64 < 32 else 0.0)
				"Checks":
					p = Color(c, 1.0 if (x / 64 + y / 64) % 2 == 0 else 0.0)
			out.set_pixel(x, y, p)
	made[key] = out
	return out
