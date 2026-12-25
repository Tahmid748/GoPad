@tool
extends RefCounted
# Which settings matter for each kind of node, in plain words, and how to read and write them.
# A row is [property, label, kind, options, only if]. Rows are inherited down the class tree.
#   property  "a:b" is b inside the resource a; a trailing ".x" is one part of a vector or color
#   kind      num [step, low, high, unit], slide [low, high, step, unit], switch ("not" turns it around, or a bit to flip), choice [[text, value]] or where the list comes from,
#             text, long, lines, color, vec [names, step, low, unit], layers, node, file, need (a file you should pick first), res (a set in node_start.gd, or a class), effect, items, flags, do
#   unit      how it is shown: "deg", "inv" (100% is none), "db" (percent), "neg", "all" (every part alike), or a number to multiply by
#   only if   "property", "property=value" or "property!=value"

const Start := preload("res://addons/gopad/scene/node_presets.gd")
const PCT := [0, 1, .01, 100]
const SIDES := [["Left", 0], ["Center", 1], ["Right", 2]]
const LINEUP := [["Start", 0], ["Middle", 1], ["End", 2]]
const FILL := [["Fill", 1], ["Start", 0], ["Middle", 4], ["End", 8]]
const FLAT := [["Same as parent", 0], ["Sharp", 1], ["Smooth", 2]]
const GAP := [1, 0]
const TEXTSIZE := ["theme_override_font_sizes/font_size", "Text size", "num", [1, 6]]
const FONT := ["theme_override_fonts/font", "Font", "file", "Font"]
const BACK := [
	["theme_override_styles/panel:bg_color", "Background", "color"],
	["theme_override_styles/panel:corner_radius_top_left", "Round corners", "slide", [0, 100, 1]],
	["theme_override_styles/panel:border_width_left", "Outline", "slide", [0, 20, 1]],
	[
		"theme_override_styles/panel:border_color",
		"Outline color",
		"color",
		null,
		"theme_override_styles/panel:border_width_left"
	]
]
const HARD := [
	["physics_material_override:bounce", "Bounciness", "slide", PCT],
	["physics_material_override:friction", "Grip", "slide", PCT]
]
const SOUND := [
	["stream", "Sound", "need", "Sound"],
	["volume_db", "Volume", "slide", [0, 200, 1, "db"]],
	["pitch_scale", "Speed and pitch", "slide", [.1, 3, .05]],
	["autoplay", "Play on start", "switch"]
]
const SOUND2 := [
	["max_polyphony", "At the same time", "slide", [1, 16, 1]],
	["bus", "Sound channel", "choice", "buses"]
]
const JOIN := [["node_a", "First body", "node"], ["node_b", "Second body", "node"]]
const RAY := [
	["enabled", "On", "switch"],
	["target_position", "Reaches to", "vec"],
	["collision_mask", "Notices", "layers"],
	["collide_with_bodies", "Notices bodies", "switch"],
	["collide_with_areas", "Notices areas", "switch"]
]
const BITS := [
	["amount", "How many", "slide", [1, 500, 1]],
	["lifetime", "Lasts (seconds)", "slide", [.1, 10, .1]],
	["emitting", "On", "switch"],
	["one_shot", "Only once", "switch"],
	["explosiveness", "All at once", "slide", PCT]
]
const WAYS := [["A point", 0], ["A ball", 1], ["A box", 3]]
const WALK := [
	["motion_mode", "Moves like", "choice", [["On the ground", 0], ["Floating", 1]]],
	["floor_max_angle", "Steepest slope (°)", "slide", [0, 89, 1, "deg"], "motion_mode=0"],
	["floor_stop_on_slope", "Stands still on slopes", "switch", null, "motion_mode=0"]
]
const PULL := [
	["gravity_space_override", "Own gravity", "choice", [["No", 0], ["Add", 1], ["Instead", 3]]]
]
const HEAR := [["max_distance", "Heard up to", "num", [1, 0]]]
const MAT := "surface_material_override/0"
const CUT := [
	["operation", "Joins by", "choice", [["Adding", 0], ["Overlap", 1], ["Cutting", 2]]],
	["use_collision", "Solid", "switch"]
]
const MATTER := [
	["material", "Made of", "res", "material"], ["material:albedo_color", "Color", "color"]
]
const BATCH := ["", "Kind of effect", "effect"]
const ANIM := [
	["autoplay", "Play on start", "choice", "animations"],
	["speed_scale", "Speed", "slide", [0, 4, .05]]
]
const ALIGN := ["alignment", "Text sits", "choice", SIDES]
const DIR4 := ["left", "top", "right", "bottom"]

const TITLE := {
	"CollisionObject3D": "Layers",
	"CollisionObject2D": "Layers",
	"Light3D": "Light",
	"Light2D": "Light",
	"SpriteBase3D": "Picture",
	"Sprite2D": "Picture",
	"Sprite3D": "Picture",
	"BaseButton": "Tapping",
	"Range": "Numbers",
	"CSGShape3D": "Building",
	"GeometryInstance3D": "Drawing",
	"CanvasItem": "Look",
	"Control": "Fine-tuning",
	"Node": "Running",
	"Node3D": "Look",
	"PathFollow3D": "Following",
	"PathFollow2D": "Following",
	"WorldEnvironment": "Sky and mood",
	"CharacterBody3D": "Walking",
	"CharacterBody2D": "Walking",
	"RigidBody3D": "Weight and bounce",
	"RigidBody2D": "Weight and bounce",
	"StaticBody3D": "Surface",
	"StaticBody2D": "Surface",
	"GPUParticles3D": "Effect",
	"GPUParticles2D": "Effect",
	"CPUParticles3D": "Effect",
	"CPUParticles2D": "Effect",
	"MeshInstance3D": "Shape",
	"BoxContainer": "Layout",
	"GridContainer": "Layout",
	"FlowContainer": "Layout",
	"MarginContainer": "Space around",
	"AudioStreamPlayer": "Sound",
	"AudioStreamPlayer2D": "Sound",
	"AudioStreamPlayer3D": "Sound",
	"LineEdit": "Typing",
	"TextEdit": "Typing",
	"Joint3D": "What it joins",
	"Joint2D": "What it joins",
	"Label": "Text",
	"Label3D": "Text",
	"RichTextLabel": "Text",
	"Camera3D": "View",
	"Camera2D": "View",
	"Area3D": "Noticing",
	"Area2D": "Noticing"
}
# these rows wait under More
const LATE := ["Node", "Node3D", "CanvasItem", "Control", "GeometryInstance3D", "BaseButton"]
# their other properties are left to All settings
const BASE := [
	"Node",
	"Node3D",
	"Node2D",
	"CanvasItem",
	"Control",
	"GeometryInstance3D",
	"VisualInstance3D",
	"Viewport",
	"Window",
	"CollisionObject3D",
	"CollisionObject2D",
	"PhysicsBody3D",
	"PhysicsBody2D",
	"BaseButton",
	"Container"
]

