@tool
extends PanelContainer
# Shrinks the sheet's content while the on-screen keyboard is open.

const UI := preload("res://addons/gopad/ui.gd")
var body: Control
var shell: Control
func fit() -> void: body.custom_minimum_size.y = minf(shell.size.y - UI.keyboard_height(shell) - (190 if UI.keyboard_height(shell) == 0 else 110) * UI.S, 620 * UI.S)
