@tool
extends "res://tools/test_iphone.gd"
# The tools on a phone: Reshape, Paint, Collision, Make and the editors for single kinds of nodes. Run with --gopad-iphone --iphone2.

func run_ipad() -> void:
	var f: Control = g.frame; var r: Node = g.root(); f.scale_pick = 4; f.index = 1; var c: Node = r.get_node("Crate 3"); var made := {}
	for t in ["AnimationPlayer", "AnimatedSprite3D", "Path3D", "CollisionShape3D"]: g.add_node(t, r); await wait(3); made[t] = g.sel
	for up in [true, false]:
		var t := "up_" if up else "side_"; await turn(up); g.select(c); await wait(4)
		g.reshape(); await wait(8); g.vm.open(g.vm.parts[0]); g.vm.show_kinds(); g.vm.picks = [0]; g.vm.changed.emit(); await fits(t + "reshape", g.stage); ok(t + "reshape: nothing over Faces, Edges, Points", not g.vm.kinds.get_global_rect().intersects(card_of(g.play_b).get_global_rect())); await shot("pt_%sreshape" % t); g.vm.show_colors(); await fits(t + "face colors", g.bar); await shot("pt_%scolors" % t); g.vm.show_wheel(); await fits(t + "color wheel", g.vm); await shot("pt_%swheel" % t); g.vm.show_wheel(); g.vm.show_colors(); g.end_reshape()
		for e in [["paint", g.PAINT, c], ["collision", "res://addons/gopad/editors/collide.gd", c]]: g.select(e[2]); g.open_editor(e[1], e[2]); await wait(8); await fits(t + e[0], g.hud); await shot("pt_%s%s" % [t, e[0]]); await apart(t + e[0]); g.close_editor()
		for k in made:
			var n: Node = made[k]; g.select(n); var list: Array = g.Editors.for_node(n); if list.is_empty(): say("no editor for " + k); continue
			g.open_editor(list[0][2], n); await wait(8); await fits(t + k, g.hud); await shot("pt_%s%s" % [t, k])
			if k == "AnimationPlayer" and up: g.editor.new_anim("Open"); 
			if k == "AnimationPlayer": g.select(c); await wait(4); g.editor.add_key(c, "position"); await wait(6); await fits(t + "keys", g.hud); await shot("pt_%skeys" % t); g.editor.sheet("home"); await wait(4); await fits(t + "animations page", g.sheet); g.sheet.hide()
			g.close_editor()
	g.open_make(); await wait(12); await fits("make", g.sheet); await shot("pt_make"); g.start_making("Cube"); await wait(20)
	for up in [true, false]: await turn(up); await fits("making", g.stage); await apart("making"); await shot("pt_making_%s" % up)
	# The whole object shows, on every phone, both ways up
	for i in f.list.size():
		f.index = i
		for up in [true, false]:
			var t: String = "%s %s: " % [f.list[i].name, "upright" if up else "sideways"]; await turn(up)
			if not g.vm.visible: g.select(g.root().get_child(0)); g.reshape(); await wait(6)
			clear(t + "after turning", g.vm); g.vm.find(); await wait(3); clear(t + "reshape", g.vm); if i in [1, f.list.size() - 1]: await shot("pt_view_%d%s" % [mini(i, 2), "up" if up else "side"])
			g.vm.picks = [face_up()]; g.vm.changed.emit(); g.vm.make_room(); await g.get_tree().create_timer(.3).timeout; var a: Dictionary = g.vm.arrows(); var mid: Vector2 = g.vm.cam.unproject_position(g.vm.heart()); ok(t + "arrow is free", not a.is_empty() and a.values().all(func(x): return g.vm.gap().has_point(x.at) and x.at.distance_to(mid) > 36), [a, mid]); await apart(t + "top row"); ok(t + "the switch has its own place", not [card_of(g.pill), g.undo_card, card_of(g.play_b)].any(func(c): return c.get_global_rect().intersects(g.vm.kinds.get_global_rect())), g.vm.kinds.get_global_rect()); clear(t + "with an arrow", g.vm)
			if i == 1: await shot("pt_arrow_%s" % up)
			g.vm.paint_faces(Color.RED); await wait(2); g.undo(); await wait(8); ok(t + "room for Redo", g.redo_b.visible and not [card_of(g.pill), g.undo_card, card_of(g.play_b)].any(func(c): return c.get_global_rect().intersects(g.vm.kinds.get_global_rect())), [g.undo_card.get_global_rect(), card_of(g.pill).get_global_rect(), g.vm.kinds.get_global_rect()]); await apart(t + "with Redo")
			g.end_reshape(); await wait(3); clear(t + "arrange", g.v3); g.v3.find(); clear(t + "found again", g.v3)
	f.index = 1; await turn(true)
	# Drawn cuts, pulling edges, the way back and the warning
	for up in [true, false]:
		var t := "up_" if up else "side_"; await turn(up); var v: Control = g.vm
		if not v.visible: g.select(g.root().get_child(0)); g.reshape(); await wait(8)
		v.use_kind("face"); v.set_cutting(true); v.set_drawing(true); await fits(t + "draw", g.stage); await shot("pt_%sdraw" % t)
		var top := face_up(); for p in [Vector3(-.2, 0, -.2), Vector3(.2, 0, -.2), Vector3(.2, 0, .2)]: v.trail.append(v.Knife.on_face(top, v.shape.center(top) + p))
		v.changed.emit(); v.overlay.queue_redraw(); await fits(t + "drawn points", g.stage); await shot("pt_%sdrawn" % t); v.set_cutting(false)
		v.use_kind("edge"); v.picks = [v.shape.edges()[0]]; v.use_tool("pull"); await fits(t + "pull an edge", g.stage); await shot("pt_%sedge" % t); v.use_kind("face")
		v.picks = [0, 1]; v.changed.emit(); await fits(t + "connect", g.stage); v.picks = []; v.changed.emit()
		var was: Vector3 = v.target; v.target = Vector3(0, 60, 0); v.aim(); await g.get_tree().create_timer(.5).timeout; ok(t + "a way back shows up", g.find_b.visible); await fits(t + "way back", g.find_b); ok(t + "way back is clear of the switch", not g.find_b.get_global_rect().intersects(v.kinds.get_global_rect()), [g.find_b.get_global_rect(), v.kinds.get_global_rect()]); await shot("pt_%slost" % t); v.target = was; v.aim(); await g.get_tree().create_timer(.5).timeout
		f.quit(); await wait(8); ok(t + "closing asks", g.sheet.visible and find("Throw this object away", g.sheet) != null); await fits(t + "warning", g.sheet); await shot("pt_%swarn" % t); await b_in("Keep editing"); await wait(4)
	say("DONE fails=%d" % fails); g.get_tree().quit()

func face_up() -> int:
	for i in g.vm.shape.faces.size(): if g.vm.shape.normal(i).y > .9: return i
	return 0
func clear(what: String, v: Control) -> void: # nothing covers the object
	var r: Rect2 = v.on_glass(v.bounds(g.root())); var over := [card_of(g.pill), card_of(g.play_b), g.bar] + ([v.kinds] if v == g.vm else [])
	ok(what, Rect2(Vector2.ZERO, g.size).encloses(r) and minf(r.size.x, r.size.y) > 90 and not over.any(func(c): return c.is_visible_in_tree() and c.get_global_rect().intersects(r)), [r, over.map(func(c): return c.get_global_rect())])
