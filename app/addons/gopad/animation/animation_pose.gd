@tool
extends RefCounted
# Reads the tracks of an animation in plain words, and shows a moment of it in the level without losing the level's own values.

const SPATIAL := [
	"position",
	"rotation",
	"rotation_degrees",
	"quaternion",
	"basis",
	"scale",
	"transform",
	"global_position",
	"global_rotation",
	"global_transform"
]
const LAYOUT := ["offset_left", "offset_top", "offset_right", "offset_bottom"]
const WORDS := {
	"position": "Position",
	"rotation": "Turn",
	"rotation_degrees": "Turn",
	"quaternion": "Turn",
	"scale": "Size",
	"size": "Size",
	"visible": "Show or hide",
	"modulate": "Tint",
	"self_modulate": "Color",
	"color": "Color",
	"albedo_color": "Color",
	"light_color": "Color",
	"font_color": "Color",
	"light_energy": "Brightness",
	"energy": "Brightness",
	"text": "Text",
	"font_size": "Text size",
	"volume_db": "Loudness",
	"fov": "Zoom",
	"transparency": "See-through"
}
const PARTS := {"x": 0, "y": 1, "z": 2, "w": 3, "r": 0, "g": 1, "b": 2, "a": 3}
var base: Node  # track paths start here
var rows := []
var kept := {}  # node id -> {property: the level's own value}


static func first(prop: String) -> String:
	return prop.get_slice(":", 0)


# ---- What the tracks are ----
func read(a: Animation) -> void:
	rows = []
	if a:
		for i in a.get_track_count():
			rows.append(row(a, i))


func row(a: Animation, i: int) -> Dictionary:
	var p := a.track_get_path(i)
	var who := String(p.get_concatenated_names())
	var sub := String(p.get_concatenated_subnames())
	var type := a.track_get_type(i)
	var n: Node = (
		base.get_node_or_null(NodePath(who if who != "" else "."))
		if is_instance_valid(base)
		else null
	)
	var convert := func(k): return a.track_get_key_time(i, k)
	var r := {
		"i": i,
		"type": type,
		"path": str(p),
		"node": n,
		"prop": sub,
		"lock": a.track_is_compressed(i),
		"keys": range(a.track_get_key_count(i)).map(convert)
	}
	r.who = String(n.name) if n else who.get_file() if who.get_file() != "" else "?"
	# the visible part of an object
	if n and n.name == "Main" and n != base and n.get_parent():
		r.who = String(n.get_parent().name)
	match type:
		Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D:
			r.prop = {
				Animation.TYPE_POSITION_3D: "position",
				Animation.TYPE_ROTATION_3D: "quaternion",
				Animation.TYPE_SCALE_3D: "scale"
			}[type]
			# a bone
			if sub != "":
				r.lock = true
				r.word = sub + " " + WORDS[r.prop].to_lower()
				var b: int = n.find_bone(sub) if n is Skeleton3D else -1
				r.prop = (
					"bones/%d/%s" % [b, "rotation" if r.prop == "quaternion" else r.prop]
					if b >= 0
					else ""
				)
		Animation.TYPE_BLEND_SHAPE:
			r.lock = true
			r.word = "Shape " + sub
			r.prop = "blend_shapes/" + sub
		Animation.TYPE_BEZIER:
			r.lock = true
			r.word = (
				word(first(sub), n) + (" " + sub.get_slice(":", 1).to_upper() if ":" in sub else "")
			)
		Animation.TYPE_METHOD:
			r.prop = ""
			r.word = "Functions"
		Animation.TYPE_AUDIO:
			r.prop = ""
			r.word = "Sound"
		Animation.TYPE_ANIMATION:
			r.lock = true
			r.prop = ""
			r.word = "Other animations"
	if not r.has("word"):
		r.word = word(r.prop, n)
	r.title = "%s: %s" % [r.who, r.word]
	r.missing = n == null
	return r


static func word(prop: String, n: Node) -> String:
	if n is Control and prop == "scale":
		return "Stretch"
	var last := prop.get_slice(":", prop.get_slice_count(":") - 1).get_file()
	return WORDS.get(last, last.capitalize())


# the row that animates this property, if any
func find(n: Node, prop: String) -> Dictionary:
	for r in rows:
		if (
			r.node == n
			and r.prop != ""
			and r.type != Animation.TYPE_BEZIER
			and (
				r.prop == prop
				or (prop == "rotation" and r.prop in ["quaternion", "rotation_degrees"])
			)
		):
			return r
	return {}


# curve tracks from desktop Godot, one for each number
func curves(n: Node, prop: String) -> Array:
	var keep_2 := func(r):
		return (
			r.node == n
			and r.type == Animation.TYPE_BEZIER
			and (r.prop == prop or first(r.prop) == prop)
		)
	return rows.filter(keep_2)


func animated(n: Node, prop: String) -> bool:
	return not find(n, prop).is_empty() or not curves(n, prop).is_empty()


# ---- Showing a moment ----
static func sample(a: Animation, r: Dictionary, t: float) -> Variant:
	if r.keys.is_empty():
		return null
	match r.type:
		Animation.TYPE_VALUE:
			if a.value_track_get_update_mode(r.i) != Animation.UPDATE_DISCRETE:
				return a.value_track_interpolate(r.i, t)
			var k := a.track_find_key(r.i, t, Animation.FIND_MODE_NEAREST)
			return a.track_get_key_value(r.i, k) if k >= 0 else null
		Animation.TYPE_POSITION_3D:
			return a.position_track_interpolate(r.i, t)
		Animation.TYPE_ROTATION_3D:
			return a.rotation_track_interpolate(r.i, t)
		Animation.TYPE_SCALE_3D:
			return a.scale_track_interpolate(r.i, t)
		Animation.TYPE_BLEND_SHAPE:
			return a.blend_shape_track_interpolate(r.i, t)
		Animation.TYPE_BEZIER:
			return a.bezier_track_interpolate(r.i, t)
	return null


func at(a: Animation, t: float) -> void:
	rest()
	for r in rows:
		if not is_instance_valid(r.node) or r.prop == "" or not a.track_is_enabled(r.i):
			continue
		var v: Variant = sample(a, r, t)
		if v == null or (":" in r.prop and r.node.get_indexed(":" + r.prop) == null):
			continue
		keep(r.node, r.prop)
		r.node.set_indexed(":" + r.prop, v)


# Under which names the level's own value is stored, so putting it back is exact.
static func family(n: Node, prop: String) -> Array:
	var f := first(prop)
	if n is Node3D and f in SPATIAL:
		return ["transform"]
	if n is Control and (f in ["position", "size", "global_position"] or f in LAYOUT):
		return LAYOUT
	return [prop if n.get(f) is Object else f]


func keep(n: Node, prop: String) -> void:
	var mine: Dictionary = kept.get_or_add(n.get_instance_id(), {})
	for k in family(n, prop):
		if not mine.has(k):
			mine[k] = n.get_indexed(":" + k)


# is any of these showing the animation right now?
func shown(n: Node, props: Array) -> bool:
	var mine: Dictionary = kept.get(n.get_instance_id(), {})
	for p in props:
		for k in family(n, p):
			if mine.keys().any(func(x): return first(x) == first(k)):
				return true
	return false


func rest() -> void:
	for id in kept:
		var n := instance_from_id(id)
		if n:
			for k in kept[id]:
				n.set_indexed(":" + k, kept[id][k])
	kept = {}
