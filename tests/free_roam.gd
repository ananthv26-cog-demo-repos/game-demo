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
	# The launch screen adds the city a piece at a time. Hold its districts back as they arrive.
	node_added.connect(_hold_districts)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	while not current_scene or current_scene.name != &"FreeRoam" or not current_scene.parts.is_empty():
		await process_frame
	node_added.disconnect(_hold_districts)
	game = current_scene
	player = get_first_node_in_group("player")
	if not player:
		push_error("No player in the default scene")
		quit(1)
		return
	var districts := game.world.get_node("Districts") as Node
	await _ticks(12)
	_tap("toggle_minimap")
	_check(not paused and not player.controls_enabled and game.get_node("Arrival").visible,
			"no map or control before the plaza streams")
	districts.process_mode = Node.PROCESS_MODE_INHERIT
	# Loading runs on worker threads, so bound it by real time rather than ticks.
	var deadline := Time.get_ticks_msec() + 60000
	while not player.controls_enabled and Time.get_ticks_msec() < deadline:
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
	paused = false
	game.queue_free()
	await process_frame
	await process_frame
	if FileAccess.file_exists(economy.save_path):
		DirAccess.remove_absolute(economy.save_path)
	print("Free roam: ", "failed" if failed else "passed")
	quit(int(failed))


func _hold_districts(node: Node) -> void:
	if node.name == &"Districts" and node.get_parent().name == &"SFWorld":
		node.process_mode = Node.PROCESS_MODE_DISABLED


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
	_tap("enter_exit_vehicle")
	await _ticks(25)
	if not _check(car.driver == player and car.get_node("Chase").current, "enter EV"):
		return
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
	for i in 1500:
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
