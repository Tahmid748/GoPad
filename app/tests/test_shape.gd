extends SceneTree
## Tests the modeller's shapes, without a window. Saves only to user://.
##
## [codeblock]
## godot --headless --path app -s res://tests/test_shape.gd
## [/codeblock]

const Shape := preload("res://addons/gopad/modeler/editable_mesh.gd")
const Ops := preload("res://addons/gopad/modeler/mesh_operations.gd")
const Knife := preload("res://addons/gopad/modeler/knife_tool.gd")
const Share := preload("res://addons/gopad/modeler/mesh_export.gd")
var fails := 0
var passes := 0


func ok(what: String, good: bool, info: Variant = "") -> void:
	if good:
		passes += 1
	else:
		fails += 1
		print("FAIL %s  %s" % [what, info])


# Area, volume, and whether every triangle's normal agrees with its direction.
func measure(m: Mesh) -> Dictionary:
	var out := {"area": 0.0, "volume": 0.0, "wrong": 0, "tris": 0}
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ids: PackedInt32Array = (
			a[Mesh.ARRAY_INDEX]
			if a[Mesh.ARRAY_INDEX] != null
			else PackedInt32Array(range(v.size()))
		)
		for i in range(0, ids.size(), 3):
			var p := v[ids[i]]
			var q := v[ids[i + 1]]
			var r := v[ids[i + 2]]
			var c := (r - p).cross(q - p)
			out.area += c.length() / 2
			out.volume += p.dot(r.cross(q)) / 6
			out.tris += 1
			if c.length() > .0000001 and c.dot(n[ids[i]]) <= 0:
				out.wrong += 1
	return out


func check(what: String, m: Mesh, s: RefCounted) -> void:
	ok(what + " converts", s != null)
	if s == null:
		return
	ok(what + " has no problems", s.problems().is_empty(), s.problems())
	var b: ArrayMesh = s.bake()
	var x := m.get_aabb()
	var y := b.get_aabb()
	ok(
		what + " keeps its size",
		x.position.distance_to(y.position) < .0001 and x.size.distance_to(y.size) < .0001,
		[x, y]
	)
	var p := measure(m)
	var q := measure(b)
	ok(what + " keeps its surface", absf(p.area - q.area) < maxf(p.area, .001) * .001, [p, q])
	ok(
		what + " keeps its volume",
		absf(p.volume - q.volume) < maxf(absf(p.volume), .001) * .001,
		[p, q]
	)
	ok(what + " faces outwards", q.wrong == 0, q)
	var again: RefCounted = Shape.from_mesh(b)
	ok(what + " reads back the same", again != null and s.same_as(again))


