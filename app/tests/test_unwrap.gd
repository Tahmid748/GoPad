extends SceneTree
## Tests how Paint lays objects out and paints on them, without a window. Saves only to user://.
##
## [codeblock]
## godot --headless --path app -s res://tests/test_unwrap.gd
## [/codeblock]

const Shape := preload("res://addons/gopad/modeler/editable_mesh.gd")
const Ops := preload("res://addons/gopad/modeler/mesh_operations.gd")
const Sheet := preload("res://addons/gopad/modeler/paint/paint_texture.gd")
const Doc := preload("res://addons/gopad/modeler/paint/paint_document.gd")
const Tips := preload("res://addons/gopad/modeler/paint/paint_brush.gd")
var fails := 0
var passes := 0
var old_dir := []


func ok(what: String, good: bool, info: Variant = "") -> void:
	if good:
		passes += 1
	else:
		fails += 1
		print("FAIL %s  %s" % [what, info])


func part(m: Mesh, c := Color("4fa8d8")) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name = "Unwrap test"
	n.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	n.set_surface_override_material(0, mat)
	root.add_child(n)
	return n


func put(n: MeshInstance3D, d: Doc) -> void:
	var v := d.fork("Unwrap test")
	for x in v:
		n.set(x, v[x])


func tip(c := Color.RED, soft := false) -> Tips:
	var t := Tips.new()
	t.color = c
	t.soft = soft
	return t


func facing(d: Doc, v: Vector3) -> int:
	for i in d.patches.size():
		if d.patches[i].n.dot(v) > .99:
			return i
	return -1


func color(d: Doc, p: Vector3, i: int) -> Color:
	return d.color_at({"at": p, "patch": i})


