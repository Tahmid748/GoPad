@tool
extends RefCounted
# The modeller's tools. Each takes a shape and gives back a changed copy; the original is never touched.
# Faces you picked keep their numbers, so they stay picked afterwards. No interface code here.

const Shape := preload("res://addons/gopad/modeler/editable_mesh.gd")


# Picked faces that touch along an edge move together.
static func groups(s: Shape, picked: Array) -> Array:
	if picked.size() < 2:
		return [picked] if picked else []
	var use := s.edge_uses()
	var left := {}
	var out := []
	for f in picked:
		left[f] = true
	for first in picked:
		if not left.erase(first):
			continue
		var g := [first]
		var i := 0
		while i < g.size():
			var f := s.faces[g[i]]
			i += 1
			for k in f.size():
				for o: int in use.get(Vector2i(f[(k + 1) % f.size()], f[k]), []):
					if left.erase(o):
						g.append(o)
		out.append(g)
	return out


# Outwards from these faces, or zero if they face every way at once.
static func way(s: Shape, group: Array) -> Vector3:
	var sum := Vector3.ZERO
	var all := .0
	for f: int in group:
		var a := s.area_of(s.faces[f])
		sum += a
		all += a.length()
	return sum.normalized() if sum.length() > all * .01 else Vector3.ZERO


static func middle(s: Shape, group: Array) -> Vector3:
	var sum := Vector3.ZERO
	for f: int in group:
		sum += s.center(f)
	return sum / maxi(group.size(), 1)


# True if everything around these faces runs straight along n. Pushing them in then only shortens those walls;
# growing new ones would leave a paper-thin rim standing.
static func slides(s: Shape, group: Array, n: Vector3) -> bool:
	return around(s, group).all(func(f): return absf(s.normal(f).dot(n)) < .001)


static func around(s: Shape, group: Array) -> Array:
	var use := s.edge_uses()
	var out := {}
	for f: int in group:
		var c := s.faces[f]
		for k in c.size():
			for o: int in use.get(Vector2i(c[(k + 1) % c.size()], c[k]), []):
				if not o in group:
					out[o] = true
	return out.keys()


# ---- Picking a lot at once. kind is face, edge or point; what comes back is picked the same way. ----
static func edge(a: int, b: int) -> Vector2i:
	return Vector2i(a, b) if a < b else Vector2i(b, a)


static func every(s: Shape, kind: String) -> Array:
	if kind == "face":
		return range(s.faces.size())
	if kind == "edge":
		return Array(s.edges())
	var out := {}
	for f in s.faces:
		for p in f:
			out[p] = true
	return out.keys()


# one step further on every side
static func grow(s: Shape, kind: String, picked: Array) -> Array:
	if kind == "face":
		return picked + around(s, picked)
	var has := {}
	var out := {}
	for x in picked:
		out[x] = true
	for x in picked:
		if kind == "point":
			has[x] = true
		else:
			has[x.x] = true
			has[x.y] = true
	for e in s.edges():
		if has.has(e.x) or has.has(e.y):
			if kind == "edge":
				out[e] = true
			else:
				out[e.x] = true
				out[e.y] = true
	return out.keys()


# all that face the way the picked ones do
static func same_side(s: Shape, picked: Array) -> Array:
	var ways := []
	for f: int in picked:
		var n := s.normal(f)
		if not ways.any(func(w): return w.dot(n) > .97):
			ways.append(n)
	var keep := func(f): return f in picked or ways.any(func(w): return w.dot(s.normal(f)) > .97)
	return range(s.faces.size()).filter(keep)