func reload(m: Mesh, ext: String) -> Mesh:
	var r := Node3D.new()
	var i := MeshInstance3D.new()
	i.mesh = m
	r.add_child(i)
	i.owner = r
	var p := PackedScene.new()
	p.pack(r)
	r.free()
	var f := "user://shape_test." + ext
	ResourceSaver.save(p, f)
	var n: Node = ResourceLoader.load(f, "", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var out: Mesh = n.get_child(0).mesh
	n.free()
	DirAccess.remove_absolute(f)
	return out


func corners(s: RefCounted) -> Dictionary:
	var out := {}
	for f in s.faces:
		out[f.size()] = out.get(f.size(), 0) + 1
	return out


func _init() -> void:
	basics()
	samples()
	odd_ones()
	damage()
	pulls()
	reshapes()
	cuts()
	connects()
	drawn()
	edge_pulls()
	small_parts()
	mirrors()
	wild()
	speed()
	await solids()
	print("SHAPE TESTS: %d passed, %d failed" % [passes, fails])
	quit(1 if fails else 0)


func basics() -> void:
	var cyl := CylinderMesh.new()
	cyl.radial_segments = 32
	cyl.rings = 0
	var cone := CylinderMesh.new()
	cone.top_radius = 0
	cone.radial_segments = 32
	cone.rings = 0
	var ball := SphereMesh.new()
	ball.radial_segments = 32
	ball.rings = 16
	var cut := BoxMesh.new()
	cut.subdivide_width = 3
	cut.subdivide_depth = 2
	for t in [
		["box", BoxMesh.new(), {4: 6}, 8],
		["cut box", cut, {4: 6}, 8],
		["cylinder", cyl, {4: 32, 32: 2}, 64],
		["cone", cone, {3: 32, 32: 1}, 33],
		["ramp", PrismMesh.new(), {4: 3, 3: 2}, 6],
		["ball", ball, {3: 64, 4: 480}, 514]
	]:
		var s: RefCounted = Shape.from_mesh(t[1])
		check(t[0], t[1], s)
		ok(
			t[0] + " has clean faces",
			corners(s) == t[2] and s.points.size() == t[3],
			[corners(s), s.points.size()]
		)
		ok(t[0] + " is closed", s.is_closed())
		ok(t[0] + " edges add up", s.points.size() - s.edges().size() + s.faces.size() == 2)


func samples() -> void:
	for f in DirAccess.get_files_at("res://objects"):
		if f.get_extension() != "tscn":
			continue
		var n: Node = load("res://objects/" + f).instantiate()
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			# Reshape says no to animated ones, like the alligator
			if m.skin:
				continue
			var name := f.get_basename() + "/" + m.name
			var s: RefCounted = Shape.from_node(m)
			check(name, m.mesh, s)
			if s == null:
				continue
			ok(
				name + " keeps its look",
				s.bake().surface_get_material(0) == m.get_active_material(0)
			)
			for ext in ["tscn", "scn"]:
				var back: RefCounted = Shape.from_mesh(reload(s.bake(), ext))
				ok(name + " survives saving as " + ext, back != null and s.same_as(back))
			print(
				(
					"  %-22s %4d triangles -> %4d faces%s"
					% [
						name,
						measure(m.mesh).tris,
						s.faces.size(),
						"" if s.is_closed() else "  (open)"
					]
				)
			)
		n.free()


func odd_ones() -> void:
	# An L-shaped block, small enough to upset Godot's splitter
	for k in [1.0, .001]:
		var l: RefCounted = Shape.new()
		l.materials.append(null)
		for z in [0, 1]:
			for p in [
				Vector2(0, 0),
				Vector2(0, 4),
				Vector2(1, 4),
				Vector2(1, 1),
				Vector2(4, 1),
				Vector2(4, 0)
			]:
				l.points.append(Vector3(p.x, p.y, z) * k)
		l.faces.append(PackedInt32Array([6, 7, 8, 9, 10, 11]))
		l.faces.append(PackedInt32Array([5, 4, 3, 2, 1, 0]))
		for i in 6:
			l.faces.append(PackedInt32Array([i, (i + 1) % 6, (i + 1) % 6 + 6, i + 6]))
		for f in l.faces:
			var u := PackedVector2Array()
			u.resize(f.size())
			l.uvs.append(u)
			l.mats.append(0)
		ok("L block is sound", l.problems().is_empty() and l.is_closed(), l.problems())
		var q := measure(l.bake())
		ok("L block volume", is_equal_approx(q.volume / (k * k * k), 7.0) and q.wrong == 0, q)
		var bare: ArrayMesh = l.bake()
		bare.remove_meta(Shape.KEY)
		var s: RefCounted = Shape.from_mesh(bare)
		ok("L block converts back", corners(s) == {6: 2, 4: 6} and s.is_closed(), corners(s))
	var plane: RefCounted = Shape.from_mesh(PlaneMesh.new())
	ok("a flat sheet is open", plane.faces.size() == 1 and not plane.is_closed())
	# Two colors: one unused slot is dropped, and neighbours of different colors stay apart
	var two: RefCounted = Shape.from_mesh(BoxMesh.new())
	var red := StandardMaterial3D.new()
	two.materials.append(StandardMaterial3D.new())
	two.materials.append(red)
	two.mats[3] = 2
	var b: ArrayMesh = two.bake()
	ok(
		"two colors make two surfaces",
		b.get_surface_count() == 2 and b.surface_get_material(1) == red
	)
	var t: RefCounted = Shape.from_mesh(b)
	ok("colors read back", t.mats[3] == 1 and t.materials[1] == red)
	red.normal_enabled = true
	ok("bumpy materials get tangents", two.bake().surface_get_arrays(1)[Mesh.ARRAY_TANGENT] != null)


func damage() -> void:
	ok("no mesh is refused", Shape.why_not(null) != "" and Shape.from_mesh(null) == null)
	var lines := ArrayMesh.new()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[0] = PackedVector3Array([Vector3.ZERO, Vector3.ONE])
	lines.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, a)
	ok("lines are refused", Shape.why_not(lines) != "")
	var skinned := ArrayMesh.new()
	a = BoxMesh.new().get_mesh_arrays()
	var n: int = a[0].size()
	var bones := PackedInt32Array()
	bones.resize(n * 4)
	var w := PackedFloat32Array()
	w.resize(n * 4)
	for i in n:
		w[i * 4] = 1
	a[Mesh.ARRAY_BONES] = bones
	a[Mesh.ARRAY_WEIGHTS] = w
	skinned.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	ok("skinned meshes are refused", Shape.why_not(skinned) != "")
	var good: ArrayMesh = Shape.from_mesh(BoxMesh.new()).bake()
	var d: Dictionary = good.get_meta(Shape.KEY)
	var newer := d.duplicate()
	newer.version = 99
	good.set_meta(Shape.KEY, newer)
	ok("newer data is refused", Shape.from_mesh(good) == null)
	for key in ["points", "sizes", "corners", "uvs", "mats"]:
		var bad := d.duplicate()
		bad.erase(key)
		good.set_meta(Shape.KEY, bad)
		var s: RefCounted = Shape.from_mesh(good)
		ok(
			"missing %s is rebuilt" % key,
			s != null and s.faces.size() == 6 and s.problems().is_empty()
		)
	var off := d.duplicate()
	var c: PackedInt32Array = d.corners.duplicate()
	c[0] = 999
	off.corners = c
	good.set_meta(Shape.KEY, off)
	var r: RefCounted = Shape.from_mesh(good)
	ok("wrong corners are rebuilt", r != null and r.faces.size() == 6 and r.problems().is_empty())


