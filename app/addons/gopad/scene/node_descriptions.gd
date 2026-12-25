@tool
extends RefCounted
## A plain-language description of every node type, grouped for browsing: [class, description,
## search terms].

## Godot keeps these only for old projects.
const OLD := ["TileMap", "ParallaxBackground", "ParallaxLayer", "SkeletonIK3D"]
const HIDDEN := ["MissingNode"]
const COMMON := {
	"3D":
	[
		"Node3D",
		"MeshInstance3D",
		"StaticBody3D",
		"RigidBody3D",
		"CharacterBody3D",
		"Area3D",
		"CollisionShape3D",
		"Camera3D",
		"OmniLight3D",
		"SpotLight3D",
		"DirectionalLight3D",
		"WorldEnvironment",
		"GPUParticles3D",
		"Label3D",
		"AudioStreamPlayer3D"
	],
	"2D":
	[
		"Node2D",
		"Sprite2D",
		"AnimatedSprite2D",
		"TileMapLayer",
		"StaticBody2D",
		"RigidBody2D",
		"CharacterBody2D",
		"Area2D",
		"CollisionShape2D",
		"Camera2D",
		"GPUParticles2D",
		"PointLight2D"
	],
	"UI":
	[
		"Label",
		"Button",
		"TextureRect",
		"Panel",
		"ProgressBar",
		"HBoxContainer",
		"VBoxContainer",
		"GridContainer",
		"MarginContainer",
		"Control",
		"CanvasLayer"
	],
	"Other": ["Node", "Timer", "AudioStreamPlayer", "AnimationPlayer"]
}

