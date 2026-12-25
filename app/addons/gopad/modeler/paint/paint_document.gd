@tool
extends RefCounted
## One paintable part of an object. Every flat patch of the surface gets its own region of a square
## texture at a uniform scale, so a round dab is a plain circle and can use [Image]'s fast
## operations. Regions have a painted border that hides seams. Positions are in the mesh's units
## times "aspect", which cancels non-uniform scaling. Contains no interface code.

const Shape := preload("res://addons/gopad/modeler/editable_mesh.gd")
const Sheet := preload("res://addons/gopad/modeler/paint/paint_texture.gd")
const Tips := preload("res://addons/gopad/modeler/paint/paint_brush.gd")
const KEY := Sheet.KEY
const MOST := 20000  # triangles.


class Patch:
	var tris := PackedInt32Array()
	var surf := 0
	var n: Vector3  # outwards, and the picture's right and down
	var x: Vector3
	var y: Vector3
	var d := .0  # How far its plane is from the middle.
	var o: Vector2  # A spot p is drawn at (p.x, p.y) * scale + o.
	var rect: Rect2i
	var mid: Vector3  # A ball around it.
	var far := .0
	var both := false  # Its back shows as well.
	var near := PackedInt32Array()  # Neighbours that carry on without a sharp edge.

	func at(p: Vector3, k: float) -> Vector2:
		return Vector2(p.dot(x), p.dot(y)) * k + o


var part: MeshInstance3D
var shape: Shape  # Set if the part was reshaped before: its faces are the patches.
var points := PackedVector3Array()  # Three corners for each triangle.
var normals := PackedVector3Array()
var uvs := PackedVector2Array()  # Where each corner was in its old texture, 0 to 1.
var colors := PackedColorArray()
var surfs := PackedInt32Array()  # One per triangle.
var of := PackedInt32Array()  # Which patch a triangle is in.
## With a shape: face * 3, corner a, b, c of each triangle, see from_shape.
var corners := PackedInt32Array()
var faces := PackedInt32Array()
var patches: Array[Patch] = []
var looks := []  # One per surface: where its colors come from.
var k := .0  # Pixels for one unit.
var side := 0  # The picture is side by side.
var aspect := Vector3.ONE
var sharp := false
var solid := false  # Nothing sticks out, so nothing can hide behind anything.
var tree: TriangleMesh
var base: Image  # How it looked before any paint.
var img: Image
var sheet: Sheet
var origin: Mesh  # What the part had before we painted.
var mesh: ArrayMesh  # What it has once painted. Null until then.
var frozen := false  # The scene was saved: carry on in a new picture.
var props := {}  # What to set on the part to show our picture.
var under: Sheet  # The picture it had, if it was painted before.
var under_turns := 0
var pad := 3


static func why_not(n: MeshInstance3D) -> String:
	if n.skin or (n.mesh and n.mesh is ArrayMesh and n.mesh.get_blend_shape_count() > 0):
		return "Animated shapes can't be painted yet"
	if Shape.why_not(n.mesh) != "":
		return Shape.why_not(n.mesh).replace("reshaped", "painted").replace("change", "paint")
	var tris := 0
	for i in n.mesh.get_surface_count():
		if n.get_active_material(i) is ShaderMaterial:
			return "This one has its own special look, so it can't be painted"
		if n.mesh is ArrayMesh:
			tris += (
				maxi(
					n.mesh.surface_get_array_index_len(i),
					(
						n.mesh.surface_get_array_len(i)
						if n.mesh.surface_get_array_index_len(i) == 0
						else 0
					)
				)
				/ 3
			)
	return "This shape has too many faces to paint" if tris > MOST else ""


## sharpness: 1 for sharp pixels, 0 for smooth, -1 to keep what it has.
static func open(n: MeshInstance3D, sharpness := -1) -> RefCounted:
	if why_not(n) != "":
		return null
	var s := new()
	s.part = n
	s.origin = n.mesh
	if not s.read(sharpness):
		return null
	s.lay_out()
	s.note_under()
	return s


func note_under() -> void:
	under = null
	for l in looks:
		if l.meta:
			under = Sheet.of(l.tex)
	under_turns = under.turns if under else 0


## True while our pixels are what the part shows. Undo may bring back another shape or an older
## picture.
func fits() -> bool:
	var same_sharpness := func(l): return l.meta.is_empty() or l.meta.get("sharp", false) == sharp
	return (
		part.mesh == mesh and mesh != null
		or (
			part.mesh == origin
			and looks.all(same_sharpness)
			and (under == null or under.turns == under_turns)
		)
	)


func read(sharpness: int) -> bool:
	var m := part.mesh
	var had := {}
	for i in m.get_surface_count():
		looks.append(look_of(part.get_active_material(i)))
		if had.is_empty() and looks[i].meta:
			had = looks[i].meta
	var s := part.global_basis.get_scale().abs() if part.is_inside_tree() else part.scale.abs()
	s /= maxf(maxf(s.x, s.y), maxf(s.z, .000001))
	s = s.max(Vector3.ONE * .001)
	aspect = had.get("aspect", s)
	# Stretched since it was painted.
	if not (s / aspect / (s / aspect).x).is_equal_approx(Vector3.ONE):
		var r := s / aspect
		if maxf(r.x, maxf(r.y, r.z)) / minf(r.x, minf(r.y, r.z)) > 1.1:
			aspect = s
			had = {}
	sharp = had.get("sharp", false) if sharpness < 0 else sharpness == 1
	k = had.get("k", .0) if had.get("sharp", false) == sharp else .0
	pad = 1 if sharp else 3
	if m.has_meta(Shape.KEY):
		shape = Shape.new()
		for i in m.get_surface_count():
			shape.materials.append(null)
		if not shape.read(m.get_meta(Shape.KEY)):
			shape = null
	if shape:
		from_shape()
	else:
		from_mesh(m)
	if points.is_empty():
		return false
	tree = TriangleMesh.new()
	tree.create_from_faces(points)
	return true


