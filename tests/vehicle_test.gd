extends SceneTree

const CAR := preload("res://scenes/vehicles/hover_car.tscn")
const HILL := Basis(Vector3.RIGHT, -atan(0.115))
var failed := false
var trace: FileAccess


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)


func _road(pose: Transform3D, size := Vector3(140, 0.4, 160)) -> StaticBody3D:
	var road := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	road.add_child(shape)
	road.transform = pose
	root.add_child(road)
	return road


func _run() -> void:
	if OS.has_environment("HILL_TRACE"):
		trace = FileAccess.open(OS.get_environment("HILL_TRACE"), FileAccess.WRITE)
		trace.store_line("rounded,wet,tick,x,z,speed,steer,yaw_rate,camera_yaw,front_N,rear_N,front_travel,slip,gap,FL,FR,RL,RR")
	_road(Transform3D(Basis.IDENTITY, Vector3(0, -0.2, 80)))
	_road(Transform3D(HILL, HILL * Vector3(0, -0.2, -80)))
	_rounded_lane()
	await _doors()
	await _impact_recovery()
	var dry: Dictionary = await _measure(false)
	var wet: Dictionary = await _measure(true)
	_check(dry.stop > 8 and wet.stop > dry.stop * 1.25 and wet.stop < 32, "Wet braking distance")
	_check(dry.turn > wet.turn * 1.08 and wet.turn > 1, "Wet cornering grip")
	print("Jolt hill suite: dry ", dry, " wet ", wet)
	await _survey_contact()
	if trace:
		trace.close()
	# Fixed simulation time can outrun the real-time audio thread's last mix.
	if ResourceLoader.exists("res://scripts/audio/vehicle_audio.gd"):
		OS.delay_msec(120)
		await process_frame
	quit(int(failed))


# Drive the actual surveyed triangles as well as the synthetic crest fixtures.
func _survey_contact() -> void:
	var data := preload("res://scenes/world/city_data.gd").new()
	var terrain := preload("res://scenes/world/terrain.gd").new()
	root.add_child(terrain)
	var north := Vector2(-0.164, -0.986).normalized()
	var market := Vector2(-1, 1).normalized()
	# Reference limits from the full-tile collider: max unloaded wheel samples,
	# peak travel (m), peak slip (m/s) and exit speed (m/s).
	for route in [
		[Vector2(-1849, -534), north, 26, 0.057, 0.415, 21.32],
		[Vector2(-1992, -510), north, 12, 0.043, 0.431, 19.50],
		[Vector2(-748, 748), market, 0, 0.017, 0.476, 16.61],
	]:
		var start: Vector2 = route[0]
		var direction: Vector2 = route[1]
		var rise := (data.height_at(start + direction) - data.height_at(start - direction)) / 2
		var forward := Vector3(direction.x, rise, direction.y).normalized()
		terrain.stream(data, start)
		for wet in [false, true]:
			var car = CAR.instantiate()
			car.freeze = false
			car.position = Vector3(start.x, data.height_at(start), start.y)
			car.basis = Basis.looking_at(forward)
			car.linear_velocity = forward * 15
			root.add_child(car)
			car.wetness = float(wet)
			var misses := 0
			var unloaded := 0
			var slip := 0.0
			var travel := 0.0
			for tick in 180:
				car.throttle = 0.12
				car.steer = 0.18 if tick in range(60, 74) else (-0.18 if tick in range(74, 88) else 0.0)
				await physics_frame
				if tick < 4:
					continue
				slip = maxf(slip, car.slip)
				for i in 4:
					misses += int(not is_finite(car.clearance[i]))
					unloaded += int(car.loads[i] <= 0)
					travel = maxf(travel, absf(car.travel[i]))
			print("Survey ", start, " wet=", wet, " misses=", misses, " unloaded=", unloaded,
				" travel=", travel, " slip=", slip, " speed=", car.linear_velocity.length())
			_check(misses == 0 and unloaded <= route[2], "Survey wheel contact")
			_check(absf(travel - route[3]) < 0.002, "Survey suspension travel")
			_check(absf(slip - route[4]) < 0.02 and absf(car.linear_velocity.length() - route[5]) < 0.1,
				"Survey steering and grip")
			car.free()
	await _chestnut_queue(data, terrain)
	terrain.free()


