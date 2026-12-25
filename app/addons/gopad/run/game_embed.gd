@tool
extends Control
## Shows the running game inside the shell, using the embedded window of Godot's Game workspace.

var panel: Control
var home: Node
var place := 0
var single := false


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE  # Only the game window itself should show.
	modulate.a = 0
	hide()


func take() -> bool:
	var base := EditorInterface.get_base_control()
	if panel:
		return true
	var views := base.find_children("*", "GameView", true, false)
	var found := base.find_children("*", "EmbeddedProcess", true, false)
	if views.is_empty() or found.is_empty():
		# On a phone they run in GoPad itself.
		if not OS.has_feature("ios") and not OS.has_feature("android"):
			push_warning(
				"GoPad Engine: this Godot can't embed games, so they open in their own window."
			)
		return false
	# 4.8 has a toggle button for this, older versions a menu item.
	for b: Button in views[0].find_children("*", "Button", true, false):
		if (
			b.toggle_mode
			and b.tooltip_text.begins_with("Run the game embedded")
			and not b.button_pressed
		):
			b.set_pressed_no_signal(true)
			if b.get_signal_connection_list("toggled").is_empty():
				b.pressed.emit()
			else:
				b.toggled.emit(true)
	for m: PopupMenu in views[0].find_children("*", "PopupMenu", true, false):
		set_options(m)
	panel = found[0]
	home = panel.get_parent()
	place = panel.get_index()
	home.remove_child(panel)
	var t := Theme.new()  # No focus border, so the game fills the screen.
	t.set_stylebox("FocusViewport", "EditorStyles", StyleBoxEmpty.new())
	theme = t
	add_child(panel)
	panel.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.show()
	return true


## Embedded, not floating, stretched to fill.
func set_options(m: PopupMenu) -> void:
	for i in m.item_count:
		var t := m.get_item_text(i)
		var want := -1
		if t.begins_with("Embed Game"):
			want = 1
		elif t.begins_with("Make Game Workspace Floating") or "Floating" in t:
			want = 0
		elif t.begins_with("Stretch"):
			want = 1
		if want >= 0 and m.is_item_checked(i) != (want == 1):
			m.id_pressed.emit(m.get_item_id(i))


## Godot can't embed in single-window mode. Lift it only while a game runs; the user's setting stays
## as it is.
func before_play() -> void:
	if get_tree().root.gui_embed_subwindows:
		single = true
		get_tree().root.gui_embed_subwindows = false


func after_play() -> void:
	if single:
		single = false
		get_tree().root.gui_embed_subwindows = true


func give_back() -> void:
	after_play()
	if panel and is_instance_valid(home):
		remove_child(panel)
		home.add_child(panel)
		home.move_child(panel, place)
	panel = null
