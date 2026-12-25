@tool
extends RefCounted
# Cuts along a line you draw. The line is a list of spots on the shape: on a corner, on an edge, or somewhere on a face.
# It may cross many faces, bend inside them, or close into an outline. No interface code here.

const Shape := preload("res://addons/gopad/modeler/editable_mesh.gd")
const Ops := preload("res://addons/gopad/modeler/mesh_operations.gd")


# ---- Spots: {at, faces, point (or -1), edge, t} ----
static func corner(s: Shape, p: int) -> Dictionary:
	return {
		"at": s.points[p],
		"faces": range(s.faces.size()).filter(func(f): return p in s.faces[f]),
		"point": p,
		"edge": Vector2i(-1, -1),
		"t": 0.0
	}


# e: smaller point first
static func on_edge(s: Shape, e: Vector2i, t: float) -> Dictionary:
	if t < .0005:
		return corner(s, e.x)
	if t > .9995:
		return corner(s, e.y)
	var out := []
	for f in s.faces.size():
		var c := s.faces[f]
		var i := c.find(e.x)
		if i >= 0 and (c[(i + 1) % c.size()] == e.y or c[i - 1 if i > 0 else c.size() - 1] == e.y):
			out.append(f)
	return {
		"at": s.points[e.x].lerp(s.points[e.y], t), "faces": out, "point": -1, "edge": e, "t": t
	}


static func on_face(f: int, at: Vector3) -> Dictionary:
	return {"at": at, "faces": [f], "point": -1, "edge": Vector2i(-1, -1), "t": 0.0}


static func inside(a: Dictionary) -> bool:
	return a.point < 0 and a.edge.x < 0


static func same(a: Dictionary, b: Dictionary, near: float) -> bool:
	return (a.point == b.point and a.point >= 0) or a.at.distance_to(b.at) < near


static func near_of(s: Shape) -> float:
	return maxf(s.size_box().get_longest_axis_size() * .0002, .000001)


# positions as seen straight onto the face
static func lay_flat(s: Shape, f: int, list: Array) -> PackedVector2Array:
	var n := s.normal(f)
	var x := n.cross(Vector3.UP if absf(n.y) < .9 else Vector3.RIGHT).normalized()
	var y := n.cross(x)
	var o := s.points[s.faces[f][0]]
	var big := maxf(s.size_box().get_longest_axis_size(), .000001)
	var out := PackedVector2Array()
	for p: Vector3 in list:
		out.append(Vector2((p - o).dot(x), (p - o).dot(y)) / big)
	return out


static func outline(s: Shape, f: int) -> PackedVector2Array:
	return lay_flat(s, f, Array(s.faces[f]).map(func(p): return s.points[p]))


# ---- Finding the way ----


# From spot to spot over the surface: {nodes, faces}, where faces[i] holds the line from node i to the next (-1 along an edge). Empty if there is no way.
static func route(s: Shape, spots: Array, closed := false) -> Dictionary:
	var near := near_of(s)
	var nodes := []
	var faces := []
	var list := spots.duplicate()
	if closed and spots.size() > 1:
		list.append(spots[0])
	for sp: Dictionary in list:
		if nodes.is_empty():
			nodes.append(sp)
			continue
		if same(nodes[-1], sp, near):
			continue
		var way := between(s, nodes[-1], sp)
		if way.is_empty():
			return {}
		for w: Array in way:
			faces.append(w[0])
			nodes.append(w[1])
	if closed and nodes.size() > 1:
		nodes.pop_back()
	return {"nodes": nodes, "faces": faces}