# Once around: from two faces next to each other on over the faces behind them, or along the line an edge or two neighboring points are on.
static func loop(s: Shape, kind: String, picked: Array) -> Array:
	var use := s.edge_uses()
	var out := {}
	for x in picked:
		out[x] = true
	if kind == "face":
		for f: int in picked:
			var c := s.faces[f]
			for k in c.size():
				var matches := func(o): return o in picked and o != f
				if not use.get(Vector2i(c[(k + 1) % c.size()], c[k]), []).any(matches):
					continue
				var at := f  # leave through the side opposite the shared one, on and on
				var i := k
				while s.faces[at].size() == 4:
					var q := s.faces[at]
					var a := q[(i + 2) % 4]
					var b := q[(i + 3) % 4]
					var next: Array = use.get(Vector2i(b, a), [])
					if next.size() != 1 or out.has(next[0]) and next[0] in picked:
						break
					at = next[0]
					if out.has(at):
						break
					out[at] = true
					i = s.faces[at].find(b)
		return out.keys()
	var ends := {}  # point -> its edges
	for e in s.edges():
		for p in [e.x, e.y]:
			ends.get_or_add(p, []).append(e)
	var keep_2 := func(e): return e.x in picked and e.y in picked
	var from := picked if kind == "edge" else Array(s.edges()).filter(keep_2)
	var got := {}
	for e: Vector2i in from:
		got[e] = true
		for start in [e.x, e.y]:
			var p: int = start
			var now := e
			# straight on is the one edge that shares no face with this one
			while ends[p].size() == 4:
				var mine: Array = use.get(now, []) + use.get(Vector2i(now.y, now.x), [])
				var keep_3 := func(o):
					return (
						o != now
						and not (use.get(o, []) + use.get(Vector2i(o.y, o.x), [])).any(
							func(f): return f in mine
						)
					)
				var on: Array = ends[p].filter(keep_3)
				if on.size() != 1 or got.has(on[0]):
					break
				now = on[0]
				got[now] = true
				p = now.y if now.x == p else now.x
	if kind == "edge":
		return got.keys()
	for e: Vector2i in got:
		out[e.x] = true
		out[e.y] = true
	return out.keys()


# How far these faces can go inwards before they come out of the other side, or use up the walls around them.
static func room(s: Shape, picked: Array) -> float:
	var least := INF
	for g in groups(s, picked):
		var n := way(s, g)
		var low := INF
		var cap := INF
		if n == Vector3.ZERO:
			continue
		for p in s.points:
			low = minf(low, p.dot(n))
		for f: int in g:
			for p in s.faces[f]:
				cap = minf(cap, s.points[p].dot(n))
		least = minf(least, cap - low)
		if slides(s, g, n):
			for o: int in around(s, g):
				for p in s.faces[o]:
					var gap := cap - s.points[p].dot(n)
					if gap > .00001:
						least = minf(least, gap)
	return 0.0 if least == INF else least


# Extrude: the faces move out (or in, if by is negative) and new walls grow around them.
static func pull(s: Shape, picked: Array, by: float) -> Shape:
	var out := s.copy()
	if is_zero_approx(by):
		return out
	for g in groups(s, picked):
		var n := way(s, g)
		if n == Vector3.ZERO:
			continue
		if by < 0 and slides(s, g, n):
			var moved := {}
			for f: int in g:
				for p in s.faces[f]:
					if not moved.has(p):
						moved[p] = true
						out.points[p] += n * by
			continue
		var inside := {}
		var lifted := {}
		for f: int in g:
			for k in s.faces[f].size():
				inside[Vector2i(s.faces[f][k], s.faces[f][(k + 1) % s.faces[f].size()])] = true
		for f: int in g:
			var old := s.faces[f]
			var new := PackedInt32Array()
			for p in old:
				if not lifted.has(p):
					lifted[p] = out.points.size()
					out.points.append(s.points[p] + n * by)
				new.append(lifted[p])
			out.faces[f] = new
		for f: int in g:
			var old := s.faces[f]
			for k in old.size():
				var a := old[k]
				var b := old[(k + 1) % old.size()]
				if inside.has(Vector2i(b, a)):
					continue
				var w := s.points[a].distance_to(s.points[b])
				out.faces.append(PackedInt32Array([a, b, lifted[b], lifted[a]]))
				# the paint at the edge carries on down the wall
				if painted(s.materials[s.mats[f]]):
					var u := s.uvs[f]
					var v := u[(k + 1) % old.size()]
					out.uvs.append(PackedVector2Array([u[k], v, v, u[k]]))
				else:
					out.uvs.append(
						PackedVector2Array(
							[
								Vector2.ZERO,
								Vector2(w, 0),
								Vector2(w, absf(by)),
								Vector2(0, absf(by))
							]
						)
					)
				out.mats.append(s.mats[f])
	out.tidy()
	return out


