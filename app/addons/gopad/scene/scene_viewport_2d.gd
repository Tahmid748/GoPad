@tool
extends "res://addons/gopad/scene/scene_viewport.gd"
## Viewport for 2D nodes and the game's interface.

var port: SubViewport
var peek: SubViewport
var peek_cam: Camera3D
var back: TextureRect
var shift := Vector2.ZERO
var scl := 1.0
var ed := {}
var layers := {}
var fitted := false


func _init() -> void:
	super()
	var bg := ColorRect.new()
	bg.color = Color("151d2e")
	bg.set_anchors_preset(PRESET_FULL_RECT)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)
	peek = SubViewport.new()
	peek_cam = Camera3D.new()
	peek_cam.cull_mask = (1 << 20) - 1
	peek.add_child(peek_cam)
	add_child(peek)
	back = TextureRect.new()
	back.mouse_filter = MOUSE_FILTER_IGNORE
	back.modulate = Color(1, 1, 1, .55)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(back)
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_preset(PRESET_FULL_RECT)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	port = SubViewport.new()
	port.transparent_bg = true
	port.gui_disable_input = true
	port.disable_3d = true
	box.add_child(port)
	add_child(box)
	make_overlay()


func screen() -> Vector2:
	return Vector2(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height")
	)


func set_root(r: Node) -> void:
	for l in layers:
		RenderingServer.viewport_remove_canvas(port.get_viewport_rid(), layers[l])
	layers.clear()
	root = r
	if live():
		port.world_2d = r.get_viewport().find_world_2d()
		var c := r.find_children("*", "Camera3D", true, false)
		if c or r is Node3D:
			peek.world_3d = r.get_viewport().find_world_3d()
		peek.size = screen()
		back.texture = peek.get_texture()
		back.visible = not c.is_empty()
		if c:
			peek_cam.global_transform = (
				c[0].global_transform if c[0].is_inside_tree() else c[0].transform
			)
			peek_cam.fov = c[0].fov
			var who = c[0].owner if c[0].owner != root else c[0].get_parent()
			if who is CharacterBody3D:
				peek_cam.look_at_from_position(
					who.global_position + Vector3(4.1, 4.9, 7.6), who.global_position + Vector3.UP
				)
			peek_cam.current = true
	apply()


func fit() -> void:
	var m := Vector2(40, 84) * UI.scale
	scl = minf((size.x - m.x * 2) / screen().x, (size.y - m.y * 2) / screen().y)
	shift = (size - screen() * scl) / 2
	apply()


func apply() -> void:
	port.global_canvas_transform = xf()
	back.position = shift
	back.size = screen() * scl
	overlay.queue_redraw()


func xf() -> Transform2D:
	return Transform2D(0, Vector2(scl, scl), 0, shift)


func _process(dt: float) -> void:
	super(dt)
	if not visible or not live():
		return
	var now := {}
	for l: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		if l.visible:
			now[l.get_instance_id()] = l
	for id in layers.keys():
		if not now.has(id):
			RenderingServer.viewport_remove_canvas(port.get_viewport_rid(), layers[id])
			layers.erase(id)
	for id in now:
		var l: CanvasLayer = now[id]
		if not layers.has(id):
			layers[id] = l.get_canvas()
			RenderingServer.viewport_attach_canvas(port.get_viewport_rid(), l.get_canvas())
			RenderingServer.viewport_set_canvas_stacking(
				port.get_viewport_rid(), l.get_canvas(), l.layer, l.get_index()
			)
		RenderingServer.viewport_set_canvas_transform(
			port.get_viewport_rid(), l.get_canvas(), l.get_final_transform()
		)


func look(d: Vector2) -> void:
	pan(d)


func pan(d: Vector2) -> void:
	shift += d
	apply()


func zoom(f: float, at: Vector2) -> void:
	var n := clampf(scl * f, .1, 6.0)
	shift = at - (at - shift) * n / scl
	scl = n
	apply()


func rect_of(n: Node) -> Rect2:
	var r := Rect2()
	if n is Control:
		r = n.get_global_rect()
	elif n is Sprite2D and n.texture:
		r = n.get_global_transform() * n.get_rect()
	elif n is AnimatedSprite2D and first_frame(n):
		var s: Vector2 = first_frame(n).get_size()
		r = n.get_global_transform() * Rect2(n.offset - (s / 2 if n.centered else Vector2.ZERO), s)
	elif n is TileMapLayer and n.tile_set and n.get_used_rect().has_area():
		var u: Rect2i = n.get_used_rect()
		var e := u.end - Vector2i.ONE
		var t := Rect2(n.map_to_local(u.position), Vector2.ZERO)
		for c in [e, Vector2i(e.x, u.position.y), Vector2i(u.position.x, e.y)]:
			t = t.expand(n.map_to_local(c))
		var h := Vector2(n.tile_set.tile_size) / 2
		r = n.get_global_transform() * t.grow_individual(h.x, h.y, h.x, h.y)
	elif n is Node2D and Outlines.rect2(n).size != Vector2.ZERO:
		r = n.get_global_transform() * Outlines.rect2(n)
	elif n is Node2D:
		r = Rect2(n.global_position - Vector2(24, 24), Vector2(48, 48))
	var l: CanvasLayer = n.get_canvas_layer_node() if n is CanvasItem else null
	return xf() * ((l.get_final_transform() * r) if l else r)