## Where the colors of a material come from, in a form that is quick to read.
func look_of(m: Material) -> Dictionary:
	var l := {
		"material": m,
		"meta": {},
		"tex": null,
		"image": null,
		"color": Color(.6, .6, .6),
		"base": Color(.6, .6, .6),
		"both": false,
		"vertex": 0,
		"repeat": true,
		"soft": true,
		"scale": Vector3.ONE,
		"offset": Vector3.ZERO,
		"three": 0
	}
	if not m is BaseMaterial3D:
		return l
	l.color = m.albedo_color
	l.both = m.cull_mode == BaseMaterial3D.CULL_DISABLED
	l.soft = not (
		m.texture_filter
		in [
			BaseMaterial3D.TEXTURE_FILTER_NEAREST,
			BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS,
			BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
		]
	)
	if m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
		l.color.a = 1
	l.base = l.color
	l.repeat = m.texture_repeat
	if m.vertex_color_use_as_albedo:
		l.vertex = 2 if m.vertex_color_is_srgb else 1
	l.tex = m.albedo_texture
	l.image = Sheet.pixels(m.albedo_texture)
	l.scale = m.uv1_scale
	l.offset = m.uv1_offset
	if m.uv1_triplanar:
		l.three = 2 if m.uv1_world_triplanar else 1
	if m.has_meta(KEY) and l.image:
		l.meta = m.get_meta(KEY)
		l.base = l.meta.get("color", Color.WHITE)
		var b: Array = l.meta.get("bases", [])
		if b:
			l.base_image = Sheet.pixels(b[0])
		# Tinted in Settings since.
		if m.albedo_color != Color.WHITE:
			l.base = times(l.base, m.albedo_color)
	elif l.image:
		l.base_image = l.image
	return l


## The way light mixes them.
static func times(a: Color, b: Color) -> Color:
	var c := a.srgb_to_linear() * b.srgb_to_linear()
	c = c.linear_to_srgb()
	c.a = a.a * b.a
	return c


func from_shape() -> void:
	for f in shape.faces.size():
		var t := shape.triangles(f)
		var n := shape.normal(f)
		var p := Patch.new()
		p.surf = shape.mats[f]
		for i in range(0, t.size(), 3):
			p.tris.append(faces.size())
			faces.append(f)
			surfs.append(p.surf)
			of.append(f)
			for j in 3:
				var c := t[i + j]
				corners.append(c)
				points.append(shape.points[shape.faces[f][c]] * aspect)
				normals.append(n)
				uvs.append(shape.uvs[f][c])
		patches.append(p)


func from_mesh(m: Mesh) -> void:
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var count := v.size()
		var n := (
			PackedVector3Array() if a[Mesh.ARRAY_NORMAL] == null else a[Mesh.ARRAY_NORMAL]
			as PackedVector3Array
		)
		var u := (
			PackedVector2Array() if a[Mesh.ARRAY_TEX_UV] == null else a[Mesh.ARRAY_TEX_UV]
			as PackedVector2Array
		)
		var c := (
			PackedColorArray() if a[Mesh.ARRAY_COLOR] == null else a[Mesh.ARRAY_COLOR]
			as PackedColorArray
		)
		var ids := (
			PackedInt32Array(range(count)) if a[Mesh.ARRAY_INDEX] == null else a[Mesh.ARRAY_INDEX]
			as PackedInt32Array
		)
		for i in range(0, ids.size() - 2, 3):
			var p := v[ids[i]]
			var q := v[ids[i + 1]]
			var r := v[ids[i + 2]]
			if p == q or q == r or p == r:
				continue
			surfs.append(s)
			for j in 3:
				var id := ids[i + j]
				points.append(v[id] * aspect)
				normals.append(n[id] if n.size() == count else (r - p).cross(q - p).normalized())
				uvs.append(u[id] if u.size() == count else Vector2.ZERO)
				colors.append(c[id] if c.size() == count else Color.WHITE)
	join_flat()


## Numbers the corners, so triangles that touch can find each other.
func numbers() -> PackedInt32Array:
	var box := AABB(points[0], Vector3.ZERO)
	for p in points:
		box = box.expand(p)
	var step := Vector3.ONE * maxf(box.get_longest_axis_size() * .00002, .0000001)
	var ids := {}
	var out := PackedInt32Array()
	for p in points:
		var q := p.snapped(step)
		if not ids.has(q):
			ids[q] = ids.size()
	for p in points:
		out.append(ids[p.snapped(step)])
	return out


func edges(ids: PackedInt32Array) -> Dictionary:
	var out := {}
	for i in ids.size():
		var e := ids[i] * 1048576 + ids[i + 1 if i % 3 < 2 else i - 2]
		if out.has(e):
			out[e].append(i / 3)
		else:
			out[e] = [i / 3]
	return out


