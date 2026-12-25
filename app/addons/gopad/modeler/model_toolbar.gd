@tool
extends RefCounted
# The bottom bar while reshaping. It shows only what fits what you picked.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
# quick ones; "Any color" opens the full picker
const SWATCHES := [
	"ef5b45",
	"e59a5c",
	"ffc93c",
	"74b84a",
	"3d8062",
	"4fa8d8",
	"8f86d8",
	"d8647f",
	"f4f1ec",
	"55535c"
]


static func tools(v: Control, done: Callable) -> Array:
	var kids := []  # icons only when there is little room
	var n: int = v.picks.size()
	var tight: bool = v.size.x < 1080 * UI.S or UI.phone
	if v.shape == null:
		kids.append(UI.label("  Tap the part to reshape  ", 16, UI.INK, true))
	# pick many: slide a finger over them, or take whole groups
	elif v.sweeping:
		kids.append(
			UI.label(
				(
					"  Slide over the %ss  " % v.kind
					if n == 0
					else "  %d %s%s  " % [n, v.kind, "" if n == 1 else "s"]
				),
				16,
				UI.INK,
				true
			)
		)
		# Swap picks all the others
		for t in [
			["All", "all"],
			["Grow", "grow"],
			["Loop", "loop"],
			["Same side", "side"],
			["Swap", "swap"],
			["None", "x"]
		]:
			if t[1] == "side" and v.kind != "face":
				continue
			var b := UI.button(t[0], t[1], v.pick_more.bind(t[0]))
			b.tooltip_text = t[0]
			b.disabled = n == 0 and not t[0] in ["All", "Swap"]
			kids.append(b)
		kids.append(UI.button("Finish", "check", v.set_sweeping.bind(false), "main"))
		return kids
	elif v.cutting:
		var small: bool = v.size.x < 800 * UI.S
		var spots: int = v.trail.size()
		if v.drawing:
			kids.append(
				UI.label(
					(
						"  Tap or draw a line  "
						if spots == 0
						else "  %d point%s  " % [spots, "" if spots == 1 else "s"]
					),
					16,
					UI.INK,
					true
				)
			)
		else:
			kids.append(
				UI.label(
					(
						"  Swipe across the %s  "
						% (
							"shape"
							if n == 0
							else "picked face" if n == 1 else "%d picked faces" % n
						)
					),
					16,
					UI.INK,
					true
				)
			)
		if spots == 0:
			for t in [["Straight", "cut", false], ["Draw", "path", true]]:
				var b := UI.button(
					"" if small else t[0],
					t[1],
					v.set_drawing.bind(t[2]),
					"on" if v.drawing == t[2] else ""
				)
				b.tooltip_text = t[0]
				kids.append(b)
		var s := UI.button(
			"" if small else "Snap", "snap", v.set_snap.bind(not v.snap), "on" if v.snap else ""
		)
		s.tooltip_text = "Snap"
		kids.append(s)
		if spots > 0:
			var t := UI.button("" if small else "Take back", "undo", v.take_back)
			t.tooltip_text = "Take back"
			kids.append(t)
			if spots > 2:
				var c := UI.button(
					"" if small else "Close outline", "loop", v.finish_cut.bind(true)
				)
				c.tooltip_text = "Close outline"
				kids.append(c)
			if spots > 1:
				var c := UI.button("Cut", "check", v.finish_cut, "main")
				c.tooltip_text = "Cut"
				kids.append(c)
			return kids
		kids.append(UI.button("Finish cutting", "check", v.set_cutting.bind(false), "main"))
		return kids
	elif n == 0:
		kids.append(
			UI.label(
				"  Tap %s  " % {"face": "a face", "edge": "an edge", "point": "a point"}[v.kind],
				16,
				UI.INK,
				true
			)
		)
		for t in [
			["Pick many", "sweep", v.set_sweeping.bind(true)],
			["Cut", "cut", v.set_cutting.bind(true)],
			["Snap", "snap", v.set_snap.bind(not v.snap)],
			["Export", "export", v.export],
			["Save as object", "keep", v.save_object],
			["Paint", "brush", v.paint_wanted.emit]
		]:
			# the whole object has its own Save
			if t[0] == ("Save as object" if v.making else "Paint"):
				continue
			var b := UI.button(
				"" if v.size.x < 800 * UI.S else t[0],
				t[1],
				t[2],
				"on" if t[0] == "Snap" and v.snap else ""
			)
			b.tooltip_text = t[0]
			kids.append(b)
	else:
		kids.append(
			UI.label(
				(
					"  %d %s%s  " % [n, v.kind, "" if n == 1 else "s"]
					if UI.phone or v.size.x > 800 * UI.S
					else "  %d " % n
				),
				16,
				UI.INK,
				true
			)
		)
		var many := UI.button("", "sweep", v.set_sweeping.bind(true))
		many.tooltip_text = "Pick many"
		kids.append(many)
		var face: bool = v.kind == "face"
		var one: bool = v.kind == "point" and n == 1
		for t in [
			["Pull", "pull"],
			["Shrink", "shrink"],
			["Move", "move"],
			["Turn", "turn"],
			["Resize", "size"]
		]:
			if (
				(not face and t[1] == "shrink")
				or (v.kind == "point" and t[1] == "pull")
				or (one and t[1] in ["turn", "size"])
			):
				continue
			var b := UI.button(
				"" if tight else t[0], t[1], v.use_tool.bind(t[1]), "on" if v.tool == t[1] else ""
			)
			b.tooltip_text = t[0]
			kids.append(b)
		if face or n > 1 or v.kind == "edge":
			var k := UI.button(
				"" if tight else "Cut", "cut", v.set_cutting.bind(true) if face else v.cut_picked
			)
			k.tooltip_text = "Cut"
			kids.append(k)
		if v.kind == "edge":
			var p := UI.button("" if tight else "Add point", "plus", v.add_points)
			p.tooltip_text = "Add point"
			kids.append(p)
		if face and n > 1:
			var j := UI.button("" if tight else "Connect", "link", v.connect_faces)
			j.tooltip_text = "Connect"
			kids.append(j)
		if face and n == 1:
			var m := UI.button("" if tight else "Mirror", "mirror", v.mirror)
			m.tooltip_text = "Mirror"
			kids.append(m)
		if face:
			var c := UI.button(
				"" if tight else "Color", "color", v.show_colors, "on" if v.coloring else ""
			)
			c.tooltip_text = "Color"
			kids.append(c)
		var d := UI.button("", "trash", v.delete)
		d.tooltip_text = "Delete"
		kids.append(d)
	var end := UI.button(
		"Arrange" if v.making else "Done", "move" if v.making else "check", done, "main"
	)
	end.tooltip_text = "Move, turn and add whole shapes" if v.making else "Done"
	kids.append(end)
	if n == 0 or not v.coloring:
		return kids
	var row := []
	for s in SWATCHES:
		var b := UI.button("", "", v.paint_faces.bind(Color(s)), "fill")
		b.tooltip_text = "#" + s
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, UI.box(Color(s), 12))
		row.append(b)
	var any := UI.button("Any color", "color", v.show_wheel, "on" if v.wheel else "fill")
	any.tooltip_text = "Any color"
	row.append(any)
	return [UI.row([UI.row(row), UI.row(kids)], true)]
