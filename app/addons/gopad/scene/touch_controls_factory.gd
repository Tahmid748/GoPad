@tool
extends RefCounted
## Creates on-screen game controls: a [VirtualJoystick] and a jump [Button] inside one [Control].

const Ops := preload("res://addons/gopad/file_system/file_operations.gd")
const ProjectStore := preload("res://addons/gopad/project_manager/project_store.gd")
## Drew both itself, and only while playing, so there was nothing to move in 2D.
const OLD := "res://scripts/touch_controls.gd"

const ARROW := '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64"><path d="M32 54V13M13 31L32 12L51 31" fill="none" stroke="#17240a" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/></svg>'


static func style(c: Color, r := 100) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.corner_detail = 16
	return s


static func stick(ahead := true) -> Control:
	var j := VirtualJoystick.new()
	j.name = "Stick"
	j.anchor_top = 1
	j.anchor_bottom = 1
	j.offset_left = 16
	j.offset_top = -246
	j.offset_right = 246
	j.offset_bottom = -16
	j.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for s in ["normal_joystick", "pressed_joystick"]:
		j.add_theme_stylebox_override(s, style(Color("151d2e73"), 200))
	for s in ["normal_tip", "pressed_tip"]:
		j.add_theme_stylebox_override(s, style(Color.WHITE))
	for p in [
		["joystick_mode", 1],
		["joystick_size", 170.0],
		["tip_size", 76.0],
		["action_left", &"left"],
		["action_right", &"right"],
		["action_up", &"forward" if ahead else &"ui_up"],
		["action_down", &"back" if ahead else &"ui_down"]
	]:
		j.set(p[0], p[1])
	return j


static func jump(script: Script) -> Button:
	var b := Button.new()
	b.name = "Jump"
	b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_left = -154
	b.offset_top = -164
	b.offset_right = -34
	b.offset_bottom = -44
	b.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	b.grow_vertical = Control.GROW_DIRECTION_BEGIN
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Jump"
	b.icon = DPITexture.create_from_string(ARROW)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.set_script(script)
	for s in ["normal", "hover"]:
		b.add_theme_stylebox_override(s, style(Color("b4adcb")))
	b.add_theme_stylebox_override("pressed", style(Color("7b7598")))
	return b


## A scene made with an older GoPad: put real ones in place of the drawn ones. One step to undo.
static func renew(shell: Control, top: Node) -> void:
	if top == null:
		return
	for n in [top] + top.find_children("*", "Control", true, false):
		if (
			n is Control
			and n.get_script()
			and n.get_script().resource_path == OLD
			and n.get_child_count() == 0
			and (n == top or n.owner == top)
		):
			if n.has_meta("kept_old") or not bring(["touch_area.gd", "touch_button.gd"]):
				return
			n.set_meta("kept_old", true)  # Undone means: leave it.
			var a: Script = n.get_script()
			var u: EditorUndoRedoManager = shell.ur()
			u.create_action("Stick you can move", UndoRedo.MERGE_DISABLE, top)
			u.add_do_method(n, "set_script", load("res://scripts/touch_area.gd"))
			u.add_undo_method(n, "set_script", a)
			for k in [stick(), jump(load("res://scripts/touch_button.gd"))]:
				u.add_do_method(n, "add_child", k)
				u.add_do_property(k, "owner", top)
				u.add_do_reference(k)
				u.add_undo_method(n, "remove_child", k)
			u.commit_action()
			shell.toast("The stick and Jump button can now be moved in 2D")
			return


## GoPad's own copies of these scripts.
static func bring(names: Array) -> bool:
	for f in names:
		var to: String = "res://scripts/" + f
		if FileAccess.file_exists(to):
			continue
		var from: String = ""
		for d in [
			ProjectStore.master() + "/scripts/",
			OS.get_environment("GOPAD_NEW") + "/3D game/scripts/"
		]:
			if FileAccess.file_exists(d + f):
				from = d + f
				break
		if (
			from == ""
			or not Ops.make_dirs(ProjectSettings.globalize_path("res://scripts"))
			or DirAccess.copy_absolute(from, ProjectSettings.globalize_path(to)) != OK
		):
			return false
		EditorInterface.get_resource_filesystem().update_file(to)
	return true