## Triangles that lie flat together become one patch.
func join_flat() -> void:
	var ids := numbers()
	var use := edges(ids)
	var count := surfs.size()
	var way := PackedVector3Array()
	of.resize(count)
	of.fill(-1)
	for t in count:
		way.append(
			(
				(points[t * 3 + 2] - points[t * 3])
				. cross(points[t * 3 + 1] - points[t * 3])
				. normalized()
			)
		)
	for first in count:
		if of[first] >= 0:
			continue
		var p := Patch.new()
		p.surf = surfs[first]
		var n := way[first]
		var d := n.dot(points[first * 3])
		var flat := maxf(absf(d), points[first * 3].distance_to(points[first * 3 + 1])) * .0005
		of[first] = patches.size()
		p.tris.append(first)
		var g := 0
		while g < p.tris.size():
			var t := p.tris[g]
			g += 1
			for j in 3:
				for o: int in use.get(ids[t * 3 + (j + 1) % 3] * 1048576 + ids[t * 3 + j], []):
					if of[o] >= 0 or surfs[o] != p.surf or way[o].dot(n) < .99995:
						continue
					if (
						absf(n.dot(points[o * 3]) - d) > flat
						or absf(n.dot(points[o * 3 + 1]) - d) > flat
						or absf(n.dot(points[o * 3 + 2]) - d) > flat
					):
						continue
					of[o] = patches.size()
					p.tris.append(o)
		patches.append(p)


func lay_out() -> void:
	var olds := uvs.duplicate()
	var paint: Dictionary = {}
	var count := patches.size()
	for l in looks:
		if l.meta and l.image and l.image.get_width() == l.image.get_height() and l.tex:
			paint = l
			break
	var was: int = paint.image.get_width() if paint else 0
	var keeps := PackedByteArray()
	keeps.resize(count)
	var all_keep := paint and k > 0
	for i in count:
		var p := patches[i]
		var l: Dictionary = looks[p.surf]
		frame(p)
		if (
			k > 0
			and paint
			and l.tex == paint.tex
			and l.color == Color.WHITE
			and l.scale == Vector3.ONE
			and l.offset == Vector3.ZERO
			and stays(p, was)
		):
			keeps[i] = 1
		else:
			all_keep = false
	if all_keep and not overlaps(was):
		side = was
		img = paint.image
		base = Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
		base.fill(img.get_pixel(0, 0) if img else Color.WHITE)
		for p in patches:
			var l: Dictionary = looks[p.surf]
			if l.get("base_image") == null:
				base.fill_rect(p.rect, l.base)
			else:
				base.blit_rect(l.base_image, p.rect, p.rect.position)
		places()
		neighbours()
		return
	var had: Array[Rect2i] = []
	for p in patches:
		had.append(p.rect)
	var k0 := k
	var spots := find_room()
	if not is_equal_approx(k0, k):
		keeps.fill(0)
	var first: Color = looks[patches[0].surf].base
	img = Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	img.fill(first)
	base = Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	base.fill(first)
	var slow := []
	for i in count:
		var p := patches[i]
		var l: Dictionary = looks[p.surf]
		var from: Rect2i = had[i]
		p.rect = Rect2i(spots[i], p.rect.size)
		# Only moves, so not a single pixel changes.
		if keeps[i]:
			p.o += Vector2(p.rect.position - from.position)
			img.fill_rect(p.rect, l.base)
			base.fill_rect(p.rect, l.base)
			img.blit_rect(l.image, from, p.rect.position)
			if l.get("base_image"):
				base.blit_rect(l.base_image, from, p.rect.position)
			continue
		p.o += Vector2(spots[i])
		base.fill_rect(p.rect, l.base)
		img.fill_rect(p.rect, l.color)
		if l.image or l.vertex:
			slow.append([i, l.image, l.color, false])
		if l.get("base_image") or (l.vertex and not l.meta):
			slow.append([i, l.get("base_image"), l.color, true])
	places()
	if slow:
		uvs_of(olds)
		var out := []
		out.resize(slow.size())
		var lock := Mutex.new()
		var one := func(j: int):
			var r := resample(slow[j][0], slow[j][1], slow[j][2])
			lock.lock()
			out[j] = r
			lock.unlock()
		var id := WorkerThreadPool.add_group_task(one, slow.size(), -1, true)
		WorkerThreadPool.wait_for_group_task_completion(id)
		for j in slow.size():
			var r: Rect2i = patches[slow[j][0]].rect
			(base if slow[j][3] else img).blit_rect(
				out[j], Rect2i(Vector2i.ZERO, r.size), r.position
			)
	neighbours()


func frame(p: Patch) -> void:
	var sum := Vector3.ZERO
	p.both = looks[p.surf].both
	for t in p.tris:
		sum += (points[t * 3 + 2] - points[t * 3]).cross(points[t * 3 + 1] - points[t * 3])
	p.n = sum.normalized() if sum.length() > 0 else Vector3.UP
	var up := Vector3.FORWARD if absf(p.n.y) > .9 else Vector3.UP
	p.x = up.cross(p.n).normalized()
	p.y = p.n.cross(p.x) * -1.0
	measure(p, 1.0 if k <= 0 else k)
	var box := AABB(points[p.tris[0] * 3], Vector3.ZERO)
	for t in p.tris:
		for j in 3:
			box = box.expand(points[t * 3 + j])
	p.mid = box.get_center()
	p.far = box.size.length() / 2
	p.d = 0
	for t in p.tris:
		p.d += p.n.dot(points[t * 3] + points[t * 3 + 1] + points[t * 3 + 2]) / 3 / p.tris.size()


