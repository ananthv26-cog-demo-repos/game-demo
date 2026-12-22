extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := preload("res://scenes/test/bay_launch.tscn").instantiate()
	root.add_child(scene)
	var player := scene.get_node("PierVisitor")
	var bay := scene.get_node("BayTravel")
	var boat := bay.get_node("Sundog")
	await physics_frame
	await physics_frame
	_check(bay.panel.visible, "Launch discoverable")
	player.set_meta("active_vehicle", player)
	await _press_f()
	_check(not bay.active, "Cannot take over from a car")
	player.remove_meta("active_vehicle")
	await _press_f()
	_check(bay.active == boat and not player.controls_enabled and not player.visible, "Boarded")
	_check(player.collision_layer == 0 and bay.get_node("Chase").current, "Possession")
	_check(not bay.get_node("Chase").is_physics_interpolated(), "Boat camera is not smoothed twice")
	Input.action_press("vehicle_accelerate")
	for i in 180:
		await physics_frame
	await _press_f()
	_check(bay.active == boat and boat.position.z > -80, "Piloting; no moving exit")
	Input.action_release("vehicle_accelerate")
	Input.action_press("vehicle_handbrake")
	for i in 90:
		await physics_frame
	Input.action_release("vehicle_handbrake")
	await _press_f()
	_check(bay.active == boat and is_zero_approx(boat.speed), "No exit into unknown water")
	Input.action_press("vehicle_accelerate")
	Input.action_press("vehicle_boost")
	for i in 840:
		await physics_frame
	Input.action_release("vehicle_boost")
	Input.action_release("vehicle_accelerate")
	_check(boat.position.z > 177 and boat.position.z < 182, "Second launch blocks travel")
	await _press_f()
	_check(not bay.active and player.position.z > 176 and player.visible, "Rincon landing")
	_check(player.controls_enabled and player.collision_layer == 2 and player.collision_mask == 5
		and not player.has_meta("active_vehicle") and player.get_node("Camera").current, "Restored player")
	await _press_f()
	boat.position = Vector3(375.5, -2, -88.1)
	await _press_f()
	await process_frame
	await process_frame
	_check(not bay.active and bay._nearby() == boat, "Can reboard at the outer dock corner")
	scene.free()
	await _swim_exit(false)
	await _swim_exit(true)
	print("Bay travel: %d failures" % failures)
	quit(int(failures > 0))


func _swim_exit(look_back: bool) -> void:
	var shore := preload("res://scenes/player/bay_test.tscn").instantiate()
	var bay := preload("res://scenes/water/bay_travel.tscn").instantiate()
	shore.add_child(bay)
	var boat := bay.get_node("Sundog") as Node3D
	var player := shore.get_node("Player") as CharacterBody3D
	boat.position = Vector3(410, -2, -50)
	boat.rotation.y = -PI / 2
	player.position = boat.position + Vector3(0, -1.34, -3)
	root.add_child(shore)
	var camera := player.get_node("Camera") as Camera3D
	# The pre-boarding orbit would put the hull between the camera and the exit.
	camera.yaw = PI
	for i in 30:
		await physics_frame
	await _press_f()
	_check(bay.active == boat, "Board from water")
	if look_back:
		Input.action_press("camera_look_back")
	for i in 15:
		await physics_frame
	var previous := root.get_camera_3d().global_position
	await _press_f(1)
	_check(camera.current and player.visible and not bay.active, "Swimmer and follow camera restored")
	var space := player.get_world_3d().direct_space_state
	var largest_step := 0.0
	var blocked := 0
	for i in 65:
		if look_back and i == 12:
			Input.action_release("camera_look_back")
		var face := player.global_position + Vector3.UP * 1.6
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, face, 4)
		ray.hit_from_inside = true
		if not camera.is_position_in_frustum(face) or not space.intersect_ray(ray).is_empty():
			blocked += 1
		largest_step = maxf(largest_step, previous.distance_to(camera.global_position))
		previous = camera.global_position
		await physics_frame
	_check(blocked == 0, "Hull-clear view from exit frame (%d blocked)" % blocked)
	_check(largest_step < 0.5, "Continuous handoff (largest step %.2f m)" % largest_step)
	var focus := player.global_position + Vector3.UP * 1.64
	_check(player.is_swimming() and absf(previous.distance_to(focus) - camera.distance) < 0.2,
		"Settled at swimming follow distance")
	await _press_f()
	_check(bay.active == boat and bay.get_node("Chase").current, "Reboard after swimming")
	shore.free()


func _press_f(ticks := 2) -> void:
	var event := InputEventAction.new()
	event.action = "enter_exit_vehicle"
	event.pressed = true
	root.push_input(event)
	for i in ticks:
		await physics_frame
	event.pressed = false
	root.push_input(event)


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
