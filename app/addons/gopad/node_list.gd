@tool
extends VBoxContainer
# Every kind of node Godot has: the common ones first, the rest through search.

const UI := preload("res://addons/gopad/ui.gd")
const COMMON := {
	"3D": [["Node3D", "Empty group, to keep objects together"], ["MeshInstance3D", "A 3D shape"], ["StaticBody3D", "Solid and doesn't move"], ["RigidBody3D", "Falls and can be pushed"], ["CharacterBody3D", "Moved by your script, like a player"], ["Area3D", "Notices what enters it"], ["CollisionShape3D", "The solid outline of a body or area"],
		["Camera3D", "What the player sees"], ["OmniLight3D", "Light in every direction, like a bulb"], ["SpotLight3D", "A cone of light"], ["DirectionalLight3D", "Sunlight"], ["WorldEnvironment", "Sky, fog and glow"], ["GPUParticles3D", "Smoke, sparks and rain"], ["Label3D", "Text in the level"], ["AudioStreamPlayer3D", "Sound from one spot"]],
	"2D": [["Node2D", "Empty group, to keep objects together"], ["Sprite2D", "A picture"], ["AnimatedSprite2D", "A picture that moves"], ["TileMapLayer", "A level made of tiles"], ["StaticBody2D", "Solid and doesn't move"], ["RigidBody2D", "Falls and can be pushed"], ["CharacterBody2D", "Moved by your script, like a player"], ["Area2D", "Notices what enters it"], ["CollisionShape2D", "The solid outline of a body or area"], ["Camera2D", "What the player sees"]],
	"UI": [["Label", "Text"], ["Button", "Something to tap"], ["TextureRect", "A picture"], ["Panel", "A plain background"], ["HBoxContainer", "Lines things up side by side"], ["VBoxContainer", "Stacks things"], ["GridContainer", "Lays things out in a grid"], ["MarginContainer", "Adds space around things"], ["Control", "Empty UI group"], ["CanvasLayer", "Keeps UI on top of the game"]],
	"Other": [["Node", "Empty, often used just for a script"], ["Timer", "Does something after a while"], ["AudioStreamPlayer", "Music and sounds"], ["AnimationPlayer", "Plays animations"]]}

var shell: Control
var box: LineEdit
var rows: VBoxContainer
var where: HBoxContainer
var parent: Node
var every := []

func setup(s: Control, into: Node) -> void:
	shell = s; parent = into; size_flags_vertical = SIZE_EXPAND_FILL
	where = HBoxContainer.new(); add_child(where); draw_where()
	box = LineEdit.new(); box.placeholder_text = "Search all nodes"; box.custom_minimum_size.y = 46 * UI.S; box.clear_button_enabled = true; box.text_changed.connect(func(_t): fill()); add_child(box)
	rows = VBoxContainer.new(); add_child(UI.scroll(rows)); fill()

func draw_where() -> void:
	for c in where.get_children(): where.remove_child(c); c.queue_free()
	where.add_child(UI.label("  Goes inside ", 15, UI.SUB)); var spots := [shell.root()]
	if is_instance_valid(shell.sel) and shell.sel != shell.root(): spots.append(shell.sel)
	for n in spots: where.add_child(UI.button(String(n.name), "", func(): parent = n; draw_where.call_deferred(), "on" if n == parent else "fill"))

func fill() -> void:
	for c in rows.get_children(): rows.remove_child(c); c.queue_free()
	var q := box.text.strip_edges().replace(" ", "").to_lower()
	if q == "":
		for k in (["2D", "UI", "3D", "Other"] if shell.flat else ["3D", "UI", "2D", "Other"]):
			rows.add_child(UI.label("  " + k, 14, UI.SUB, true))
			for t in COMMON[k]: rows.add_child(row(t[0], t[1]))
		return
	if every.is_empty(): every = kinds()
	var first := []; var rest := []
	for t in every:
		var at: int = t.to_lower().find(q)
		if at == 0: first.append(t)
		elif at > 0: rest.append(t)
	var notes := {}
	for k in COMMON: for t in COMMON[k]: notes[t[0]] = t[1]
	for t in (first + rest).slice(0, 40): rows.add_child(row(t, notes.get(t, "")))
	if rows.get_child_count() == 0: rows.add_child(UI.label("  Nothing found", 16, UI.SUB))

static func kinds() -> Array:
	var out := Array(ClassDB.get_inheriters_from_class("Node")).filter(func(c): return ClassDB.can_instantiate(c) and ClassDB.is_class_enabled(c) and ClassDB.class_get_api_type(c) == ClassDB.API_CORE).map(func(c): return String(c))
	for c in ProjectSettings.get_global_class_list(): if ClassDB.is_parent_class(c.base, "Node") and not c.path.begins_with("res://addons/"): out.append(String(c.class))
	out.append("Node"); out.sort(); return out

func row(type: String, note: String) -> Button:
	var b := UI.button(type, "", func(): shell.sheet.hide(); shell.add_node(type, parent), "fill"); b.icon = shell.node_icon(type); b.expand_icon = false; b.add_theme_constant_override("icon_max_width", int(22 * UI.S))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size.y = 50 * UI.S; b.set_meta("type", type)
	var l := UI.label(note, 14, UI.SUB); l.set_anchors_and_offsets_preset(PRESET_FULL_RECT); l.offset_left = 230 * UI.S; l.offset_right = -10 * UI.S; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; l.mouse_filter = MOUSE_FILTER_IGNORE; b.add_child(l); return b

# A new node, ready to be seen where Godot's own default would be blank.
static func make(type: String) -> Node:
	if not ClassDB.class_exists(type):
		for c in ProjectSettings.get_global_class_list(): if c.class == type: return load(c.path).new()
		return null
	var n: Node = ClassDB.instantiate(type); n.name = type
	if n is MeshInstance3D: n.mesh = BoxMesh.new()
	elif n is CollisionShape3D: n.shape = BoxShape3D.new()
	elif n is CollisionShape2D: n.shape = RectangleShape2D.new(); n.shape.size = Vector2(64, 64)
	elif n is Label3D or n is Label or n is Button: n.text = "Button" if n is Button else "Text"
	elif n is Sprite2D or n is TextureRect:
		n.texture = PlaceholderTexture2D.new(); n.texture.size = Vector2(200, 200)
	return n