func measure(p: Patch, s: float) -> void:
	var low := Vector2(INF, INF)
	var high := -low
	for t in p.tris:
		for j in 3:
			var q := points[t * 3 + j]
			var v := Vector2(q.dot(p.x), q.dot(p.y)) * s
			low = low.min(v)
			high = high.max(v)
	var nudge := .0 if sharp else .25
	p.o = -low + Vector2.ONE * (pad + nudge)
	p.rect = Rect2i(
		Vector2i.ZERO,
		(
			Vector2i((high - low + Vector2.ONE * (nudge - .01)).ceil().max(Vector2.ONE))
			+ Vector2i.ONE * pad * 2
		)
	)


## True if the patch still lies in the old picture at the right scale. It may be turned or mirrored.
func stays(p: Patch, was: int) -> bool:
	var a := p.tris[0] * 3
	var b := a
	var most := .0
	for t in p.tris:
		for j in 3:
			var d := points[t * 3 + j].distance_squared_to(points[a])
			if d > most:
				most = d
				b = t * 3 + j
	var u0 := uvs[a] * was
	var u := uvs[b] * was - u0
	var p0 := Vector2(points[a].dot(p.x), points[a].dot(p.y))
	var q := (Vector2(points[b].dot(p.x), points[b].dot(p.y)) - p0) * k
	if absf(u.length() - q.length()) > .1 or q.length() < .01:
		return false
	for flip: float in [1.0, -1.0]:
		var f := Vector2(q.x * flip, q.y)
		var turn := f.angle_to(u)
		if absf(turn) < .0005:
			turn = 0
		var cs := cos(turn)
		var sn := sin(turn)
		var x := p.x * (cs * flip) - p.y * sn
		var y := p.x * (sn * flip) + p.y * cs
		var o := u0 - Vector2(points[a].dot(x), points[a].dot(y)) * k
		var good := true
		var low := Vector2(INF, INF)
		var high := -low
		for t in p.tris:
			for j in 3:
				var i := t * 3 + j
				var v := Vector2(points[i].dot(x), points[i].dot(y)) * k + o
				if v.distance_to(uvs[i] * was) > .1:
					good = false
					break
				low = low.min(v)
				high = high.max(v)
			if not good:
				break
		if not good:
			continue
		p.x = x
		p.y = y
		p.o = o
		var c := Vector2i((low + Vector2.ONE * .01).floor()) - Vector2i.ONE * pad
		p.rect = Rect2i(c, Vector2i((high - Vector2.ONE * .01).ceil()) + Vector2i.ONE * pad - c)
		return Rect2i(0, 0, was, was).encloses(p.rect)
	return false


func overlaps(was: int) -> bool:
	var cells := {}
	var g := maxi(was / 32, 4)
	for i in patches.size():
		var r := patches[i].rect.grow(-1)
		for cx in range(r.position.x / g, r.end.x / g + 1):
			for cy in range(r.position.y / g, r.end.y / g + 1):
				var c := cy * 4096 + cx
				if not cells.has(c):
					cells[c] = []
				for o: int in cells[c]:
					if patches[o].rect.grow(-1).intersects(r):
						return true
				cells[c].append(i)
	return false


## Picks the size of the picture and the scale, then packs the patches in rows, tallest first.
func find_room() -> Array:
	var box := AABB(points[0], Vector3.ZERO)
	for p in points:
		box = box.expand(p)
	var long := maxf(box.get_longest_axis_size(), .00001)
	var world := (
		maxf(
			part.global_basis.get_scale().abs().x,
			maxf(part.global_basis.get_scale().abs().y, part.global_basis.get_scale().abs().z)
		)
		if part.is_inside_tree()
		else 1.0
	)
	var most := 2048 if patches.size() > 700 or long * world > 8 else 1024
	var kept := k > 0
	if sharp and not kept:
		k = clampf(16 * world, 16 / long, 64 / long)
		for p in patches:
			measure(p, k)
	if sharp or kept:
		side = 32 if sharp else 1024
		while side <= (1024 if sharp else 2048):
			var r := pack()
			if r:
				return r
			side *= 2
	side = most
	if not kept or sharp:
		k = side / long
	for tries in 200:
		for p in patches:
			measure(p, k)
		var r := pack()
		if r:
			return r
		k *= .95
	return []


func pack() -> Array:
	var order := range(patches.size())
	var tallest_first := func(a, b):
		return (
			patches[a].rect.size.y > patches[b].rect.size.y
			if patches[a].rect.size.y != patches[b].rect.size.y
			else a < b
		)
	order.sort_custom(tallest_first)
	var out := []
	out.resize(order.size())
	var x := 0
	var y := 0
	var high := 0
	for i: int in order:
		var s := patches[i].rect.size
		if x + s.x > side:
			x = 0
			y += high
			high = 0
		if s.x > side or y + s.y > side:
			return []
		out[i] = Vector2i(x, y)
		x += s.x
		high = maxi(high, s.y)
	return out


func places() -> void:
	for i in patches.size():
		for t in patches[i].tris:
			for j in 3:
				uvs[t * 3 + j] = patches[i].at(points[t * 3 + j], k) / side


