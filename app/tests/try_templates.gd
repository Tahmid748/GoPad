extends SceneTree
# Plays the 3D and 2D templates by itself and says what works. Godot --path app --audio-driver Dummy -s res://tests/try_templates.gd -- 3d|2d <folder for pictures>

var out := ""
var fails := 0
var who: Node


func ok(what: String, good: bool) -> void:
	print("  %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		fails += 1


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func wait(s: float) -> void:
	await create_timer(s).timeout


func _init() -> void:
	go.call_deferred()


func go() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[1]
	root.size = Vector2i(1180, 820)
	var three := a[0] == "3d"
	if a[0] == "covers":
		await covers()
		quit()
		return
	change_scene_to_file(
		"res://templates/%s.tscn" % ("platformer_3d" if three else "platformer_2d")
	)
	await wait(1.0)
	who = current_scene.get_node("Alligator")
	if three:
		await world()
	else:
		await run()
	print("DONE fails=%d" % fails)
	quit()


# ---- The pictures on the New project page ----
func covers() -> void:
	root.size = Vector2i(960, 640)
	for c in [
		["3d", "templates/platformer_3d"],
		["2d", "templates/platformer_2d"],
		["island", "templates/island"]
	]:
		change_scene_to_file("res://%s.tscn" % c[1])
		await wait(1.2)
		current_scene.get_node("Screen").hide()
		if c[0] == "3d":
			who = current_scene.get_node("Alligator")
			who.dancing = true
			await wait(.6)
		if c[0] == "2d":
			who = current_scene.get_node("Alligator")
			who.position.x = 640
			Input.action_press("right")
			await wait(.35)
		await shot("cover_" + c[0])
		Input.action_release("right")


# ---- 3D: walk to a spot, whichever way the camera looks ----
func to(x: float, z: float, most := 6.0, jump := false) -> bool:
	var t := 0.0
	while t < most and is_instance_valid(who):
		var way := Vector2(x - who.global_position.x, z - who.global_position.z)
		if way.length() < .35:
			break
		steer(way.normalized().rotated(who.get_node("View").rotation.y))
		t += root.get_physics_process_delta_time()
		if jump and who.is_on_floor():
			Input.action_press("jump")
		await physics_frame
		Input.action_release("jump")
	steer(Vector2.ZERO)
	return Vector2(x - who.global_position.x, z - who.global_position.z).length() < .6


# a real finger on the glass, which Godot also turns into a mouse click
func tap(spot: Vector3) -> void:
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = root.get_final_transform() * root.get_camera_3d().unproject_position(spot)
		e.pressed = down
		Input.parse_input_event(e)
		await wait(.1)


func steer(v: Vector2) -> void:
	for d in [["left", -v.x], ["right", v.x], ["forward", -v.y], ["back", v.y]]:
		if d[1] > .01:
			Input.action_press(d[0], d[1])
		else:
			Input.action_release(d[0])


func world() -> void:
	var s := current_scene
	var play: AnimationPlayer = who.get_node("Body/Model/AnimationPlayer")
	await wait(.3)
	await shot("w1_start")
	ok("stands and idles", who.is_on_floor() and play.current_animation == "Idle")
	Input.action_press("jump")
	await wait(.15)
	Input.action_release("jump")
	ok("jumps", play.current_animation == "Jump")
	await shot("w2_jump")
	await wait(.45)
	ok("falls", not who.is_on_floor() or play.current_animation == "Idle")
	await wait(.6)
	ok("walks to the friend", await to(2.6, 4.2))
	await wait(.5)
	var f := s.get_node("Home/Alligator friend")
	ok(
		"the friend waves",
		(
			f.get_node("Bubble").visible
			and f.get_node("Body/Model/AnimationPlayer").current_animation == "Wave"
		)
	)
	await shot("w3_friend")
	await tap(f.global_position + Vector3(0, .8, 0))
	ok(
		"and dances when tapped",
		f.get_node("Body/Model/AnimationPlayer").current_animation == "Dance"
	)
	await shot("w3_dance")
	var box: Node3D = s.get_node("Home/Toys/Box 2")
	var was := box.global_position
	ok("resting boxes stay put", s.get_node("Home/Toys/Box 6").global_position.y > 1.9)
	await to(-7.5, 2.4)
	await to(-7.6, -3.2, 2.5)
	await shot("w4_boxes")
	ok("boxes move when pushed", box.global_position.distance_to(was) > .2)
	who.global_position = Vector3(0, .1, 4.5)
	who.velocity = Vector3.ZERO
	await to(0, 2.6)
	await to(.8, 1.3)
	await to(1.2, 0)
	await wait(.2)
	ok(
		"coins count: " + s.get_node("Screen/Coin counter").text,
		s.get_node("Screen/Coin counter").text == "Coins: 3"
	)
	await to(5, -7.6)
	await to(5, -11, 1.0)
	ok("the gate is closed", who.global_position.z > -9.4)
	ok("reaches the button", await to(3.2, -6.6))
	await wait(1.4)
	await shot("w5_gate")
	await to(5, -7.6)
	await to(5, -12)
	ok("the gate opens", who.global_position.z < -11)
	await shot("w6_bridge")
	ok("over the bridge", await to(5, -17))
	await shot("w7_meadow")
	who.global_position = Vector3(9, .1, -21)
	await to(11, -21, 1.2)
	ok("the pad throws you up", who.velocity.y > 8)
	ok("lands on the crystal island", await to(16.6, -21, 3.0))
	await wait(.6)
	ok("and stands on it", who.is_on_floor() and who.global_position.y > 3)
	await shot("w8_crystals")
	await to(18, -24)
	var n := 0
	for hop in [-28.2, -32.6, -36.5]:
		for tries in 400:
			var x := 18.0
			for p in ["Moving platform", "Moving platform 2"]:
				if absf(s.get_node(p).global_position.z - hop) < 1:
					x = s.get_node(p).global_position.x
			if absf(x - who.global_position.x) < 1.2:
				break
			await physics_frame
		await hop_to(hop)
		n += int(who.global_position.y > 3)
	ok("jumps over the platforms", n == 3)
	await shot("w9_platforms")
	ok("reaches the flag", await to(18, -41))
	await wait(.7)
	ok(
		"wins and dances",
		s.get_node("Screen/Win message").visible and play.current_animation == "Dance"
	)
	await shot("w10_finish")
	who.global_position.y = -9
	await wait(.3)
	ok("falling brings you back", who.global_position.y > -1)


func hop_to(z: float) -> void:
	var s := current_scene
	Input.action_press("jump")
	for i in 90:
		var x: float = who.global_position.x
		for p in ["Moving platform", "Moving platform 2"]:
			if absf(s.get_node(p).global_position.z - z) < 1:
				x = s.get_node(p).global_position.x
		var way := Vector2(x - who.global_position.x, z - who.global_position.z)
		steer(
			(way.normalized() if way.length() > .25 else Vector2.ZERO).rotated(
				who.get_node("View").rotation.y
			)
		)
		await physics_frame
		Input.action_release("jump")
		if i > 10 and who.is_on_floor() and way.length() < .8:
			break
	steer(Vector2.ZERO)
	await wait(.1)


# ---- 2D: run right, and jump at the spots given ----
func run() -> void:
	var s := current_scene
	var pic: AnimatedSprite2D = who.get_node("Picture")
	ok("stands and idles", who.is_on_floor() and pic.animation == "idle")
	await shot("r1_start")
	await dash(8, [])
	ok("runs", pic.animation == "run")
	await shot("r2_run")
	await dash(24.5, [17.2, 21.8])
	await shot("r3_slime")
	var slimes := s.get_node("Slimes").get_child_count()
	who.velocity = Vector2.ZERO
	var foe: Node2D = s.get_node("Slimes").get_child(0)
	who.position = foe.position + Vector2(0, -160)
	await wait(.9)
	ok("squashes a slime", s.get_node("Slimes").get_child_count() < slimes)
	who.position = Vector2(29 * 64, 640)
	await dash(34.6, [30.6])
	ok("jumps up the step", who.position.y <= 513)
	await shot("r4_step")
	var p: Node2D = s.get_node("Moving platform")
	who.position = p.position + Vector2(0, -20)
	await wait(.8)
	ok("rides the platform", absf(who.position.x - p.position.x) < 60 and who.is_on_floor())
	await shot("r5_ride")
	who.position = Vector2(52.6 * 64, 520)
	await wait(.45)
	ok("the spring throws you up", who.velocity.y < -600 or who.position.y < 420)
	await wait(.3)
	await shot("r6_spring")
	who.velocity = Vector2.ZERO
	who.position = Vector2(69 * 64, 540)
	await wait(.5)
	ok("spikes send you back", who.position.x < 200)
	print("    at ", who.position)
	who.velocity = Vector2.ZERO
	who.position = Vector2(64.6 * 64, 630)
	await dash(80.3, [66.6, 72.0, 76.6, 78.1, 79.1])
	await shot("r7_far")
	ok("gets over the wall at the end", who.position.x > 80 * 64)
	who.position = Vector2(100 * 64, 560)
	await dash(102, [])
	await wait(.8)
	ok("wins and dances", s.get_node("Screen/Win message").visible and pic.animation == "dance")
	await shot("r8_finish")
	print("    ", s.get_node("Screen/Coin counter").text)


func dash(x: float, jumps: Array) -> void:
	Input.action_press("right")
	var t := 0
	while who.position.x < x * 64 and t < 700:
		t += 1
		if jumps and who.position.x > jumps[0] * 64 and who.is_on_floor():
			Input.action_press("jump")
			jumps.pop_front()
		elif t % 8 == 0:
			Input.action_release("jump")
		await physics_frame
	Input.action_release("right")
