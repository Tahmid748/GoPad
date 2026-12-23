@tool
extends RefCounted
# The modeller's tools. Each takes a shape and gives back a changed copy; the original is never touched.
# Faces you picked keep their numbers, so they stay picked afterwards. No interface code here.

const Shape := preload("res://addons/gopad/model/shape.gd")

# Picked faces that touch along an edge move together.
static func groups(s: Shape, picked: Array) -> Array:
	var use := s.edge_uses(); var left := {}; var out := []
	for f in picked: left[f] = true
	for first in picked:
		if not left.erase(first): continue
		var g := [first]; var i := 0
		while i < g.size():
			var f := s.faces[g[i]]; i += 1
			for k in f.size():
				for o: int in use.get(Vector2i(f[(k + 1) % f.size()], f[k]), []): if left.erase(o): g.append(o)
		out.append(g)
	return out

# Outwards from these faces, or zero if they face every way at once.
static func way(s: Shape, group: Array) -> Vector3:
	var sum := Vector3.ZERO; var all := .0
	for f: int in group: var a := s.area_of(s.faces[f]); sum += a; all += a.length()
	return sum.normalized() if sum.length() > all * .01 else Vector3.ZERO

static func middle(s: Shape, group: Array) -> Vector3:
	var sum := Vector3.ZERO
	for f: int in group: sum += s.center(f)
	return sum / maxi(group.size(), 1)

# How far these faces can go inwards before they come out of the other side.
static func room(s: Shape, picked: Array) -> float:
	var least := INF
	for g in groups(s, picked):
		var n := way(s, g); var low := INF; var cap := INF
		if n == Vector3.ZERO: continue
		for p in s.points: low = minf(low, p.dot(n))
		for f: int in g: for p in s.faces[f]: cap = minf(cap, s.points[p].dot(n))
		least = minf(least, cap - low)
	return 0.0 if least == INF else least

# Extrude: the faces move out (or in, if by is negative) and new walls grow around them.
static func pull(s: Shape, picked: Array, by: float) -> Shape:
	var out := s.copy()
	if is_zero_approx(by): return out
	for g in groups(s, picked):
		var n := way(s, g)
		if n == Vector3.ZERO: continue
		var inside := {}; var lifted := {}
		for f: int in g: for k in s.faces[f].size(): inside[Vector2i(s.faces[f][k], s.faces[f][(k + 1) % s.faces[f].size()])] = true
		for f: int in g:
			var old := s.faces[f]; var new := PackedInt32Array()
			for p in old:
				if not lifted.has(p): lifted[p] = out.points.size(); out.points.append(s.points[p] + n * by)
				new.append(lifted[p])
			out.faces[f] = new
		for f: int in g:
			var old := s.faces[f]
			for k in old.size():
				var a := old[k]; var b := old[(k + 1) % old.size()]
				if inside.has(Vector2i(b, a)): continue
				var w := s.points[a].distance_to(s.points[b])
				out.faces.append(PackedInt32Array([a, b, lifted[b], lifted[a]]))
				out.uvs.append(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, absf(by)), Vector2(0, absf(by))]))
				out.mats.append(s.mats[f])
	out.tidy()
	return out

# Moves the faces' own points, stretching whatever is attached. Adds nothing.
static func shift(s: Shape, picked: Array, by: Vector3) -> Shape:
	var out := s.copy(); var done := {}
	for f: int in picked:
		for p in s.faces[f]:
			if not done.has(p): done[p] = true; out.points[p] += by
	return out
