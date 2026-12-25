@tool
extends PanelContainer
# The project's files: folders you can open, make, fill and rename.

const UI := preload("res://addons/gopad/gui/ui_theme.gd")
const Ops := preload("res://addons/gopad/file_system/file_operations.gd")
const TYPES := {
	"tscn": ["Scene", "cube"],
	"scn": ["Scene", "cube"],
	"gd": ["Script", "code"],
	"tres": ["Resource", "panel"],
	"res": ["Resource", "panel"],
	"gdshader": ["Shader", "sun"],
	"png": ["Picture", "image"],
	"jpg": ["Picture", "image"],
	"jpeg": ["Picture", "image"],
	"webp": ["Picture", "image"],
	"svg": ["Picture", "image"],
	"wav": ["Sound", "sound"],
	"ogg": ["Sound", "sound"],
	"mp3": ["Sound", "sound"],
	"glb": ["3D model", "cube"],
	"gltf": ["3D model", "cube"],
	"fbx": ["3D model", "cube"],
	"ttf": ["Font", "text"],
	"otf": ["Font", "text"]
}

var shell: Control
var dir := "res://"
var picking := false
var picked := {}
var body: ScrollContainer
var footer := false


func _init() -> void:
	add_theme_stylebox_override("panel", UI.box(UI.PANEL, 24, 16, 14))


func wide() -> float:
	return minf(shell.area().x - (16 if UI.phone else 40) * UI.S, 690 * UI.S)


func page(
	title: String, back: Callable, tools: Array, content: Control, foot: Control = null
) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var top := []
	if back.is_valid():
		top.append(UI.button("", "back", back))
	var t := UI.label(title, 22, UI.INK, true)
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	top.append(t)
	top.append_array(tools)
	# nothing to go back to before a project is picked
	if not shell.choosing:
		top.append(UI.button("", "x", shell.sheet.hide))
	var kids := [UI.row(top)]
	body = null
	if content is ScrollContainer:
		body = content
	kids.append(content)
	if foot:
		kids.append(foot)
	footer = foot != null
	add_child(UI.row(kids, true))
	custom_minimum_size.x = wide()
	fit()
	reset_size()


# called again when the keyboard opens or the iPad turns
func fit() -> void:
	custom_minimum_size.x = wide()
	if is_instance_valid(body):
		body.custom_minimum_size.y = clampf(
			body.get_child(0).get_combined_minimum_size().y + 2,
			130 * UI.S,
			maxf(130 * UI.S, shell.room_y(190, 142 if footer else 90))
		)
	# a phone may have turned
	if UI.phone or shell.layout != laid:
		for g in find_children("*", "GridContainer", true, false):
			if g.has_meta("cell"):
				g.columns = columns()
	laid = shell.layout


var laid := ""


func columns() -> int:
	return UI.columns(wide() - 32 * UI.S)


func home() -> void:
	only_scenes = false
	list()


func home_scenes() -> void:
	only_scenes = true
	picking = false
	picked.clear()
	dir = "res://"
	list()


var only_scenes := false  # Scenes in the drop-down: every scene there is, to switch between


func scene_list() -> void:
	var v := VBoxContainer.new()
	var now: String = shell.root().scene_file_path if shell.root() else ""
	var main: String = Ops.main_scene()
	var parts := {"Levels": [], "Objects": []}
	for p in shell.files("res://", "tscn"):
		var k: Array = Ops.scene_kind(p)
		(
			parts[
				"Levels"
				if p == main or k[1] or k[0] == "" or not ClassDB.is_parent_class(k[0], "Node3D")
				else "Objects"
			]
			. append(p)
		)
	for t in parts:
		if parts[t].is_empty():
			continue
		var compare := func(a, b):
			return a == main if (a == main) != (b == main) else a.naturalnocasecmp_to(b) < 0
		parts[t].sort_custom(compare)
		v.add_child(UI.label("  " + t, 14, UI.SUB, true))
		var g := GridContainer.new()
		g.columns = columns()
		g.set_meta("cell", true)
		v.add_child(g)
		for p in parts[t]:
			var b := tile(p, false)
			g.add_child(b)
			if p == now:
				UI.style(b, "on")
				b.custom_minimum_size = UI.tile_size() * UI.S
			if p == main:
				var l := UI.label("Plays first", 12, UI.ACCENT, true)
				l.add_theme_stylebox_override("normal", UI.box(UI.PANEL, 8, 6, 2))
				l.position = Vector2(8, UI.tile_size().y - 54) * UI.S
				l.mouse_filter = MOUSE_FILTER_IGNORE
				b.add_child(l)
	if v.get_child_count() == 0:
		v.add_child(UI.label("No scenes yet. Tap New scene to make one.", 16, UI.SUB))
	page("Scenes", Callable(), [UI.button("New scene", "plus", new_page, "main")], UI.scroll(v))


