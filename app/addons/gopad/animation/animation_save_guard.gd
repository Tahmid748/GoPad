@tool
extends Node
# Hidden in the open scene while Animate is open. Godot tells every node before and after a save, so a preview pose never gets into the file.

var ed: Control


func _notification(what: int) -> void:
	if not is_instance_valid(ed):
		return
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		ed.pose.rest()
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		ed.show_pose()