const ROWS := {
	"Node":
	[
		[
			"process_mode",
			"When the game is paused",
			"choice",
			[
				["Same as parent", 0],
				["Stop", 1],
				["Only run then", 2],
				["Keep going", 3],
				["Never run", 4]
			]
		]
	],
	"Node3D": [["visible", "Show it", "switch"]],
	"CanvasItem":
	[
		["visible", "Show it", "switch"],
		["modulate.a", "See-through", "slide", [0, 1, .01, "inv"]],
		["z_index", "In front (higher is nearer)", "num", [1]],
		["texture_filter", "Pixels", "choice", FLAT],
		["y_sort_enabled", "Lower things go in front", "switch"],
		["material", "Blending", "res", "look2"]
	],
	"GeometryInstance3D":
	[
		["transparency", "See-through", "slide", PCT],
		["cast_shadow", "Shadow", "choice", [["None", 0], ["Normal", 1], ["Shadow only", 3]]],
		["visibility_range_end", "Hide when farther than", "num", [1, 0]]
	],
	"Control":
	[
		["custom_minimum_size", "Smallest size", "vec", [["Wide", "Tall"], 1, 0]],
		["rotation", "Turn (°)", "num", [1, null, null, "deg"]],
		["clip_contents", "Hide what sticks out", "switch"],
		["mouse_filter", "Taps", "choice", [["Stop here", 0], ["Go on too", 1], ["Go through", 2]]],
		["tooltip_text", "Hint", "text"]
	],
	# 3D
	"MeshInstance3D":
	[
		["mesh", "Shape", "res", "mesh"],
		["mesh:text", "Text", "text"],
		[MAT, "Made of", "res", "material"],
		[MAT + ":roughness", "Shine", "slide", [0, 1, .01, "inv"]],
		[MAT + ":metallic", "Metal", "slide", PCT],
		[MAT + ":albedo_texture", "Picture on it", "file", "Picture"],
		[
			MAT + ":uv1_scale",
			"Repeat the picture",
			"slide",
			[.1, 20, .1, "all"],
			MAT + ":albedo_texture"
		]
	],
	"SoftBody3D":
	[
		["total_mass", "Weight (kg)", "num", [.1, .1]],
		["linear_stiffness", "Stiffness", "slide", PCT],
		["pressure_coefficient", "Air inside", "slide", [0, 10, .1]],
		["collision_layer", "Is on", "layers"],
		["collision_mask", "Touches", "layers"]
	],
	"Camera3D":
	[
		["fov", "Wide view (°)", "slide", [10, 120, 1], "projection=0"],
		["projection", "Looks", "choice", [["Normal", 0], ["Flat", 1]]],
		["size", "Height of the view", "num", [.5, .5], "projection=1"],
		["current", "Use this camera", "switch"],
		["far", "Sees up to", "num", [10, 1]]
	],
	"SpriteBase3D":
	[
		["pixel_size", "Size", "slide", [.001, .1, .001, 100]],
		["flip_h", "Flip sideways", "switch"],
		["flip_v", "Flip upside down", "switch"],
		["billboard", "Turns to the camera", "choice", [["No", 0], ["Yes", 1], ["Upright", 2]]],
		["texture_filter", "Pixels", "choice", [["Sharp", 0], ["Smooth", 3]]],
		["shaded", "Lit by lights", "switch"]
	],
	"Sprite3D":
	[
		["texture", "Picture", "need", "Picture"],
		["hframes", "Picture columns", "num", [1, 1]],
		["vframes", "Picture rows", "num", [1, 1]],
		["frame", "Which one", "num", [1, 0]]
	],
	"AnimatedSprite3D": ANIM,
	"Label3D":
	[
		["text", "Text", "long"],
		["font_size", "Text size", "num", [1, 1]],
		["font", "Font", "file", "Font"],
		["outline_size", "Outline", "slide", [0, 60, 1]],
		["outline_modulate", "Outline color", "color"],
		["billboard", "Turns to the camera", "choice", [["No", 0], ["Yes", 1], ["Upright", 2]]],
		["no_depth_test", "Seen through walls", "switch"],
		["shaded", "Lit by lights", "switch"]
	],
	"Decal":
	[
		["texture_albedo", "Picture", "need", "Picture"],
		["size", "Covers", "vec", [["Wide", "Deep", "Long"], .1, 0]],
		["albedo_mix", "Strength", "slide", PCT]
	],
	"PathFollow3D":
	[
		["progress_ratio", "How far along", "slide", PCT],
		["loop", "Goes round again", "switch"],
		[
			"rotation_mode",
			"Turns with the path",
			"choice",
			[["No", 0], ["Sideways", 1], ["Fully", 3]]
		],
		["h_offset", "Beside it", "num", [.1]],
		["v_offset", "Above it", "num", [.1]]
	],
	"SpringArm3D":
	[
		["spring_length", "Distance", "slide", [0, 20, .1]],
		["margin", "Space from walls", "num", [.01, 0]],
		["collision_mask", "Bumps into", "layers"]
	],
	"RemoteTransform3D":
	[
		["remote_path", "Object to move", "node"],
		["update_position", "Copy place", "switch"],
		["update_rotation", "Copy turn", "switch"],
		["update_scale", "Copy size", "switch"]
	],
	"CSGShape3D": CUT,
	"CSGBox3D": [["size", "Measures", "vec", [["Wide", "Tall", "Deep"], .1, .01]]] + MATTER,
	"CSGSphere3D":
	(
		[
			["radius", "Radius", "num", [.1, .01]],
			["radial_segments", "Smoothness", "slide", [4, 64, 1]]
		]
		+ MATTER
	),
	"CSGCylinder3D":
	(
		[
			["radius", "Radius", "num", [.1, .01]],
			["height", "Height", "num", [.1, .01]],
			["sides", "Sides", "slide", [3, 64, 1]],
			["cone", "Pointed", "switch"]
		]
		+ MATTER
	),
	"CSGTorus3D":
	(
		[["inner_radius", "Hole", "num", [.1, .01]], ["outer_radius", "Outside", "num", [.1, .01]]]
		+ MATTER
	),
	"CSGPolygon3D":
	(
		[
			["mode", "Made by", "choice", [["Pulling", 0], ["Spinning", 1], ["A path", 2]]],
			["depth", "Depth", "num", [.1, .01], "mode=0"],
			["spin_degrees", "Spins (°)", "slide", [1, 360, 1], "mode=1"],
			["path_node", "Path", "node", null, "mode=2"]
		]
		+ MATTER
	),
	"CSGMesh3D": [["mesh", "Shape", "res", "mesh"]] + MATTER,
	"GridMap":
	[
		["cell_size", "Block size", "vec", [["Wide", "Tall", "Deep"], .1, .1]],
		["mesh_library", "Blocks", "res", "MeshLibrary"]
	],
	# Light and mood
	"Light3D":
	[
		["light_energy", "Brightness", "slide", [0, 8, .1]],
		["shadow_enabled", "Shadows", "switch"],
		["shadow_blur", "Soft shadows", "slide", [0, 5, .1], "shadow_enabled"]
	],
	"OmniLight3D": [["omni_range", "Reach", "slide", [0, 50, .5]]],
	"SpotLight3D":
	[
		["spot_range", "Reach", "slide", [0, 50, .5]],
		["spot_angle", "Cone (°)", "slide", [1, 90, 1]]
	],
	"AreaLight3D":
	[
		["area_range", "Reach", "slide", [0, 50, .5]],
		["area_size", "Panel size", "vec", [["Wide", "Tall"], .1, .1]]
	],
	"DirectionalLight3D": [["directional_shadow_max_distance", "Shadows up to", "num", [5, 1]]],
	"WorldEnvironment":
	[
		["environment", "Kind of sky", "res", "environment"],
		["environment:background_energy_multiplier", "Brightness", "slide", [0, 4, .05]],
		[
			"environment:background_color",
			"Sky color",
			"color",
			null,
			"environment:background_mode=1"
		],
		["environment:sky:sky_material:sky_top_color", "Sky color", "color"],
		["environment:sky:sky_material:sky_horizon_color", "Horizon color", "color"],
		["environment:sky:sky_material:ground_bottom_color", "Ground color", "color"],
		["environment:fog_enabled", "Fog", "switch"],
		[
			"environment:fog_density",
			"Fog thickness",
			"slide",
			[0, .1, .001, 1000],
			"environment:fog_enabled"
		],
		["environment:fog_light_color", "Fog color", "color", null, "environment:fog_enabled"],
		["environment:glow_enabled", "Glow", "switch"],
		[
			"environment:glow_intensity",
			"Glow strength",
			"slide",
			[0, 4, .05],
			"environment:glow_enabled"
		],
		["environment:adjustment_enabled", "Change the colors", "switch"],
		[
			"environment:adjustment_brightness",
			"Light",
			"slide",
			[.2, 2, .01],
			"environment:adjustment_enabled"
		],
		[
			"environment:adjustment_contrast",
			"Contrast",
			"slide",
			[.2, 2, .01],
			"environment:adjustment_enabled"
		],
		[
			"environment:adjustment_saturation",
			"Colorful",
			"slide",
			[0, 2, .01],
			"environment:adjustment_enabled"
		]
	],
	"ReflectionProbe":
	[
		["size", "Covers", "vec", [["Wide", "Tall", "Deep"], .5, .1]],
		["intensity", "Strength", "slide", PCT],
		["update_mode", "Updates", "choice", [["Once", 0], ["Always (slow)", 1]]]
	],
	"FogVolume":
	[
		["size", "Covers", "vec", [["Wide", "Tall", "Deep"], .5, .1]],
		["material:density", "Thickness", "slide", [0, 8, .1]],
		["material:albedo", "Color", "color"]
	],
	"Trail3D":
	[
		["emitting", "On", "switch"],
		["lifetime", "Lasts (seconds)", "slide", [.05, 10, .05]],
		["width", "Width", "slide", [.01, 5, .01]],
		["color", "Color", "color"],
		["width_curve", "Thickness along it", "res", "curve"]
	],
	# Effects
	"GPUParticles3D":
	(
		[BATCH]
		+ BITS
		+ [
			["process_material:scale_min", "Size", "slide", [.01, 5, .01]],
			["process_material:initial_velocity_min", "Speed", "slide", [0, 30, .1]],
			["process_material:spread", "Spread (°)", "slide", [0, 180, 1]],
			["process_material:gravity.y", "Falls", "slide", [-20, 20, .1, "neg"]],
			["process_material:color", "Color", "color"],
			["process_material:emission_shape", "Comes from", "choice", WAYS],
			[
				"process_material:emission_sphere_radius",
				"Ball size",
				"num",
				[.1, .01],
				"process_material:emission_shape=1"
			],
			[
				"process_material:emission_box_extents",
				"Box size",
				"vec",
				[["Wide", "Tall", "Deep"], .1, 0],
				"process_material:emission_shape=3"
			]
		]
	),
	"CPUParticles3D":
	(
		[BATCH]
		+ BITS
		+ [
			["scale_amount_min", "Size", "slide", [.01, 5, .01]],
			["initial_velocity_min", "Speed", "slide", [0, 30, .1]],
			["spread", "Spread (°)", "slide", [0, 180, 1]],
			["gravity.y", "Falls", "slide", [-20, 20, .1, "neg"]],
			["color", "Color", "color"],
			["emission_shape", "Comes from", "choice", WAYS]
		]
	),
	"GPUParticles2D":
	(
		[BATCH]
		+ BITS
		+ [
			["texture", "Picture", "file", "Picture"],
			["process_material:scale_min", "Size", "slide", [.01, 5, .01]],
			["process_material:initial_velocity_min", "Speed", "slide", [0, 1500, 5]],
			["process_material:spread", "Spread (°)", "slide", [0, 180, 1]],
			["process_material:gravity.y", "Falls", "slide", [-2000, 2000, 10]],
			["process_material:color", "Color", "color"],
			["process_material:emission_shape", "Comes from", "choice", WAYS],
			[
				"process_material:emission_sphere_radius",
				"Circle size",
				"num",
				[1, 1],
				"process_material:emission_shape=1"
			],
			[
				"process_material:emission_box_extents",
				"Box size",
				"vec",
				[["Wide", "Tall", "Deep"], 1, 0],
				"process_material:emission_shape=3"
			]
		]
	),
	"CPUParticles2D":
	(
		[BATCH]
		+ BITS
		+ [
			["texture", "Picture", "file", "Picture"],
			["scale_amount_min", "Size", "slide", [.01, 5, .01]],
			["initial_velocity_min", "Speed", "slide", [0, 1500, 5]],
			["spread", "Spread (°)", "slide", [0, 180, 1]],
			["gravity.y", "Falls", "slide", [-2000, 2000, 10]],
			["color", "Color", "color"],
			["emission_shape", "Comes from", "choice", WAYS]
		]
	),
	"GPUParticlesAttractor3D": [["strength", "Pull", "slide", [-50, 50, .5]]],
	"GPUParticlesAttractorSphere3D": [["radius", "Reach", "num", [.1, .1]]],
	"GPUParticlesAttractorBox3D": [["size", "Covers", "vec", [["Wide", "Tall", "Deep"], .1, .1]]],
	"GPUParticlesCollisionBox3D": [["size", "Measures", "vec", [["Wide", "Tall", "Deep"], .1, .1]]],
	"GPUParticlesCollisionSphere3D": [["radius", "Radius", "num", [.1, .1]]],
	"GPUParticlesCollisionHeightField3D":
	[["size", "Covers", "vec", [["Wide", "Tall", "Deep"], .5, .1]]],
	# Bodies
	"CollisionObject3D":
	[["collision_layer", "Is on", "layers"], ["collision_mask", "Touches", "layers"]],
	"CollisionObject2D":
	[["collision_layer", "Is on", "layers"], ["collision_mask", "Touches", "layers"]],
	"StaticBody3D": HARD + [["constant_linear_velocity", "Carries things along", "vec"]],
	"StaticBody2D": HARD + [["constant_linear_velocity", "Carries things along", "vec"]],
	"RigidBody3D":
	(
		[["mass", "Weight (kg)", "num", [.1, .01]]]
		+ HARD
		+ [
			["gravity_scale", "Gravity", "slide", [0, 3, .05]],
			["linear_damp", "Slows down", "slide", [0, 10, .1]],
			["lock_rotation", "Never tips over", "switch"],
			["freeze", "Frozen", "switch"],
			["continuous_cd", "Very fast (won't pass through walls)", "switch"]
		]
	),
	"RigidBody2D":
	(
		[["mass", "Weight (kg)", "num", [.1, .01]]]
		+ HARD
		+ [
			["gravity_scale", "Gravity", "slide", [0, 3, .05]],
			["linear_damp", "Slows down", "slide", [0, 10, .1]],
			["lock_rotation", "Never tips over", "switch"],
			["freeze", "Frozen", "switch"],
			[
				"continuous_cd",
				"Very fast (won't pass through walls)",
				"choice",
				[["No", 0], ["Yes", 2]]
			]
		]
	),
	"CharacterBody3D":
	WALK + [["floor_snap_length", "Sticks to the ground", "slide", [0, 1, .01], "motion_mode=0"]],
	"CharacterBody2D":
	WALK + [["floor_snap_length", "Sticks to the ground", "slide", [0, 32, .5], "motion_mode=0"]],
	"VehicleBody3D":
	[
		["engine_force", "Engine", "slide", [-500, 500, 5]],
		["brake", "Brake", "slide", [0, 50, .5]],
		["steering", "Steering (°)", "slide", [-60, 60, 1, "deg"]]
	],
	"VehicleWheel3D":
	[
		["use_as_traction", "The engine turns it", "switch"],
		["use_as_steering", "It steers", "switch"],
		["wheel_radius", "Radius", "num", [.05, .01]],
		["wheel_friction_slip", "Grip", "slide", [0, 20, .1]],
		["suspension_stiffness", "Spring stiffness", "slide", [0, 200, 1]],
		["suspension_travel", "Spring travel", "slide", [0, 2, .01]]
	],
	"Area3D":
	(
		[["monitoring", "Notices others", "switch"], ["monitorable", "Others notice it", "switch"]]
		+ PULL
		+ [
			["gravity", "Pulls", "slide", [-30, 30, .1], "gravity_space_override!=0"],
			["gravity_point", "Pulls to the middle", "switch", null, "gravity_space_override!=0"]
		]
	),
	"Area2D":
	(
		[["monitoring", "Notices others", "switch"], ["monitorable", "Others notice it", "switch"]]
		+ PULL
		+ [
			["gravity", "Pulls", "slide", [-3000, 3000, 10], "gravity_space_override!=0"],
			["gravity_point", "Pulls to the middle", "switch", null, "gravity_space_override!=0"]
		]
	),
	"CollisionShape3D":
	[["shape", "Shape", "res", "shape3"], ["disabled", "Solid", "switch", "not"]],
	"CollisionShape2D":
	[
		["shape", "Shape", "res", "shape2"],
		["disabled", "Solid", "switch", "not"],
		["one_way_collision", "Jump up through it", "switch"]
	],
	"CollisionPolygon3D":
	[["depth", "Depth", "num", [.1, .01]], ["disabled", "Solid", "switch", "not"]],
	"CollisionPolygon2D":
	[["disabled", "Solid", "switch", "not"], ["one_way_collision", "Jump up through it", "switch"]],
	"RayCast3D": RAY,
	"RayCast2D": RAY,
	"ShapeCast3D": [["shape", "Shape", "res", "shape3"]] + RAY,
	"ShapeCast2D": [["shape", "Shape", "res", "shape2"]] + RAY,
	"Joint3D":
	JOIN + [["exclude_nodes_from_collision", "They bump into each other", "switch", "not"]],
	"Joint2D": JOIN + [["disable_collision", "They bump into each other", "switch", "not"]],
	"HingeJoint3D":
	[
		["angular_limit/enable", "Stops at an angle", "switch"],
		["angular_limit/lower", "From (°)", "slide", [-180, 180, 1, "deg"], "angular_limit/enable"],
		["angular_limit/upper", "To (°)", "slide", [-180, 180, 1, "deg"], "angular_limit/enable"],
		["motor/enable", "Motor", "switch"],
		[
			"motor/target_velocity",
			"Motor speed (° a second)",
			"slide",
			[-720, 720, 5, "deg"],
			"motor/enable"
		],
		["motor/max_impulse", "Motor strength", "num", [.1, .01], "motor/enable"]
	],
	"SliderJoint3D":
	[
		["linear_limit/lower_distance", "Slides from", "num", [.1]],
		["linear_limit/upper_distance", "Slides to", "num", [.1]]
	],
	"ConeTwistJoint3D":
	[
		["swing_span", "Swings (°)", "slide", [0, 180, 1, "deg"]],
		["twist_span", "Twists (°)", "slide", [0, 180, 1, "deg"]]
	],
	"PinJoint3D": [["params/damping", "Slows down", "slide", [.01, 8, .01]]],
	"PinJoint2D":
	[
		["softness", "Stretchy", "slide", [0, 16, .1]],
		["motor_enabled", "Motor", "switch"],
		[
			"motor_target_velocity",
			"Motor speed (° a second)",
			"slide",
			[-720, 720, 5, "deg"],
			"motor_enabled"
		]
	],
	"GrooveJoint2D":
	[["length", "Length", "num", [1, 1]], ["initial_offset", "Starts at", "num", [1, 1]]],
	"DampedSpringJoint2D":
	[
		["length", "Length", "num", [1, 1]],
		["rest_length", "Length at rest", "num", [1, 0]],
		["stiffness", "Stiffness", "slide", [.1, 64, .1]],
		["damping", "Slows down", "slide", [.01, 16, .01]]
	],
	"NavigationAgent3D":
	[
		["target_desired_distance", "Stops this close", "num", [.1, .1]],
		["max_speed", "Top speed", "num", [.5, .1]],
		["avoidance_enabled", "Avoids others", "switch"],
		["radius", "Its size", "num", [.1, .1], "avoidance_enabled"]
	],
	"NavigationAgent2D":
	[
		["target_desired_distance", "Stops this close", "num", [1, 1]],
		["max_speed", "Top speed", "num", [10, 1]],
		["avoidance_enabled", "Avoids others", "switch"],
		["radius", "Its size", "num", [1, 1], "avoidance_enabled"]
	],
	"NavigationRegion3D":
	[
		["", "Find where to walk", "do", "bake"],
		["enabled", "On", "switch"],
		["navigation_mesh:agent_radius", "Space from walls", "num", [.25, 0]],
		["navigation_mesh:agent_max_slope", "Steepest slope (°)", "slide", [0, 80, 1]]
	],
	"NavigationRegion2D": [["enabled", "On", "switch"]],
	"NavigationObstacle3D":
	[
		["radius", "Radius", "num", [.1, 0]],
		["height", "Height", "num", [.1, 0]],
		["avoidance_enabled", "Walkers go around it", "switch"]
	],
	"NavigationObstacle2D":
	[["radius", "Radius", "num", [1, 0]], ["avoidance_enabled", "Walkers go around it", "switch"]],
	"NavigationLink3D":
	[
		["start_position", "From", "vec"],
		["end_position", "To", "vec"],
		["bidirectional", "Works both ways", "switch"]
	],
	"NavigationLink2D":
	[
		["start_position", "From", "vec"],
		["end_position", "To", "vec"],
		["bidirectional", "Works both ways", "switch"]
	],
	# 2D
	"Sprite2D":
	[
		["texture", "Picture", "need", "Picture"],
		["flip_h", "Flip sideways", "switch"],
		["flip_v", "Flip upside down", "switch"],
		["hframes", "Picture columns", "num", [1, 1]],
		["vframes", "Picture rows", "num", [1, 1]],
		["frame", "Which one", "num", [1, 0]],
		["texture_filter", "Pixels", "choice", FLAT]
	],
	"AnimatedSprite2D":
	(
		ANIM
		+ [
			["flip_h", "Flip sideways", "switch"],
			["flip_v", "Flip upside down", "switch"],
			["texture_filter", "Pixels", "choice", FLAT]
		]
	),
	"Camera2D":
	[
		["zoom", "Zoom", "slide", [.1, 5, .05, "all"]],
		["enabled", "Use this camera", "switch"],
		["position_smoothing_enabled", "Follow smoothly", "switch"],
		[
			"position_smoothing_speed",
			"Follow speed",
			"slide",
			[.5, 20, .5],
			"position_smoothing_enabled"
		],
		["limit_enabled", "Stop at the edges", "switch"],
		["limit_left", "Left edge", "num", [10], "limit_enabled"],
		["limit_right", "Right edge", "num", [10], "limit_enabled"],
		["limit_top", "Top edge", "num", [10], "limit_enabled"],
		["limit_bottom", "Bottom edge", "num", [10], "limit_enabled"]
	],
	"Light2D":
	[
		["energy", "Brightness", "slide", [0, 8, .1]],
		["enabled", "On", "switch"],
		["shadow_enabled", "Shadows", "switch"]
	],
	"PointLight2D":
	[
		["texture_scale", "Reach", "slide", [.1, 20, .1]],
		["texture", "Shape of the light", "file", "Picture"]
	],
	"DirectionalLight2D": [["max_distance", "Shadows up to", "num", [50, 0]]],
	"Line2D":
	[
		["width", "Width", "num", [1, 0]],
		["closed", "Joins up at the end", "switch"],
		["joint_mode", "Corners", "choice", [["Sharp", 0], ["Cut", 1], ["Round", 2]]],
		["width_curve", "Thickness along it", "res", "curve"],
		["gradient", "Colors along it", "res", "gradient"],
		["texture", "Picture", "file", "Picture"]
	],
	"Polygon2D": [["texture", "Picture", "file", "Picture"]],
	"PathFollow2D":
	[
		["progress_ratio", "How far along", "slide", PCT],
		["loop", "Goes round again", "switch"],
		["rotates", "Turns with the path", "switch"],
		["h_offset", "Farther along", "num", [1]],
		["v_offset", "Beside it", "num", [1]]
	],
	"Parallax2D":
	[
		["scroll_scale", "Moves with the camera", "slide", [0, 2, .01, "all"]],
		["autoscroll", "Moves by itself", "vec"],
		["repeat_size", "Repeats every", "vec", [["Across", "Down"], 1, 0]],
		["repeat_times", "Copies", "num", [1, 1]]
	],
	"ParallaxLayer":
	[
		["motion_scale", "Moves with the camera", "slide", [0, 2, .01, "all"]],
		["motion_mirroring", "Repeats every", "vec", [["Across", "Down"], 1, 0]]
	],
	"RemoteTransform2D":
	[
		["remote_path", "Object to move", "node"],
		["update_position", "Copy place", "switch"],
		["update_rotation", "Copy turn", "switch"],
		["update_scale", "Copy size", "switch"]
	],
	"TileMapLayer":
	[
		["enabled", "On", "switch"],
		["collision_enabled", "Solid", "switch"],
		["texture_filter", "Pixels", "choice", FLAT]
	],
	"TouchScreenButton":
	[
		["texture_normal", "Picture", "need", "Picture"],
		["texture_pressed", "Picture while held", "file", "Picture"],
		["action", "Presses", "choice", "actions"],
		["visibility_mode", "Shown", "choice", [["Always", 0], ["On touch screens", 1]]]
	],
	"MeshInstance2D": [["texture", "Picture", "file", "Picture"]],
	"MultiMeshInstance2D": [["texture", "Picture", "file", "Picture"]],
	"CanvasLayer":
	[
		["layer", "In front (higher is nearer)", "num", [1]],
		["visible", "Show it", "switch"],
		["follow_viewport_enabled", "Moves with the level", "switch"]
	],
	# UI
	"Label":
	[
		["text", "Text", "long"],
		TEXTSIZE,
		["horizontal_alignment", "Text sits", "choice", SIDES],
		["vertical_alignment", "Up or down", "choice", [["Top", 0], ["Middle", 1], ["Bottom", 2]]],
		["autowrap_mode", "Long text", "choice", [["One line", 0], ["Wraps", 3]]],
		FONT,
		["uppercase", "ALL CAPITALS", "switch"],
		["theme_override_constants/outline_size", "Outline", "slide", [0, 40, 1]],
		[
			"theme_override_colors/font_outline_color",
			"Outline color",
			"color",
			null,
			"theme_override_constants/outline_size"
		]
	],
	"RichTextLabel":
	[
		["text", "Text", "long"],
		["bbcode_enabled", "Use [b]tags[/b]", "switch"],
		["theme_override_font_sizes/normal_font_size", "Text size", "num", [1, 6]],
		["horizontal_alignment", "Text sits", "choice", SIDES],
		["fit_content", "Grows with the text", "switch"],
		["theme_override_fonts/normal_font", "Font", "file", "Font"]
	],
	"Button":
	[
		["text", "Text", "text"],
		TEXTSIZE,
		["icon", "Picture", "file", "Picture"],
		["expand_icon", "Picture fits the button", "switch", null, "icon"],
		ALIGN,
		["flat", "No background", "switch"],
		FONT,
		["theme_override_colors/font_color", "Text color", "color"]
	],
	"BaseButton":
	[["disabled", "Can be tapped", "switch", "not"], ["toggle_mode", "Stays pressed", "switch"]],
	"LinkButton": [["text", "Text", "text"], ["uri", "Web address", "text"], TEXTSIZE],
	"OptionButton": [["", "Choices, one on each line", "items", "popup/item_%d/text"]],
	"MenuButton": [["", "Choices, one on each line", "items", "popup/item_%d/text"]],
	"TextureButton":
	[
		["texture_normal", "Picture", "need", "Picture"],
		["texture_pressed", "Picture while held", "file", "Picture"],
		[
			"stretch_mode",
			"Picture",
			"choice",
			[["Stretch", 0], ["Fit inside", 5], ["Fill and crop", 6]]
		],
		["flip_h", "Flip sideways", "switch"]
	],
	"TextureRect":
	[
		["texture", "Picture", "need", "Picture"],
		[
			"stretch_mode",
			"Fits by",
			"choice",
			[["Stretching", 0], ["Fit inside", 5], ["Fill and crop", 6], ["Repeating", 1]]
		],
		["flip_h", "Flip sideways", "switch"],
		["flip_v", "Flip upside down", "switch"],
		["texture_filter", "Pixels", "choice", FLAT]
	],
	"NinePatchRect":
	[
		["texture", "Picture", "need", "Picture"],
		["patch_margin_left", "Left edge", "num", GAP],
		["patch_margin_right", "Right edge", "num", GAP],
		["patch_margin_top", "Top edge", "num", GAP],
		["patch_margin_bottom", "Bottom edge", "num", GAP]
	],
	"Panel": BACK,
	"PanelContainer": BACK,
	"ColorPickerButton": [["edit_alpha", "Can be see-through", "switch"]],
	"LineEdit":
	[
		["placeholder_text", "Hint while empty", "text"],
		["text", "Text", "text"],
		TEXTSIZE,
		["alignment", "Text sits", "choice", SIDES],
		["max_length", "Most letters (0 is any)", "num", [1, 0]],
		["secret", "Hide the letters", "switch"],
		["clear_button_enabled", "Has a clear button", "switch"],
		["editable", "Can be changed", "switch"]
	],
	"TextEdit":
	[
		["placeholder_text", "Hint while empty", "text"],
		["text", "Text", "long"],
		TEXTSIZE,
		["wrap_mode", "Long lines", "choice", [["Run on", 0], ["Wrap", 1]]],
		["editable", "Can be changed", "switch"]
	],
	"Range":
	[
		["value", "Now", "num", [1]],
		["min_value", "Smallest", "num", [1]],
		["max_value", "Largest", "num", [1]],
		["step", "Goes in steps of", "num", [.1, 0]]
	],
	"ProgressBar":
	[
		["show_percentage", "Show the number", "switch"],
		["fill_mode", "Fills", "choice", [["Right", 0], ["Left", 1], ["Down", 2], ["Up", 3]]]
	],
	"Slider": [["editable", "Can be moved", "switch"], ["tick_count", "Marks", "num", [1, 0]]],
	"SpinBox":
	[
		["prefix", "Before the number", "text"],
		["suffix", "After the number", "text"],
		["editable", "Can be changed", "switch"]
	],
	"TextureProgressBar":
	[
		["texture_under", "Picture behind", "file", "Picture"],
		["texture_progress", "Picture that fills", "file", "Picture"],
		["texture_over", "Picture in front", "file", "Picture"],
		[
			"fill_mode",
			"Fills",
			"choice",
			[
				["Right", 0],
				["Left", 1],
				["Down", 2],
				["Up", 3],
				["Round", 4],
				["Round, backward", 5]
			]
		],
		["tint_progress", "Color", "color"]
	],
	"ItemList":
	[
		["", "Items, one on each line", "items", "item_%d/text"],
		["select_mode", "Pick", "choice", [["One", 0], ["Several", 1]]],
		["max_columns", "Columns", "num", [1, 0]]
	],
	"TabBar":
	[
		["", "Tabs, one on each line", "items", "tab_%d/title"],
		["current_tab", "Open tab", "num", [1, 0]]
	],
	"PopupMenu": [["", "Choices, one on each line", "items", "item_%d/text"]],
	"BoxContainer":
	[
		["theme_override_constants/separation", "Gap", "num", GAP],
		["alignment", "Things sit at the", "choice", LINEUP]
	],
	"GridContainer":
	[
		["columns", "Columns", "slide", [1, 12, 1]],
		["theme_override_constants/h_separation", "Gap across", "num", GAP],
		["theme_override_constants/v_separation", "Gap down", "num", GAP]
	],
	"FlowContainer":
	[
		["alignment", "Things sit at the", "choice", LINEUP],
		["theme_override_constants/h_separation", "Gap across", "num", GAP],
		["theme_override_constants/v_separation", "Gap down", "num", GAP]
	],
	"MarginContainer":
	[
		["theme_override_constants/margin_left", "Left", "num", GAP],
		["theme_override_constants/margin_right", "Right", "num", GAP],
		["theme_override_constants/margin_top", "Top", "num", GAP],
		["theme_override_constants/margin_bottom", "Bottom", "num", GAP]
	],
	"ScrollContainer":
	[
		[
			"vertical_scroll_mode",
			"Scrolls up and down",
			"choice",
			[["No", 0], ["Yes", 1], ["Hidden bar", 3]]
		],
		[
			"horizontal_scroll_mode",
			"Scrolls sideways",
			"choice",
			[["No", 0], ["Yes", 1], ["Hidden bar", 3]]
		]
	],
	"TabContainer":
	[
		["current_tab", "Open tab", "num", [1, 0]],
		["tab_alignment", "Tabs sit", "choice", SIDES],
		["tabs_position", "Tabs are at the", "choice", [["Top", 0], ["Bottom", 1]]]
	],
	"AspectRatioContainer":
	[
		["ratio", "Wide for each tall", "num", [.05, .05]],
		[
			"stretch_mode",
			"Fits by",
			"choice",
			[["Width", 0], ["Height", 1], ["Fit inside", 2], ["Cover", 3]]
		]
	],
	"SplitContainer":
	[
		["theme_override_constants/separation", "Gap", "num", GAP],
		["dragging_enabled", "The line can be dragged", "switch"],
		["collapsed", "Closed", "switch"]
	],
	"FoldableContainer": [["title", "Title", "text"], ["folded", "Folded shut", "switch"]],
	"SubViewportContainer": [["stretch", "The view fills it", "switch"]],
	"VirtualJoystick":
	[
		["joystick_mode", "Stays", "choice", [["In place", 0], ["At touch", 1], ["Follows", 2]]],
		["joystick_size", "Size", "slide", [40, 400, 5]],
		["tip_size", "Handle size", "slide", [10, 200, 5]],
		["deadzone_ratio", "Ignores tiny moves", "slide", PCT],
		["action_left", "Left presses", "choice", "actions"],
		["action_right", "Right presses", "choice", "actions"],
		["action_up", "Up presses", "choice", "actions"],
		["action_down", "Down presses", "choice", "actions"]
	],
	"VideoStreamPlayer":
	[
		["stream", "Video (.ogv)", "res", "VideoStream"],
		["autoplay", "Play on start", "switch"],
		["loop", "Repeat", "switch"],
		["volume_db", "Volume", "slide", [0, 200, 1, "db"]],
		["expand", "Fits its box", "switch"]
	],
	"SubViewport":
	[
		["size", "Size in dots", "vec", [["Wide", "Tall"], 1, 2]],
		["transparent_bg", "See-through background", "switch"],
		["own_world_3d", "A 3D world of its own", "switch"],
		[
			"render_target_update_mode",
			"Updates",
			"choice",
			[["Once", 1], ["When seen", 2], ["Always", 4]]
		]
	],
	"Window": [["title", "Title", "text"], ["size", "Size", "vec", [["Wide", "Tall"], 1, 100]]],
	"AcceptDialog": [["dialog_text", "Message", "long"], ["ok_button_text", "Yes button", "text"]],
	"ConfirmationDialog": [["cancel_button_text", "No button", "text"]],
	# Sound and the rest
	"AudioStreamPlayer": SOUND + SOUND2,
	"AudioStreamPlayer2D": SOUND + HEAR + SOUND2,
	"AudioStreamPlayer3D":
	SOUND + HEAR + [["unit_size", "Loud within", "slide", [.1, 100, .1]]] + SOUND2,
	"Timer":
	[
		["wait_time", "Seconds", "num", [.1, .01]],
		["one_shot", "Repeats", "switch", "not"],
		["autostart", "Starts by itself", "switch"]
	],
	"AnimationPlayer": ANIM,
	"AnimationTree": [["anim_player", "Animations from", "node"], ["active", "On", "switch"]],
	"HTTPRequest": [["timeout", "Give up after (seconds)", "num", [1, 0]]],
	"BoneAttachment3D": [["bone_name", "Bone", "text"]]
}

