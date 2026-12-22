extends SceneTree
## Walk the default scene at 60 Hz. No teleporting, inventory grants or possession shortcuts.

var game: Node
var player: CharacterBody3D
var economy: Node
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	economy = root.get_node("Economy")
	economy.save_path = "user://roam_%d.cfg" % OS.get_process_id()
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(game)
	current_scene = game
	player = get_first_node_in_group("player")
	if not player:
		push_error("No player in the default scene")
		quit(1)
		return
	var districts := game.world.get_node("Districts") as Node
	districts.process_mode = Node.PROCESS_MODE_DISABLED
	await _ticks(12)
	_tap("toggle_minimap")
	_check(not paused and not player.controls_enabled and game.get_node("Arrival").visible,
			"no map or control before the plaza streams")
	districts.process_mode = Node.PROCESS_MODE_INHERIT
	for tick in 1800:
		if player.controls_enabled:
			break
		await physics_frame
	if not _check(player.controls_enabled, "spawn becomes controllable"):
		quit(1)
		return
	var plaza := districts.get_node("golden_gate_marina/Presidio")
	var hit := KinematicCollision3D.new()
	_check(player.test_move(player.global_transform, Vector3.DOWN * 0.25, hit)
			and hit.get_collider() == plaza, "plaza floor at control handoff")
	for door in ["Bar", "Shop", "Office"]:
		_check(plaza.get_node(door).is_in_group(&"enterable_interior"), door + " available at spawn")
	await _ticks(90)
	_check(player.is_on_floor() and player.camera.current and game.get_node("StreetDirector").mission == null,
			"on foot without a mission")
	_check(game.get_node("PlayHUD/Readouts").car_marker == game.get_node("WestBeach").position,
			"Breakwater locator points to nearest usable EV")
	_tap("toggle_minimap")
	_check(paused and game.world.is_map_open(), "map pauses play")
	_tap("toggle_minimap")
	_check(not paused and not game.world.is_map_open(), "map returns control")
	var sage := game.find_child("Sage", true, false) as CharacterBody3D
	await _ticks(115)
	_check(sage != null and sage.global_position.distance_to(sage.home) > 0.3, "resident walking")
	await _bar()
	if not failed:
		await _drive()
	if not failed:
		await _bay()
	if not failed:
		_check_lighting()
		_check_parking("Marina", Vector2(-4488.77, -1180.31), Vector2(-4342.2, -1204.78))
		_check_parking("UnionStreet", Vector2(-1275.72, -653.72), Vector2(-1365.14, -638.78))
		_check_parking("Mission", Vector2(-2088.45, 3271.94), Vector2(-2173.89, 3278.97))
	paused = false
	game.queue_free()
	await process_frame
	await process_frame
	if FileAccess.file_exists(economy.save_path):
		DirAccess.remove_absolute(economy.save_path)
	print("Free roam: ", "failed" if failed else "passed")
	quit(int(failed))


func _check_parking(id: String, start: Vector2, end: Vector2) -> void:
	const Traffic := preload("res://scripts/core/traffic/street_stream.gd")
	var stream: Traffic = game.get_node("SFWorld/StreetTraffic")
	var car := game.get_node(id) as RigidBody3D
	var spot := Vector2(car.position.x, car.position.z)
	var direction := start.direction_to(end)
	var along := direction.dot(spot - start)
	# Allow a half-car beyond the 16 m red curbs at both ends.
	_check(along >= 19 and start.distance_to(end) - along >= 19, id + " outside red curbs")
	_check(direction.dot(-Vector2(car.basis.z.x, car.basis.z.z)) > 0.999, id + " faces traffic flow")
	for lane: PackedVector2Array in stream.exits[start]:
		if lane[-1] != end:
			continue
		var driver := Traffic.Driver.new()
		stream._route(driver, lane, 0)
		var clearance := direction.cross(spot - driver.path.get_closest_point(spot))
		driver.free()
		# Both coupes need 2.1 m combined half-width, plus a passing gap.
		_check(clearance > 2.6 and clearance < 3.0, id + " beside the right lane")
		return
	_check(false, id + " traffic lane present")


