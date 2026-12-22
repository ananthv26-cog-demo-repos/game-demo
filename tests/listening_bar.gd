extends SceneTree
## Rehearse the 16th Street set at 60 Hz. Pass -- breakwater for Crissy Field, -- walk for control.

const MIN_WALK_SPEED := 1.3 # m/s, lower bound in player_test.gd

var world := preload("res://scenes/world/sf_world.tscn").instantiate()
var player := preload("res://scenes/player/player.tscn").instantiate()
var bar: Node3D
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mission := "breakwater" not in OS.get_cmdline_user_args()
	var site := "soma_mission/Sixteenth" if mission else "golden_gate_marina/Presidio"
	world.focus = Vector2(-2144, 3288) if mission else Vector2(-6548, -1294)
	var env := WorldEnvironment.new()
	env.environment = preload("res://scenes/world/sf_cyberpunk_environment.tres")
	world.add_child(env)
	root.add_child(world)
	var deadline := Time.get_ticks_msec() + 90000
	while Time.get_ticks_msec() < deadline:
		bar = world.get_node_or_null("Districts/" + site + "/Bar")
		if bar:
			break
		await process_frame
	if not bar:
		push_error("Bar failed to stream")
		player.free()
		world.free()
		quit(1)
		return
	player.position = bar.to_global(Vector3(0, 0.1, 6.5))
	player.rotation.y = bar.global_rotation.y
	root.add_child(player)
	player.camera.pitch = 12
	await _ticks(80)
	for i in 50:
		player.camera.pitch = lerpf(12, -11, smoothstep(0, 49, i))
		await physics_frame
	if "walk" in OS.get_cmdline_user_args():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	await _visit(mission, site)
	player.queue_free()
	world.queue_free()
	await process_frame
	if DisplayServer.get_name() == "headless":
		# Let the real-time mixer release the plaza birds' last flutter.
		OS.delay_msec(120)
	await process_frame
	quit(int(failed))


func _visit(mission: bool, site: String) -> void:
	var deck := bar.get_node("Room/Jukebox")
	_check(bar.venue_name == ("Luna" if mission else "Breakwater"), "local branding")
	_check(deck.luna == mission and deck._sleeves.size() == 2, "local catalogue")
	await _walk(0, -2.5)
	await _face(-2, -3.3)
	_press()
	_check(deck._memory.get("introduced", false), "Jo introduces Mina")
	var jo := bar.get_node("Room/Jo")
	var clue := "luna" if mission else "blackout"
	_check(jo.voice and jo.voice.stream and jo.voice.stream.resource_path.ends_with("jo_" + clue + ".ogg"),
		"hear Jo's venue-specific clue")
	jo.prompt(false)
	jo._process(0)
	_check(not jo.panel.visible and jo._caption.visible and jo._caption.text == jo.subtitle.text,
		"Jo's clue stays overhead after the prompt moves away")
	jo.prompt(true)
	jo._process(0)
	_check(jo.panel.visible and not jo._caption.visible, "refocusing Jo does not duplicate the clue")
	await _ticks(110)
	await _walk(-1.48, -4.47)
	await _face(-0.98, -5.4)
	_press()
	_check(deck._next() == 2, "Mina cues side C")
	var mina := bar.get_node("Room/Mina")
	_check(mina.voice and mina.voice.stream and mina.voice.stream.resource_path.ends_with("mina_" + clue + ".ogg"),
		"hear Mina's directions")
	await _ticks(130)
	await _walk(-1, -3.85)
	await _walk(3.45, -4.39)
	await _face(4.38, -4.59)
	_check(deck._hint.visible, "jukebox wins focus over patrons")
	await _ticks(60)
	_press()
	await _ticks(120)
	_check(deck._side == 2 and deck._music.stream.loop, "hidden loop selected")
	if DisplayServer.get_name() != "headless":
		_check(deck._music.playing and deck._music.get_playback_position() > 0, "music playing")
	if mission:
		_check(bar.get_parent()._music.stream == deck._music.stream, "Xan received the encore")
	await _walk(0, -3.72)
	await _walk(0, 4.2)
	await _ticks(90)
	_check(deck._mix == 0, "shut door silences bar")
	if DisplayServer.get_name() == "headless":
		player.position = bar.to_global(Vector3(0, 0.1, 12))
		await _ticks(8)
		_check(not bar.has_node("Room"), "leave streaming range")
		player.position = bar.to_global(Vector3(0, 0.1, 2.7))
		await _ticks(8)
		deck = bar.get_node("Room/Jukebox")
		_check(deck._side == 2 and deck._sleeves.size() == 3, "return to unlocked record")
		for side in 3:
			deck.interact(player)
			_check(deck._side == side, "cycle to side %d" % side)
		var doorstep: Vector3 = player.position
		player.position = Vector3(12000, 5, 12000)
		await _ticks(8)
		var departed := not is_instance_valid(bar)
		player.position = doorstep
		var deadline := Time.get_ticks_msec() + 90000
		while not is_instance_valid(bar) and Time.get_ticks_msec() < deadline:
			await process_frame
			bar = world.get_node_or_null("Districts/" + site + "/Bar")
		await _ticks(20)
		_check(departed and is_instance_valid(bar) and bar.get_node("Room/Jukebox")._side == 2,
			"record survives district travel")
		if not mission and is_instance_valid(bar):
			# Let the coast collect its threaded loads before tearing down the world.
			var coast := world.get_node("Districts/golden_gate_marina")
			while not coast.pending.is_empty() and Time.get_ticks_msec() < deadline:
				await process_frame


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _face(x: float, z: float) -> void:
	var diff: Vector3 = bar.to_global(Vector3(x, 0, z)) - player.global_position
	var start: float = player.camera.yaw
	for i in 36:
		player.camera.yaw = lerp_angle(start, atan2(-diff.x, -diff.z), smoothstep(0, 35, i))
		await physics_frame


func _walk(x: float, z: float) -> void:
	await _face(x, z)
	var target := Vector3(x, 0, z)
	var start := bar.to_local(player.global_position)
	start.y = 0
	var max_ticks := ceili(start.distance_to(target) / MIN_WALK_SPEED * Engine.physics_ticks_per_second)
	Input.action_press("move_forward")
	for i in max_ticks:
		var offset: Vector3 = bar.to_global(target) - player.global_position
		offset.y = 0
		if offset.length() < 0.23:
			break
		player.camera.yaw = atan2(-offset.x, -offset.z)
		await physics_frame
	Input.action_release("move_forward")
	await _ticks(15)
	_check(bar.to_local(player.global_position).distance_to(target) < 0.46, "walk to %s" % Vector2(x, z))


func _press() -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _check(ok: bool, label: String) -> void:
	print(label, ": ", ok)
	if not ok:
		push_error(label)
		failed = true