# Writing the first also writes the others, times a number.
const PAIRS := {
	"initial_velocity_min": {"initial_velocity_max": 1.5},
	"scale_min": {"scale_max": 1.5},
	"scale_amount_min": {"scale_amount_max": 1.5},
	"corner_radius_top_left":
	{"corner_radius_top_right": 1, "corner_radius_bottom_left": 1, "corner_radius_bottom_right": 1},
	"border_width_left": {"border_width_top": 1, "border_width_right": 1, "border_width_bottom": 1}
}
# made when first needed
const FRESH := {
	"physics_material_override": "PhysicsMaterial",
	MAT: "StandardMaterial3D",
	"material": "StandardMaterial3D",
	"theme_override_styles/panel": "StyleBoxFlat"
}


# ---- Reading and writing ----
static func head(n: Object, k: String) -> Variant:
	if k.begins_with("theme_override_") and (n is Control or n is Window):
		var t := k.get_slice("/", 0).trim_prefix("theme_override_")
		var name := k.get_slice("/", 1)
		match t:
			"constants":
				return n.get_theme_constant(name)
			"font_sizes":
				return n.get_theme_font_size(name)
			"colors":
				return n.get_theme_color(name)
	var v: Variant = n.get(k)
	if v == null and k == MAT and n is MeshInstance3D and n.mesh and n.mesh.get_surface_count():
		v = n.get_active_material(0)
	return v


