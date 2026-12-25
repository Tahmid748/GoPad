@tool
extends RefCounted
# Which touch editor opens for which node: [classes, button text, icon, script].

const DIR := "res://addons/gopad/editors/"
const ALL := [
	[["AnimationPlayer"], "Animate", "film", "animation.gd"],
	[["AnimatedSprite2D", "AnimatedSprite3D"], "Frames", "film", "frames.gd"],
	[["TileMapLayer"], "Tiles", "grid", "tiles.gd"],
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
		"points.gd"
	],
	[["CollisionShape2D", "CollisionShape3D"], "Shape", "shape", "collision.gd"]
]


# [text, icon, path] for each editor that fits
static func for_node(n: Node) -> Array:
	var out := []
	for e in ALL:
		if e[0].any(func(c): return n.is_class(c)) and ResourceLoader.exists(DIR + e[3]):
			out.append([e[1], e[2], DIR + e[3]])
	return out