func _check_lighting() -> void:
	var clock := game.get_node("SFWorld/Clock")
	var sun := game.get_node("Sun") as DirectionalLight3D
	var lighting := game.get_node("Environment") as WorldEnvironment
	var env := lighting.environment
	clock.set_time(4, 18 * 60)
	var dusk := sun.light_energy
	clock.set_time(4, 19 * 60)
	var twilight := sun.light_energy
	clock.set_time(4, 22 * 60)
	var night := sun.light_energy
	_check(dusk > twilight and twilight > night, "city clock dims the sun after plaza loading")
	clock.set_time(5, 9 * 60)
	_check(sun.light_energy > night and lighting.environment == env, "daylight returns in place")
	var lab := root.get_node("TuningLab")
	_check(lab.apply_tuning({"environment": {"preset": "sf_golden_optimism"}}), "select golden preset")
	var golden := sun.light_energy
	clock.set_time(5, 22 * 60)
	_check(lighting.environment != env and golden > night and is_equal_approx(sun.light_energy, golden),
			"explicit lookdev preset stays in control")


func _bar() -> void:
	await _walk(Vector2(-6548, -1285.8))
	var jo := game.find_child("Jo", true, false)
	var mina := game.find_child("Mina", true, false)
	if not _check(jo != null and mina != null, "bar patrons loaded"):
		return
	_tap("interact")
	if not _check(jo.memory.has(player.get_instance_id()), "talk to Jo"):
		return
	await _ticks(108)
	await _walk(Vector2(-6548, -1283.8))
	_tap("interact")
	if not _check(paused and economy._shop == "bar", "bar counter"):
		return
	await _button("Buy   $8")
	await _button("Drink")
	_check(economy.bag.cash == 342 and economy.bag.boost_left > 0, "paid and drank")
	await _button("Steal")
	await _button("Confirm theft")
	var police := get_first_node_in_group("wanted")
	if not _check(not paused and police.level == 1 and economy.bag.owned.has("coffee"), "theft alarm"):
		return
	await _walk(Vector2(-6546.4, -1283.1), 0.90)
	var body := mina.get_node("Visual") as Node3D
	var clear_fall := true
	for i in 4:
		_tap("melee_attack")
		for tick in 38:
			await physics_frame
			if mina.get_meta("melee_defeated", false):
				var axis := PhysicsRayQueryParameters3D.create(body.global_position + body.global_basis.y * 0.1,
						body.global_position + body.global_basis.y * 1.8, 1)
				if not body.get_world_3d().direct_space_state.intersect_ray(axis).is_empty():
					clear_fall = false
		if i == 1:
			var lens: Camera3D = player.camera
			var separation := absf(lens.unproject_position(mina.global_position).x
					- lens.unproject_position(player.global_position).x)
			_check(separation > root.get_visible_rect().size.x * 0.045, "fighters visible side by side")
	_check(mina.get_meta("melee_defeated", false), "defeat after four hits")
	_check(clear_fall, "fall clears bar furniture throughout descent")
	_check(game.get_node("Melee").player_health < 100, "counterattack")
	_check(police.level > 1, "witnesses escalate pursuit")
	var facing: Vector3 = -player.camera.global_basis.z
	facing.y = 0
	Input.action_press("move_forward")
	await _ticks(5)
	Input.action_release("move_forward")
	_check(player.velocity.normalized().dot(facing.normalized()) > 0.98, "walk along combat view")
	await _walk(Vector2(-6548, -1286))
	await _walk(Vector2(-6548, -1295))