static func new_for(n: Object, k: String) -> Resource:
	if not FRESH.has(k) or (k == "material" and not n is CSGShape3D) or (k == MAT and not k in n):
		return null
	# start from what is showing now
	if k == "theme_override_styles/panel":
		var s: StyleBox = n.get_theme_stylebox("panel")
		if s is StyleBoxFlat:
			return s
	return ClassDB.instantiate(FRESH[k])


static func part(path: String) -> String:
	var e := path.right(2)
	return e[1] if e in [".x", ".y", ".z", ".a"] else ""


static func has(n: Object, path: String) -> bool:
	if part(path) != "":
		path = path.left(-2)
	var o: Object = n
	var steps := path.split(":")
	for i in steps.size():
		if not steps[i] in o and not steps[i].begins_with("theme_override_"):
			return false
		if i == steps.size() - 1:
			return true
		var v: Variant = head(o, steps[i])
		if v == null:
			v = new_for(o, steps[i])
		if not v is Object:
			return false
		o = v
	return false


static func read(n: Object, path: String) -> Variant:
	var p := part(path)
	var o: Object = n
	if p != "":
		path = path.left(-2)
	var v: Variant = null
	for s in path.split(":"):
		if not o:
			return null
		v = head(o, s)
		if v == null:
			v = new_for(o, s) if ":" in path else null
		o = v if v is Object else null
	return v[p] if p != "" and v != null else v