## Old corners, with everything the material does to them worked in.
func uvs_of(olds: PackedVector2Array) -> void:
	old = olds
	for t in surfs.size():
		var l: Dictionary = looks[surfs[t]]
		if l.image == null:
			continue
		var n := patches[of[t]].n.abs()
		for j in 3:
			var i := t * 3 + j
			if l.three:
				var v := points[i] / aspect
				if l.three == 2 and part.is_inside_tree():
					v = part.global_transform * v
				v = (v * l.scale + l.offset) * Vector3(1, -1, 1)
				old[i] = (
					Vector2(v.x, v.y)
					if n.z >= n.x and n.z >= n.y
					else Vector2(v.x, v.z) if n.y >= n.x else Vector2(-v.z, v.y)
				)
			else:
				old[i] = old[i] * Vector2(l.scale.x, l.scale.y) + Vector2(l.offset.x, l.offset.y)


var old := PackedVector2Array()


## Draws one patch from another picture, wherever its corners were there. Runs beside others, so it
## only reads.
func resample(i: int, from: Image, tint: Color) -> Image:
	var p := patches[i]
	var l: Dictionary = looks[p.surf]
	var w := p.rect.size.x
	var h := p.rect.size.y
	var out := PackedByteArray()
	out.resize(w * h * 4)
	var data := from.get_data() if from else PackedByteArray()
	var fw := from.get_width() if from else 1
	var fh := from.get_height() if from else 1
	var smooth: bool = l.soft and not (sharp and l.meta)
	var wrap: bool = l.repeat and not l.meta
	var lut := []
	var plain := tint == Color.WHITE
	if not plain:
		for c in 3:
			var a := PackedByteArray()
			for v in 256:
				a.append(roundi(times(Color(v / 255.0, 0, 0), Color(tint[c], 0, 0)).r * 255))
			lut.append(a)
	var shade: bool = l.vertex > 0 and colors.size() == points.size()
	var ts := []
	for t in p.tris:
		var a := p.at(points[t * 3], k)
		var b := p.at(points[t * 3 + 1], k)
		var c := p.at(points[t * 3 + 2], k)
		var big := (b - a).cross(c - a)
		if absf(big) > .0000001:
			ts.append([a, b, c, big, old[t * 3], old[t * 3 + 1], old[t * 3 + 2], t * 3])
	if ts.is_empty():
		return img.get_region(p.rect)
	var size := Vector2(fw, fh)
	var cur: Array = ts[0]
	for y in h:
		for x in w:
			var q := Vector2(p.rect.position.x + x + .5, p.rect.position.y + y + .5)
			var best := -INF
			var s := .0
			var r := .0
			for t: Array in [cur] if ts.size() == 1 else ts:
				var v: float = (q - t[0]).cross(t[2] - t[0]) / t[3]
				var u: float = (t[1] - t[0]).cross(q - t[0]) / t[3]
				var least := minf(1 - u - v, minf(u, v))
				if least > best:
					best = least
					s = v
					r = u
					cur = t
				if least >= 0:
					break
			var a := 1 - s - r
			if best < 0:
				a = maxf(a, 0)
				s = maxf(s, 0)
				r = maxf(r, 0)
				var all := a + s + r
				a /= all
				s /= all
				r /= all
			var at := (y * w + x) * 4
			var red := 255.0
			var green := 255.0
			var blue := 255.0
			var alpha := 255.0
			if from:
				var uv: Vector2 = (cur[4] * a + cur[5] * s + cur[6] * r) * size
				if smooth:
					uv -= Vector2(.5, .5)
					var fx := floori(uv.x)
					var fy := floori(uv.y)
					var dx := uv.x - fx
					var dy := uv.y - fy
					var x0 := posmod(fx, fw) if wrap else clampi(fx, 0, fw - 1)
					var x1 := posmod(fx + 1, fw) if wrap else clampi(fx + 1, 0, fw - 1)
					var y0 := posmod(fy, fh) if wrap else clampi(fy, 0, fh - 1)
					var y1 := posmod(fy + 1, fh) if wrap else clampi(fy + 1, 0, fh - 1)
					var i0 := (y0 * fw + x0) * 4
					var i1 := (y0 * fw + x1) * 4
					var i2 := (y1 * fw + x0) * 4
					var i3 := (y1 * fw + x1) * 4
					var w0 := (1 - dx) * (1 - dy)
					var w1 := dx * (1 - dy)
					var w2 := (1 - dx) * dy
					var w3 := dx * dy
					red = data[i0] * w0 + data[i1] * w1 + data[i2] * w2 + data[i3] * w3
					green = (
						data[i0 + 1] * w0
						+ data[i1 + 1] * w1
						+ data[i2 + 1] * w2
						+ data[i3 + 1] * w3
					)
					blue = (
						data[i0 + 2] * w0
						+ data[i1 + 2] * w1
						+ data[i2 + 2] * w2
						+ data[i3 + 2] * w3
					)
					alpha = (
						data[i0 + 3] * w0
						+ data[i1 + 3] * w1
						+ data[i2 + 3] * w2
						+ data[i3 + 3] * w3
					)
				else:
					var fx := floori(uv.x)
					var fy := floori(uv.y)
					var i0 := (
						(
							(posmod(fy, fh) if wrap else clampi(fy, 0, fh - 1)) * fw
							+ (posmod(fx, fw) if wrap else clampi(fx, 0, fw - 1))
						)
						* 4
					)
					red = data[i0]
					green = data[i0 + 1]
					blue = data[i0 + 2]
					alpha = data[i0 + 3]
			if not plain:
				red = lut[0][roundi(red)]
				green = lut[1][roundi(green)]
				blue = lut[2][roundi(blue)]
				alpha *= tint.a
			if shade:
				var c: Color = colors[cur[7]] * a + colors[cur[7] + 1] * s + colors[cur[7] + 2] * r
				if l.vertex == 1:
					c = c.linear_to_srgb()
				var m := times(Color(red / 255, green / 255, blue / 255, alpha / 255), c)
				red = m.r * 255
				green = m.g * 255
				blue = m.b * 255
			out[at] = roundi(red)
			out[at + 1] = roundi(green)
			out[at + 2] = roundi(blue)
			out[at + 3] = roundi(alpha)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)


