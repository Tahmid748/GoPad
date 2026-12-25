@tool
extends Control
## Base class for touch editors of one kind of node, drawn over the viewport. To add one, extend
## this class and list it in node_editor_registry.gd. Make every change through shell.set_prop(),
## shell.commit() or shell.ur(), so that undo and the running game follow.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")

var shell: Control
var node: Node


## Build the interface here. Return why it can't open, or ""
func start() -> String:
	return ""


## The player leaves: finish what is half done.
func stop() -> void:
	pass


## Height taken at the bottom of the screen, in points (not times UI.scale).
func dock() -> float:
	return 0.0


## Keep this open when another node is selected?
func stays(_n: Node) -> bool:
	return false


## Something changed, for example by undo.
func refresh() -> void:
	pass


## A node was changed in the level or in Settings.
func edited(_n: Node, _props: Array) -> void:
	pass


## Put the level back as it is saved, because undo or redo comes next. refresh() follows.
func rest() -> void:
	pass


## Stay open when switching between 3D and 2D?
func both_views() -> bool:
	return false


func can_undo() -> bool:
	return true


## One finger in the level, if view_down says it wants it. Two fingers always move the view. v is
## shell.viewport_2d or shell.viewport_3d. In 2D, v.xf() turns level positions into screen positions.
func view_down(_v: Control, _p: Vector2) -> bool:
	return false


func view_move(_v: Control, _p: Vector2) -> void:
	pass


func view_up(_v: Control, _p: Vector2, _cancel: bool) -> void:
	pass


## Draw on v.overlay.
func view_paint(_v: Control) -> void:
	pass