func _chestnut_queue(data, terrain) -> void:
	const Driver := preload("res://scripts/core/traffic/street_driver.gd")
	const EAST := Vector2(0.9864, -0.1643)
	const SOUTH := Vector2(0.1643, 0.9864)
	const START := Vector2(-3660.34, -679.94) + EAST * 21 - SOUTH * 2.1
	terrain.stream(data, START)
	var car = CAR.instantiate()
	car.position = Vector3(START.x, data.height_at(START) + 0.02, START.y)
	car.basis = Basis.looking_at(Vector3(-EAST.x, 0, -EAST.y))
	car.owned = true
	car.max_contacts_reported = 16
	car.contact_monitor = true
	root.add_child(car)
	var pilot := Pilot.new()
	pilot.add_to_group("player")
	pilot.collision_layer = 2
	var door := START - SOUTH * 1.65
	pilot.position = Vector3(door.x, data.height_at(door) + 0.15, door.y)
	root.add_child(pilot)
	var front := Driver.new()
	var rear := Driver.new()
	# Reproduce the QA teleport inside two queued cars, independent of stream timing.
	for other in [front, rear]:
		other.setup(0, Color.WHITE)
		other.basis = car.basis
		var at := START + SOUTH * 0.25 + EAST * (-3.0 if other == front else 3.0)
		other.position = Vector3(at.x, data.height_at(at) + 0.035, at.y)
		root.add_child(other)
	await physics_frame
	await physics_frame
	await _press_f()
	_check(car.freeze and not car.driver and pilot.controls_enabled and not car.prompt.visible,
		"Clear door must not release a chassis embedded in traffic")
	Input.action_press("vehicle_accelerate")
	for tick in 90:
		await physics_frame
	Input.action_release("vehicle_accelerate")
	_check(car.position.y >= data.height_at(START), "Embedded EV stays above Chestnut")

	# Allow resting bumper contact: the front and rear extend 2.63 and 2.21 m
	# from the EV origin, and the hatchbacks extend 2.10 m each way.
	front.position -= car.basis.z * 1.72
	rear.position += car.basis.z * 1.31
	await physics_frame
	await physics_frame
	await _press_f()
	_check(car.driver == pilot, "Enter a tightly parked EV")
	var boxed_ticks := 0
	var min_height := INF
	var peak := 0.0
	Input.action_press("vehicle_accelerate")
	for tick in 600:
		match tick:
			241:
				Input.action_release("vehicle_accelerate")
				Input.action_press("vehicle_brake")
			337:
				Input.action_release("vehicle_brake")
				Input.action_press("vehicle_accelerate")
				Input.action_press("vehicle_boost")
				Input.action_press("vehicle_steer_left")
			379:
				Input.action_release("vehicle_boost")
				Input.action_release("vehicle_steer_left")
			480:
				front.free()
		await physics_frame
		if tick < 480:
			var contacts: Array = car.get_colliding_bodies()
			boxed_ticks += int(front in contacts and rear in contacts)
		var xz := Vector2(car.position.x, car.position.z)
		min_height = minf(min_height, car.position.y - data.height_at(xz))
		peak = maxf(peak, car.linear_velocity.length())
	Input.action_release("vehicle_accelerate")
	print("Chestnut boxed ticks: ", boxed_ticks, " minimum height: ", min_height, " peak: ", peak)
	_check(boxed_ticks > 420, "Sustained contact with both bumpers")
	_check(min_height > -0.15 and peak < 25, "No road penetration or velocity spike")
	_check((START - Vector2(car.position.x, car.position.z)).dot(EAST) > 8, "Drives west after release")
	rear.free()
	car.free()
	pilot.free()


func _launch(wet: bool, crest: bool, x := 0.0):
	var car = CAR.instantiate()
	car.freeze = false
	var slope := Basis.IDENTITY if crest else HILL
	car.transform = Transform3D(slope, slope * Vector3(x, 0, 6 if crest else -10))
	car.linear_velocity = -slope.z * 15.0
	root.add_child(car)
	car.wetness = float(wet)
	return car


