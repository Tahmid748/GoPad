@tool
extends PanelContainer
## Shrinks the sheet's content while the on-screen keyboard is open.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
var body: Control
var shell: Control


func fit() -> void:
	body.custom_minimum_size.y = minf(
		shell.room_y(190 if UI.keyboard_height(shell) == 0 else 110), 620 * UI.scale
	)