# Steps from a to b, each [face, where it leaves that face].
static func between(s: Shape, a: Dictionary, b: Dictionary) -> Array:
	var along := false
	for f: int in a.faces:
		if not f in b.faces:
			continue
		var o := outline(s, f)
		var two := lay_flat(s, f, [a.at, b.at])
		if on_rim(o, (two[0] + two[1]) / 2):
			along = true
			continue
		if clear(o, two):
			return [[f, b]]
	if along:
		return [[-1, b]]
	var up := Vector3.ZERO
	for x in [a, b]:
		for f: int in x.faces:
			up += s.normal(f) / x.faces.size()
	var n: Vector3 = (b.at - a.at).cross(up)
	if n.length() < .0000001:
		return []
	return walk(s, a, b, Plane(n.normalized(), a.at), {}, 0)


static func walk(
	s: Shape, a: Dictionary, b: Dictionary, plane: Plane, been: Dictionary, deep: int
) -> Array:
	if deep > 80:
		return []
	var near := near_of(s)
	var tries := []
	for f: int in a.faces:
		if been.has(f):
			continue
		var c := s.faces[f]
		var o := outline(s, f)
		for k in c.size():
			var e := Ops.key(c[k], c[(k + 1) % c.size()])
			var d0 := plane.distance_to(s.points[e.x])
			var d1 := plane.distance_to(s.points[e.y])
			var q := {}
			if absf(d0) < near:
				q = corner(s, e.x)
			elif absf(d1) < near:
				q = corner(s, e.y)
			elif d0 * d1 < 0:
				q = on_edge(s, e, d0 / (d0 - d1))
			if q.is_empty() or same(a, q, near) or not clear(o, lay_flat(s, f, [a.at, q.at])):
				continue
			tries.append([q.at.distance_to(b.at), f, q])
	tries.sort_custom(func(x, y): return x[0] < y[0])
	for t: Array in tries:
		var next := been.duplicate()
		next[t[1]] = true
		var q: Dictionary = t[2]
		for f: int in q.faces:
			if f in b.faces and f != t[1] and clear(outline(s, f), lay_flat(s, f, [q.at, b.at])):
				return [[t[1], q], [f, b]]
		var rest := walk(s, q, b, plane, next, deep + 1)
		if rest:
			return [[t[1], q]] + rest
	return []


static func on_rim(o: PackedVector2Array, p: Vector2) -> bool:
	for i in o.size():
		if (
			Geometry2D.get_closest_point_to_segment(p, o[i], o[(i + 1) % o.size()]).distance_to(p)
			< .0002
		):
			return true
	return false


# True if the line stays inside the outline. It may start and end on it.
static func clear(o: PackedVector2Array, line: PackedVector2Array) -> bool:
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		for t in [.03, .35, .65, .97]:
			if not Geometry2D.is_point_in_polygon(a.lerp(b, t), o) or on_rim(o, a.lerp(b, .5)):
				return false
		for k in o.size():
			if crosses(a, b, o[k], o[(k + 1) % o.size()]):
				return false
	return true