# The properties of the node itself that change when these paths change. Resources inside it are copied, never changed in place.
static func write(n: Object, vals: Dictionary) -> Dictionary:
	var out := {}
	for path in vals:
		put(n, out, path, vals[path])
		var last: String = path.get_slice(":", path.count(":"))
		var from: String = path.trim_suffix(last)
		for k in PAIRS.get(last, {}):
			put(n, out, from + k, vals[path] * PAIRS[last][k])
	return out


static func put(n: Object, out: Dictionary, path: String, v: Variant) -> void:
	var p := part(path)
	if p != "":
		path = path.left(-2)
	var k := path.get_slice(":", 0)
	var now: Variant = out[k] if out.has(k) else head(n, k)
	if ":" in path:
		out[k] = inside(now if now else new_for(n, k), path.trim_prefix(k + ":"), v, p)
	else:
		out[k] = fit(now, v, p, n, k)


static func inside(r: Resource, path: String, v: Variant, p: String) -> Resource:
	if r == null:
		return null
	var c: Resource = r.duplicate()
	var k := path.get_slice(":", 0)
	c.set(
		k,
		(
			inside(r.get(k), path.trim_prefix(k + ":"), v, p)
			if ":" in path
			else fit(r.get(k), v, p, r, k)
		)
	)
	if c is BaseMaterial3D and k == "albedo_color":
		c.transparency = (
			maxi(c.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA)
			if c.albedo_color.a < 1
			else BaseMaterial3D.TRANSPARENCY_DISABLED if r.albedo_color.a < 1 else c.transparency
		)
	return c