func sound(what: String, s: RefCounted) -> void:
	ok(what + " is sound", s.problems().is_empty() and s.is_closed(), s.problems())


func facing(s: RefCounted, d: Vector3) -> int:
	for i in s.faces.size():
		if s.normal(i).dot(d) > .99:
			return i
	return -1


func pulls() -> void:
	var s: RefCounted = Shape.from_mesh(BoxMesh.new())
	var keep: RefCounted = s.copy()
	var top := facing(s, Vector3.UP)
	var right := facing(s, Vector3.RIGHT)
	var low := facing(s, Vector3.DOWN)
	var a: RefCounted = Ops.pull(s, [top], .5)
	sound("pull out", a)
	ok(
		"pull out grows",
		(
			is_equal_approx(measure(a.bake()).volume, 1.5)
			and a.faces.size() == 10
			and a.points.size() == 12
		),
		[a.faces.size(), a.points.size()]
	)
	ok("pulled face stays picked", a.normal(top).y > .99 and is_equal_approx(a.center(top).y, 1.0))
	ok("the original is untouched", s.same_as(keep))
	var c: RefCounted = Ops.pull(s, [top], -.4)
	sound("push in", c)
	ok(
		"push in leaves no thin rim",
		c.faces.size() == 6 and is_equal_approx(measure(c.bake()).area, 4.4),
		c.faces.size()
	)
	ok("push in shrinks", is_equal_approx(measure(c.bake()).volume, .6), measure(c.bake()))
	var two: RefCounted = Ops.pull(s, [top, right], .5)
	sound("two joined faces", two)
	ok("joined faces share walls", two.faces.size() == 12, two.faces.size())
	var far: RefCounted = Ops.pull(s, [top, low], .5)
	sound("two far faces", far)
	ok("far faces go their own way", is_equal_approx(measure(far.bake()).volume, 2.0))
	ok(
		"pulling everything changes nothing",
		(
			Ops.pull(s, range(6), .5).same_as(s)
			and Ops.pull(s, [], .5).same_as(s)
			and Ops.pull(s, [top], 0.0).same_as(s)
		)
	)
	ok("room inwards", is_equal_approx(Ops.room(s, [top]), 1.0), Ops.room(s, [top]))
	var m: RefCounted = Ops.shift(s, Ops.points_of(s, [top]), Vector3(.3, .5, 0))
	sound("move", m)
	ok("move adds nothing", m.faces.size() == 6 and is_equal_approx(measure(m.bake()).volume, 1.5))
	s.materials.append(null)
	s.mats[top] = 1
	var d: RefCounted = Ops.pull(s, [top], .5)
	ok("walls keep the face's color", d.mats.count(1) == 5, d.mats)


func same_solid(what: String, s: RefCounted, a: RefCounted) -> void:
	sound(what, a)
	var p := measure(s.bake())
	var q := measure(a.bake())
	ok(
		what + " changes nothing you can see",
		is_equal_approx(p.area, q.area) and is_equal_approx(p.volume, q.volume),
		[p, q]
	)
	ok(
		what + " edges add up",
		(
			a.points.size() - a.edges().size() + a.faces.size()
			== s.points.size() - s.edges().size() + s.faces.size()
		)
	)


func edge_pulls() -> void:
	var s: RefCounted = Shape.from_mesh(BoxMesh.new())
	var t: PackedInt32Array = s.faces[facing(s, Vector3.UP)]
	var e: Vector2i = Ops.key(t[0], t[1])
	var got: Array = Ops.pull_edges(s, [e], Vector3(0, .5, 0))
	var w: RefCounted = got[0]
	sound("edge pulled up", w)
	ok(
		"a wall with two sides",
		(
			w.faces.size() == 8
			and w.points.size() == 10
			and w.is_closed()
			and w.normal(6).is_equal_approx(-w.normal(7))
		),
		w.faces.size()
	)
	ok(
		"the new edge is given back",
		(
			got[1].size() == 1
			and is_equal_approx(w.points[got[1][0].x].y, 1)
			and is_equal_approx(w.points[got[1][0].y].y, 1)
		),
		got[1]
	)
	var again: Array = Ops.pull_edges(w, got[1], Vector3(.3, 0, .3))
	sound("and pulled on", again[0])
	ok("goes on from there", again[0].faces.size() == 10 and again[0].is_closed())
	var thick: RefCounted = Ops.pull(w, [6], .2)
	sound("wall made thick", thick)
	ok(
		"thick wall is solid",
		thick.is_closed() and is_equal_approx(measure(thick.bake()).volume, 1 + .5 * .2),
		measure(thick.bake())
	)
	var gone: RefCounted = Ops.dissolve(w, got[1])
	same_solid("deleting its edge takes the wall away", s, gone)
	ok("nothing left of it", gone.faces.size() == 6 and gone.points.size() == 8)
	var ring := range(4).map(func(i): return Ops.key(t[i], t[(i + 1) % 4]))
	var box: Array = Ops.pull_edges(s, ring, Vector3(0, .4, 0))
	sound("a rim all round", box[0])
	ok(
		"corners are shared",
		(
			box[0].points.size() == 12
			and box[0].faces.size() == 14
			and box[1].size() == 4
			and box[0].is_closed()
		)
	)
	ok("none along itself", Ops.pull_edges(s, [e], s.points[e.y] - s.points[e.x])[1].is_empty())
	var open: RefCounted = Ops.remove(s, [facing(s, Vector3.UP)])
	var keep := func(x): return open.points[x.x].y > .4 and open.points[x.y].y > .4
	var top: Array = open.edges().filter(keep)
	var up: Array = Ops.pull_edges(open, top, Vector3(0, .5, 0))
	ok("beside a hole has no problems", up[0].problems().is_empty(), up[0].problems())
	var matches := func(f):
		return range(5).any(func(o): return up[0].normal(o).is_equal_approx(up[0].normal(f)))
	ok(
		"carries the sides on",
		up[0].faces.size() == 9 and range(5, 9).all(matches),
		up[0].faces.size()
	)