func _drive() -> void:
	var car := game.get_node("WestBeach") as RigidBody3D
	var parked := car.position
	await _walk(Vector2(parked.x, parked.z + 1.7))
	_check(car.has_node("Motorist") and car.get_node("Motorist").asleep
			and car.prompt.visible and "Driver asleep" in car.prompt.text, "warn before waking the driver")
	_tap("enter_exit_vehicle")
	await _ticks(25)
	if not _check(car.driver == player and car.get_node("Chase").current, "enter EV"):
		return
	var owner := game.get_node_or_null("Alex") as CharacterBody3D
	_check(not car.has_node("Motorist") and owner and owner.state == owner.State.FLEE
			and owner.memory.get(player.get_instance_id()) == "theft"
			and get_first_node_in_group("wanted").level >= 2, "woken driver flees and reports theft")
	_check(not game.get_node("PlayHUD/Readouts").car_marker.is_finite(), "hide locator while driving")
	var occupant := car.get_node_or_null("Occupant") as Node3D
	if not _check(occupant != null and occupant.is_visible_in_tree()
			and occupant.outfit_id == player.rig.outfit_id, "seated driver wears current outfit"):
		return
	var head := occupant.skeleton as Skeleton3D
	var at := head.get_bone_global_pose(head.find_bone("mixamorig_Head")).origin
	var seat := car.to_local(head.to_global(at))
	print("Driver head: ", seat)
	_check(absf(seat.x) < 0.18 and seat.y > 0.86 and seat.y < 1.13 and seat.z < -0.22,
			"driver in center seat below roof")
	Input.action_press("camera_look_back")
	await _ticks(100)
	_check(car.to_local(car.get_node("Chase").global_position).z < -3 and car.linear_velocity.length() < 0.5,
			"stationary EV look-back")
	Input.action_release("camera_look_back")
	await _ticks(25)
	Input.action_press("vehicle_accelerate")
	await _ticks(100)
	Input.action_release("vehicle_accelerate")
	Input.action_press("vehicle_brake")
	for i in 240:
		await physics_frame
		if car.linear_velocity.length() < 0.55:
			break
	Input.action_release("vehicle_brake")
	await _ticks(20)
	_check(parked.distance_to(car.position) > 8, "drive away")
	_tap("enter_exit_vehicle")
	await _ticks(24)
	_check(player.controls_enabled and player.camera.current, "return to foot")
	_check(not car.has_node("Occupant"), "seat empty after exit")


func _bay() -> void:
	await _walk(Vector2(-6575, -1305))
	await _walk(Vector2(-6544, -1344))
	await _walk(Vector2(-6544, -1395))
	_check(player.is_swimming(), "walk into swimming depth")
	var boat := game.find_child("Presidio", true, false).get_node_or_null("Launches/Sundog")
	if not _check(boat != null, "launch present"):
		return
	var berth: Vector3 = boat.global_position
	await _walk(Vector2(berth.x, berth.z), 3.9)
	_tap("enter_exit_vehicle")
	await _ticks(30)
	if not _check(player.get_meta("active_vehicle", null) == boat, "board from water"):
		return
	Input.action_press("vehicle_accelerate")
	await _ticks(210)
	Input.action_release("vehicle_accelerate")
	_check(berth.distance_to(boat.global_position) > 20, "pilot into the bay")


func _walk(to: Vector2, tolerance := 0.32) -> void:
	var delta := to - Vector2(player.position.x, player.position.z)
	var angle := atan2(-delta.x, -delta.y)
	var start_yaw: float = player.camera.yaw
	for i in 36:
		player.camera.yaw = lerp_angle(start_yaw, angle, smoothstep(0, 35, i))
		await physics_frame
	Input.action_press("move_forward")
	var max_step := 0.0
	var previous := player.global_position
	var travel_ticks := ceili((delta.length() / 1.5 + 2.0) * Engine.physics_ticks_per_second)
	for i in travel_ticks:
		delta = to - Vector2(player.position.x, player.position.z)
		if delta.length() <= tolerance:
			break
		player.camera.yaw = atan2(-delta.x, -delta.y)
		await physics_frame
		max_step = maxf(max_step, player.global_position.distance_to(previous))
		previous = player.global_position
	Input.action_release("move_forward")
	_check(max_step < 0.25, "continuous traversal (largest step %.3f m)" % max_step)
	_check(delta.length() <= tolerance, "reach %s" % to)
	await _ticks(14)


func _button(title: String) -> void:
	await _ticks(35)
	for button in economy.find_children("*", "Button", true, false):
		if button.text == title and button.is_visible_in_tree():
			button.grab_focus()
			_tap("ui_accept")
			await _ticks(12)
			return
	_check(false, title)


func _tap(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(ok: bool, message: String) -> bool:
	print(Engine.get_physics_frames(), " ", message, ": ", ok, " ", player.position)
	if not ok:
		push_error(message)
		failed = true
	return ok