const ALL := {
	"3D":
	[
		["Node3D", "Empty group, to keep objects together", "folder parent holder pivot"],
		["MeshInstance3D", "A 3D shape", "cube box ball sphere object model cylinder"],
		["Camera3D", "What the player sees", "view look screen"],
		["Sprite3D", "A flat picture in the level", "picture image sign photo coin"],
		[
			"AnimatedSprite3D",
			"A flat picture that moves, in the level",
			"picture image animation coin frames"
		],
		["Label3D", "Text in the level", "text words sign name score"],
		["Path3D", "A line for things to follow", "track rail route road line curve"],
		["PathFollow3D", "Moves along a Path3D it is inside", "track rail train platform follow"],
		[
			"SpringArm3D",
			"Holds a camera and keeps it out of walls",
			"camera follow third person boom"
		],
		["Marker3D", "Marks a spot, such as where to start", "spawn point start position place"],
		["RemoteTransform3D", "Makes another object copy its place", "follow attach copy"],
		["CSGBox3D", "A box you can add to or cut from others", "cube shape cut hole build block"],
		["CSGSphere3D", "A ball you can add to or cut from others", "ball shape cut hole build"],
		[
			"CSGCylinder3D",
			"A cylinder or cone to add or cut",
			"tube cone pipe shape cut hole build"
		],
		["CSGTorus3D", "A donut to add or cut", "donut ring shape cut hole build"],
		["CSGPolygon3D", "A drawn outline pulled into 3D", "shape extrude cut build wall"],
		["CSGMesh3D", "Your own 3D shape to add or cut", "model shape cut hole build"],
		["CSGCombiner3D", "Holds CSG shapes that join together", "group shape cut build"],
		["GridMap", "A level built from 3D blocks", "tiles blocks grid voxel level"],
		[
			"MultiMeshInstance3D",
			"Many copies of one shape, drawn fast",
			"grass trees crowd copies many"
		]
	],
	"2D":
	[
		["Node2D", "Empty group, to keep objects together", "folder parent holder pivot"],
		["Sprite2D", "A picture", "image photo character player coin enemy"],
		[
			"AnimatedSprite2D",
			"A picture that moves",
			"animation image character player coin enemy frames walk run"
		],
		["TileMapLayer", "A level made of tiles", "tiles grid map ground platform level"],
		["Camera2D", "What the player sees", "view follow scroll zoom"],
		["Line2D", "A line through points", "draw rope trail laser"],
		["Polygon2D", "A flat shape with a color", "shape draw color triangle ground"],
		["Path2D", "A line for things to follow", "track rail route line curve"],
		["PathFollow2D", "Moves along a Path2D it is inside", "track rail train platform follow"],
		[
			"Parallax2D",
			"A background that moves slower than the game",
			"background scroll sky depth endless"
		],
		["Marker2D", "Marks a spot, such as where to start", "spawn point start position place"],
		["RemoteTransform2D", "Makes another object copy its place", "follow attach copy"],
		[
			"TouchScreenButton",
			"A picture to tap while you play",
			"touch button jump controls mobile gamepad"
		],
		["CanvasGroup", "Fades several pictures as if they were one", "group fade together"],
		["MeshInstance2D", "A 3D shape drawn flat", "shape model"],
		[
			"MultiMeshInstance2D",
			"Many copies of one shape, drawn fast",
			"grass stars crowd copies many"
		]
	],
	"UI":
	[
		["Label", "Text", "words title score writing"],
		["Button", "Something to tap", "press click menu play start"],
		["TextureRect", "A picture", "image photo icon logo background"],
		["Panel", "A plain background", "box card window rectangle"],
		["ColorRect", "A block of color", "rectangle background fade box color"],
		["ProgressBar", "A bar that fills up", "health life loading energy bar"],
		[
			"TextureProgressBar",
			"A bar that fills up, made of pictures",
			"health life hearts round bar picture"
		],
		["HSlider", "A handle to drag sideways", "volume slide drag settings"],
		["VSlider", "A handle to drag up and down", "volume slide drag settings"],
		["LineEdit", "A place to type one line", "type input name text field keyboard"],
		["TextEdit", "A place to type a lot", "type input writing text field keyboard notes"],
		["RichTextLabel", "Text with colors, bold and pictures", "words story dialog talk bold"],
		["CheckBox", "A box to tick", "tick option settings yes no"],
		["CheckButton", "An on and off switch", "toggle switch option settings"],
		[
			"OptionButton",
			"A list that drops down to choose from",
			"choose dropdown select menu settings"
		],
		["SpinBox", "A number with up and down arrows", "number amount count"],
		["TextureButton", "A picture to tap", "press click picture image icon button"],
		["LinkButton", "Text to tap, like a link", "web link press url"],
		["MenuButton", "Opens a menu when tapped", "menu dropdown"],
		["ColorPickerButton", "Lets the player choose a color", "color paint choose"],
		["ColorPicker", "A full color chooser", "color paint choose"],
		["ItemList", "A list to pick from", "inventory choose items levels"],
		[
			"VirtualJoystick",
			"A stick on the screen to steer with",
			"joystick touch move controls mobile walk gamepad"
		],
		["HBoxContainer", "Lines things up side by side", "row line layout"],
		["VBoxContainer", "Stacks things", "column stack layout menu"],
		["GridContainer", "Lays things out in a grid", "grid layout inventory table levels"],
		["MarginContainer", "Adds space around things", "space border padding layout"],
		["CenterContainer", "Keeps things in the middle", "middle center layout"],
		["PanelContainer", "A background that fits what is inside", "box card window layout"],
		["ScrollContainer", "Lets you scroll what doesn't fit", "scroll list swipe"],
		["TabContainer", "Pages with tabs on top", "tabs pages settings"],
		["TabBar", "Just the row of tabs", "tabs pages"],
		["HFlowContainer", "Side by side, going on to the next line", "wrap row layout"],
		["VFlowContainer", "Stacked, going on to the next column", "wrap column layout"],
		["HSplitContainer", "Two sides with a line you can drag", "split layout"],
		["VSplitContainer", "Top and bottom with a line you can drag", "split layout"],
		["AspectRatioContainer", "Keeps what is inside the same shape", "ratio square layout"],
		["FoldableContainer", "A section that folds open and shut", "fold open close accordion"],
		["BoxContainer", "Lines things up or stacks them", "row column layout"],
		["FlowContainer", "Lines things up and wraps them", "wrap layout"],
		["SplitContainer", "Two parts with a line you can drag", "split layout"],
		["Container", "Empty base for your own layout", "layout"],
		["NinePatchRect", "A picture frame that stretches well", "border frame picture window"],
		["HSeparator", "A thin line between things", "line divider"],
		["VSeparator", "A thin upright line between things", "line divider"],
		["Control", "Empty UI group", "folder group holder"],
		["CanvasLayer", "Keeps UI on top of the game", "screen hud score overlay"],
		["AcceptDialog", "A message with an OK button", "message popup window alert"],
		["ConfirmationDialog", "Asks yes or no", "question popup window sure"],
		["PopupMenu", "A menu that pops up", "menu list popup"],
		["PopupPanel", "A small box that pops up", "popup window"],
		["Window", "A window of its own", "popup window"]
	],
	"Sound":
	[
		["AudioStreamPlayer", "Music and sounds", "sound music song audio noise effect jump coin"],
		[
			"AudioStreamPlayer2D",
			"Sound from one spot, louder when near",
			"sound music audio noise effect"
		],
		["AudioStreamPlayer3D", "Sound from one spot", "sound music audio noise effect near"],
		[
			"AudioListener2D",
			"Where the player hears from, if not the camera",
			"sound ears hear audio"
		],
		[
			"AudioListener3D",
			"Where the player hears from, if not the camera",
			"sound ears hear audio"
		]
	],
	"Physics":
	[
		["StaticBody3D", "Solid and doesn't move", "ground floor wall platform solid"],
		["RigidBody3D", "Falls and can be pushed", "gravity fall ball crate box bounce throw"],
		[
			"CharacterBody3D",
			"Moved by your script, like a player",
			"player jump walk run move enemy character"
		],
		[
			"AnimatableBody3D",
			"Solid and moved by an animation, like a lift",
			"platform moving elevator door lift"
		],
		[
			"Area3D",
			"Notices what enters it",
			"trigger coin pickup collect zone goal touch hit door water"
		],
		["CollisionShape3D", "The solid outline of a body or area", "solid hitbox collider wall"],
		["CollisionPolygon3D", "A solid outline you draw", "solid hitbox collider"],
		["VehicleBody3D", "A car", "car truck drive vehicle"],
		["VehicleWheel3D", "One wheel of a car", "car wheel tire"],
		["SoftBody3D", "Squishy, like cloth or jelly", "cloth jelly soft flag"],
		[
			"RayCast3D",
			"A straight line that notices what it hits",
			"laser aim ground check see shoot"
		],
		["ShapeCast3D", "A shape that notices what is in its way", "check ground hit"],
		["PinJoint3D", "Joins two bodies at a point", "chain rope join attach"],
		["HingeJoint3D", "Joins two bodies like a door", "door hinge swing gate join"],
		["SliderJoint3D", "Joins two bodies so they slide", "drawer slide piston join"],
		["ConeTwistJoint3D", "Joins two bodies like a shoulder", "arm ragdoll join"],
		["Generic6DOFJoint3D", "Joins two bodies with every setting", "join spring motor"],
		["NavigationAgent3D", "Finds the way for its parent", "enemy follow chase path ai walk"],
		["NavigationRegion3D", "Where characters can walk", "path ai walk map area enemy"],
		["NavigationObstacle3D", "Something characters walk around", "path ai avoid"],
		[
			"NavigationLink3D",
			"A shortcut between walkable areas, like a jump",
			"path ai jump ladder"
		],
		["StaticBody2D", "Solid and doesn't move", "ground floor wall platform solid"],
		["RigidBody2D", "Falls and can be pushed", "gravity fall ball crate box bounce throw"],
		[
			"CharacterBody2D",
			"Moved by your script, like a player",
			"player jump walk run move enemy character"
		],
		[
			"AnimatableBody2D",
			"Solid and moved by an animation, like a lift",
			"platform moving elevator door lift"
		],
		[
			"Area2D",
			"Notices what enters it",
			"trigger coin pickup collect zone goal touch hit door water"
		],
		["CollisionShape2D", "The solid outline of a body or area", "solid hitbox collider wall"],
		["CollisionPolygon2D", "A solid outline you draw", "solid hitbox collider ground"],
		[
			"RayCast2D",
			"A straight line that notices what it hits",
			"laser aim ground check see shoot"
		],
		["ShapeCast2D", "A shape that notices what is in its way", "check ground hit"],
		["PinJoint2D", "Joins two bodies at a point", "chain rope join attach wheel"],
		["GrooveJoint2D", "Joins two bodies so one slides along a line", "slide join piston"],
		["DampedSpringJoint2D", "Joins two bodies with a spring", "spring bounce join"],
		["NavigationAgent2D", "Finds the way for its parent", "enemy follow chase path ai walk"],
		["NavigationRegion2D", "Where characters can walk", "path ai walk map area enemy"],
		["NavigationObstacle2D", "Something characters walk around", "path ai avoid"],
		[
			"NavigationLink2D",
			"A shortcut between walkable areas, like a jump",
			"path ai jump ladder"
		]
	],
	"Effects":
	[
		["OmniLight3D", "Light in every direction, like a bulb", "light lamp bulb torch fire glow"],
		["SpotLight3D", "A cone of light", "light lamp torch flashlight stage"],
		["DirectionalLight3D", "Sunlight", "light sun moon day shadow"],
		["AreaLight3D", "Soft light from a flat panel", "light window screen lamp neon"],
		["WorldEnvironment", "Sky, fog and glow", "sky background weather fog night light day"],
		[
			"GPUParticles3D",
			"Smoke, sparks and rain",
			"fire smoke rain snow explosion magic dust particle"
		],
		[
			"CPUParticles3D",
			"Smoke and sparks, for older devices",
			"fire smoke rain snow explosion magic dust particle"
		],
		["Trail3D", "A ribbon that follows what moves", "trail ribbon sword streak tail"],
		[
			"Decal",
			"A picture stuck onto the ground or a wall",
			"picture sticker blood shadow poster"
		],
		[
			"ReflectionProbe",
			"Gives shiny things something to reflect",
			"mirror shine metal reflect"
		],
		["GPUParticlesAttractorSphere3D", "Pulls particles to a point", "magnet particle pull"],
		["GPUParticlesAttractorBox3D", "Pulls particles inside a box", "magnet wind particle pull"],
		["GPUParticlesCollisionBox3D", "A box particles bounce off", "particle bounce floor"],
		["GPUParticlesCollisionSphere3D", "A ball particles bounce off", "particle bounce"],
		[
			"GPUParticlesCollisionHeightField3D",
			"Ground particles land on",
			"particle rain snow ground"
		],
		["PointLight2D", "Light from one spot", "light lamp bulb torch glow fire"],
		["DirectionalLight2D", "Sunlight for 2D", "light sun moon day shadow"],
		["LightOccluder2D", "Blocks 2D light, making a shadow", "shadow light wall"],
		["CanvasModulate", "Tints the whole 2D level, for night", "dark night color tint light"],
		[
			"GPUParticles2D",
			"Smoke, sparks and rain",
			"fire smoke rain snow explosion magic dust particle"
		],
		[
			"CPUParticles2D",
			"Smoke and sparks, for older devices",
			"fire smoke rain snow explosion magic dust particle"
		],
		["VideoStreamPlayer", "Plays a video", "movie film video cutscene"]
	],
	"Other":
	[
		["Node", "Empty, often used just for a script", "script manager folder"],
		["Timer", "Does something after a while", "wait time clock delay seconds repeat countdown"],
		["AnimationPlayer", "Plays animations", "move animate keyframe film"],
		["AnimationTree", "Blends animations together", "animate walk run mix"],
		["VisibleOnScreenNotifier3D", "Notices when it is on the screen", "seen visible screen"],
		[
			"VisibleOnScreenNotifier2D",
			"Notices when it is on the screen",
			"seen visible screen leave"
		],
		[
			"VisibleOnScreenEnabler3D",
			"Runs its parent only while on the screen",
			"seen visible screen sleep"
		],
		[
			"VisibleOnScreenEnabler2D",
			"Runs its parent only while on the screen",
			"seen visible screen sleep"
		],
		[
			"SubViewportContainer",
			"Shows another view on the screen",
			"split screen minimap mirror second camera"
		],
		[
			"SubViewport",
			"Another view, for a mirror or a minimap",
			"split screen minimap mirror second camera"
		],
		["HTTPRequest", "Gets something from the internet", "web internet download online"],
		["Skeleton3D", "The bones inside a 3D character", "bones character rig"],
		["Skeleton2D", "The bones inside a 2D character", "bones character rig"],
		["Bone2D", "One bone of a 2D character", "bones character rig arm leg"],
		[
			"BoneAttachment3D",
			"Holds something on a bone, like a sword in a hand",
			"bones hand hat sword attach"
		]
	],
	"For experts":
	[
		["Tree", "A list with branches, filled by a script", "list branches"],
		["CodeEdit", "A place to type code", "code editor"],
		["FileDialog", "Lets the player choose a file", "file open save"],
		["BaseButton", "Empty base for your own button", "button"],
		["Range", "Empty base for bars and sliders", "slider"],
		["VisualInstance3D", "Empty base for things you can see", "shape"],
		["GeometryInstance3D", "Empty base for 3D shapes", "shape"],
		["Popup", "Base for things that pop up", "popup"],
		["MenuBar", "A row of menus, like on a computer", "menu"],
		["HScrollBar", "Just a scroll bar, sideways", "scroll"],
		["VScrollBar", "Just a scroll bar, up and down", "scroll"],
		["ReferenceRect", "An outline you only see while making the game", "box outline"],
		["GraphEdit", "A board for boxes joined by lines", "graph"],
		["GraphElement", "Base for things on a GraphEdit", "graph"],
		["GraphNode", "A box on a GraphEdit", "graph"],
		["GraphFrame", "A frame around boxes on a GraphEdit", "graph"],
		["StatusIndicator", "An icon beside the PC's clock. Not on iPad", "tray"],
		["BackBufferCopy", "Lets a shader see what is behind it", "shader"],
		["FogVolume", "A cloud of fog. Needs Godot's Forward+ mode", "fog cloud mist"],
		["VoxelGI", "Realistic bounced light. Needs Godot's Forward+ mode", "light bounce"],
		["LightmapGI", "Works out realistic light ahead of time, on a PC", "light bake bounce"],
		["LightmapProbe", "Helps LightmapGI light moving things", "light bake"],
		["OccluderInstance3D", "Skips drawing what is hidden behind it", "faster speed hide"],
		[
			"GPUParticlesAttractorVectorField3D",
			"Pushes particles along a 3D picture",
			"particle wind"
		],
		["GPUParticlesCollisionSDF3D", "A detailed shape particles bounce off", "particle bounce"],
		["RootMotionView", "Shows how an animation moves its character", "animate"],
		["ImporterMeshInstance3D", "Used while bringing in a model", "import"],
		["PhysicalBone3D", "A bone that falls, for ragdolls", "ragdoll bones"],
		["PhysicalBone2D", "A bone that falls, for ragdolls", "ragdoll bones"],
		["PhysicalBoneSimulator3D", "Runs the falling bones of a ragdoll", "ragdoll bones"],
		["SkeletonModifier3D", "Base for things that change bones", "bones"],
		["LookAtModifier3D", "Turns a bone to look at something", "bones head look"],
		["AimModifier3D", "Points a bone at another bone", "bones aim"],
		["CopyTransformModifier3D", "Makes a bone copy another", "bones copy"],
		["ConvertTransformModifier3D", "Turns one bone's movement into another's", "bones"],
		["BoneConstraint3D", "Base for ties between bones", "bones"],
		["BoneSpaceAdjuster3D", "Adjusts the space bones work in", "bones"],
		["BoneTwistDisperser3D", "Spreads a twist over several bones", "bones"],
		["LimitAngularVelocityModifier3D", "Stops bones turning too fast", "bones"],
		["ModifierBoneTarget3D", "Follows a bone, as a target for others", "bones"],
		["RetargetModifier3D", "Moves animations to another skeleton", "bones"],
		["TwoBoneIK3D", "Bends an arm or leg to reach a point", "bones ik arm leg"],
		["CCDIK3D", "Bends a chain of bones to reach a point", "bones ik"],
		["FABRIK3D", "Bends a chain of bones to reach a point, smoothly", "bones ik"],
		["JacobianIK3D", "Bends a chain of bones to reach a point, exactly", "bones ik"],
		["SplineIK3D", "Bends a chain of bones along a path", "bones ik tail"],
		["SpringBoneSimulator3D", "Makes hair and tails swing", "bones hair tail cape"],
		["SpringBoneCollision3D", "Base for what swinging hair bumps into", "bones hair"],
		["SpringBoneCollisionCapsule3D", "A pill that swinging hair bumps into", "bones hair"],
		["SpringBoneCollisionPlane3D", "A flat wall that swinging hair bumps into", "bones hair"],
		["SpringBoneCollisionSphere3D", "A ball that swinging hair bumps into", "bones hair"],
		[
			"MultiplayerSpawner",
			"Makes new objects appear for every player",
			"online multiplayer network"
		],
		[
			"MultiplayerSynchronizer",
			"Keeps values the same for every player",
			"online multiplayer network"
		],
		["ShaderGlobalsOverride", "Changes shader values for one scene", "shader"],
		["ResourcePreloader", "Loads files ahead of time", "load files"],
		["XROrigin3D", "The middle of a VR play space", "vr headset"],
		["XRCamera3D", "The player's head in VR", "vr headset camera"],
		["XRController3D", "A VR controller in a hand", "vr headset hand"],
		["XRNode3D", "Something a VR headset follows", "vr headset"],
		["XRAnchor3D", "A spot in the real room, for AR", "ar vr headset"],
		["XRBodyModifier3D", "Moves bones with the player's body in VR", "vr headset"],
		["XRFaceModifier3D", "Moves a face with the player's face in VR", "vr headset"],
		["XRHandModifier3D", "Moves bones with the player's hand in VR", "vr headset"],
		["OpenXRHand", "Moves a hand model in VR", "vr headset"],
		["OpenXRRenderModel", "Shows the real controller in VR", "vr headset"],
		["OpenXRRenderModelManager", "Shows all real controllers in VR", "vr headset"],
		["OpenXRVisibilityMask", "Skips the parts a VR headset can't show", "vr headset"],
		["OpenXRFoveatedInsetViewport", "A sharper view in the middle, for VR", "vr headset"],
		["OpenXRCompositionLayerQuad", "A flat, sharp screen in VR", "vr headset"],
		["OpenXRCompositionLayerCylinder", "A curved, sharp screen in VR", "vr headset"],
		["OpenXRCompositionLayerEquirect", "A screen all around you in VR", "vr headset"],
		["TileMap", "Old. Use TileMapLayer instead", "tiles"],
		["ParallaxBackground", "Old. Use Parallax2D instead", "background scroll"],
		["ParallaxLayer", "Old. Use Parallax2D instead", "background scroll"],
		["SkeletonIK3D", "Old. Use TwoBoneIK3D instead", "bones ik"]
	]
}

