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
	print("Bay travel: %d failures" % failures)
	quit(int(failures > 0))


func _press_f() -> void:
	var event := InputEventAction.new()
	event.action = "enter_exit_vehicle"
	event.pressed = true
	root.push_input(event)
	await physics_frame
	await physics_frame
	event.pressed = false
	root.push_input(event)


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