# only a real crossing, not a touch at an end
static func crosses(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var x: Variant = Geometry2D.segment_intersects_segment(a, b, c, d)
	return x != null and x.distance_to(a) > .0003 and x.distance_to(b) > .0003


# An end in the middle of a face goes on straight to its edge.
static func run_out(s: Shape, from: Dictionary, end: Dictionary) -> Dictionary:
	var f: int = end.faces[0]
	var c := s.faces[f]
	var o := outline(s, f)
	var two := lay_flat(s, f, [from.at, end.at])
	var way := (two[1] - two[0]).normalized()
	var best := INF
	var out := {}
	for k in c.size():
		var a := o[k]
		var b := o[(k + 1) % o.size()]
		var x: Variant = Geometry2D.segment_intersects_segment(two[1], two[1] + way * 4, a, b)
		if x == null or x.distance_to(two[1]) >= best:
			continue
		best = x.distance_to(two[1])
		var t: float = a.distance_to(x) / a.distance_to(b)
		var e := Ops.key(c[k], c[(k + 1) % c.size()])
		out = on_edge(s, e, t if e.x == c[k] else 1.0 - t)
	return out


# ---- Cutting. Gives back [shape or null, why not]. ----
static func cut(s: Shape, spots: Array, closed := false) -> Array:
	var way := route(s, spots, closed)
	if way.is_empty() or way.nodes.size() < (3 if closed else 2):
		return [null, "Draw a longer line"]
	var nodes: Array = way.nodes
	var faces: Array = way.faces
	var near := near_of(s)
	if not closed:
		for last in [false, true]:
			var end: Dictionary = nodes[-1] if last else nodes[0]
			if not inside(end):
				continue
			var more := run_out(s, nodes[-2] if last else nodes[1], end)
			if more.is_empty():
				return [null, "Start and finish at an edge, or close the outline"]
			if same(more, end, near):
				nodes[-1 if last else 0] = more
				continue
			if last:
				nodes.append(more)
				faces.append(end.faces[0])
			else:
				nodes.push_front(more)
				faces.push_front(end.faces[0])
	# New points on edges and faces. The same spot twice is one point.
	var out: Shape = s.copy()
	var ids := []
	var on := {}
	for x: Dictionary in nodes:
		if x.point >= 0:
			ids.append(x.point)
			continue
		var id := -1
		if x.edge.x >= 0:
			for had: Array in on.get(x.edge, []):
				if absf(had[0] - x.t) < .0005:
					id = had[1]
		if id < 0:
			id = out.points.size()
			out.points.append(x.at)
			if x.edge.x >= 0:
				if not on.has(x.edge):
					on[x.edge] = []
			if x.edge.x >= 0:
				on[x.edge].append([x.t, id])
		ids.append(id)
	for f in out.faces.size():
		var c := out.faces[f]
		var u := out.uvs[f]
		var nc := PackedInt32Array()
		var nu := PackedVector2Array()
		for k in c.size():
			var k2 := (k + 1) % c.size()
			var e := Ops.key(c[k], c[k2])
			nc.append(c[k])
			nu.append(u[k])
			if not on.has(e):
				continue
			var row: Array = on[e].duplicate()
			var ahead := c[k] == e.x
			row.sort_custom(func(a, b): return a[0] < b[0] if ahead else a[0] > b[0])
			for r: Array in row:
				nc.append(r[1])
				nu.append(u[k].lerp(u[k2], r[0] if ahead else 1.0 - r[0]))
		if nc.size() > c.size():
			out.faces[f] = nc
			out.uvs[f] = nu
	# Pieces of the line that run through one face, from rim to rim
	var n := ids.size()
	var first := 0
	if closed:
		while first < n and inside(nodes[first]):
			first += 1
		if first == n:
			return window(s, out, faces[0], ids)
	var parts := {}
	var any := false
	var chain := [ids[first]]
	for i in n if closed else n - 1:
		var f: int = faces[(first + i) % n]
		var at := (first + i + 1) % n
		chain.append(ids[at])
		if inside(nodes[at]):
			continue
		if f >= 0:
			if not parts.has(f):
				parts[f] = [f]
			var done := false
			for g: int in parts[f]:
				if split_along(s, out, f, g, chain):
					parts[f].append(out.faces.size() - 1)
					done = true
					any = true
					break
			if not done:
				return [null, "The line can't cross itself"]
		chain = [ids[at]]
	if not any:
		return [null, "There is an edge here already"]
	out.tidy()
	return [out, ""]


# f: the face as it was, for its texture. g: the piece of it to split.
static func split_along(s: Shape, out: Shape, f: int, g: int, chain: Array) -> bool:
	var c := out.faces[g]
	var u := out.uvs[g]
	var i := c.find(chain[0])
	var j := c.find(chain[-1])
	if i < 0 or j < 0 or i == j or tangled(out, g, chain):
		return false
	if not clear(outline(out, g), lay_flat(out, g, chain.map(func(p): return out.points[p]))):
		return false
	var mid := PackedInt32Array(chain.slice(1, -1))
	var mu := PackedVector2Array()
	for p in mid:
		mu.append(Ops.uv_at(s, f, out.points[p]))
	var back := mid.duplicate()
	back.reverse()
	var bu := mu.duplicate()
	bu.reverse()
	var one := walk_ring(c, u, i, j)  # each piece: its part of the rim, then home along the line
	var two := walk_ring(c, u, j, i)
	out.faces[g] = one[0] + back
	out.uvs[g] = one[1] + bu
	out.faces.append(two[0] + mid)
	out.uvs.append(two[1] + mu)
	out.mats.append(out.mats[g])
	return true


static func walk_ring(c: PackedInt32Array, u: PackedVector2Array, i: int, j: int) -> Array:
	var a := PackedInt32Array()
	var b := PackedVector2Array()
	var k := i
	while true:
		a.append(c[k])
		b.append(u[k])
		if k == j:
			return [a, b]
		k = (k + 1) % c.size()
	return []


static func tangled(s: Shape, f: int, chain: Array, closed := false) -> bool:
	var p := lay_flat(s, f, chain.map(func(x): return s.points[x]))
	var n := p.size() if closed else p.size() - 1
	for i in n:
		for j in range(i + 2, n):
			if closed and i == 0 and j == n - 1:
				continue
			if (
				Geometry2D.segment_intersects_segment(p[i], p[i + 1], p[j], p[(j + 1) % p.size()])
				!= null
			):
				return true
	return false


# An outline drawn in the middle of one face. The rest of the face gets two edges out to the rim, as a face can't have a hole.
static func window(s: Shape, out: Shape, f: int, ids: Array) -> Array:
	var loop := PackedInt32Array(ids)
	if tangled(out, f, ids, true):
		return [null, "The line can't cross itself"]
	if out.area_of(loop).dot(s.normal(f)) < 0:
		loop.reverse()
	var rim := outline(s, f)
	var hole := lay_flat(out, f, Array(loop).map(func(p): return out.points[p]))
	var c := s.faces[f]
	var u := s.uvs[f]
	var ways := []
	for i in loop.size() - 1:
		if not clear(rim, hole.slice(i, i + 2)):
			return [null, "Keep the outline on the face"]
	for i in c.size():
		for j in loop.size():
			ways.append([rim[i].distance_to(hole[j]), i, j])
	ways.sort_custom(func(a, b): return a[0] < b[0])
	var good := []
	for w: Array in ways:
		var line := PackedVector2Array([rim[w[1]], hole[w[2]]])
		var free := clear(rim, line)
		for k in hole.size():
			if free and crosses(line[0], line[1], hole[k], hole[(k + 1) % hole.size()]):
				free = false
		if free and Geometry2D.is_point_in_polygon(line[0].lerp(line[1], .98), hole):
			free = false
		if not free:
			continue
		for v: Array in good:
			if (
				v[1] == w[1]
				or v[2] == w[2]
				or (
					Geometry2D.segment_intersects_segment(line[0], line[1], rim[v[1]], hole[v[2]])
					!= null
				)
			):
				continue
			var lu := PackedVector2Array()
			for p in loop:
				lu.append(Ops.uv_at(s, f, out.points[p]))
			var turned := loop.duplicate()
			turned.reverse()
			var tu := lu.duplicate()
			tu.reverse()
			var last := loop.size() - 1
			var pieces := []
			for x in [[v, w], [w, v]]:
				var r := walk_ring(c, u, x[0][1], x[1][1])
				var h := walk_ring(turned, tu, last - x[1][2], last - x[0][2])
				pieces.append([r[0] + h[0], r[1] + h[1]])
			var n := s.normal(f)
			if pieces.any(func(p): return out.area_of(p[0]).dot(n) <= 0):
				continue
			out.faces[f] = loop
			out.uvs[f] = lu
			for p: Array in pieces:
				out.faces.append(p[0])
				out.uvs.append(p[1])
				out.mats.append(s.mats[f])
			out.tidy()
			return [out, ""]
		good.append(w)
		if good.size() > 40:
			break
	return [null, "There is no room for this outline"]