# Extrude for edges: a new face grows out of each one. It is thin, with a front and a back, so it shows from both sides;
# beside a hole it only gets the side that carries the surface on. Edges that run along the way make none. Gives back [shape, the edges that moved].
static func pull_edges(s: Shape, picked: Array, by: Vector3) -> Array:
	var out := s.copy()
	var use := s.edge_uses()
	var lifted := {}
	var ends := []
	for e: Vector2i in picked:
		if along(s, e, by):
			continue
		for p in [e.x, e.y]:
			if not lifted.has(p):
				lifted[p] = out.points.size()
				out.points.append(s.points[p] + by)
		var one: Array = use.get(e, [])
		var two: Array = use.get(Vector2i(e.y, e.x), [])
		var w := s.points[e.x].distance_to(s.points[e.y])
		for way in [
			[e.x, e.y, two if two else one, not two.is_empty() or one.size() > 1],
			[e.y, e.x, one if one else two, not one.is_empty() or two.size() > 1]
		]:
			# the open side of a hole
			if not way[3]:
				continue
			var a: int = way[0]
			var b: int = way[1]
			var f: int = way[2][0]
			var c := s.faces[f]
			var u := s.uvs[f]
			out.faces.append(PackedInt32Array([a, b, lifted[b], lifted[a]]))
			out.mats.append(s.mats[f])
			if painted(s.materials[s.mats[f]]):
				var ua := u[c.find(a)]
				var ub := u[c.find(b)]
				out.uvs.append(PackedVector2Array([ua, ub, ub, ua]))
			else:
				out.uvs.append(
					PackedVector2Array(
						[
							Vector2.ZERO,
							Vector2(w, 0),
							Vector2(w, by.length()),
							Vector2(0, by.length())
						]
					)
				)
		ends.append(key(lifted[e.x], lifted[e.y]))
	return [out, ends]


static func along(s: Shape, e: Vector2i, by: Vector3) -> bool:
	return (s.points[e.y] - s.points[e.x]).normalized().cross(by.normalized()).length() < .001


# by paint_doc.gd
static func painted(m: Material) -> bool:
	return m != null and m.has_meta("gopad_paint")


# Inset: a smaller copy of the faces inside a border, like a picture in its frame. Null if there is no room for it.
static func shrink(s: Shape, picked: Array, by: float) -> Shape:
	var out := s.copy()
	if by <= .000001:
		return out
	for g in groups(s, picked):
		if not frame(s, out, g, by):
			return null
	out.tidy()
	return out