# Separate test lane. Increase the grade linearly over 14 m instead of
# snapping the road normal from level to 11.5% at the first contact.
func _rounded_lane() -> void:
	_road(Transform3D(Basis.IDENTITY, Vector3(100, -0.2, 10)), Vector3(40, 0.4, 20))
	var last := Vector3(100, 0, 0)
	for i in range(1, 30):
		var distance := 0.5 * i if i <= 28 else 75.0
		var fall := distance * distance / 28.0 if i <= 28 else distance - 7.0
		var end := Vector3(100, -0.115 * fall, -distance)
		var slope := Basis.looking_at(end - last)
		var center := (last + end) * 0.5 - slope.y * 0.2
		_road(Transform3D(slope, center), Vector3(40, 0.4, last.distance_to(end)))
		last = end


func _crest(wet: bool, rounded: bool) -> float:
	var x := 100.0 if rounded else 0.0
	var car = _launch(wet, true, x)
	var camera = car.get_node("Chase")
	camera.follow()
	var minimum := INF
	var unloaded := 0
	var max_gap := 0.0
	var previous_yaw := 0.0
	for i in 180:
		car.steer = 0.55 if i in range(90, 111) else (-0.55 if i in range(111, 132) else 0.0)
		await physics_frame
		var load_n: float = car.loads[0] + car.loads[1]
		if i > 12 and i < 90:
			minimum = minf(minimum, load_n)
			max_gap = maxf(max_gap, car.clearance[0])
			if load_n == 0:
				unloaded += 1
				_check(car.linear_velocity.length() > 13 and car.lateral_slip[0] == 0
					and car.lateral_slip[1] == 0, "Unloaded front tires carry no slip at speed")
		_check(absf(camera.rotation.y - previous_yaw) < 0.02, "Chase camera yaw step")
		previous_yaw = camera.rotation.y
		if i == 89:
			_check(load_n > 7300 and load_n < 10200, "Front axle settled after crest")
		if trace:
			trace.store_csv_line(PackedStringArray([int(rounded), int(wet), i, car.position.x - x,
				car.position.z, car.linear_velocity.length(), car.steering_angle, car.angular_velocity.y,
				camera.rotation.y, load_n, car.loads[2] + car.loads[3], car.travel[0], car.slip,
				car.clearance[0], car.lateral_slip[0], car.lateral_slip[1], car.lateral_slip[2], car.lateral_slip[3]]))
	if rounded:
		_check(minimum > 3000 and minimum < 8250 and max_gap < 0.001, "Rounded crest contact")
	else:
		_check(unloaded > 0 and unloaded < 24 and max_gap > 0.01 and max_gap < 0.1,
			"Sharp seam briefly unloads the axle")
	print("Rounded: ", rounded, " wet: ", wet, " unloaded ticks: ", unloaded,
		" max gap (m): ", max_gap, " final slip (m/s): ", car.slip)
	_check(car.position.x < x - 0.5 and car.slip < 0.3 and absf(car.angular_velocity.y) < 0.06,
		"Steering response and recovery")
	_check(absf(camera.rotation.y - car.rotation.y) < 0.03, "Camera catches up after correction")
	car.free()
	return minimum


func _measure(wet: bool) -> Dictionary:
	var seam := await _crest(wet, false)
	var rounded := await _crest(wet, true)
	var car = _launch(wet, false)
	car.brake = true
	var start: Vector3 = car.position
	for i in 220:
		await physics_frame
		if car.linear_velocity.length() < 0.15:
			break
	var stop := start.distance_to(car.position)
	_check(car.linear_velocity.length() < 0.15, "Stopped downhill")
	car.free()
	car = _launch(wet, false)
	car.steer = 1.0
	for i in 72:
		await physics_frame
	var turn: float = -car.position.x
	car.free()
	return {"seam_N": seam, "rounded_N": rounded, "stop": stop, "turn": turn}


class Pilot extends CharacterBody3D:
	var controls_enabled := true

	func set_controls_enabled(value: bool) -> void:
		controls_enabled = value


