@tool
extends "res://addons/gopad/files_panel.gd"
# The pages of Animate: choosing and changing animations, and what a new key can hold.

const Num := preload("res://addons/gopad/settings_panel.gd").Num
const PickFile := preload("res://addons/gopad/pick_file.gd")
const Pose := preload("res://addons/gopad/editors/anim_pose.gd")
const LOOPS := [["Play once", "right"], ["Loop", "loop"], ["Back and forth", "slide"]]
var ed: Control

func home() -> void:
	var v := VBoxContainer.new(); var a: Animation = ed.anim()
	var flow := HFlowContainer.new(); for s in ["h_separation", "v_separation"]: flow.add_theme_constant_override(s, int(6 * UI.S))
	for n in ed.names(): flow.add_child(UI.button(n, "film", func(): ed.choose(n); home(), "on" if n == ed.cur else "fill"))
	v.add_child(flow)
	if a:
		v.add_child(part("Change " + ed.cur))
		v.add_child(wide_row([UI.button("Rename", "text", rename, "fill"), UI.button("Copy", "copy", func(): ed.copy_anim(); home(), "fill"), UI.button("Delete", "trash", func(): ed.delete_anim(); home(), "fill")]))
		v.add_child(UI.row([number("Length in seconds", a.length, .1, .1, ed.set_length), number("Speed of them all", ed.node.speed_scale, .1, .1, ed.set_speed)]))
		var ls := []
		for i in 3: ls.append(UI.button(LOOPS[i][0], LOOPS[i][1], func(): ed.set_loop(i); home(), "on" if a.loop_mode == i else "fill"))
		v.add_child(wide_row(ls))
		var auto := CheckButton.new(); auto.text = "Play when the game starts"; auto.focus_mode = FOCUS_NONE; auto.custom_minimum_size.y = 46 * UI.S; auto.button_pressed = ed.node.autoplay == ed.cur; auto.toggled.connect(ed.set_auto); v.add_child(auto)
		v.add_child(part("How do I play it?")); var code := "$%s.play(\"%s\")" % [ed.node.name if String(ed.node.name).is_valid_ascii_identifier() else "\"%s\"" % ed.node.name, ed.cur]
		var c := UI.label(code, 16); c.add_theme_font_override("font", EditorInterface.get_base_control().get_theme_font("source", "EditorFonts")); c.clip_text = true; c.size_flags_horizontal = SIZE_EXPAND_FILL
		var holder: Node = ed.node.get_parent() if ed.node != shell.root() else ed.node
		v.add_child(UI.row([c, UI.button("Copy line", "copy", func(): DisplayServer.clipboard_set(code); shell.toast("Copied"), "fill")]))
		v.add_child(UI.label("Put this line in the script of %s, where it should start." % holder.name, 14, UI.SUB))
		if UI.phone: v.get_child(-1).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page("Animations", Callable(), [UI.button("New", "plus", new_page, "main")], UI.scroll(v))

func part(t: String) -> Label: return UI.label(t, 15, UI.SUB, true)
func wide_row(kids: Array) -> Control:
	for k in kids:
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		if UI.phone and not UI.wide and k is Button: k.icon = null
	return UI.row(kids)
func number(label: String, v: float, step: float, low: float, cb: Callable) -> Control:
	var n := Num.new(); n.step = step; n.low = low; n.setup(label); n.show_value(v); n.changed.connect(cb); return n

func rename() -> void:
	ask("Rename", ed.cur.get_file(), "Rename", home, func(t):
		var e: String = ed.rename_anim(t)
		if e == "": home()
		return e)
func new_page() -> void:
	var flow := HFlowContainer.new(); for t in ed.ideas(): flow.add_child(UI.button(t, "", func(): ed.new_anim(t); shell.sheet.hide(), "fill"))
	ask("New animation", "", "Make it", home if ed.anim() else Callable(), func(t):
		var e: String = ed.new_anim(t)
		if e == "": shell.sheet.hide()
		return e, UI.row([part("Or take one of these"), flow], true))

# ---- Adding a key ----
func key_page(n: Node) -> void:
	if n == null: objects(); return
	var v := VBoxContainer.new(); var g := grid()
	for p in ed.common(n): g.add_child(cell(p[0], p[1], func(): shell.sheet.hide(); p[2].call()))
	v.add_child(g)
	v.add_child(line("Something else about it", "more", all_page.bind(n)))
	v.add_child(line("Call a function", "code", calls_page.bind(n)))
	v.add_child(line("Play a sound", "sound", func(): PickFile.pick(shell, "Sound", func(f): ed.add_sound(f[0]))))
	page("Key for %s at %s s" % [n.name, str(snappedf(ed.time, .01))], Callable(), [UI.button("Other object", "nodes", objects, "fill")], UI.scroll(v))
func grid() -> GridContainer: var g := GridContainer.new(); g.columns = 3 if wide() > 560 * UI.S else 2; return g
func cell(t: String, ic: String, cb: Callable) -> Button: return line(t, ic, cb)

func objects() -> void:
	var v := VBoxContainer.new(); var r: Node = shell.root()
	for n in [r] + r.find_children("*", "", true, false):
		if n == ed.node or (n != r and n.owner != r): continue
		var b := line("     ".repeat(mini(4, r.get_path_to(n).get_name_count() if n != r else 0)) + String(n.name), "", func(): shell.jump_to(n); key_page(n)); b.icon = shell.node_icon(n.get_class()); v.add_child(b)
	page("Which one should change?", Callable(), [], UI.scroll(v))

func all_page(n: Node) -> void:
	var g := grid()
	for p in n.get_property_list():
		if ed.keyable(n, p.name) and p.usage & PROPERTY_USAGE_EDITOR and p.type != TYPE_OBJECT: g.add_child(cell(Pose.word(p.name, n), "", func(): shell.sheet.hide(); ed.add_key(n, p.name)))
	page("What should change?", key_page.bind(n), [], UI.scroll(g))

func calls_page(n: Node) -> void:
	var v := VBoxContainer.new(); var s: Script = n.get_script(); var mine := []
	if s: for m in s.get_script_method_list(): if not m.name.begins_with("_") and not m.name.begins_with("@") and m.args.is_empty() and not m.name in mine: mine.append(m.name)
	for m in mine: v.add_child(line(m + "()", "code", func(): shell.sheet.hide(); ed.add_call(n, m)))
	if mine.is_empty(): v.add_child(UI.label("%s has no functions of its own to call. Only ones that need nothing in the brackets show here." % n.name, 15, UI.SUB)); v.get_child(0).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(part("Always there"))
	for m in ["show", "hide", "play", "stop", "restart", "queue_free"]: if n.has_method(m) and not m in mine: v.add_child(line(m + "()" + ("   takes it out of the game" if m == "queue_free" else ""), "code", func(): shell.sheet.hide(); ed.add_call(n, m)))
	page("Call a function", key_page.bind(n), [], UI.scroll(v))