## The picture it shows now.
func first_frame(n: AnimatedSprite2D) -> Texture2D:
	return (
		n.sprite_frames.get_frame_texture(n.animation, n.frame)
		if (
			n.sprite_frames
			and n.sprite_frames.has_animation(n.animation)
			and n.frame < n.sprite_frames.get_frame_count(n.animation)
		)
		else null
	)


## A tile layer covers a lot, but only its tiles can be tapped.
func on_tile(n: Node, p: Vector2) -> bool:
	if not n is TileMapLayer or n.tile_set == null or not n.get_used_rect().has_area():
		return true
	var l: CanvasLayer = n.get_canvas_layer_node()
	var x: Transform2D = (
		xf() * (l.get_final_transform() if l else Transform2D()) * n.get_global_transform()
	)
	return n.get_cell_source_id(n.local_to_map(x.affine_inverse() * p)) != -1


func pick(p: Vector2) -> Node:
	var mark: Node = Outlines.icon_at(self, p)
	if mark:
		return mark
	var list := root.find_children("*", "CanvasItem", true, false)
	list.reverse()
	for n in list:
		if (
			n.owner == root
			and not locked(n)
			and (n.visible or n == sel)
			and rect_of(n).grow(6 * UI.scale).has_point(p)
			and on_tile(n, p)
			and Outlines.over(self, n, p)
		):
			return n
	return null


## A finger on a level of tiles moves the view, unless the layer is chosen.
func can_drag(n: Node) -> bool:
	return (
		not (n is Control and n.get_parent() is Container) and not (n is TileMapLayer and n != sel)
	)


func state(n: Node) -> Dictionary:
	if n is Control:
		return {
			"offset_left": n.offset_left,
			"offset_top": n.offset_top,
			"offset_right": n.offset_right,
			"offset_bottom": n.offset_bottom
		}
	return {"position": n.position}


func handles() -> Dictionary:
	if not has_sel() or not sel is Control or locked(sel) or not can_drag(sel):
		return {}
	return {"size": in_view(rect_of(sel).end + Vector2(14, 14) * UI.scale)}


func handle_at(p: Vector2) -> String:
	var h := handles()
	return "size" if h and h.size.distance_to(p) < 27 * UI.scale else ""


func start_edit(p: Vector2, mode: String) -> void:
	ed = {
		"mode": mode,
		"at": p,
		"pos": sel.position,
		"size": sel.size if sel is Control else Vector2.ZERO
	}


func edit(p: Vector2) -> void:
	var d: Vector2 = (p - ed.at) / scl
	ed.erase("gx")
	ed.erase("gy")
	if ed.mode == "size":
		var s: Vector2 = ed.size + d
		sel.size = (s.snapped(Vector2(4, 4)) if snap else s).max(Vector2(16, 16))
		tip = "%d x %d" % [sel.size.x, sel.size.y]
	else:
		var n: Vector2 = ed.pos + d
		if snap:
			n = n.snapped(Vector2(4, 4))
		if snap and sel is Control and not sel.get_parent() is Control:
			var c := screen() / 2
			if absf(n.x + ed.size.x / 2 - c.x) < 10:
				n.x = c.x - ed.size.x / 2
				ed.gx = c.x
			if absf(n.y + ed.size.y / 2 - c.y) < 10:
				n.y = c.y - ed.size.y / 2
				ed.gy = c.y
		sel.position = n
	tip_at = in_view(Vector2(rect_of(sel).get_center().x, rect_of(sel).position.y - 12 * UI.scale))


func paint() -> void:
	var f := Rect2(shift, screen() * scl)
	overlay.draw_rect(f, Color(1, 1, 1, .5), false, 2 * UI.scale)
	overlay.draw_string(
		UI.font(),
		f.position + Vector2(2, -8) * UI.scale,
		"Game screen",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		int(14 * UI.scale),
		UI.SUB
	)
	Outlines.paint(self)
	if is_instance_valid(guest) and "own_handles" in guest:
		return
	if not has_sel() or not sel is CanvasItem:
		return
	var r := rect_of(sel)
	overlay.draw_rect(r, UI.ACCENT, false, 2 * UI.scale)
	if not one.is_empty() and one.kind == "edit":
		if ed.has("gx"):
			overlay.draw_line(
				xf() * Vector2(ed.gx, 0), xf() * Vector2(ed.gx, screen().y), UI.ACCENT, UI.scale
			)
		if ed.has("gy"):
			overlay.draw_line(
				xf() * Vector2(0, ed.gy), xf() * Vector2(screen().x, ed.gy), UI.ACCENT, UI.scale
			)
		draw_tip()
		return
	var hs := handles()
	for h in hs:
		draw_handle(hs[h], h)