func neighbours() -> void:
	var ids := numbers()
	var use := edges(ids)
	var once := {}
	for t in surfs.size():
		for j in 3:
			for o: int in use.get(ids[t * 3 + (j + 1) % 3] * 1048576 + ids[t * 3 + j], []):
				var a := of[t]
				var b := of[o]
				if (
					a != b
					and patches[a].surf == patches[b].surf
					and not once.has(a * 1048576 + b)
					and patches[a].n.dot(patches[b].n) > .88
				):
					once[a * 1048576 + b] = true
					patches[a].near.append(b)
	var some := {}
	for i in ids.size():
		some[ids[i]] = points[i]
	solid = some.size() * patches.size() < 200000 and patches.size() > 3
	if not solid:
		return
	var room := .0
	for p in patches:
		room = maxf(room, p.far)
	for p in patches:
		for q: Vector3 in some.values():
			if p.n.dot(q) - p.d > room * .002:
				solid = false
				return


## A new picture, and what to set on the part to show it.
func fork(title: String) -> Dictionary:
	origin = part.mesh
	under = sheet if sheet else under
	under_turns = under.turns if under else 0
	for l in looks:
		if l.tex and l.meta and l.tex.has_meta(KEY) and l.tex.resource_path.begins_with(Sheet.DIR):
			Sheet.ours[l.tex.resource_path] = true
	var i := Image.new()
	i.copy_from(img)
	img = i
	sheet = Sheet.create(img, title, not sharp)
	frozen = false
	var bases := []
	if looks.any(func(l): return l.get("base_image") != null or (l.vertex and not l.meta)):
		bases = [Sheet.create(base.duplicate(), title + " base", false).tex]
	var made := {}
	var mats: Array[Material] = []
	for l in looks:
		if not made.has(l.material):
			var m: BaseMaterial3D = (
				l.material.duplicate() if l.material is BaseMaterial3D else StandardMaterial3D.new()
			)
			if l.material == null:
				m.roughness = .8
				m.metallic = .2
			m.albedo_color = Color.WHITE
			m.albedo_texture = sheet.tex
			m.uv1_scale = Vector3.ONE
			m.uv1_offset = Vector3.ZERO
			m.uv1_triplanar = false
			m.vertex_color_use_as_albedo = false
			# Their pictures were laid out for the old places.
			for f in ["normal_enabled", "heightmap_enabled"]:
				m.set(f, false)
			for f in ["roughness_texture", "metallic_texture", "ao_texture", "emission_texture"]:
				m.set(f, null)
			m.texture_filter = (
				BaseMaterial3D.TEXTURE_FILTER_NEAREST
				if sharp
				else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			)
			m.texture_repeat = false
			var note := {"k": k, "aspect": aspect, "sharp": sharp, "color": l.base}
			if bases:
				note.bases = bases
			m.set_meta(KEY, note)
			made[l.material] = m
		mats.append(made[l.material])
	mesh = bake(mats)
	var out := {"mesh": mesh}
	if part.material_override:
		out.material_override = null
	for j in mesh.get_surface_count():
		out["surface_material_override/%d" % j] = null
	props = out
	return out


func bake(mats: Array[Material]) -> ArrayMesh:
	if shape:
		var s: Shape = shape.copy()
		s.materials = mats
		for t in faces.size():
			var u := s.uvs[faces[t]]
			for j in 3:
				u[corners[t * 3 + j]] = uvs[t * 3 + j]
			s.uvs[faces[t]] = u
		return s.bake()
	var m := ArrayMesh.new()
	for f in mats.size():
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var u := PackedVector2Array()
		for t in surfs.size():
			if surfs[t] == f:
				for j in 3:
					var i := t * 3 + j
					v.append(points[i] / aspect)
					n.append(normals[i])
					u.append(uvs[i])
		if v.is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = u
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(m.get_surface_count() - 1, mats[f])
	return m


var before := {}  # patch -> its pixels when the stroke began
var changed := {}  # patch -> the part of it that changed
var sure := {}  # Patches known to be in view during this stroke.
var eye := Vector3.ZERO  # Where you look from.
var around := PackedInt32Array()  # Patches near the brush.
var around_at := Vector3.INF
var around_r := .0
var fills := {}  # patch -> [pattern pixels, the same but faint]


func begin(eye_at: Vector3) -> void:
	before.clear()
	changed.clear()
	sure.clear()
	eye = eye_at
	around_at = Vector3.INF


func touch(i: int, r: Rect2i) -> void:
	if not before.has(i):
		before[i] = img.get_region(patches[i].rect)
		changed[i] = r
	else:
		changed[i] = changed[i].merge(r)


## From the finger into the shape. from and to are in this part's space. Gives {at, patch}, or {} if
## it misses.
func hit(from: Vector3, to: Vector3) -> Dictionary:
	for tries in 6:
		var h := tree.intersect_segment(from, to)
		if h.is_empty():
			return {}
		var i := of[h.face_index]
		var way := to - from
		if h.normal.dot(way) < 0 or patches[i].both:
			return {"at": h.position, "patch": i, "tri": h.face_index}
		from = h.position + way.normalized() * maxf(way.length() * .00001, .00001)
	return {}