func drawn() -> void:
	var s: RefCounted = Shape.from_mesh(BoxMesh.new())
	var top := facing(s, Vector3.UP)
	var right := facing(s, Vector3.RIGHT)
	var front := facing(s, Vector3.BACK)
	var on := func(f: int, x: float, y: float, z: float) -> Dictionary:
		return Knife.on_face(f, Vector3(x, y, z))
	var a: Array = Knife.cut(
		s, [on.call(top, -.3, .5, .1), on.call(top, 0, .5, -.2), on.call(top, .3, .5, .1)]
	)
	ok("a bent line", a[0] != null, a[1])
	if a[0]:
		same_solid("bent line", s, a[0])
		ok(
			"runs out to the edges",
			a[0].faces.size() == 7 and a[0].points.size() == 13,
			[a[0].faces.size(), a[0].points.size()]
		)
	var b: Array = Knife.cut(
		s,
		[
			on.call(top, -.3, .5, -.3),
			on.call(top, .3, .5, -.3),
			on.call(top, .3, .5, .3),
			on.call(top, 0, .5, 0),
			on.call(top, -.3, .5, .3)
		],
		true
	)
	ok("an outline on one face", b[0] != null, b[1])
	if b[0]:
		same_solid("outline", s, b[0])
		ok("the outline is one face", b[0].faces.size() == 8 and b[0].faces[top].size() == 5)
		var hill: RefCounted = Ops.pull(b[0], [top], .4)
		sound("pulled outline", hill)
		ok("and can be pulled", measure(hill.bake()).volume > 1.05)
	var c: Array = Knife.cut(s, [on.call(top, 0, .5, 0), on.call(front, .1, 0, .5)])
	ok("over an edge", c[0] != null, c[1])
	if c[0]:
		same_solid("over an edge", s, c[0])
		ok("cuts both faces", c[0].faces.size() == 8, c[0].faces.size())
	var d: Array = Knife.cut(
		s, [on.call(top, .2, .5, .2), on.call(right, .5, .2, .2), on.call(front, .2, .2, .5)], true
	)
	ok("an outline round a corner", d[0] != null, d[1])
	if d[0]:
		same_solid("round a corner", s, d[0])
		ok("three faces cut", d[0].faces.size() == 9, d[0].faces.size())
	var t: PackedInt32Array = s.faces[top]
	var e: Array = Knife.cut(s, [Knife.corner(s, t[0]), Knife.corner(s, t[2])])
	ok(
		"corner to corner",
		e[0] != null and e[0].faces.size() == 7 and e[0].points.size() == 8,
		e[1]
	)
	ok(
		"along an edge does nothing",
		Knife.cut(s, [Knife.corner(s, t[0]), Knife.corner(s, t[1])])[0] == null
	)
	ok(
		"a knot is refused",
		(
			(
				Knife
				. cut(
					s,
					[
						on.call(top, -.3, .5, -.3),
						on.call(top, .3, .5, .3),
						on.call(top, .3, .5, -.3),
						on.call(top, -.3, .5, .3)
					],
					true
				)[0]
			)
			== null
		)
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var good := 0
	var tried := 0
	for m: Mesh in [
		BoxMesh.new(), SphereMesh.new(), CylinderMesh.new(), TorusMesh.new(), PrismMesh.new()
	]:
		if m is SphereMesh or m is CylinderMesh:
			m.radial_segments = 12
		if m is TorusMesh:
			m.rings = 12
			m.ring_segments = 8
		if m is SphereMesh:
			m.rings = 6
		var o: RefCounted = Shape.from_mesh(m)
		for i in 60:
			var spots := []
			var f: int = rng.randi() % o.faces.size()
			for k in rng.randi_range(2, 5):
				var use: Dictionary = o.edge_uses()
				var ring: PackedInt32Array = o.faces[f]
				var w := Vector3.ZERO
				var sum := 0.0
				for p in ring:
					var g := rng.randf_range(.1, 1)
					w += o.points[p] * g
					sum += g
				spots.append(Knife.on_face(f, w / sum))
				var step := rng.randi() % ring.size()
				f = use[Vector2i(ring[(step + 1) % ring.size()], ring[step])][0]
			tried += 1
			var got: Array = Knife.cut(o, spots, rng.randf() < .4 and spots.size() > 2)
			if got[0]:
				good += 1
				ok(
					"random line is sound",
					(
						got[0].problems().is_empty()
						and got[0].is_closed()
						and absf(measure(got[0].bake()).volume - measure(o.bake()).volume) < .002
						and absf(measure(got[0].bake()).area - measure(o.bake()).area) < .02
					),
					[m.get_class(), i, got[0].problems(), measure(got[0].bake()), measure(o.bake())]
				)
	ok("most random lines work", good > tried * .6, [good, tried])
	print("  drawn cuts: %d of %d random lines" % [good, tried])


func connects() -> void:
	var s: RefCounted = Shape.from_mesh(BoxMesh.new())
	var top := facing(s, Vector3.UP)
	var low := facing(s, Vector3.DOWN)
	var thin: Array = Ops.connect_faces(s, [top, low])
	ok("no paper-thin walls", thin[0] == null and "Shrink" in thin[1], thin[1])
	var framed: RefCounted = Ops.shrink(Ops.shrink(s, [top], .2), [low], .2)
	var hole: RefCounted = Ops.connect_faces(framed, [top, low])[0]
	sound("tunnel", hole)
	ok(
		"tunnel goes right through",
		(
			is_equal_approx(measure(hole.bake()).volume, 1 - .36)
			and hole.points.size() - hole.edges().size() + hole.faces.size() == 0
		),
		measure(hole.bake())
	)
	# A U: two towers on a slab, joined across the gap
	var slab := BoxMesh.new()
	slab.size = Vector3(3, .5, 1)
	var u: RefCounted = Shape.from_mesh(slab)
	u = Ops.slice(Ops.slice(u, Plane(Vector3.RIGHT, .5)).shape, Plane(Vector3.RIGHT, -.5)).shape
	var keep := func(f): return u.normal(f).y > .9 and absf(u.center(f).x) > .6
	var tops := range(u.faces.size()).filter(keep)
	u = Ops.pull(u, tops, 1.0)
	u = Ops.slice(u, Plane(Vector3.UP, .75)).shape
	var keep_4 := func(f):
		return (
			absf(u.normal(f).x) > .9 and absf(absf(u.center(f).x) - .5) < .01 and u.center(f).y > .8
		)
	var inner := range(u.faces.size()).filter(keep_4)
	var v0: float = measure(u.bake()).volume
	var arch: RefCounted = Ops.connect_faces(u, inner)[0]
	sound("bridge", arch)
	ok(
		"bridge fills the gap",
		(
			inner.size() == 2
			and is_equal_approx(measure(arch.bake()).volume, v0 + .5)
			and arch.is_closed()
		),
		[inner.size(), measure(arch.bake()), v0]
	)
	# Different numbers of corners
	var odd: RefCounted = Ops.shrink(Ops.shrink(s, [top], .2), [low], .2)
	var e: PackedInt32Array = odd.faces[low]
	odd = Ops.add_points(odd, [Ops.key(e[0], e[1]), Ops.key(e[1], e[2])])[0]
	var mixed: RefCounted = Ops.connect_faces(odd, [top, low])[0]
	sound("four to six corners", mixed)
	ok(
		"still a clean tunnel",
		is_equal_approx(measure(mixed.bake()).volume, 1 - .36),
		measure(mixed.bake())
	)
	var cyl := CylinderMesh.new()
	cyl.radial_segments = 16
	cyl.rings = 0
	var c: RefCounted = Shape.from_mesh(cyl)
	var t2 := facing(c, Vector3.UP)
	var l2 := facing(c, Vector3.DOWN)
	var pipe: RefCounted = (
		Ops.connect_faces(Ops.shrink(Ops.shrink(c, [t2], .1), [l2], .1), [t2, l2])[0]
	)
	sound("pipe", pipe)
	ok("pipe is hollow", measure(pipe.bake()).volume < measure(c.bake()).volume * .5)
	var cut: Dictionary = Ops.slice(s, Plane(Vector3.RIGHT, 0), [top])
	var one: RefCounted = Ops.connect_faces(cut.shape, [top, 6])[0]
	same_solid("joining halves", s, one)
	ok("halves become one face", one.faces.size() == 6)
	ok("a bent pair is refused", Ops.connect_faces(s, [top, facing(s, Vector3.RIGHT)])[0] == null)
	ok(
		"three apart are refused",
		Ops.connect_faces(framed, [top, low, facing(framed, Vector3.RIGHT)])[0] == null
	)


func cuts() -> void:
	var s: RefCounted = Shape.from_mesh(BoxMesh.new())
	var keep: RefCounted = s.copy()
	var top := facing(s, Vector3.UP)
	var right := facing(s, Vector3.RIGHT)
	var a: Dictionary = Ops.slice(s, Plane(Vector3.UP, .2))
	same_solid("cut around", s, a.shape)
	ok(
		"cut around splits the walls",
		a.shape.faces.size() == 10 and a.shape.points.size() == 12 and a.cuts.size() == 4,
		corners(a.shape)
	)
	ok("cutting leaves the original alone", s.same_as(keep))
	var u: float = 0
	for c in 4:
		u += a.shape.uvs[right][c].distance_to(
			Ops.uv_at(s, right, a.shape.points[a.shape.faces[right][c]])
		)
	ok("cut keeps the texture still", u < .001, u)
	var d: Dictionary = Ops.slice(s, Plane(Vector3(1, 0, 1).normalized(), 0))
	same_solid("corner to corner", s, d.shape)
	ok(
		"corner to corner needs no new points",
		d.shape.points.size() == 8 and d.shape.faces.size() == 8
	)
	var one: Dictionary = Ops.slice(s, Plane(Vector3.RIGHT, .1), [top])
	same_solid("one face", s, one.shape)
	ok("only that face is cut", one.shape.faces.size() == 7 and one.shape.points.size() == 10)
	ok(
		"a miss cuts nothing",
		(
			Ops.slice(s, Plane(Vector3.UP, 3)).is_empty()
			and Ops.slice(s, Plane(Vector3.UP, .5)).is_empty()
		)
	)
	var e := Vector2i(
		mini(s.faces[right][0], s.faces[right][1]), maxi(s.faces[right][0], s.faces[right][1])
	)
	var ring: Array = Ops.cut_edges(s, [e])
	same_solid("around from an edge", s, ring[0])
	ok(
		"goes all the way around",
		ring[1].size() == 4 and ring[0].faces.size() == 10,
		corners(ring[0])
	)
	var opposite: RefCounted = Ops.connect_points(s, [s.faces[top][0], s.faces[top][2]])
	same_solid("join points", s, opposite)
	ok("joining adds an edge", opposite.faces.size() == 7)
	ok(
		"neighbours have nothing to join",
		Ops.connect_points(s, [s.faces[top][0], s.faces[top][1]]) == null
	)
	var p: Array = Ops.add_points(s, [e])
	same_solid("add a point", s, p[0])
	ok("one point more", p[1].size() == 1 and p[0].points.size() == 9 and p[0].faces.size() == 6)
	var bar: RefCounted = Ops.pull(Ops.slice(s, Plane(Vector3.RIGHT, .1)).shape, [top], .5)
	sound("pull half", bar)
	var l: Dictionary = Ops.slice(bar, Plane(Vector3.UP, .25))
	same_solid("an L shape", bar, l.shape)
	for m: Mesh in [
		SphereMesh.new(), TorusMesh.new(), CylinderMesh.new(), PrismMesh.new(), CapsuleMesh.new()
	]:
		var o: RefCounted = Shape.from_mesh(m)
		for w: Plane in [
			Plane(Vector3.UP, .07),
			Plane(Vector3(1, 2, 3).normalized(), .11),
			Plane(Vector3.RIGHT, .013)
		]:
			var got: Dictionary = Ops.slice(o, w)
			ok("%s can be cut" % m.get_class(), not got.is_empty())
			if got:
				same_solid(m.get_class() + " cut", o, got.shape)


func reshapes() -> void:
	var s: RefCounted = Shape.from_mesh(BoxMesh.new())
	var keep: RefCounted = s.copy()
	var top := facing(s, Vector3.UP)
	var right := facing(s, Vector3.RIGHT)
	var a: RefCounted = Ops.shrink(s, [top], .2)
	sound("shrink", a)
	var q := measure(a.bake())
	ok(
		"shrink makes a frame",
		(
			a.faces.size() == 10
			and is_equal_approx(a.area_of(a.faces[top]).length(), .36)
			and is_equal_approx(q.area, 6.0)
			and is_equal_approx(q.volume, 1.0)
		),
		[a.faces.size(), q]
	)
	var u0 := 0.0
	for f in range(6, 10):
		u0 += a.uvs[f][0].distance_to(a.uvs[f][1])
	ok(
		"shrink keeps the texture still",
		(
			u0 > 0
			and Ops.uv_at(s, top, a.points[a.faces[top][0]]).is_equal_approx(a.uvs[top][0])
			and Ops.uv_at(s, top, s.points[s.faces[top][2]]).is_equal_approx(s.uvs[top][2])
		)
	)
	ok(
		"shrink stops when there is no room",
		(
			Ops.shrink(s, [top], .5) == null
			and Ops.shrink(s, [top], .7) == null
			and Ops.shrink(s, [top], .49) != null
		)
	)
	var pit: RefCounted = Ops.pull(a, [top], -.5)
	sound("pit", pit)
	ok(
		"pushing the inner face digs a hole",
		is_equal_approx(measure(pit.bake()).volume, 1 - .36 * .5),
		measure(pit.bake())
	)
	var two: RefCounted = Ops.shrink(s, [top, right], .2)
	sound("shrink around a corner", two)
	ok("joined faces share one frame", two.faces.size() == 12, two.faces.size())
	var stack: RefCounted = Ops.pull(s, [top], .5)
	ok("walls limit pushing", is_equal_approx(Ops.room(stack, [top]), .5), Ops.room(stack, [top]))
	var t: RefCounted = Ops.turn(s, Ops.points_of(s, [top]), s.center(top), Vector3.UP, PI / 4)
	sound("turn", t)
	ok(
		"turn keeps height and size",
		(
			is_equal_approx(t.center(top).y, .5)
			and is_equal_approx(t.area_of(t.faces[top]).length(), 1.0)
		)
	)
	var z: RefCounted = Ops.resize(s, Ops.points_of(s, [top]), s.center(top), .5)
	sound("resize", z)
	ok(
		"resize tapers",
		(
			is_equal_approx(z.area_of(z.faces[top]).length(), .25)
			and is_equal_approx(measure(z.bake()).volume, 7.0 / 12)
		),
		measure(z.bake())
	)
	var d: RefCounted = Ops.remove(s, [top, right])
	ok(
		"delete leaves a hole",
		d.faces.size() == 4 and d.problems().is_empty() and not d.is_closed()
	)
	ok("can't delete everything", Ops.remove(s, range(6)) == null)
	var c: RefCounted = Ops.color(s, [top], Color.RED)
	c = Ops.color(c, [right], Color.RED)
	var b: ArrayMesh = c.bake()
	ok(
		"same color shares a material",
		(
			b.get_surface_count() == 2
			and c.mats[top] == c.mats[right]
			and b.surface_get_material(1).albedo_color == Color.RED
		)
	)
	c = Ops.color(c, range(6), Color.BLUE)
	ok("coloring all leaves one material", c.bake().get_surface_count() == 1)
	ok("the original is still untouched", s.same_as(keep))


func small_parts() -> void:
	var s: RefCounted = Shape.from_mesh(BoxMesh.new())
	var keep: RefCounted = s.copy()
	var top := facing(s, Vector3.UP)
	var c: PackedInt32Array = s.faces[top]
	var roof: RefCounted = Ops.shift(s, [c[0], c[1]], Vector3(0, .5, 0))
	sound("lifting an edge", roof)
	ok(
		"lifting an edge makes a slope",
		is_equal_approx(measure(roof.bake()).volume, 1.25),
		measure(roof.bake())
	)
	var peak: RefCounted = Ops.shift(s, [c[0]], Vector3(0, .5, 0))
	sound("lifting a point", peak)
	ok(
		"a bent face still fills",
		measure(peak.bake()).volume > 1 and measure(peak.bake()).wrong <= 2,
		measure(peak.bake())
	)
	var cut: RefCounted = Ops.dissolve(s, [c[0]])
	ok(
		"deleting a point closes the gap",
		(
			cut != null
			and cut.is_closed()
			and cut.problems().is_empty()
			and cut.points.size() == 7
			and cut.faces.size() == 4
		),
		[cut.points.size(), cut.faces.size()] if cut else null
	)
	var join: RefCounted = Ops.dissolve(s, [Vector2i(mini(c[0], c[1]), maxi(c[0], c[1]))])
	ok(
		"deleting an edge joins two faces",
		join != null and join.is_closed() and join.problems().is_empty() and join.faces.size() == 5
	)
	var sheet: RefCounted = Shape.from_mesh(PlaneMesh.new())
	ok(
		"a sheet keeps its points and edges",
		Ops.dissolve(sheet, [0]) == null and Ops.dissolve(sheet, [Vector2i(0, 1)]) == null
	)
	var split: RefCounted = Ops.pull(s, [top], .5)
	var keep_5 := func(e):
		return is_equal_approx(split.points[e.x].y, .5) and is_equal_approx(split.points[e.y].y, .5)
	var ring: Array = split.edges().filter(keep_5)
	var smooth: RefCounted = Ops.dissolve(split, ring)
	ok(
		"deleting a ring of edges tidies the walls",
		(
			ring.size() == 4
			and smooth.is_closed()
			and smooth.faces.size() == 6
			and is_equal_approx(measure(smooth.bake()).volume, 1.5)
		),
		[ring.size(), smooth.faces.size()]
	)
	ok("the original is untouched here too", s.same_as(keep))


func mirrors() -> void:
	var s: RefCounted = Shape.from_mesh(BoxMesh.new())
	var right := facing(s, Vector3.RIGHT)
	var top := facing(s, Vector3.UP)
	var keep: RefCounted = s.copy()
	var a: RefCounted = Ops.mirror(s, right)
	sound("mirror", a)
	var q := measure(a.bake())
	ok(
		"mirror doubles",
		(
			is_equal_approx(q.volume, 2.0)
			and q.wrong == 0
			and a.faces.size() == 10
			and a.points.size() == 12
		),
		[q, a.faces.size()]
	)
	var slope: RefCounted = Ops.shift(s, [s.faces[top][0]], Vector3(0, .4, 0))
	var b: RefCounted = Ops.mirror(slope, facing(slope, Vector3.LEFT))
	sound("mirror a slope", b)
	ok(
		"both halves match",
		is_equal_approx(measure(b.bake()).volume, measure(slope.bake()).volume * 2)
	)
	var arm: RefCounted = Ops.pull(Ops.shrink(s, [right], .2), [right], .5)
	ok(
		"won't mirror through itself",
		Ops.mirror(arm, facing(s, Vector3.UP)) != null and Ops.mirror(arm, 6) == null,
		arm.normal(6)
	)
	ok("mirror leaves the original", s.same_as(keep))


# Reshaped objects must be solid where they look solid, and open where they look open.
func solids() -> void:
	await process_frame
	var s: RefCounted = Shape.from_mesh(BoxMesh.new())
	var top := facing(s, Vector3.UP)
	var pit: RefCounted = Ops.pull(Ops.shrink(s, [top], .2), [top], -.6)
	for still in [true, false]:
		var body: Node3D = StaticBody3D.new() if still else RigidBody3D.new()
		if not still:
			body.freeze = true
		var m := MeshInstance3D.new()
		m.name = "Main"
		m.mesh = BoxMesh.new()
		m.position.y = .5
		body.add_child(m)
		var far := MeshInstance3D.new()
		far.mesh = SphereMesh.new()
		far.position.y = 4
		body.add_child(far)
		var c := CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		c.position.y = .5
		body.add_child(c)
		root.add_child(body)
		for k in body.get_children():
			k.owner = body
		ok("finds the collision", Share.only_collider(body, body) == c)
		var parts: Array = Share.solid_parts(c, [m, far])
		ok("only the parts it covers", parts == [m])
		m.mesh = pit.bake()
		c.shape = Share.solid(c, parts)
		await physics_frame
		await physics_frame
		var hit := body.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(0, 3, 0), Vector3(0, -1, 0))
		)
		ok(
			"solid %s" % ("with its hole" if still else "without dents"),
			not hit.is_empty() and absf(hit.position.y - (.4 if still else 1.0)) < .01,
			hit.get("position")
		)
		body.free()