# keep the type the property has
static func fit(now: Variant, v: Variant, p: String, _o: Object, _k: String) -> Variant:
	if p != "":
		now[p] = v
		return now
	if now == null or v == null or typeof(now) == typeof(v) or now is Object or v is Object:
		return v
	return roundi(v) if now is int and v is float else type_convert(v, typeof(now))


# ---- What is shown is not always what is stored ----
static func unit(r: Array) -> Variant:
	if r[3] is Array and r[2] in ["num", "slide", "vec"] and r[3].size() > 3:
		return r[3][3]
	return r[3] if r[2] == "switch" and r[3] is String else null


static func to_view(v: Variant, u: Variant) -> Variant:
	if u is int or u is float:
		return v * u
	match u:
		"deg":
			return rad_to_deg(v) if not v is Vector3 else v * 180 / PI
		"inv":
			return (1 - v) * 100
		"db":
			return db_to_linear(v) * 100
		"neg":
			return -v
		"all":
			return v.x
		"not":
			return not v
	return v


static func to_node(v: Variant, u: Variant, now: Variant) -> Variant:
	if u is int or u is float:
		return v / float(u)
	match u:
		"deg":
			return deg_to_rad(v) if not v is Vector3 else v * PI / 180
		"inv":
			return 1 - v / 100.0
		"db":
			return linear_to_db(maxf(v, .01) / 100.0)
		"neg":
			return -v
		"all":
			return Vector3(v, v, v) if now is Vector3 else Vector2(v, v)
		"not":
			return not v
	return v