func go(d: String) -> void:
	dir = d
	picked.clear()
	list()


# ---- The list ----
func list() -> void:
	if only_scenes:
		scene_list()
		return
	if not DirAccess.dir_exists_absolute(dir):
		dir = "res://"
	var g := GridContainer.new()
	g.columns = columns()
	g.set_meta("cell", true)
	for d in Ops.folders(dir):
		g.add_child(tile(d, true))
	for f in Ops.files(dir):
		g.add_child(tile(f, false))
	var content: Control = UI.scroll(g)
	if g.get_child_count() == 0:
		content = UI.scroll(
			UI.label(
				"This folder is empty. Tap New to add something, or move files here.", 16, UI.SUB
			)
		)
	var foot: Control = null
	if picking:
		var n := picked.size()
		foot = UI.row(
			[
				UI.label("  Tap files to pick them" if n == 0 else "  %d picked" % n, 16, UI.SUB),
				UI.gap()
			]
		)
		if n:
			foot.add_child(UI.button("Move", "folder", move_page.bind(picked.keys(), list), "fill"))
			foot.add_child(
				UI.button("Delete", "trash", delete_page.bind(picked.keys(), list), "fill")
			)
	var on_select := func():
		picking = not picking
		picked.clear()
		list()
	page(
		Ops.title(dir),
		Callable() if dir == "res://" else go.bind(dir.get_base_dir()),
		[
			UI.button("Done" if picking else "Select", "", on_select, "on" if picking else "fill"),
			UI.button("New", "plus", new_page, "main")
		],
		content,
		foot
	)


func tile(p: String, folder: bool) -> Button:
	var tap := func():
		if picking:
			if picked.has(p):
				picked.erase(p)
			else:
				picked[p] = true
			var y := body.scroll_vertical
			list()
			keep.call_deferred(y)
		elif folder:
			go(p)
		else:
			open(p)
	var b := UI.button("", "", tap, "tile")
	b.custom_minimum_size = UI.tile_size() * UI.S
	b.size_flags_horizontal = SIZE_EXPAND_FILL if UI.phone else SIZE_FILL
	b.set_meta("path", p)
	var t := TextureRect.new()
	t.texture = look(p, folder)
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.set_anchors_preset(PRESET_FULL_RECT)
	t.offset_bottom = -30 * UI.S
	t.offset_top = 8 * UI.S
	t.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(t)
	if folder:
		t.modulate = UI.ACCENT
	var l := UI.label(Ops.title(p), 14)
	l.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	l.offset_top = -30 * UI.S
	l.offset_left = 6 * UI.S
	l.offset_right = -6 * UI.S
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_child(l)
	if picking:
		if picked.has(p):
			UI.style(b, "on")
			b.custom_minimum_size = UI.tile_size() * UI.S
			var c := TextureRect.new()
			c.texture = UI.icon("check", 24)
			c.modulate = UI.ACCENT
			c.position = Vector2(UI.tile_size().x - 30, 6) * UI.S
			b.add_child(c)
	else:
		var m := UI.button("", "more", menu.bind(p, folder))
		m.size = Vector2(44, 40) * UI.S
		m.position = Vector2(UI.tile_size().x - 44, 0) * UI.S
		b.add_child(m)
	return b


func keep(y: int) -> void:
	if is_instance_valid(body):
		body.scroll_vertical = y


func look(p: String, folder: bool) -> Texture2D:
	if folder:
		return UI.icon("folder", 48)
	var t: Array = TYPES.get(p.get_extension().to_lower(), ["File", "text"])
	if t[0] == "Picture" and ResourceLoader.exists(p):
		var x := load(p) as Texture2D
		if x:
			return x
	if t[0] == "Scene":
		var k: Array = Ops.scene_kind(p)
		if ClassDB.is_parent_class(k[0], "Node3D"):
			return shell.picture(p)
		if ClassDB.is_parent_class(k[0], "CanvasItem"):
			return UI.icon("screen", 48)
	return UI.icon(t[1], 48)