func like(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < .03


func check(what: String, d: Doc) -> void:
	ok(what + " opens", d != null)
	if d == null:
		return
	ok(what + " has no overlaps", not d.overlaps(d.side))
	var worst := .0
	var out := 0
	for i in d.patches.size():
		var p := d.patches[i]
		if not Rect2i(0, 0, d.side, d.side).encloses(p.rect):
			out += 1
		for t in p.tris:
			for j in 3:
				var a := t * 3 + j
				var b := t * 3 + (j + 1) % 3
				var l := (d.points[a] - d.points[b]).length() * d.k
				worst = maxf(worst, absf((d.uvs[a] - d.uvs[b]).length() * d.side - l))
				if not Rect2(p.rect).has_point(d.uvs[a] * d.side):
					out += 1
	ok(what + " has even scale", worst < .6, worst)
	ok(what + " stays inside", out == 0, out)


func _init() -> void:
	run.call_deferred()


func run() -> void:
	old_dir = (
		Array(DirAccess.get_files_at(Sheet.DIR)) if DirAccess.dir_exists_absolute(Sheet.DIR) else []
	)
	layouts()
	dabs()
	again()
	reshaped()
	textured()
	speed()
	if DirAccess.dir_exists_absolute(Sheet.DIR):
		for f in DirAccess.get_files_at(Sheet.DIR):
			if not f in old_dir and f.begins_with("unwrap_test"):
				DirAccess.remove_absolute(Sheet.DIR.path_join(f))
	print("UNWRAP TESTS: %d passed, %d failed" % [passes, fails])
	quit(1 if fails else 0)


func layouts() -> void:
	var ball := SphereMesh.new()
	ball.radial_segments = 32
	ball.rings = 16
	var stretched := part(BoxMesh.new())
	stretched.scale = Vector3(1, 4, .5)
	for t in [
		["box", part(BoxMesh.new()), 6],
		["ball", part(ball), 544],
		["cylinder", part(CylinderMesh.new()), -1],
		["torus", part(TorusMesh.new()), -1],
		["ramp", part(PrismMesh.new()), 5],
		["stretched box", stretched, 6]
	]:
		for sharp in [0, 1]:
			var at := Time.get_ticks_msec()
			var d: Doc = Doc.open(t[1], sharp)
			check(t[0], d)
			if t[2] > 0:
				ok(t[0] + " patches", d.patches.size() == t[2], d.patches.size())
			print(
				(
					"  %-14s %4d patches, %4d px, %.0f px per unit, %d ms, solid %s"
					% [t[0], d.patches.size(), d.side, d.k, Time.get_ticks_msec() - at, d.solid]
				)
			)
	ok("box hides nothing", Doc.open(part(BoxMesh.new())).solid)


func dabs() -> void:
	var n := part(BoxMesh.new())
	var d: Doc = Doc.open(n)
	var blue := Color("4fa8d8")
	var top := facing(d, Vector3.UP)
	var front := facing(d, Vector3.BACK)
	var right := facing(d, Vector3.RIGHT)
	var back := facing(d, Vector3.FORWARD)
	var low := facing(d, Vector3.DOWN)
	ok("starts in its own color", like(color(d, Vector3(0, .5, 0), top), blue))
	var eye := Vector3(.4, 2, 3)
	d.begin(eye)
	var h := d.hit(eye, Vector3(0, .2, .5) * 2 - eye * 1.0)
	h = d.hit(Vector3(0, .5, 5), Vector3(0, .5, -5)) if h.is_empty() else h
	var edge := Vector3(0, .5, .5)
	d.dab(edge, .1, tip())
	ok(
		"paints both sides of an edge",
		(
			like(color(d, Vector3(0, .5, .45), top), Color.RED)
			and like(color(d, Vector3(0, .45, .5), front), Color.RED)
		)
	)
	ok("only near the brush", like(color(d, Vector3(0, .5, .3), top), blue))
	var bad := 0
	for x in range(-80, 81, 4):
		if (
			like(color(d, Vector3(x / 1000.0, .5, .5), top), Color.RED)
			!= like(color(d, Vector3(x / 1000.0, .5, .5), front), Color.RED)
		):
			bad += 1
	ok("no seam along the edge", bad == 0, bad)
	var parts := d.finish()
	ok("one stroke, two patches", parts.size() == 2, parts.size())
	d.begin(eye)
	d.dab(Vector3(0, .5, -.5), .1, tip())
	ok(
		"not on the far side",
		(
			like(color(d, Vector3(0, .5, -.45), top), Color.RED)
			and like(color(d, Vector3(0, .45, -.5), back), blue)
		)
	)
	d.cancel()
	ok("cancel takes it back", like(color(d, Vector3(0, .5, -.45), top), blue))
	# Soft: smooth across an edge
	d.begin(eye)
	for i in 6:
		d.dab(Vector3(-.3 + i * .02, .5, .5), .12, tip(Color.GREEN, true))
	var most := .0
	for x in range(-380, -100, 10):
		var a := color(d, Vector3(x / 1000.0, .5, .499), top)
		var b := color(d, Vector3(x / 1000.0, .499, .5), front)
		most = maxf(most, absf(a.g - b.g))
	ok("soft paint matches across the edge", most < .08, most)
	d.finish()
	# Fill, eraser, pattern
	eye = Vector3(3, 1, 3)
	d.begin(eye)
	d.fill([right], tip(Color.YELLOW))
	ok(
		"fill",
		(
			like(color(d, Vector3(.5, 0, 0), right), Color.YELLOW)
			and like(color(d, Vector3(0, 0, .5), front), blue)
		)
	)
	d.finish()
	var e := tip()
	e.kind = "erase"
	d.begin(eye)
	d.dab(Vector3(.5, 0, 0), .1, e)
	ok(
		"eraser",
		(
			like(color(d, Vector3(.5, 0, 0), right), blue)
			and like(color(d, Vector3(.5, .3, 0), right), Color.YELLOW)
		)
	)
	e.soft = true
	for i in 12:
		d.dab(Vector3(.5, .3, 0), .1, e)
	ok(
		"soft eraser",
		like(color(d, Vector3(.5, .3, 0), right), blue),
		color(d, Vector3(.5, .3, 0), right)
	)
	d.finish()
	for w in Tips.PATTERNS:
		var t := tip()
		t.kind = "pattern"
		t.pattern = w
		t.width = .5
		d.begin(eye)
		d.fill([front], t)
		d.dab(Vector3(0, .5, 0), .2, t)
		ok(w + " leaves marks", d.finish().size() > 0)
	for w in Tips.PATTERNS:
		Tips.tile(w, Color.RED).save_png("user://tile_%s.png" % w)
	# Something in the way
	var two := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.append_from(
		BoxMesh.new(), 0, Transform3D(Basis.from_scale(Vector3(1, 1, .02)), Vector3(0, 0, .06))
	)
	st.append_from(
		BoxMesh.new(), 0, Transform3D(Basis.from_scale(Vector3(1, 1, .02)), Vector3.ZERO)
	)
	two = st.commit()
	var dd: Doc = Doc.open(part(two))
	ok("thin plates can hide things", not dd.solid)
	dd.begin(Vector3(0, 0, 5))
	dd.dab(Vector3(0, 0, .07), .15, tip())
	var hidden := 0
	for i in dd.before:
		if dd.patches[i].d < .05 or dd.patches[i].n.z < .5:
			hidden += 1
	ok(
		"paint stays off what is hidden",
		hidden == 0 and dd.before.size() == 1,
		[hidden, dd.before.size()]
	)


# Opening again must change nothing, undo must restore every pixel, and copies must stay apart.
func again() -> void:
	for m in [BoxMesh.new(), SphereMesh.new(), Shape.from_mesh(CylinderMesh.new()).bake()]:
		var n := part(m)
		var d: Doc = Doc.open(n)
		var was := n.mesh.get_aabb()
		d.begin(Vector3(0, 3, 3))
		put(n, d)
		var clean := d.img.get_data()
		d.dab(Vector3(0, .4, .4), .3, tip())
		var parts := d.finish()
		var painted := d.img.get_data()
		ok("it painted", clean != painted)
		ok("same size", was.is_equal_approx(n.mesh.get_aabb()))
		d.sheet.patch(parts, 1)
		ok("undo restores every pixel", d.img.get_data() == clean)
		d.sheet.patch(parts, 2)
		ok("redo too", d.img.get_data() == painted)
		var twin: MeshInstance3D = n.duplicate()
		root.add_child(twin)
		var e: Doc = Doc.open(twin)
		ok(
			"opening again changes nothing",
			e.side == d.side and e.k == d.k and e.img.get_data() == painted
		)
		put(twin, e)
		e.begin(Vector3(0, 3, 3))
		e.fill([0], tip(Color.GREEN))
		e.finish()
		e.sheet.show()
		ok(
			"copies stay apart",
			(
				d.img.get_data() == painted
				and e.img.get_data() != painted
				and d.sheet.tex.resource_path != e.sheet.tex.resource_path
			)
		)
		var back: Shape = Shape.from_node(n)
		ok("can still be reshaped", back != null and back.problems().is_empty())


func reshaped() -> void:
	var n := part(BoxMesh.new())
	var d: Doc = Doc.open(n)
	var top := facing(d, Vector3.UP)
	put(n, d)
	d.begin(Vector3(0, 5, 0))
	d.fill([top], tip(Color.GREEN))
	d.dab(Vector3(0, .5, 0), .1, tip())
	d.finish()
	d.sheet.show()
	var s: Shape = Shape.from_node(n)
	ok("clean faces after painting", s.faces.size() == 6, s.faces.size())
	var t := -1
	for i in 6:
		if s.normal(i).y > .9:
			t = i
	s = Ops.shrink(s, [t], .2)
	s = Ops.pull(s, [t], .5)
	n.mesh = s.bake()
	var e: Doc = Doc.open(n)
	check("reshaped box", e)
	ok("walls have a patch each", e.patches.size() == 14, e.patches.size())
	ok(
		"paint is kept",
		(
			like(color(e, Vector3(0, 1, 0), facing_at(e, Vector3(0, 1, 0))), Color.RED)
			and like(color(e, Vector3(.2, 1, .2), facing_at(e, Vector3(.2, 1, .2))), Color.GREEN)
			and like(color(e, Vector3(.45, .5, 0), facing_at(e, Vector3(.45, .5, 0))), Color.GREEN)
		)
	)
	ok(
		"new walls match",
		like(color(e, Vector3(.3, .8, 0), facing_at(e, Vector3(.3, .8, 0))), Color.GREEN),
		color(e, Vector3(.3, .8, 0), facing_at(e, Vector3(.3, .8, 0)))
	)
	ok("same scale", is_equal_approx(e.k, d.k), [e.k, d.k])
	put(n, e)
	s = Shape.from_node(n)
	s = Ops.shift(s, Ops.points_of(s, [t]), Vector3(.2, .3, 0))
	n.mesh = s.bake()
	var f: Doc = Doc.open(n)
	check("slanted box", f)
	ok(
		"paint survives slanting",
		like(color(f, Vector3(.2, 1.3, 0), facing_at(f, Vector3(.2, 1.3, 0))), Color.RED)
	)
	var c: Shape = Ops.color(Shape.from_node(n), [t], Color.BLUE)
	ok(
		"Color replaces the paint",
		(
			c.materials[c.mats[t]].albedo_texture == null
			and c.materials[c.mats[t]].albedo_color == Color.BLUE
		)
	)
	n.mesh = c.bake()
	var g: Doc = Doc.open(n)
	check("colored after painting", g)
	ok(
		"and Paint takes that over",
		like(color(g, Vector3(.2, 1.3, 0), facing_at(g, Vector3(.2, 1.3, 0))), Color.BLUE)
	)
	var m: Shape = Ops.mirror(Shape.from_node(part(d.mesh)), 0)
	var mm: Doc = Doc.open(part(m.bake()))
	check("mirrored", mm)
	var h: Doc = Doc.open(n, 1)
	check("sharp pixels", h)
	ok("sharp is small", h.side <= 256, h.side)


func facing_at(d: Doc, p: Vector3) -> int:
	var best := -1
	var least := INF
	for i in d.patches.size():
		var x := d.closest(d.patches[i], p).distance_to(p)
		if x < least:
			least = x
			best = i
	return best


func textured() -> void:
	var i := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			i.set_pixel(x, y, Color.RED if x < 32 else Color.GREEN)
	var n := part(PlaneMesh.new(), Color.WHITE)
	n.get_surface_override_material(0).albedo_texture = ImageTexture.create_from_image(i)
	var d: Doc = Doc.open(n)
	ok(
		"a picture is kept",
		(
			like(color(d, Vector3(-.5, 0, .3), 0), Color.RED)
			and like(color(d, Vector3(.5, 0, .3), 0), Color.GREEN)
		)
	)
	put(n, d)
	d.begin(Vector3(0, 5, 0))
	d.fill([0], tip(Color.BLUE))
	d.finish()
	d.sheet.show()
	var e: Doc = Doc.open(n)
	ok("the original is remembered", like(color(e, Vector3(.5, 0, 0), 0), Color.BLUE))
	var t := tip()
	t.kind = "erase"
	e.begin(Vector3(0, 5, 0))
	e.fill([0], t)
	ok(
		"and the eraser brings it back",
		(
			like(color(e, Vector3(.5, 0, .3), 0), Color.GREEN)
			and like(color(e, Vector3(-.5, 0, .3), 0), Color.RED)
		)
	)
	var v := part(BoxMesh.new(), Color.WHITE)
	v.get_surface_override_material(0).uv1_scale = Vector3(2, 2, 2)
	v.get_surface_override_material(0).albedo_texture = ImageTexture.create_from_image(i)
	check("repeated picture", Doc.open(v))


func speed() -> void:
	var ball := SphereMesh.new()
	ball.radial_segments = 32
	ball.rings = 16
	for m in [BoxMesh.new(), ball, TorusMesh.new()]:
		for r: float in [.02, .1, .3]:
			for kind in ["color", "soft", "Bricks"]:
				var d: Doc = Doc.open(part(m))
				var t := tip(Color.RED, kind == "soft")
				if kind == "Bricks":
					t.kind = "pattern"
					t.pattern = kind
					t.width = .5
				var eye := Vector3(0, 1.5, 3)
				d.begin(eye)
				var a := Time.get_ticks_usec()
				var worst := 0
				for i in 40:
					var b := Time.get_ticks_usec()
					var h := d.hit(
						eye, Vector3(-.2 + i * .01, .1, 0) + (Vector3(-.2 + i * .01, .1, 0) - eye)
					)
					if h:
						d.dab(h.at, r, t)
					worst = maxi(worst, Time.get_ticks_usec() - b)
				print(
					(
						"  %-12s r %.2f %-7s %.2f ms a dab, worst %.1f"
						% [
							m.get_class(),
							r,
							kind,
							(Time.get_ticks_usec() - a) / 40000.0,
							worst / 1000.0
						]
					)
				)