static func frame(s: Shape, out: Shape, group: Array, by: float) -> bool:
	var edges := rim(s, group)
	var next := {}
	var prev := {}
	for e: Array in edges:
		# the outline touches itself here, so give each face its own frame
		if next.has(e[0]):
			for f: int in group:
				if group.size() < 2 or not frame(s, out, [f], by):
					return false
			return true
		next[e[0]] = e
		prev[e[1]] = e
	if edges.is_empty():
		return false
	var to := {}
	for p: int in next:
		var a := inwards(s, prev[p])
		var b := inwards(s, next[p])
		var open := 1.0 + a.dot(b)
		if open < .02:
			return false
		to[p] = out.points.size()
		out.points.append(s.points[p] + (a + b) * by / open)
	# an edge that turned around means the frame is too wide
	for e: Array in edges:
		if (
			(out.points[to[e[1]]] - out.points[to[e[0]]]).dot(s.points[e[1]] - s.points[e[0]])
			<= .0000001
		):
			return false
	for f: int in group:
		var c := s.faces[f].duplicate()
		var u := s.uvs[f].duplicate()
		for k in c.size():
			if to.has(c[k]):
				c[k] = to[c[k]]
				u[k] = uv_at(s, f, out.points[c[k]])
		out.faces[f] = c
		out.uvs[f] = u
	for e: Array in edges:
		var f: int = e[2]
		var c := s.faces[f]
		out.faces.append(PackedInt32Array([e[0], e[1], to[e[1]], to[e[0]]]))
		out.mats.append(s.mats[f])
		out.uvs.append(
			PackedVector2Array(
				[
					s.uvs[f][c.find(e[0])],
					s.uvs[f][c.find(e[1])],
					uv_at(s, f, out.points[to[e[1]]]),
					uv_at(s, f, out.points[to[e[0]]])
				]
			)
		)
	return true


# The outer edges of a group, as [from, to, face].
static func rim(s: Shape, group: Array) -> Array:
	var inside := {}
	var out := []
	for f: int in group:
		for k in s.faces[f].size():
			inside[Vector2i(s.faces[f][k], s.faces[f][(k + 1) % s.faces[f].size()])] = f
	for e: Vector2i in inside:
		if not inside.has(Vector2i(e.y, e.x)):
			out.append([e.x, e.y, inside[e]])
	return out


# From an outer edge towards the middle of its face.
static func inwards(s: Shape, e: Array) -> Vector3:
	return (s.points[e[1]] - s.points[e[0]]).cross(s.normal(e[2])).normalized()


# Where a spot on a face falls in its texture.
static func uv_at(s: Shape, f: int, p: Vector3) -> Vector2:
	var c := s.faces[f]
	var u := s.uvs[f]
	var a := s.points[c[0]]
	for k in range(1, c.size() - 1):
		var x := s.points[c[k]] - a
		var y := s.points[c[k + 1]] - a
		var n := x.cross(y)
		var big := n.length_squared()
		if big < .0000000001 * x.length_squared() * y.length_squared() or big == 0:
			continue
		return (
			u[0]
			+ (u[k] - u[0]) * (p - a).cross(y).dot(n) / big
			+ (u[k + 1] - u[0]) * x.cross(p - a).dot(n) / big
		)
	return u[0]


# ---- Moving points. These work the same for faces, edges and single points, and add nothing. ----
static func points_of(s: Shape, picked: Array) -> Array:
	var out := {}
	for f: int in picked:
		for p in s.faces[f]:
			out[p] = true
	return out.keys()


static func mean(s: Shape, who: Array) -> Vector3:
	var sum := Vector3.ZERO
	for p: int in who:
		sum += s.points[p]
	return sum / maxi(who.size(), 1)


static func change(s: Shape, who: Array, how: Callable) -> Shape:
	var out := s.copy()
	for p: int in who:
		out.points[p] = how.call(s.points[p])
	return out


static func shift(s: Shape, who: Array, by: Vector3) -> Shape:
	return change(s, who, func(p): return p + by)


static func turn(s: Shape, who: Array, mid: Vector3, axis: Vector3, angle: float) -> Shape:
	return change(s, who, func(p): return mid + (p - mid).rotated(axis, angle))


static func resize(s: Shape, who: Array, mid: Vector3, times: float) -> Shape:
	return change(s, who, func(p): return mid + (p - mid) * times)


# Takes edges (Vector2i) or points (int) out and closes the gap with one flat face. Null if none could go.
static func dissolve(s: Shape, picked: Array) -> Shape:
	var out := s.copy()
	var any := false
	for x: Variant in picked:
		any = drop(out, x) or any
	if not any:
		return null
	out.tidy()
	return out