func open(p: String) -> void:
	match TYPES.get(p.get_extension().to_lower(), ["File"])[0]:
		"Scene":
			shell.open_scene(p)
		"Script":
			shell.sheet.hide()
			shell.open_script(p)
		_:
			menu(p, false)


# ---- One file or folder ----
func menu(p: String, folder: bool) -> void:
	var kind: String = "Folder" if folder else TYPES.get(p.get_extension().to_lower(), ["File"])[0]
	var v := VBoxContainer.new()
	v.add_child(UI.label("  %s   %s" % [kind, p.trim_prefix("res://")], 15, UI.SUB))
	if folder:
		v.add_child(line("Open", "folder", go.bind(p)))
	elif kind in ["Scene", "Script"]:
		v.add_child(line("Open", TYPES[p.get_extension()][1], open.bind(p)))
	if (kind == "Scene" or kind == "3D model") and shell.can_place(p):
		var on_plus := func():
			shell.sheet.hide()
			shell.add_at = Vector2(-1, -1)
			shell.add_object(p, true)
		v.add_child(line("Put in this scene", "plus", on_plus))
	v.add_child(line("Rename", "text", rename_page.bind(p, folder)))
	v.add_child(line("Move to a folder", "folder", move_page.bind([p], menu.bind(p, folder))))
	if not folder:
		var on_copy := func():
			var to: String = Ops.make_copy(p)
			shell.toast("Copied" if to != "" else "Couldn't copy it")
			list()
		v.add_child(line("Make a copy", "copy", on_copy))
	v.add_child(line("Delete", "trash", delete_page.bind([p], menu.bind(p, folder))))
	page(Ops.title(p), list, [], UI.scroll(v))


func line(text: String, ic: String, cb: Callable, kind := "fill") -> Button:
	var b := UI.button(text, ic, cb, kind)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 52 * UI.S
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	return b


# Ask for a name. done gets the typed name and returns what is wrong with it, or "".
func ask(
	title: String,
	text: String,
	button: String,
	back: Callable,
	done: Callable,
	extra: Control = null
) -> void:
	var box := LineEdit.new()
	box.text = text
	box.placeholder_text = "Name"
	box.custom_minimum_size.y = 52 * UI.S
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	var why := UI.label("", 15, UI.BAD)  # a long one must not push the page off a phone
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size.x = 100 * UI.S
	why.hide()
	var go_on := func(_t = ""):
		var n := box.text.strip_edges()
		var e: String = "Type a name first" if Ops.clean(n) == "" else done.call(n)
		if e != "" and is_instance_valid(why):
			why.text = e
			why.show()
	box.text_submitted.connect(go_on)
	var v := UI.row([box, why], true)
	if extra:
		v.add_child(extra)
	# a keyboard leaves a phone on its side very little height
	if UI.wide:
		v.remove_child(box)
		var b := UI.button(button, "check", go_on, "main")
		var r := UI.row([box, b])
		v.add_child(r)
		v.move_child(r, 0)
	else:
		v.add_child(line(button, "check", go_on, "main"))
	page(title, back, [], v)
	box.grab_focus()
	box.select_all()


func rename_page(p: String, folder: bool) -> void:
	var on_rename := func(n):
		var to: String = p.get_base_dir().path_join(
			Ops.clean(n) + ("" if folder else "." + p.get_extension())
		)
		if to == p:
			list()
			return ""
		return moved({p: to}, "Renamed")
	ask("Rename", Ops.title(p), "Rename", menu.bind(p, folder), on_rename)


func moved(m: Dictionary, say: String) -> String:
	var e: String = shell.with_files(func(): return Ops.move(m))
	if e == "":
		picking = false
		picked.clear()
		shell.toast(say)
		list()
	return e


