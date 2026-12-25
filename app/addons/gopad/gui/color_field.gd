@tool
extends VBoxContainer
## Color swatch that expands Godot's [ColorPicker] inline.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
signal changed(c: Color)
static var open := false  # Stays open while you go from object to object.
var value := Color.WHITE
var bar: Button
var code: Label
var picker: ColorPicker


func setup(c: Color, alpha := false) -> void:
	bar = UI.button("", "", toggle, "fill")
	bar.custom_minimum_size.y = 52 * UI.scale
	bar.tooltip_text = "Choose a color"
	add_child(bar)
	code = UI.label("", 16)
	code.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(code)
	picker = ColorPicker.new()
	picker.edit_alpha = alpha
	picker.edit_intensity = false
	picker.sampler_visible = false  # its eyedropper reads the PC's screen, which an iPad can't do
	picker.add_theme_constant_override("sv_width", int(200 * UI.scale))
	picker.add_theme_constant_override("sv_height", int(190 * UI.scale))
	picker.add_theme_constant_override("h_width", int(36 * UI.scale))
	picker.add_theme_constant_override("margin", 0)
	var es := EditorInterface.get_editor_settings()  # The same saved colors as in Godot.
	for p in es.get_project_metadata("color_picker", "presets", PackedColorArray()):
		picker.add_preset(p)
	for s in ["preset_added", "preset_removed"]:
		var save_presets := func(_c):
			es.set_project_metadata("color_picker", "presets", picker.get_presets())
		picker.connect(s, save_presets)
	picker.color_changed.connect(
		func(x):
			value = x
			look()
			changed.emit(x)
	)
	picker.visible = open
	add_child(picker)
	value = c
	picker.color = c
	look()


func toggle() -> void:
	open = not open
	picker.visible = open


func show_value(c: Color) -> void:
	if c.is_equal_approx(value):
		return
	value = c
	picker.color = c
	look()


func look() -> void:
	var solid := Color(value, 1)
	for s in ["normal", "hover", "pressed"]:
		bar.add_theme_stylebox_override(s, UI.box(solid, 12))
	code.text = "#" + value.to_html(value.a < 1)
	code.add_theme_color_override(
		"font_color", Color.BLACK if solid.get_luminance() > .45 else Color.WHITE
	)
