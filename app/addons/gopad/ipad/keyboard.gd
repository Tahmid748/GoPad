# SPDX-License-Identifier: MIT
# This file can run inside games, so it is MIT, unlike the rest of GoPad. See LICENSING.md.
@tool
extends PanelContainer
# A stand-in for the iPad's on-screen keyboard. It opens when a text field gets focus.
# Used by iPad Mode and by games playing inside it, so it must not depend on the editor.

const LETTERS := ["qwertyuiop<", "asdfghjkl\n", "^zxcvbnm,.^"]
const NUMBERS := ["1234567890<", "@#$&*()'\"\n", "~%-+=/;:,.~"]
const SYMBOLS := ["1234567890<", "_^[]{}|\\\n", "~<>§!?€£¥~"]

var enabled := true
var height := 0.0
var layer := "abc"
var shift := false
var held := 0.0
var rows: VBoxContainer
var slide := 0.0
var dismissed: Control

func _init() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	var back := style(Color("2b2b2e"), 0, 8); back.content_margin_bottom = 16; add_theme_stylebox_override("panel", back)
	rows = VBoxContainer.new(); add_child(rows); hide()

func style(c: Color, r: float, pad: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new(); b.bg_color = c; b.set_corner_radius_all(int(r)); b.set_content_margin_all(pad); return b

func field() -> Control:
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit and f.editable and f.is_editing(): return f
	if f is TextEdit and f.editable: return f
	return null

func full_height() -> float:
	var s := get_viewport().get_visible_rect().size
	return s.y * (.42 if s.x > s.y else .27)

func _process(dt: float) -> void:
	var f := field()
	if f != dismissed: dismissed = null
	var want := enabled and f != null and dismissed == null
	if want and not visible: layer = "abc"; shift = false; draw_rows(); show()
	slide = move_toward(slide, 1.0 if want else 0.0, dt * 5.0)
	var s := get_viewport().get_visible_rect().size
	height = full_height() if want else 0.0
	size = Vector2(s.x, full_height()); position = Vector2(0, s.y - full_height() * ease(slide, .4))
	if slide == 0.0: hide()
	if held > 0.0:
		held += dt
		if held > .55: held -= .07; send(KEY_BACKSPACE)

func draw_rows() -> void:
	for c in rows.get_children(): rows.remove_child(c); c.queue_free()
	var k := full_height(); rows.add_theme_constant_override("separation", int(k * .025))
	for line in {"abc": LETTERS, "123": NUMBERS, "#+=": SYMBOLS}[layer]:
		var r := HBoxContainer.new(); r.size_flags_vertical = SIZE_EXPAND_FILL; r.add_theme_constant_override("separation", int(k * .025)); rows.add_child(r)
		if line.ends_with("\n"): var pad := Control.new(); pad.size_flags_horizontal = SIZE_EXPAND_FILL; pad.size_flags_stretch_ratio = .35; r.add_child(pad)
		for c: String in line:
			match c:
				"<" when line.ends_with("<"): var b := key(r, "delete", 1.35, true); b.button_down.connect(func(): send(KEY_BACKSPACE); held = .01); b.button_up.connect(func(): held = 0.0)
				"\n": key(r, "return", 1.8, true).pressed.connect(send.bind(KEY_ENTER))
				"^" when layer == "abc": key(r, "shift", 1.3, not shift).pressed.connect(func(): shift = not shift; draw_rows())
				"~" when layer != "abc": key(r, "#+=" if layer == "123" else "123", 1.3, true).pressed.connect(func(): layer = "#+=" if layer == "123" else "123"; draw_rows())
				_:
					var t := c.to_upper() if shift else c
					key(r, t).pressed.connect(func(): send(KEY_NONE, t); if shift: shift = false; draw_rows())
	var last := HBoxContainer.new(); last.size_flags_vertical = SIZE_EXPAND_FILL; last.add_theme_constant_override("separation", int(k * .025)); rows.add_child(last)
	var flip := func(): layer = "123" if layer == "abc" else "abc"; draw_rows()
	var name := ".?123" if layer == "abc" else "ABC"
	key(last, name, 1.5, true).pressed.connect(flip)
	key(last, "space", 7).pressed.connect(send.bind(KEY_NONE, " "))
	key(last, name, 1.5, true).pressed.connect(flip)
	key(last, "hide", 1.3, true).pressed.connect(dismiss)

func dismiss() -> void:
	var f := field()
	if f is LineEdit: f.unedit()
	if f: f.release_focus()

func key(r: Control, t: String, wide := 1.0, dark := false) -> Button:
	var b := Button.new(); b.text = t; b.focus_mode = FOCUS_NONE; b.clip_text = true
	b.size_flags_horizontal = SIZE_EXPAND_FILL; b.size_flags_stretch_ratio = wide; b.custom_minimum_size = Vector2(8, 8)
	var c := Color("464649") if dark else Color("6d6d70")
	for s in [["normal", c], ["hover", c], ["pressed", Color("a5a5a8")], ["hover_pressed", Color("a5a5a8")]]: b.add_theme_stylebox_override(s[0], style(s[1], 7, 2))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]: b.add_theme_color_override(s, Color.WHITE)
	b.add_theme_font_size_override("font_size", int(full_height() * (.075 if t.length() == 1 else .046)))
	r.add_child(b); return b

func send(k: Key, text := "") -> void:
	for down in [true, false]:
		var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = down
		if text != "": e.unicode = text.unicode_at(0)
		get_viewport().push_input(e, true)