static func shown(n: Node, r: Array) -> Variant:
	if r[2] == "items":
		return "\n".join(range(count(n, r[3])).map(func(i): return n.get(r[3] % i)))
	var v: Variant = read(n, r[0])
	if v == null:
		return null
	# some bits of a number
	if r[2] in ["choice", "switch"] and r[3] is Dictionary:
		return bool(int(v) & r[3].bit) if r[3].has("bit") else int(v) & r[3].mask
	return to_view(v, unit(r))


# the value a widget shows, back to {path: value}
static func stored(n: Node, r: Array, v: Variant) -> Dictionary:
	var now: Variant = read(n, r[0])
	if r[2] in ["choice", "switch"] and r[3] is Dictionary:
		var bits: int = r[3].get("bit", r[3].get("mask", 0))
		return {
			r[0]:
			(
				(int(now) & ~bits)
				| (bits if r[3].has("bit") and v else 0 if r[3].has("bit") else int(v))
			)
		}
	return {r[0]: to_node(v, unit(r), now)}


static func count(n: Node, key: String) -> int:
	return n.tab_count if key.begins_with("tab") else n.item_count


static func empty(v: Variant) -> bool:
	return v == null or preload("res://addons/gopad/scene/node_presets.gd").is_blank(v)


# ---- The page for a node: [title, rows] in order, then what waits under More ----
static func good(n: Node, r: Array) -> bool:
	if r[0] != "" and not has(n, r[0]):
		return false
	if not r[4] is String:
		return true
	var c: String = r[4]
	var no := "!=" in c
	var at := c.get_slice("!=" if no else "=", 0)
	var v: Variant = read(n, at)
	if "=" in c:
		return (v != null and int(v) == int(c.get_slice("=", 1))) != no
	return v != null and (v is Object or bool(v))


# fill in what a short row leaves out
static func whole(r: Array) -> Array:
	var out := r.duplicate()
	while out.size() < 5:
		out.append(null)
	return out


static func page(n: Node) -> Dictionary:
	var main := []
	var late := []
	var need := []
	var used := {}
	var chain := []
	var c := n.get_class()
	while c != "" and c != "Object":
		chain.append(c)
		c = ClassDB.get_parent_class(c)
	for k in chain:
		var rows := []
		for r in ROWS.get(k, []):
			r = whole(r)
			if r[0] != "" and used.has(r[0]):
				continue
			if r[0] != "":
				used[r[0]] = true
			if not good(n, r):
				continue
			if r[2] == "need" and empty(read(n, r[0])):
				need.append(r)
			else:
				rows.append(r)
		if rows:
			(late if k in LATE else main).append(
				[TITLE.get(k, words(k.trim_suffix("2D").trim_suffix("3D"))), rows]
			)
	# Everything else the node has
	var own := {}
	var at := ""
	var vars := []
	for p in n.get_property_list():
		if p.usage & PROPERTY_USAGE_CATEGORY:
			at = p.name
			continue
		if not p.usage & PROPERTY_USAGE_EDITOR or p.usage & PROPERTY_USAGE_READ_ONLY:
			continue
		# the editor only says which script they are under
		var mine: bool = (
			p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE or at != "" and not ClassDB.class_exists(at)
		)
		if p.name.begins_with("metadata/") or p.name == "script":
			continue
		if not mine and (at in BASE or not at in chain or used.has(p.name) or p.name in SKIP):
			continue
		var r := auto(p)
		if r.is_empty():
			continue
		if mine:
			vars.append(r)
		else:
			own.get_or_add(at, []).append(r)
	for k in own:
		var rows: Array = own[k]
		if k == chain[0] and not ROWS.has(k) and main.is_empty():
			main.push_front([words(k.trim_suffix("2D").trim_suffix("3D")), rows.slice(0, 8)])
			rows = rows.slice(8)
		if rows:
			late.push_front(
				["More " + words(k.trim_suffix("2D").trim_suffix("3D")).to_lower(), rows]
			)
	return {"need": need, "main": main, "vars": vars, "late": late}


