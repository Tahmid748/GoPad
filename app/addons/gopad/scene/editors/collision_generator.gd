@tool
extends "res://addons/gopad/scene/editors/viewport_editor.gd"
# Collision: makes the selected object solid. Pick a shape and it is there at once, drawn around the object.

const Solid := preload("res://addons/gopad/modeler/collision_builder.gd")
# Name, icon, what it is. Godot's own word comes first, because that is what guides on the internet call it.
const KINDS := [
	["Box", "cube", "Quick, and right for most things"],
	["Ball", "ball", "Rolls well"],
	["Capsule", "capsule", "Slides over bumps. Good for characters"],
	["Cylinder", "cylinder", "For wheels, cans and trunks"],
	["Wrapped", "wrap", "Convex: follows the outside, without dents"],
	["Simple wrap", "wrap2", "Simplified convex: like Wrapped, but rougher and quicker"],
	[
		"Pieces",
		"pieces",
		"Multiple convex: many small shapes, so dents and holes work on moving things too"
	],
	["Exact", "exact", "Trimesh: every dent and hole. For ground and buildings"]
]
var each := false  # a shape for each part
var area := false  # only notices what touches it


static func can(n: Node, root: Node) -> bool:
	return n is Node3D and Solid.theirs(n, root) and not Solid.parts(n).is_empty()


func body() -> CollisionObject3D:
	return Solid.body_of(node, shell.root())


func mine() -> Array:
	return Solid.shapes_of(node, body())


func moves(b: Node) -> bool:
	return b is RigidBody3D or b is CharacterBody3D or b is AnimatableBody3D


func begin() -> String:
	var why: String = Solid.why_not(node, shell.root())
	if why != "":
		return why
	area = body() is Area3D
	each = Solid.kind_of(mine()).ends_with("+")
	show_3d(v.bounds(node), 230)
	return ""


func choose(kind: String) -> void:
	if kind == "Pieces":
		var n := 0
		for m in Solid.parts(node):
			n += m.mesh.get_faces().size()
		if n > Solid.MANY:
			shell.toast("Too detailed to split. Try Wrapped or Exact")
			return
	var b := body()
	var fresh: bool = b == null or Solid.made_body(b, node) and (b is Area3D) != area
	var root: Node = shell.root()
	var base: Transform3D = (
		Solid.turned(node.global_transform)
		if fresh or b.get_parent() == node
		else b.global_transform
	)
	var got: Array = Solid.build(kind, each, node, base)
	if got.is_empty():
		shell.toast("It is too thin for that. Try Box")
		return
	var from := "" if fresh or b == node or b.get_parent() == node else str(b.get_path_to(node))
	var tag := kind + ("+" if each else "")
	var ur: EditorUndoRedoManager = shell.ur()
	var add: Array = got.map(func(s): return Solid.node_for(s, tag, from))
	var old := mine()
	ur.create_action("Collision " + node.name, UndoRedo.MERGE_DISABLE, root)
	if fresh:
		var to: CollisionObject3D = Area3D.new() if area else StaticBody3D.new()
		to.name = "Area" if area else "Solid"
		to.transform = node.global_transform.affine_inverse() * base
		for c in add:
			to.add_child(c, true)
		if b:
			ur.add_do_method(node, "remove_child", b)
		ur.add_do_method(node, "add_child", to, true)
		ur.add_do_reference(to)
		ur.add_undo_method(node, "remove_child", to)
		for x in [to] + add:
			ur.add_do_property(x, "owner", root)
		if b:
			put_back(ur, node, b, [b] + old)
	else:
		# it follows the object's size as it is now
		if b.get_parent() == node:
			ur.add_do_property(b, "transform", node.global_transform.affine_inverse() * base)
			ur.add_undo_property(b, "transform", b.transform)
		for o in old:
			ur.add_do_method(b, "remove_child", o)
		for c in add:
			ur.add_do_method(b, "add_child", c, true)
			ur.add_do_property(c, "owner", root)
			ur.add_do_reference(c)
			ur.add_undo_method(b, "remove_child", c)
		for o in old:
			put_back(ur, b, o, [o])
	ur.commit_action()
	done()


