extends SceneTree
## Real controller: road to Tide Ear and East Beach, then West Beach to Torpedo Wharf.
# Keep the dummy renderer from importing these meshes on a worker during a teleport.
const WEST := preload("res://scenes/world/districts/golden_gate_marina/presidio.tscn")
const SECTION := "Districts/golden_gate_marina/EastCrissy"
var world := preload("res://scenes/world/sf_world.tscn").instantiate()
var player := preload("res://scenes/player/player.tscn").instantiate()
var failed := false
var step := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label + " at " + str(player.position))
		failed = true


func _run() -> void:
	world.focus = Vector2(-5072, -1084)
	root.add_child(world)
	var deadline := Time.get_ticks_msec() + 30000
	while not world.has_node(SECTION) and Time.get_ticks_msec() < deadline:
		await process_frame
	if not world.has_node(SECTION) or not world.get_node(SECTION).get("_song"):
		push_error("East shore did not stream")
		quit(1)
		return
	var park := world.get_node(SECTION)
	player.position = Vector3(-5072, 1, -1084)
	root.add_child(player)
	for i in 50:
		await physics_frame
	_check(world.ground_height(Vector2(-5250, -1120)) < -3.1, "Wet channel below swim depth")
	_check(not park._song.playing, "No remote playback")
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	for x in range(-5270, -4884):
		for offset in [-7, -2, 2, 7]:
			var z: float = -1086.41 - (x + 5017.16) * 0.163 + offset
			var at := Vector3(x, world.ground_height(Vector2(x, z)), z)
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3, at + Vector3.DOWN, 1)
			var hit := space.intersect_ray(ray)
			_check(not hit.is_empty() and hit.collider != park, "Road/sidewalk clear at " + str(at))
	Input.action_press("sprint")
	for goal in [Vector2(-5072, -1093), Vector2(-5082, -1108), Vector2(-5104, -1120), Vector2(-5200, -1120)]:
		await _reach(goal)
	_check(park._song.playing and park._inside, "Walk-in spatial playback")
	await _reach(Vector2(-5128, -1120))
	for z in range(-1124, -1265, -4):
		await _reach(Vector2(-5128 - 7 * sin((z + 1120) * 0.051), z))
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await _west_beach()
	_check(step < 0.20, "No discontinuity")
	print("Crissy: road, pier, beach, Torpedo Wharf; largest physics step %.3f m, failed: " % step, failed)
	player.queue_free()
	world.queue_free()
	await process_frame
	await process_frame
	OS.delay_msec(120)
	quit(int(failed))


func _west_beach() -> void:
	player.position = Vector3(-6615, 0, -1447)
	player.velocity = Vector3.ZERO
	var district := "Districts/golden_gate_marina/" + WEST.get_state().get_node_name(0)
	var deadline := Time.get_ticks_msec() + 20000
	while not world.has_node(district) and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(world.has_node(district), "Stream West Beach")
	for i in 40:
		await physics_frame
	var frame := Transform3D(Basis(Vector3.UP, 1.026), Vector3(-6694, 0.45, -1515))
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var across := PhysicsRayQueryParameters3D.create(
			frame * Vector3(48, -2.45, -8), frame * Vector3(48, -2.45, 8), 1)
	_check(space.intersect_ray(across).is_empty(), "Open water between wharf piles")
	Input.action_press("sprint")
	await _reach(Vector2(-6699, -1507))
	for offset in [Vector3.ZERO, Vector3(54, 0, 0), Vector3(108, 0, 0), Vector3(108, 0, 54)]:
		var goal: Vector3 = frame * offset
		await _reach(Vector2(goal.x, goal.z))
		_check(absf(player.position.y - goal.y) < 0.16, "Walk the wharf deck")
	Input.action_release("move_forward")
	Input.action_release("sprint")


func _reach(goal: Vector2) -> void:
	if failed:
		return
	Input.action_press("move_forward")
	for i in 1000:
		var d := goal - Vector2(player.position.x, player.position.z)
		if d.length() < 0.42:
			return
		player.camera.yaw = atan2(-d.x, -d.y)
		var previous: Vector3 = player.position
		await physics_frame
		step = maxf(step, player.position.distance_to(previous))
	_check(false, "Blocked before " + str(goal))