static func drop(s: Shape, x: Variant) -> bool:
	var group := []
	var gone := [x] if x is int else []
	for f in s.faces.size():
		var c := s.faces[f]
		if x is int:
			if x in c:
				group.append(f)
		if x is Vector2i:
			for k in c.size():
				if (
					Vector2i(mini(c[k], c[(k + 1) % c.size()]), maxi(c[k], c[(k + 1) % c.size()]))
					== x
				):
					group.append(f)
	if (
		group.size() < 2
		or (x is Vector2i and group.size() != 2)
		or group.size() > s.faces.size() - 3
	):
		return false
	# the free edge of a thin wall: take the wall away
	if x is Vector2i:
		var a := Array(s.faces[group[0]])
		var b := Array(s.faces[group[1]])
		a.sort()
		b.sort()
		if a == b:
			for f: int in [maxi(group[0], group[1]), mini(group[0], group[1])]:
				s.faces.remove_at(f)
				s.uvs.remove_at(f)
				s.mats.remove_at(f)
			return true
	var next := {}
	var uv := {}
	for e: Array in rim(s, group):
		if next.has(e[0]) or e[0] in gone:
			return false
		next[e[0]] = e[1]
		uv[e[0]] = s.uvs[e[2]][s.faces[e[2]].find(e[0])]
	if next.size() < 3:
		return false
	var ring := PackedInt32Array()
	var u := PackedVector2Array()
	var at: int = next.keys()[0]
	for i in next.size():
		if at in ring or not next.has(at):
			return false
		ring.append(at)
		u.append(uv[at])
		at = next[at]
	if at != ring[0]:
		return false
	var mat := s.mats[group[0]]
	group.sort()
	group.reverse()
	for f: int in group:
		s.faces.remove_at(f)
		s.uvs.remove_at(f)
		s.mats.remove_at(f)
	s.faces.append(ring)
	s.uvs.append(u)
	s.mats.append(mat)
	return true


# Leaves a hole. Null if nothing would be left.
static func remove(s: Shape, picked: Array) -> Shape:
	if picked.size() >= s.faces.size():
		return null
	var out := s.copy()
	var order := picked.duplicate()
	order.sort()
	order.reverse()
	for f: int in order:
		out.faces.remove_at(f)
		out.uvs.remove_at(f)
		out.mats.remove_at(f)
	out.tidy()
	return out


# Other faces that share the material keep theirs. The same color twice shares one material.
static func color(s: Shape, picked: Array, c: Color) -> Shape:
	var out := s.copy()
	var made := {}
	for f: int in picked:
		var was := s.mats[f]
		if not made.has(was):
			var m: StandardMaterial3D = (
				s.materials[was].duplicate()
				if s.materials[was] is StandardMaterial3D
				else StandardMaterial3D.new()
			)
			m.albedo_color = c
			made[was] = -1
			if painted(m):
				m.albedo_texture = null
				m.remove_meta("gopad_paint")
			for i in out.materials.size():
				if twins(out.materials[i], m):
					made[was] = i
			if made[was] < 0:
				made[was] = out.materials.size()
				out.materials.append(m)
		out.mats[f] = made[was]
	return out


static func twins(a: Material, b: Material) -> bool:
	if not a is StandardMaterial3D:
		return false
	for p in b.get_property_list():
		if (
			p.usage & PROPERTY_USAGE_STORAGE
			and not (
				p.name
				in [
					"resource_path",
					"resource_name",
					"resource_local_to_scene",
					"resource_scene_unique_id"
				]
			)
			and a.get(p.name) != b.get(p.name)
		):
			return false
	return true


