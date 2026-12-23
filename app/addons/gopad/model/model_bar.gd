@tool
extends RefCounted
# The bottom bar while reshaping. It shows only what fits what you picked.

const UI := preload("res://addons/gopad/ui.gd")

static func tools(v: Control, done: Callable) -> Array:
	var kids := []; var n: int = v.picks.size()
	if v.shape == null: kids.append(UI.label("  Tap the part to reshape  ", 16, UI.INK, true))
	elif n == 0: kids.append(UI.label("  Tap a face  ", 16, UI.INK, true))
	else:
		kids.append(UI.label("  %d face%s  " % [n, "" if n == 1 else "s"], 16, UI.INK, true))
		for t in [["Pull", "pull"], ["Move", "move"]]: kids.append(UI.button(t[0], t[1], v.use_tool.bind(t[1]), "on" if v.tool == t[1] else ""))
	kids.append(UI.button("Done", "check", done, "main"))
	return kids