func closest(p: Patch, h: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var least := INF
	for t in p.tris:
		var a := points[t * 3]
		var b := points[t * 3 + 1]
		var c := points[t * 3 + 2]
		var on := h - p.n * (p.n.dot(h) - p.n.dot(a))
		var x := (b - a).cross(on - a).dot(p.n)
		var y := (c - b).cross(on - b).dot(p.n)
		var z := (a - c).cross(on - c).dot(p.n)
		if x <= 0 and y <= 0 and z <= 0:
			return on
		for e: Array in [[a, b], [b, c], [c, a]]:
			var q := Geometry3D.get_closest_point_to_segment(h, e[0], e[1])
			var d := q.distance_squared_to(h)
			if d < least:
				least = d
				best = q
	return best


## Only what you can see: it faces you, and nothing is in front of it.
func in_view(i: int, h: Vector3, r: float) -> bool:
	if sure.has(i):
		return true
	var p := patches[i]
	if not p.both and p.n.dot(eye) <= p.d:
		return false
	var q := closest(p, h)
	if q.distance_to(h) > r:
		return false
	if not solid or p.both:
		var to := q + (eye - q).normalized() * maxf(r * .08, p.far * .01)
		if not tree.intersect_segment(eye, to).is_empty():
			return false
	sure[i] = true
	return true


func reach(h: Vector3, r: float) -> PackedInt32Array:
	if h.distance_to(around_at) > around_r or around_r < r:
		around_at = h
		around_r = r * 3
		around = PackedInt32Array()
		var far := r * 4
		for i in patches.size():
			var p := patches[i]
			if p.mid.distance_to(h) < p.far + far and absf(p.n.dot(h) - p.d) < far:
				around.append(i)
	return around


## One round dab, a ball of paint of radius r around h. Everything it does to one patch is a circle.
func dab(h: Vector3, r: float, tip: Tips) -> void:
	for i in reach(h, r):
		var p := patches[i]
		var d := p.n.dot(h) - p.d
		if absf(d) >= r:
			continue
		var c := p.at(h, k)
		var flat := sqrt(r * r - d * d) * k
		var area := (
			Rect2i(
				Vector2i((c - Vector2(flat, flat)).floor()), Vector2i.ONE * (ceili(flat * 2) + 1)
			)
			. grow(2)
			. intersection(p.rect)
		)
		if not area.has_area() or not in_view(i, h, r):
			continue
		touch(i, area)
		if sharp or flat < 5:
			small(p, i, c, area, d * k, r * k, tip)
			continue
		if tip.kind == "color":
			var s := tip.stamp(flat, absf(d) / r)
			var at := Vector2i((c - Vector2(s.get_size()) / 2).round())
			img.blend_rect(
				s,
				clip(at, s.get_width(), p.rect),
				Vector2i(maxi(at.x, p.rect.position.x), maxi(at.y, p.rect.position.y))
			)
			continue
		var from := filled(i, tip)
		if not tip.soft:
			disc(p, c, flat, from[0], tip.kind == "erase")
			continue
		for f: float in [1.0, .84, .68, .5]:
			var e := r * r * f * f - d * d
			if e > 0:
				disc(p, c, sqrt(e) * k, from[1], false)
		if tip.kind == "erase" and r * r * .1 > d * d:
			disc(p, c, sqrt(r * r * .1 - d * d) * k, from[0], true)


## The part of a stamp that lands inside r.
static func clip(at: Vector2i, size: int, r: Rect2i) -> Rect2i:
	var a := Rect2i(at, Vector2i(size, size)).intersection(r)
	return Rect2i(a.position - at, a.size)


## A circle cut out of another picture.
func disc(p: Patch, c: Vector2, flat: float, from: Image, whole: bool) -> void:
	var m := Tips.disc(maxi(roundi(flat * 2), 1))
	var at := Vector2i((c - Vector2(m.get_size()) / 2).round())
	var a := Rect2i(at, m.get_size()).intersection(p.rect)
	if not a.has_area():
		return
	var src := from.get_region(Rect2i(a.position - p.rect.position, a.size))
	var mask := m if a.size == m.get_size() else m.get_region(Rect2i(a.position - at, a.size))
	if whole:
		img.blit_rect_mask(src, mask, Rect2i(Vector2i.ZERO, a.size), a.position)
	else:
		img.blend_rect_mask(src, mask, Rect2i(Vector2i.ZERO, a.size), a.position)


func small(p: Patch, i: int, c: Vector2, area: Rect2i, d: float, r: float, tip: Tips) -> void:
	var from: Image = null if tip.kind == "color" else filled(i, tip)[0]
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var far := (Vector2(x + .5 - c.x, y + .5 - c.y).length_squared() + d * d) / (r * r)
			if far >= 1:
				if r > .75 or Vector2i(x, y) != Vector2i(c.floor()):
					continue
				far = 0  # A tip smaller than a pixel still paints one.
			var s := (
				tip.color
				if from == null
				else from.get_pixel(x - p.rect.position.x, y - p.rect.position.y)
			)
			var a := (
				Tips.fade(sqrt(far))
				if tip.soft and not sharp
				else 1.0 if sharp else clampf((1 - sqrt(far)) * r + .5, 0, 1)
			)
			if tip.kind == "erase":
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(s, a))
			else:
				s.a *= a
				img.set_pixel(x, y, img.get_pixel(x, y).blend(s))