# Many random pulls and moves in a row. The seed is fixed, so a failure can be repeated.
func wild() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var steps := 0
	for run in 30:
		var s: RefCounted = Shape.from_mesh(
			[BoxMesh.new(), PrismMesh.new(), CylinderMesh.new()][run % 3]
		)
		for i in 15:
			var picked := []
			for k in r.randi_range(1, 3):
				var f := r.randi_range(0, s.faces.size() - 1)
				if not f in picked:
					picked.append(f)
			var was: RefCounted = s.copy()
			var by := r.randf_range(-.2, .6)
			var n: RefCounted
			var who: Array = Ops.points_of(s, picked)
			match r.randi_range(0, 6):
				0, 1:
					n = Ops.pull(s, picked, maxf(by, -Ops.room(s, picked) * .9))
				2:
					n = Ops.shift(
						s, who, Vector3(r.randf_range(-.2, .2), r.randf_range(-.2, .2), .1)
					)
				6:
					n = Ops.dissolve(
						s,
						(
							[r.randi_range(0, s.points.size() - 1)]
							if i % 2
							else [s.edges()[r.randi_range(0, s.edges().size() - 1)]]
						)
					)
				3:
					n = Ops.shrink(s, picked, r.randf_range(.01, .1))
				4:
					n = Ops.turn(s, who, Ops.mean(s, who), Vector3.UP, r.randf_range(-.5, .5))
				5:
					n = Ops.color(
						Ops.resize(s, who, Ops.mean(s, who), r.randf_range(.6, 1.3)),
						picked,
						[Color.RED, Color.GREEN][i % 2]
					)
			ok("refusing leaves the original alone", n != null or s.same_as(was))
			if n == null:
				continue
			ok("random step leaves the original alone", s.same_as(was))
			ok("random step stays closed", n.is_closed(), [run, i])
			# the screen refuses these too
			if not n.problems().is_empty():
				continue
			var again: RefCounted = Shape.from_mesh(n.bake())
			ok(
				"random step saves",
				(
					again != null
					and again.faces == n.faces
					and again.points == n.points
					and again.uvs == n.uvs
				),
				[run, i]
			)
			s = again
			steps += 1
	ok("random steps mostly work", steps > 350, steps)


func speed() -> void:
	var m := SphereMesh.new()
	m.radial_segments = 50
	m.rings = 39
	var t := Time.get_ticks_usec()
	var s: RefCounted = Shape.from_mesh(m)
	var a := (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	for i in 10:
		s.bake()
	print(
		(
			"  speed: %d faces, convert %.0f ms, bake %.1f ms"
			% [s.faces.size(), a, (Time.get_ticks_usec() - t) / 10000.0]
		)
	)
	var on_move_a_face := func(): Ops.shift(s, Ops.points_of(s, [500]), Vector3(0, .1, 0))
	for part in [
		["find edges", func(): s.edges()],
		["move a face", on_move_a_face],
		["pull a face", func(): Ops.pull(s, [500], .1)],
		["check", func(): s.problems()],
		["copy", func(): s.copy()]
	]:
		var t2 := Time.get_ticks_usec()
		for i in 5:
			part[1].call()
		print("  speed: %s %.1f ms" % [part[0], (Time.get_ticks_usec() - t2) / 5000.0])
