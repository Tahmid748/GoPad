@tool
extends RefCounted
# The bottom bar while reshaping. It shows only what fits what you picked.

const UI := preload("res://addons/gopad/ui.gd")
const SWATCHES := ["ef5b45", "e59a5c", "ffc93c", "74b84a", "3d8062", "4fa8d8", "8f86d8", "d8647f", "f4f1ec", "55535c"] # quick ones; "Any color" opens the full picker

static func tools(v: Control, done: Callable) -> Array:
	var kids := []; var n: int = v.picks.size(); var tight: bool = v.size.x < 1080 * UI.S # icons only when there is little room
	if v.shape == null: kids.append(UI.label("  Tap the part to reshape  ", 16, UI.INK, true))
	elif n == 0:
		kids.append(UI.label("  Tap %s  " % {"face": "a face", "edge": "an edge", "point": "a point"}[v.kind], 16, UI.INK, true))
		for t in [["Snap", "snap", v.set_snap.bind(not v.snap)], ["Export", "export", v.export], ["Save as object", "keep", v.save_object]]:
			if v.making and t[0] == "Save as object": continue # the whole object has its own Save
			var b := UI.button("" if v.size.x < 800 * UI.S else t[0], t[1], t[2], "on" if t[0] == "Snap" and v.snap else ""); b.tooltip_text = t[0]; kids.append(b)
	else:
		kids.append(UI.label("  %d %s%s  " % [n, v.kind, "" if n == 1 else "s"], 16, UI.INK, true))
		var face: bool = v.kind == "face"; var one: bool = v.kind == "point" and n == 1
		for t in [["Pull", "pull"], ["Shrink", "shrink"], ["Move", "move"], ["Turn", "turn"], ["Resize", "size"]]:
			if (not face and t[1] in ["pull", "shrink"]) or (one and t[1] in ["turn", "size"]): continue
			var b := UI.button("" if tight else t[0], t[1], v.use_tool.bind(t[1]), "on" if v.tool == t[1] else ""); b.tooltip_text = t[0]; kids.append(b)
		if face and n == 1:
			var m := UI.button("" if tight else "Mirror", "mirror", v.mirror); m.tooltip_text = "Mirror"; kids.append(m)
		if face:
			var c := UI.button("" if tight else "Color", "color", v.show_colors, "on" if v.coloring else ""); c.tooltip_text = "Color"; kids.append(c)
		var d := UI.button("", "trash", v.delete); d.tooltip_text = "Delete"; kids.append(d)
	kids.append(UI.button("Done", "check", done, "main"))
	if n == 0 or not v.coloring: return kids
	var row := []
	for s in SWATCHES:
		var b := UI.button("", "", v.paint_faces.bind(Color(s)), "fill"); b.tooltip_text = "#" + s; b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for st in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st, UI.box(Color(s), 12))
		row.append(b)
	var any := UI.button("Any color", "color", v.show_wheel, "on" if v.wheel else "fill"); any.tooltip_text = "Any color"; row.append(any)
	return [UI.row([UI.row(row), UI.row(kids)], true)]
