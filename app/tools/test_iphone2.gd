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
	say("DONE fails=%d" % fails); g.get_tree().quit()
