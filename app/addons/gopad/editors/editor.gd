@tool
extends Control
# A touch editor for one kind of node. It sits on top of the level; whatever it doesn't cover stays usable.
# To add one: extend this, then add a line to editors/list.gd.

const UI := preload("res://addons/gopad/ui.gd")
var shell: Control # use shell.set_prop / shell.commit / shell.ur() for every change, so undo and the running game follow
var node: Node

func start() -> String: return "" # build the interface here. Return why it can't open, or ""
func stop() -> void: pass # the player leaves: finish what is half done
func dock() -> float: return 0.0 # height taken at the bottom of the screen, in points (not times UI.S)
func stays(_n: Node) -> bool: return false # keep this open when another node is selected?
func refresh() -> void: pass # something changed, for example by undo
func edited(_n: Node, _props: Array) -> void: pass # a node was changed in the level or in Settings
func rest() -> void: pass # put the level back as it is saved, because undo or redo comes next. refresh() follows
func both_views() -> bool: return false # stay open when switching between 3D and 2D?
func can_undo() -> bool: return true

# One finger in the level, if view_down says it wants it. Two fingers always move the view.
# v is shell.v2 or shell.v3. In 2D, v.xf() turns level positions into screen positions.
func view_down(_v: Control, _p: Vector2) -> bool: return false
func view_move(_v: Control, _p: Vector2) -> void: pass
func view_up(_v: Control, _p: Vector2, _cancel: bool) -> void: pass
func view_paint(_v: Control) -> void: pass # draw on v.overlay