func move_page(paths: Array, back: Callable) -> void:
	var v := VBoxContainer.new()
	var put := func(d: String):
		var m := {}
		for p in paths:
			m[p] = d.path_join(p.get_file())
		var e := moved(m, "Moved to " + Ops.title(d))
		if e != "":
			shell.toast(e)
	var on_plus_2 := func():
		var on_make_it_and_2 := func(n):
			var d := dir.path_join(Ops.clean(n))
			if Ops.exists(d):
				return "That name is taken"
			DirAccess.make_dir_absolute(d)
			put.call(d)
			return ""
		ask("New folder", "", "Make it and move", move_page.bind(paths, back), on_make_it_and_2)
	v.add_child(line("New folder", "plus", on_plus_2))
	for d in ["res://"] + Ops.all_folders():
		var matches := func(p): return p.get_base_dir() == d
		if paths.any(func(p): return Ops.inside(d, p)) or paths.all(matches):
			continue
		var deep: int = d.trim_prefix("res://").count("/") + (0 if d == "res://" else 1)
		var pad := Control.new()
		pad.custom_minimum_size.x = deep * 26 * UI.S
		v.add_child(UI.row([pad, line(Ops.title(d), "folder", put.bind(d))]))
	page(
		"Move %s to" % (Ops.title(paths[0]) if paths.size() == 1 else "%d items" % paths.size()),
		back,
		[],
		UI.scroll(v)
	)


func delete_page(paths: Array, back: Callable) -> void:
	var one: String = Ops.title(paths[0]) if paths.size() == 1 else "%d items" % paths.size()
	var used: Array = Ops.users(paths)
	var v := VBoxContainer.new()
	var matches_2 := func(p): return DirAccess.dir_exists_absolute(p)
	var matches_3 := func(p): return Ops.inside(Ops.main_scene(), p)
	var notes := [
		"Everything inside goes too." if paths.any(matches_2) else "",
		(
			"Used by %s, which may stop working." % ", ".join(used.slice(0, 4).map(Ops.title))
			if used
			else ""
		),
		"This includes the scene your game starts with." if paths.any(matches_3) else "",
		Ops.bin_note()
	]
	for n in notes:
		if n != "":
			var l := UI.label(
				n, 16, UI.BAD if n.begins_with("Used") or n.begins_with("This inc") else UI.SUB
			)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(l)
	var on_trash := func():
		var e: String = shell.with_files(func(): return Ops.trash(paths))
		picking = false
		picked.clear()
		shell.toast(e if e != "" else "Deleted")
		list()
	v.add_child(UI.row([line("Keep", "back", back), line("Delete", "trash", on_trash, "main")]))
	page("Delete %s?" % one, back, [], v)


# ---- New things ----
func new_page() -> void:
	var v := VBoxContainer.new()
	if only_scenes:
		for s in Ops.SCENES:
			v.add_child(row(s[0], s[1], s[2], scene_page.bind(s[0])))
		page("New scene", list, [], UI.scroll(v))
		return
	var on_folder := func():
		var on_make_folder_2 := func(n):
			var d := dir.path_join(Ops.clean(n))
			if Ops.exists(d):
				return "That name is taken"
			DirAccess.make_dir_absolute(d)
			Ops.scan()
			go(d)
			return ""
		ask("New folder", "", "Make folder", new_page, on_make_folder_2)
	v.add_child(line("Folder", "folder", on_folder))
	v.add_child(UI.label("  Scenes", 14, UI.SUB, true))
	for s in Ops.SCENES:
		v.add_child(row(s[0], s[1], s[2], scene_page.bind(s[0])))
	v.add_child(UI.label("  Code", 14, UI.SUB, true))
	var on_code := func():
		var on_make_script_2 := func(n):
			var p := dir.path_join(Ops.clean(n) + ".gd")
			if Ops.exists(p):
				return "That name is taken"
			Ops.new_script(p)
			shell.sheet.hide()
			shell.open_script(p)
			return ""
		ask("New script", "", "Make script", new_page, on_make_script_2)
	v.add_child(line("Script", "code", on_code))
	page("New in " + Ops.title(dir), list, [], UI.scroll(v))


func row(text: String, ic: String, note: String, cb: Callable) -> Button:
	var b := line(text, ic, cb)
	var l := UI.label(note, 14, UI.SUB)
	l.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	l.offset_left = 150 * UI.S
	l.offset_right = -12 * UI.S
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(l)
	return b


func scene_page(kind: String) -> void:
	var on_make_scene := func(n):
		var p := dir.path_join(Ops.clean(n) + ".tscn")
		if Ops.exists(p):
			return "That name is taken"
		# an object you are making asks first
		if shell.made == "":
			shell.save()
		if not Ops.new_scene(kind, p, n):
			return "Couldn't make the scene"
		shell.open_scene(p)
		return ""
	ask("New " + kind, "", "Make scene", new_page, on_make_scene)
