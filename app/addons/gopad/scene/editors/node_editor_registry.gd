@tool
extends RefCounted
## Maps node types to their editors: [classes, button text, icon, script].

const DIR := "res://addons/gopad/"
const ALL := [
	[["AnimationPlayer"], "Animate", "film", "animation/animation_editor.gd"],
	[
		["AnimatedSprite2D", "AnimatedSprite3D"],
		"Frames",
		"film",
		"scene/editors/sprite_frames_editor.gd"
	],
	[["TileMapLayer"], "Tiles", "grid", "scene/editors/tile_map_editor.gd"],
	[
		[
			"Path2D",
			"Path3D",
			"Line2D",
			"Polygon2D",
			"CollisionPolygon2D",
			"CollisionPolygon3D",
			"LightOccluder2D",
			"NavigationRegion2D"
		],
		"Edit points",
		"point",
		"scene/editors/point_editor.gd"
	],
	[
		["CollisionShape2D", "CollisionShape3D"],
		"Shape",
		"shape",
		"scene/editors/collision_shape_editor.gd"
	]
]


## [text, icon, path] for each editor that fits
static func for_node(n: Node) -> Array:
	var out := []
	for e in ALL:
		if e[0].any(func(c): return n.is_class(c)):
			out.append([e[1], e[2], DIR + e[3]])
	return out