func _impact_recovery() -> void:
	var barrier := _road(Transform3D(Basis.IDENTITY, Vector3(0, 1, 0)), Vector3(6, 2, 0.5))
	barrier.physics_material_override = PhysicsMaterial.new()
	barrier.physics_material_override.bounce = 0.2
	var pilot := Pilot.new()
	root.add_child(pilot)
	var car = _launch(false, true)
	car._enter(pilot)
	Input.action_press("vehicle_accelerate")
	for tick in 30:
		await physics_frame
		if car.linear_velocity.z > 0.6:
			break
	_check(car.linear_velocity.z > 0.6, "Impact pushed the EV backwards")
	barrier.free()
	for tick in 90:
		await physics_frame
	_check(not car.brake and car.linear_velocity.z < -5.0, "Held throttle resumes after rebound")

	Input.action_release("vehicle_accelerate")
	Input.action_press("vehicle_brake")
	for tick in 150:
		await physics_frame
	_check(car.brake and car.linear_velocity.length() < 0.15, "Held brake stops without reversing")
	Input.action_release("vehicle_brake")
	await physics_frame
	Input.action_press("vehicle_brake")
	for tick in 45:
		await physics_frame
	_check(not car.brake and car.linear_velocity.z > 2.0, "Second press engages reverse")
	Input.action_release("vehicle_brake")
	Input.action_press("vehicle_accelerate")
	for tick in 90:
		await physics_frame
	_check(car.brake and car.linear_velocity.length() < 0.15, "Forward input stops a reversing EV")
	Input.action_release("vehicle_accelerate")
	car.free()
	pilot.free()


class Witness extends Node:
	var notices := 0

	func can_witness(_point: Vector3) -> bool:
		return true

	func notice(kind: StringName, _point: Vector3, _suspect: Node3D) -> void:
		if kind == &"vehicle_theft":
			notices += 1


func _press_f() -> void:
	var event := InputEventAction.new()
	event.action = "enter_exit_vehicle"
	event.pressed = true
	Input.parse_input_event(event)
	await physics_frame
	await physics_frame


func _doors() -> void:
	var wanted := preload("res://scripts/core/wanted/wanted.gd").new()
	root.add_child(wanted)
	var witness := Witness.new()
	witness.add_to_group("npc")
	root.add_child(witness)
	var player := Pilot.new()
	player.add_to_group("player")
	player.collision_layer = 2
	player.position = Vector3(0, 0, 15)
	root.add_child(player)
	var eye := Camera3D.new()
	player.add_child(eye)
	var car = CAR.instantiate()
	car.position.z = 12
	root.add_child(car)
	await physics_frame
	await physics_frame
	_check(not car.prompt.visible, "No prompt by bumper")
	player.position = Vector3(-1.8, 0, 12)
	var wall := _road(Transform3D(Basis.IDENTITY, Vector3(-1.4, 1, 12)), Vector3(0.1, 2, 2))
	await physics_frame
	await physics_frame
	_check(not car.prompt.visible, "Blocked door")
	wall.free()
	await physics_frame
	await physics_frame
	_check(car.prompt.visible, "Reachable door")
	await _press_f()
	_check(car.driver == player and not player.controls_enabled and not player.visible
		and player.collision_layer == 0 and player.get_meta("active_vehicle", null) == car, "Enter EV")
	_check(root.get_camera_3d() == car.get_node("Chase"), "Driving camera")
	_check(wanted.level == 2 and wanted.suspect() == car and witness.notices == 1,
		"Witnessed theft starts pursuit of the car")
	wall = _road(Transform3D(Basis.IDENTITY, Vector3(-1.6, 1, 12)), Vector3(0.2, 2, 2))
	await _press_f()
	_check(player.position.x > 1 and player.controls_enabled and player.visible
		and player.collision_layer == 2 and not player.has_meta("active_vehicle")
		and root.get_camera_3d() == eye, "Exit on free side and restore player")
	await _press_f()
	_check(car.driver == player and wanted.level == 2 and witness.notices == 1,
		"Report theft only on first entry")
	wall.free()
	car.free()
	player.free()
	witness.free()
	wanted.free()