## What a pattern or the eraser would put on this patch.
func filled(i: int, tip: Tips) -> Array:
	var key := "%d %s" % [i, tip.name()]
	if fills.has(key):
		return fills[key]
	if fills.size() > 400:
		fills.clear()
	var r := patches[i].rect
	var out := []
	if tip.kind == "erase":
		var b := base.get_region(r)
		out = [b, null]
		if tip.soft and not sharp:
			var l: Dictionary = looks[patches[i].surf]
			if l.get("base_image") == null and l.vertex == 0:
				var f := Image.create_empty(r.size.x, r.size.y, false, Image.FORMAT_RGBA8)
				f.fill(Color(l.base, l.base.a * Tips.FAINT))
				out[1] = f
			else:
				out[1] = Tips.faint(b)
	else:
		for t: Image in tip.tiles(k, sharp):
			out.append(spread(i, t))
	fills[key] = out
	return out


## Repeats a tile so that it lines up from patch to patch.
func spread(i: int, t: Image) -> Image:
	var p := patches[i]
	var out := Image.create_empty(p.rect.size.x, p.rect.size.y, false, Image.FORMAT_RGBA8)
	var s := t.get_width()
	var o := Vector2i((p.o - Vector2(p.rect.position)).round())
	for y in range(posmod(o.y, s) - s, p.rect.size.y, s):
		for x in range(posmod(o.x, s) - s, p.rect.size.x, s):
			out.blit_rect(t, Rect2i(0, 0, s, s), Vector2i(x, y))
	return out


## This patch and all that carry on from it smoothly.
func side_of(i: int) -> Array:
	var out := [i]
	var got := {i: true}
	var g := 0
	while g < out.size():
		for o in patches[out[g]].near:
			if not got.has(o):
				got[o] = true
				out.append(o)
		g += 1
	return out


func fill(list: Array, tip: Tips) -> void:
	for i: int in list:
		var r := patches[i].rect
		touch(i, r)
		if tip.kind == "color":
			img.fill_rect(r, tip.color)
		elif tip.kind == "erase":
			img.blit_rect(base, r, r.position)
		else:
			img.blend_rect(filled(i, tip)[0], Rect2i(Vector2i.ZERO, r.size), r.position)


func color_at(h: Dictionary) -> Color:
	var p := patches[h.patch]
	return img.get_pixelv(
		Vector2i(p.at(h.at, k).floor()).clamp(p.rect.position, p.rect.end - Vector2i.ONE)
	)


## Presses a picture onto everything in view under it. right and down are one picture width and
## height long.
func press(h: Vector3, n: Vector3, right: Vector3, down: Vector3, pic: Image) -> void:
	var r := maxf(right.length(), down.length()) * .71
	var pw := pic.get_width()
	var ph := pic.get_height()
	var pr := right / right.length_squared()
	var pd := down / down.length_squared()
	for i in reach(h, r):
		var p := patches[i]
		if p.n.dot(n) < .3 or absf(p.n.dot(h) - p.d) > r * .7 or not in_view(i, h, r):
			continue
		var c := p.at(h, k)
		var area := (
			Rect2i(
				Vector2i((c - Vector2(r, r) * k * 1.3).floor()), Vector2i.ONE * ceili(r * k * 2.6)
			)
			. intersection(p.rect)
		)
		if not area.has_area():
			continue
		touch(i, area)
		# It lies straight.
		if p.x.dot(pr) * right.length() > .9999 and p.y.dot(pd) * down.length() > .9999:
			var s := pic.duplicate() as Image
			s.resize(
				maxi(roundi(right.length() * k), 1),
				maxi(roundi(down.length() * k), 1),
				(
					Image.INTERPOLATE_NEAREST
					if sharp
					else (
						Image.INTERPOLATE_BILINEAR
						if right.length() * k > pw
						else Image.INTERPOLATE_LANCZOS
					)
				)
			)
			var at := Vector2i((c - Vector2(s.get_size()) / 2).round())
			var a := Rect2i(at, s.get_size()).intersection(p.rect)
			if a.has_area():
				img.blend_rect(s, Rect2i(a.position - at, a.size), a.position)
			continue
		var zero := p.n * p.d - h - (p.x * p.o.x + p.y * p.o.y) / k
		var dx := p.x / k
		var dy := p.y / k
		for y in range(area.position.y, area.end.y):
			var q := zero + dx * (area.position.x + .5) + dy * (y + .5)
			var u := q.dot(pr) + .5
			var v := q.dot(pd) + .5
			var su := dx.dot(pr)
			var sv := dx.dot(pd)
			for x in range(area.position.x, area.end.x):
				if u >= 0 and v >= 0 and u < 1 and v < 1:
					img.set_pixel(
						x, y, img.get_pixel(x, y).blend(pic.get_pixel(int(u * pw), int(v * ph)))
					)
				u += su
				v += sv


## Ends a stroke. Gives what the history needs: only the pixels that changed.
func finish() -> Array:
	var out := []
	for i: int in before:
		var r: Rect2i = changed[i]
		var now := img.get_region(r)
		var was: Image = before[i].get_region(Rect2i(r.position - patches[i].rect.position, r.size))
		if now.get_data() != was.get_data():
			out.append([r, Sheet.squeeze(was), Sheet.squeeze(now)])
	before.clear()
	changed.clear()
	return out


func cancel() -> void:
	for i: int in before:
		img.blit_rect(
			before[i], Rect2i(Vector2i.ZERO, patches[i].rect.size), patches[i].rect.position
		)
	before.clear()
	changed.clear()
