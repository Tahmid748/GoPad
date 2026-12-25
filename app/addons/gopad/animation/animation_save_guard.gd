@tool
extends Node
## Hidden in the open scene while the animation editor is active. Godot notifies every node before
## and after a save, which lets the preview pose be removed before it reaches the file.

var ed: Control


func _notification(what: int) -> void:
	if not is_instance_valid(ed):
		return
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		ed.pose.rest()
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		ed.show_pose()
