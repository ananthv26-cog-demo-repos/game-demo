extends SceneTree

const COAST := "Districts/golden_gate_marina/"
var failures := 0
var world := preload("res://scenes/world/sf_world.tscn").instantiate()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func _section(id: String) -> Node:
	var deadline := Time.get_ticks_msec() + 20000
	while not world.has_node(COAST + id) and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(world.has_node(COAST + id), "Stream " + id)
	return world.get_node_or_null(COAST + id)


func _run() -> void:
	world.focus = Vector2(-6544, -1360)
	root.add_child(world)
	var park := await _section("Presidio")
	var span := await _section("Span")
	if span:
		_check(not span.find_children("*", "StaticBody3D", true, false).is_empty(), "Bridge deck collision")
	if park:
		await _visit(park)
	world.focus = Vector2(-4420, -1190)
	await _section("Marina")
	await process_frame
	_check(not world.has_node(COAST + "Presidio"), "Unload distant grove")
	world.free()
	print("Golden Gate and Marina: %d failures" % failures)
	quit(int(failures > 0))


func _visit(park: Node) -> void:
	var player := preload("res://scenes/player/player.tscn").instantiate()
	var start: Vector2 = park.TRAIL[0]
	player.position = Vector3(start.x, world.ground_height(start) + 0.2, start.y)
	root.add_child(player)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	for point in park.TRAIL.slice(1, -1):
		for i in 1000:
			var delta: Vector2 = point - Vector2(player.position.x, player.position.z)
			if delta.length() < 1:
				break
			player.camera.yaw = atan2(-delta.x, -delta.y)
			await physics_frame
		_check(Vector2(player.position.x, player.position.z).distance_to(point) < 1, "Reach %s" % point)
	player.camera.yaw = 0.0
	for i in 485:
		await physics_frame
	Input.action_release("move_forward")
	_check(player.is_swimming(), "Enter the Bay from the end of the trail")
	Input.action_press("move_back")
	for i in 440:
		await physics_frame
	Input.action_release("move_back")
	Input.action_release("sprint")
	_check(not player.is_swimming() and player.position.z > -1372, "Walk back up the sand shelf")
	for building in ["Shop", "Bar", "Office"]:
		var door := park.get_node(building)
		player.position = door.position + Vector3(0, 0.1, -1.4)
		player.velocity = Vector3.ZERO
		for i in 32:
			await physics_frame
		_check(door.has_node("Room") and door.get_node("Room").visible, "Open " + building)
	var bay := park.get_node("Launches")
	for boat in bay.boats:
		player.position = boat.global_position + Vector3(-3, 0.86, 0)
		await physics_frame
		await physics_frame
		await _toggle()
		_check(bay.active == boat, "Board " + boat.name)
		var berth: Vector3 = boat.global_position
		Input.action_press("vehicle_accelerate")
		var atlas := world.get_node("DistrictMap/Atlas")
		atlas.toggle()
		for i in 20:
			await physics_frame
		_check(boat.global_position == berth and is_zero_approx(boat.speed), "Atlas blocks throttle")
		atlas.toggle()
		for i in 120:
			await physics_frame
		Input.action_release("vehicle_accelerate")
		_check(berth.distance_to(boat.global_position) > 8, "Clear the dock: " + boat.name)
		Input.action_press("vehicle_handbrake")
		for i in 70:
			await physics_frame
		Input.action_release("vehicle_handbrake")
		await _toggle()
		_check(not bay.active and player.visible, "Disembark " + boat.name)
	player.free()


func _toggle() -> void:
	var event := InputEventAction.new()
	event.action = "enter_exit_vehicle"
	event.pressed = true
	root.push_input(event)
	await physics_frame
	await physics_frame
	event.pressed = false
	root.push_input(event)