static var by := {}  # class -> [group, note, words]


static func find(type: String) -> Array:
	if by.is_empty():
		for g in ALL:
			for t in ALL[g]:
				by[t[0]] = [g, t[1], t[2].split(" ")]
	return by.get(type, ["Other", "", []])


static func note(type: String) -> String:
	return find(type)[1]


## How well a node fits what was typed; 0 is not at all. Every word typed must fit somewhere.
static func score(type: String, typed: String, flat: bool) -> float:
	var f := find(type)
	var low := type.to_lower()
	var bare := low.trim_suffix("2d").trim_suffix("3d")
	var parts := type.capitalize().to_lower().split(" ")
	var notes: PackedStringArray = f[1].to_lower().replace(",", "").replace(".", "").split(" ")
	var total := 0.0
	var words := typed.to_lower().split(" ", false)
	# "sprite 2d" is one name
	if low.contains("".join(words)):
		words = ["".join(words)]
	for w in words:
		var s := 0.0  # "sounds" finds "sound"
		var one := w.trim_suffix("s") if w.length() > 3 else w
		if low == w or bare == w:
			s = 120
		elif f[1].to_lower().trim_prefix("a ") == w:
			s = 100
		elif w in f[2] or one in f[2]:
			s = 70
		elif low.begins_with(w):
			s = 80
		elif Array(parts).any(func(p): return p.begins_with(w)):
			s = 60
		elif Array(f[2]).any(func(p): return p.begins_with(w)):
			s = 50
		elif w in notes or one in notes:
			s = 45
		elif w.length() > 1 and low.contains(w):
			s = 40
		elif w.length() > 2 and Array(notes).any(func(p): return p.begins_with(w)):
			s = 30
		if s == 0:
			return 0
		if low.begins_with(w) and s < 80:
			s += 10
		total += s
	total /= words.size()
	for g in COMMON:
		if type in COMMON[g]:
			total += 25
			break
	if not type.ends_with("3D" if flat else "2D"):
		total += 6
	return maxf(1, total - 100) if f[0] == "For experts" else total