# Doubles the shape through one flat face, as if that face were a mirror. Null if anything sticks out past it.
static func mirror(s: Shape, face: int) -> Shape:
	var n := s.normal(face)
	var at := s.points[s.faces[face][0]]
	var near := maxf(s.size_box().get_longest_axis_size() * .0001, .000001)
	var out := s.copy()
	var to := {}
	for i in s.points.size():
		var d := (s.points[i] - at).dot(n)
		if d > near:
			return null
		if d > -near:
			to[i] = i
		else:
			to[i] = out.points.size()
			out.points.append(s.points[i] - n * d * 2)
	for f in range(s.faces.size() - 1, -1, -1):
		if Array(s.faces[f]).all(func(p): return to[p] == p):
			out.faces.remove_at(f)
			out.uvs.remove_at(f)
			out.mats.remove_at(f)
			continue
		var c := PackedInt32Array()
		for p in s.faces[f]:
			c.append(to[p])
		var u := s.uvs[f].duplicate()
		c.reverse()
		u.reverse()
		out.faces.append(c)
		out.uvs.append(u)
		out.mats.append(s.mats[f])
	if out.faces.is_empty():
		return null
	out.tidy()
	return out


# ---- Cutting. Neighbours always get the same new points, so no gaps open up. New halves go to the end of the list. ----
static func key(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


# Puts a point on each edge: spots is {edge: how far along it, from its smaller point}. Gives back {edge: the new point}. Changes s.
static func put_points(s: Shape, spots: Dictionary) -> Dictionary:
	var at := {}
	for e: Vector2i in spots:
		at[e] = s.points.size()
		s.points.append(s.points[e.x].lerp(s.points[e.y], spots[e]))
	for f in s.faces.size():
		var c := s.faces[f]
		var u := s.uvs[f]
		var nc := PackedInt32Array()
		var nu := PackedVector2Array()
		for k in c.size():
			var k2 := (k + 1) % c.size()
			var e := key(c[k], c[k2])
			nc.append(c[k])
			nu.append(u[k])
			if at.has(e):
				nc.append(at[e])
				nu.append(u[k].lerp(u[k2], spots[e] if c[k] == e.x else 1.0 - spots[e]))
		if nc.size() > c.size():
			s.faces[f] = nc
			s.uvs[f] = nu
	return at


# Splits a face from one of its points to another, if the line between them runs inside it. Changes s.
static func split(s: Shape, f: int, a: int, b: int) -> bool:
	var c := s.faces[f]
	var u := s.uvs[f]
	var i := mini(c.find(a), c.find(b))
	var j := maxi(c.find(a), c.find(b))
	if i < 0 or j - i < 2 or i + c.size() - j < 2:
		return false
	var one := c.slice(i, j + 1)
	var two := c.slice(j) + c.slice(0, i + 1)
	var whole := s.area_of(c)
	for part in [one, two]:
		if s.area_of(part).dot(whole) < whole.length_squared() * .000001:
			return false
	# it may have a bay in its outline
	if c.size() > 4:
		var n := whole.normalized()
		var x := n.cross(Vector3.UP if absf(n.y) < .9 else Vector3.RIGHT).normalized()
		var y := n.cross(x)
		var flat := PackedVector2Array()
		var o := s.points[c[0]]
		var big := s.size_box().get_longest_axis_size()
		for p in c:
			flat.append(Vector2((s.points[p] - o).dot(x), (s.points[p] - o).dot(y)) / big)
		for t in [.2, .5, .8]:
			if not Geometry2D.is_point_in_polygon(flat[i].lerp(flat[j], t), flat):
				return false
	s.faces[f] = one
	s.uvs[f] = u.slice(i, j + 1)
	s.faces.append(two)
	s.uvs.append(u.slice(j) + u.slice(0, i + 1))
	s.mats.append(s.mats[f])
	return true


# Cuts straight through the shape, or only through these faces. {shape, cuts: [from, to, face]}, or empty if it misses.
static func slice(s: Shape, plane: Plane, only: Array = []) -> Dictionary:
	var out := s.copy()
	var who: Array = only if only else range(s.faces.size())
	var near := maxf(s.size_box().get_longest_axis_size() * .0001, .000001)
	var far := PackedFloat32Array()
	var spots := {}
	for p in s.points:
		var d := plane.distance_to(p)
		far.append(0.0 if absf(d) < near else d)
	for f: int in who:
		var c := s.faces[f]
		for k in c.size():
			var e := key(c[k], c[(k + 1) % c.size()])
			if far[e.x] * far[e.y] < 0:
				spots[e] = far[e.x] / (far[e.x] - far[e.y])
	var on := {}
	for p in put_points(out, spots).values():
		on[p] = true
	for p in s.points.size():
		if far[p] == 0:
			on[p] = true
	var cuts := []
	for f: int in who:
		var line := plane.normal.cross(out.normal(f))
		var row := Array(out.faces[f]).filter(func(p): return on.has(p))
		var parts := [f]
		if row.size() < 2 or line.length() < .001:
			continue
		row.sort_custom(func(a, b): return out.points[a].dot(line) < out.points[b].dot(line))
		for i in row.size() - 1:
			for g: int in parts:
				if split(out, g, row[i], row[i + 1]):
					parts.append(out.faces.size() - 1)
					cuts.append([row[i], row[i + 1], g])
					break
	return {"shape": out, "cuts": cuts} if cuts else {}


# Joins picked points that lie on the same face. Null if none do.
static func connect_points(s: Shape, picked: Array) -> Shape:
	var out := s.copy()
	var any := false
	for i in picked.size():
		for j in range(i + 1, picked.size()):
			for f in out.faces.size():
				if (
					picked[i] in out.faces[f]
					and picked[j] in out.faces[f]
					and split(out, f, picked[i], picked[j])
				):
					any = true
					break
	return out if any else null


static func add_points(s: Shape, picked: Array) -> Array:
	var out := s.copy()
	var spots := {}
	for e: Vector2i in picked:
		spots[e] = .5
	return [out, put_points(out, spots).values()]


# One edge: cuts through its middle and on around the shape, for as long as the faces have four sides. More: joins their middles.
static func cut_edges(s: Shape, picked: Array) -> Array:
	var spots := {}
	for e: Vector2i in picked:
		spots[e] = .5
	if picked.size() == 1:
		var use := s.edge_uses()
		var first: Vector2i = picked[0]
		for start: Vector2i in [first, Vector2i(first.y, first.x)]:
			var e := start
			# cross the face that uses the edge this way round, then on to its neighbour
			while use.get(e, []).size() == 1:
				var c := s.faces[use[e][0]]
				if c.size() != 4:
					break
				var k := c.find(e.x)
				e = Vector2i(c[(k + 3) % 4], c[(k + 2) % 4])
				if spots.has(key(e.x, e.y)):
					break
				spots[key(e.x, e.y)] = .5
	var out := s.copy()
	var at := put_points(out, spots)
	var new := at.values()
	for f in s.faces.size():
		var row := Array(out.faces[f]).filter(func(p): return p in new)
		var parts := [f]
		if row.size() < 2:
			continue
		for i in 1 if row.size() == 2 else row.size():
			for g: int in parts:
				if split(out, g, row[i], row[(i + 1) % row.size()]):
					parts.append(out.faces.size() - 1)
					break
	return [out, new]


# ---- Connecting faces ----


# Two separate faces (or patches of faces): opens both and joins them with walls. That is a bridge between two parts,
# or a tunnel when they are on opposite sides. Neighbours that lie flat become one face. Gives back [shape or null, why not].
static func connect_faces(s: Shape, picked: Array) -> Array:
	var g := groups(s, picked)
	if g.size() == 1:
		return flatten(s, g[0])
	if g.size() != 2:
		return [null, "Pick two faces to connect"]
	var a := ring(s, g[0])
	var b := ring(s, g[1])
	if a.is_empty() or b.is_empty():
		return [null, "These faces have a hole in them"]
	for p: Array in a:
		if b.any(func(q): return q[0] == p[0]):
			return [null, "These faces already touch at a corner"]
	b.reverse()  # walking both the same way round
	var n := a.size()
	var m := b.size()
	var best := INF
	var off := 0
	for o in m:
		var sum := 0.0
		for i in n:
			sum += s.points[a[i][0]].distance_squared_to(
				s.points[b[(o + roundi(float(i) * m / n)) % m][0]]
			)
		if sum < best - .000001:
			best = sum
			off = o
	b = b.slice(off) + b.slice(0, off)
	var out := s.copy()
	var gone := picked.duplicate()
	gone.sort()
	gone.reverse()
	for f: int in gone:
		out.faces.remove_at(f)
		out.uvs.remove_at(f)
		out.mats.remove_at(f)
	var use: Dictionary = out.edge_uses()
	var mat: int = s.mats[g[0][0]]
	var paint := painted(s.materials[mat])
	var i := 0
	var j := 0
	var along := 0.0
	while i < n or j < m:
		var p: Array = a[i % n]
		var p2: Array = a[(i + 1) % n]
		var q: Array = b[j % m]
		var q2: Array = b[(j + 1) % m]
		if use.has(Vector2i(p[0], q[0])) or use.has(Vector2i(q[0], p[0])):
			return [null, "No room for walls. Shrink the faces first"]
		# one step on both sides, or on just one when they have different numbers of corners
		var wall := [p, p2, q2, q]
		if n != m:
			var step_a: bool = (
				j == m
				or (
					i < n
					and (
						s.points[p2[0]].distance_squared_to(s.points[q[0]])
						<= s.points[p[0]].distance_squared_to(s.points[q2[0]])
					)
				)
			)
			wall = [p, p2, q] if step_a else [p, q2, q]
			if step_a:
				i += 1
			else:
				j += 1
		else:
			i += 1
			j += 1
		var wide := s.points[wall[0][0]].distance_to(s.points[wall[1][0]])
		var c := PackedInt32Array()
		var u := PackedVector2Array()
		for x: Array in wall:
			c.append(x[0])
			var far_side := x == q or x == q2
			u.append(
				(
					p[1]
					if paint
					else Vector2(
						along + (wide if x == p2 or x == q2 else 0.0),
						s.points[p[0]].distance_to(s.points[q[0]]) if far_side else 0.0
					)
				)
			)
		along += wide
		if c.size() == 3 and (c[0] == c[1] or c[1] == c[2]):
			continue
		out.faces.append(c)
		out.uvs.append(u)
		out.mats.append(mat)
	out.tidy()
	return [out, ""]


# The outline of a patch in order, as [point, uv]. Empty if it isn't one simple loop.
static func ring(s: Shape, group: Array) -> Array:
	var next := {}
	for e: Array in rim(s, group):
		if next.has(e[0]):
			return []
		next[e[0]] = [e[1], s.uvs[e[2]][s.faces[e[2]].find(e[0])]]
	if next.is_empty():
		return []
	var out := []
	var first: int = next.keys()[0]
	var at := first
	while next.has(at) and out.size() < next.size():
		out.append([at, next[at][1]])
		at = next[at][0]
		if at == first:
			break
	return out if out.size() == next.size() and at == first else []


static func flatten(s: Shape, group: Array) -> Array:
	if group.size() < 2:
		return [null, "Pick two faces to connect"]
	for f: int in group:
		if s.normal(f).dot(s.normal(group[0])) < .9999:
			return [null, "These faces already meet at an edge"]
	var loop := ring(s, group)
	if loop.is_empty():
		return [null, "These faces have a hole in them"]
	var out := s.copy()
	var c := PackedInt32Array()
	var u := PackedVector2Array()
	for x: Array in loop:
		c.append(x[0])
		u.append(x[1])
	out.faces[group[0]] = c
	out.uvs[group[0]] = u
	var gone := group.slice(1)
	gone.sort()
	gone.reverse()
	for f: int in gone:
		out.faces.remove_at(f)
		out.uvs.remove_at(f)
		out.mats.remove_at(f)
	out.tidy()
	return [out, ""]