# change by themselves, or only confuse
const SKIP := [
	"playing",
	"stream_paused",
	"paused",
	"caret_column",
	"scroll_horizontal",
	"scroll_vertical",
	"scroll_offset",
	"sleeping",
	"custom_integrator",
	"current_animation",
	"structured_text_bidi_override",
	"text_direction",
	"frame_coords",
	"seed",
	"use_fixed_seed",
	"item_count",
	"tab_count",
	"setting_count",
	"secret_character",
	"ellipsis_char",
	"progress",
	"one_way_collision_direction"
]
const SAY := {
	"Hframes": "Columns",
	"Vframes": "Rows",
	"Bbcode": "Tags",
	"Db": "(dB)",
	"Fps": "a second",
	"Uv": "picture",
	"Lod": "detail",
	"Gi": "bounced light",
	"Aabb": "box",
	"Ccd": "fast",
	"Max": "Most",
	"Min": "Least"
}


# "light_volumetric_fog_energy" -> "Light volumetric fog energy"
static func words(s: String) -> String:
	var out := s.replace("/", " ").capitalize()
	for k in SAY:
		out = (" " + out + " ").replace(" " + k + " ", " " + SAY[k] + " ").strip_edges()
	return out.left(1).to_upper() + out.substr(1).to_lower() if out != "" else s


# A row for any property, from what Godot says about it. Empty if a finger can't do much with it.
static func auto(p: Dictionary) -> Array:
	var hint: String = p.hint_string
	var kind := ""
	var opt: Variant = null
	match p.type:
		TYPE_BOOL:
			kind = "switch"
		TYPE_INT, TYPE_FLOAT:
			var whole_n: bool = p.type == TYPE_INT
			kind = "num"
			opt = [1.0 if whole_n else .1]
			match p.hint:
				PROPERTY_HINT_RANGE:
					var b := hint.split(",")
					var u: Variant = "deg" if "radians_as_degrees" in hint else null
					var low := b[0].to_float()
					var high := b[1].to_float() if b.size() > 1 else low
					var step := (
						b[2].to_float()
						if b.size() > 2 and b[2].is_valid_float()
						else 1.0 if whole_n else .01
					)
					if whole_n:
						step = maxf(step, 1)
					elif not u:
						step = maxf(step, .001)
					var open := "or_greater" in hint
					var under := "or_less" in hint
					if u:
						step = 1
					if (
						not open
						and not under
						and (high - low) / step <= 2000
						and high - low <= 1000
					):
						kind = "slide"
						opt = [low, high, step, u]
					else:
						opt = [
							step if step >= .01 or high <= 1 else .1,
							null if under else low,
							null if open else high,
							u
						]
				PROPERTY_HINT_ENUM:
					kind = "choice"
					opt = parse(hint)
				PROPERTY_HINT_FLAGS:
					kind = "flags"
					opt = parse(hint, true)
				PROPERTY_HINT_LAYERS_2D_PHYSICS, PROPERTY_HINT_LAYERS_3D_PHYSICS, PROPERTY_HINT_LAYERS_2D_RENDER, PROPERTY_HINT_LAYERS_3D_RENDER, PROPERTY_HINT_LAYERS_2D_NAVIGATION, PROPERTY_HINT_LAYERS_3D_NAVIGATION, PROPERTY_HINT_LAYERS_AVOIDANCE:
					kind = "layers"
				PROPERTY_HINT_EXP_EASING:
					kind = "slide"
					opt = [0, 8, .05]
		TYPE_STRING, TYPE_STRING_NAME:
			kind = "long" if p.hint == PROPERTY_HINT_MULTILINE_TEXT else "text"
			if p.hint == PROPERTY_HINT_ENUM:
				kind = "choice"
				opt = Array(hint.split(",")).map(func(x): return [x if x != "" else "None", x])
			elif p.hint == PROPERTY_HINT_INPUT_NAME:
				kind = "choice"
				opt = "actions"
			elif p.name == "bus" or p.name.ends_with("bus_name"):
				kind = "choice"
				opt = "buses"
			elif p.name == "language":
				return []
		TYPE_COLOR:
			kind = "color"
		TYPE_VECTOR2, TYPE_VECTOR2I, TYPE_VECTOR3, TYPE_VECTOR3I, TYPE_VECTOR4, TYPE_RECT2, TYPE_RECT2I, TYPE_AABB:
			kind = "vec"
			opt = [
				null,
				(
					1
					if (
						p.type in [TYPE_VECTOR2I, TYPE_VECTOR3I, TYPE_RECT2, TYPE_RECT2I]
						or "px" in hint
					)
					else .1
				),
				null,
				"deg" if "radians_as_degrees" in hint else null
			]
		TYPE_NODE_PATH:
			kind = "node"
			opt = hint if p.hint == PROPERTY_HINT_NODE_PATH_VALID_TYPES else ""
		TYPE_PACKED_STRING_ARRAY:
			kind = "lines"
		TYPE_OBJECT:
			if p.hint == PROPERTY_HINT_NODE_TYPE:
				kind = "node"
				opt = hint
			elif p.hint == PROPERTY_HINT_RESOURCE_TYPE:
				kind = "res"
				opt = hint
				var first := hint.get_slice(",", 0)
				var is_a := func(base): return first == base or ClassDB.is_parent_class(first, base)
				if hint in ["Texture", "Image"] or is_a.call("Texture2D"):
					kind = "file"
					opt = "Picture"
				elif is_a.call("AudioStream"):
					kind = "file"
					opt = "Sound"
				elif is_a.call("Font"):
					kind = "file"
					opt = "Font"
				elif is_a.call("PackedScene"):
					kind = "file"
					opt = "Scene"
				elif is_a.call("Mesh"):
					opt = "mesh"
				elif first in ["BaseMaterial3D", "StandardMaterial3D", "Material"]:
					opt = "material"
				else:
					var m := {
						"Environment": "environment",
						"Curve": "curve",
						"Gradient": "gradient",
						"PhysicsMaterial": "physics",
						"Shape3D": "shape3",
						"Shape2D": "shape2"
					}
					for k in m:
						if first == k:
							opt = m[k]
	if kind == "":
		return []
	return [p.name, words(p.name), kind, opt, null]


# "Off,On:3" -> [["Off", 0], ["On", 3]]
static func parse(hint: String, bits := false) -> Array:
	var out := []
	var i := 0
	for x in hint.split(","):
		if ":" in x:
			i = x.get_slice(":", x.count(":")).to_int()
			out.append([x.left(x.rfind(":")), i])
		else:
			out.append([x, 1 << i if bits else i])
		i += 1
	return out


# Lists that depend on the project or the node.
static func choices(n: Node, opt: Variant) -> Array:
	if opt is Array:
		return opt
	if opt is Dictionary:
		return opt.list
	match opt:
		"buses":
			var convert := func(i):
				return [AudioServer.get_bus_name(i), AudioServer.get_bus_name(i)]
			return range(AudioServer.bus_count).map(convert)
		"animations":
			var names: Array = []
			if n is AnimationPlayer:
				names = Array(n.get_animation_list()).filter(func(a): return a != "RESET")
			elif n.sprite_frames:
				names = Array(n.sprite_frames.get_animation_names())
			var convert_2 := func(a): return [String(a).capitalize(), String(a)]
			return [["No", ""]] + names.map(convert_2)
		"actions":
			var own := []
			for p in ProjectSettings.get_property_list():
				if p.name.begins_with("input/") and not p.name.begins_with("input/ui_"):
					own.append(p.name.trim_prefix("input/"))
			var convert_3 := func(a):
				return [
					words(a.trim_prefix("ui_")) + (" (built in)" if a.begins_with("ui_") else ""), a
				]
			return (
				[["None", ""]]
				+ (own + ["ui_left", "ui_right", "ui_up", "ui_down", "ui_accept", "ui_cancel"]).map(
					convert_3
				)
			)
	return []