func put_back(ur: EditorUndoRedoManager, up: Node, n: Node, all: Array) -> void:
	ur.add_undo_method(up, "add_child", n, true)
	ur.add_undo_method(up, "move_child", n, n.get_index())
	ur.add_undo_reference(n)
	for x in all:
		ur.add_undo_property(x, "owner", shell.root())


func remove_all() -> void:
	var b := body()
	var old := mine()
	var ur: EditorUndoRedoManager = shell.ur()
	ur.create_action("Remove collision", UndoRedo.MERGE_DISABLE, shell.root())
	if Solid.made_body(b, node):
		ur.add_do_method(node, "remove_child", b)
		put_back(ur, node, b, [b] + old)
	else:
		for o in old:
			ur.add_do_method(b, "remove_child", o)
		for o in old:
			put_back(ur, b, o, [o])
	ur.commit_action()
	done()


func done() -> void:
	shell.live.sync.call_deferred()
	shell.refresh()


# a switch changed: make the same kind the new way
func again() -> void:
	var k: String = Solid.kind_of(mine()).trim_suffix("+")
	if k in ["", Solid.OWN]:
		refresh()
	else:
		choose(k)


func adjust() -> void:
	var s: Node = mine()[0]
	shell.select(s)
	shell.open_editor("res://addons/gopad/scene/editors/collision_shape_editor.gd", s)


func refresh() -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var b := body()
	var all := mine()
	var kind: String = Solid.kind_of(all).trim_suffix("+")
	var kids := []
	var bad := false
	var hint := (
		"Pick a shape and things will bump into it"
		if all.is_empty()
		else "Your own shape. Picking another replaces it"
	)
	for k in KINDS:
		var no: bool = k[0] == "Exact" and moves(b)
		var t := UI.button(k[0], k[1], choose.bind(k[0]), "tile")
		t.add_theme_font_size_override("font_size", int(13 * UI.S))
		t.custom_minimum_size.x = 76 * UI.S
		t.disabled = no
		if no:
			t.modulate.a = .35
			t.tooltip_text = "Exact only works on things that don't move"
		if k[0] == kind:
			hint = k[2]
			for s in ["normal", "hover", "pressed"]:
				t.add_theme_stylebox_override(s, UI.box(UI.TINT))
			for c in ["font_color", "font_hover_color", "icon_normal_color", "icon_hover_color"]:
				t.add_theme_color_override(c, UI.ACCENT)
		kids.append(t)
	if kind == "Exact" and moves(b):
		bad = true
		hint = "Exact doesn't work on things that move. Try Pieces"
	if Solid.parts(node).size() > 1:
		var on_plus := func():
			each = not each
			again()
		kids.append(tool_b("One for each part", "check" if each else "plus", on_plus, each))
	if b == null or Solid.made_body(b, node):
		var on_zone := func():
			area = not area
			again()
		kids.append(tool_b("Only notices touches", "check" if area else "zone", on_zone, area))
	if (
		all.size() == 1
		and all[0] is CollisionShape3D
		and not all[0].shape is ConcavePolygonShape3D
		and not all[0].shape is ConvexPolygonShape3D
	):
		kids.append(tool_b("Adjust", "sliders", adjust))
	if all:
		kids.append(tool_b("Remove", "trash", remove_all))
	show_card("Collision", hint, bad, kids)
	v.overlay.queue_redraw()


func view_paint(w: Control) -> void:
	if w != v or not is_instance_valid(node) or not node.is_inside_tree():
		return
	for s in mine():
		Outlines.draw(v, Outlines.lines(v, s), UI.ACCENT, 2.5)
