extends SceneTree

const Drone := preload("res://scripts/core/traffic/cargo_drone.gd")
var world := preload("res://scenes/world/sf_world.tscn").instantiate()
var player := preload("res://scenes/player/player.tscn").instantiate()
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _press(action: StringName) -> void:
	Input.action_press(action)
	await _ticks(2)
	Input.action_release(action)


func _run() -> void:
	player.position = Vector3(-6548, 1.14, -1294)
	player.rotation.y = PI
	root.add_child(player)
	root.add_child(world)
	await _visit("Presidio", 5.5)
	player.position = Vector3(-4478, 4, -1175)
	await _visit("Marina", 8.5)
	player.queue_free()
	world.queue_free()
	await process_frame
	await process_frame
	print("Cargo hitch: %d failures" % failures)
	quit(int(failures > 0))


func _visit(section: String, drop: float) -> void:
	player.set_controls_enabled(false)
	var path := "Districts/golden_gate_marina/" + section + "/GullExpress"
	var deadline := Time.get_ticks_msec() + 30000
	while not world.has_node(path) and Time.get_ticks_msec() < deadline:
		await process_frame
	var drone := world.get_node_or_null(path) as Drone
	_check(drone != null, "Stream cargo in " + section)
	if not drone:
		return
	if section == "Marina":
		player.position = drone.pickup + Vector3.UP * 0.3
	else:
		var spawn: Vector3 = player.position
		player.position = drone.pickup + Vector3.BACK * 1.0 + Vector3.UP * 0.04
		drone.time = 2.8
		player.set_controls_enabled(true)
		await _ticks(60)
		_check("Catch" in player.cargo.hint and player.camera.is_position_in_frustum(drone.frame.global_position),
			"Terrace catch prompt keeps the rail in view")
		player.set_controls_enabled(false)
		player.position = spawn
	drone.time = 1.8
	await _press("cargo_grab")
	_check(not player.cargo.ride and player.cargo.hint.is_empty(), "No boarding outside on-foot mode")
	player.set_controls_enabled(true)
	await _ticks(32)
	_check("Catch" in player.cargo.hint, "Visible catch window in " + section)
	if section == "Presidio":
		_check(player.camera.is_position_in_frustum(drone.frame.to_global(Vector3(1.1, 1.1, 0))),
			"Spawn camera includes the upper fan")
	await _press("cargo_grab")
	await _ticks(40)
	_check(player.cargo.latched and player.position.is_equal_approx(drone.position), "Catch in " + section)
	if section == "Presidio":
		_check(get_nodes_in_group(&"npc").any(func(npc): return npc.state == npc.State.LISTEN),
			"Street witnesses react")
		var rig: Skeleton3D = player.rig.skeleton
		for hand in ["LeftHand", "RightHand"]:
			var id := rig.find_bone("mixamorig_" + hand)
			var grip := drone.frame.to_local(rig.to_global(rig.get_bone_global_pose(id).origin))
			_check(absf(grip.x) < 0.44 and Vector2(grip.y, grip.z).length() < 0.09, "Rail contact %s: %s" % [hand, grip])
	while drone.time / drone.LEG < drop:
		await physics_frame
	_check("roof" in player.cargo.hint, "Rooftop cue in " + section)
	var roof := drone.position
	await _press("jump")
	await _ticks(60)
	_check(not player.cargo.ride and player.is_on_floor() and player.position.distance_to(roof) < 3.5,
		"Land on real roof in %s at %s below %s" % [section, player.position, roof])
	await _press("cargo_grab")
	await _ticks(30)
	_check(player.cargo.latched, "Can board again from " + section + " roof")
	player.set_controls_enabled(false)
	_check(not player.cargo.ride, "Control transfer cancels hitch")
