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
	_visuals()
	_rounded_lane()
	await _doors()
	await _curb_theft()
	await _traffic_theft()
	await _impact_recovery()
	await _road_weather()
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


func _visuals() -> void:
	var car = CAR.instantiate()
	root.add_child(car)
	var rig = car.get_node("Rig")
	var rim: MeshInstance3D = rig.steering_wheel
	var grip := Vector3(0.15, 0, 0)
	var rest := rim.basis * grip
	_check(rim.position.is_equal_approx(Vector3(0, 0.70, -1.005)), "Steering column centered on driver")
	for angle: float in [-0.5, 0.0, 0.5]:
		car.steering_angle = angle
		rig._physics_process(0)
		var expected := rest.rotated(Vector3(0, 0.39, 1).normalized(), angle)
		_check((rim.basis * grip).is_equal_approx(expected), "Grip turns rigidly about the steering column")
	car.free()
	const Driver := preload("res://scripts/core/traffic/street_driver.gd")
	for kind in [0, 1]:
		var first := Driver.new()
		var second := Driver.new()
		first.setup(kind, Color.RED)
		second.setup(kind, Color.BLUE)
		var parts := first.visuals
		_check(parts.wheels[0].get_parent().has_node("Autopilot"), "Driverless traffic has a roof sensor")
		var hill := Transform3D(HILL, Vector3.FORWARD)
		parts.travel(Transform3D.IDENTITY, hill)
		for wheel in parts.wheels:
			_check(wheel.basis.x.is_equal_approx(Vector3.RIGHT) and not wheel.basis.is_equal_approx(Basis.IDENTITY),
				"Straight rolling wheels on a grade")
			_check_round_tire(wheel)
		var bend := Transform3D(HILL * Basis(Vector3.UP, 0.08), Vector3.FORWARD * 2)
		parts.travel(hill, bend)
		_check(parts.wheels[0].basis.x.z < -0.1 and parts.wheels[2].basis.x.is_equal_approx(Vector3.RIGHT),
			"Only the front pair steers")
		if kind == 1:
			_check(parts.calipers[0].basis.y.is_equal_approx(Vector3.UP)
				and parts.calipers[0].basis.x.is_equal_approx(parts.wheels[0].basis.x),
				"Caliper steers without spinning")
		parts.brake(true)
		_check(parts.brake_light.emission_energy_multiplier > second.visuals.brake_light.emission_energy_multiplier,
			"Brake light is independent of paint and other cars")
		parts.brake(false)
		_check(is_equal_approx(parts.brake_light.emission_energy_multiplier, second.visuals.brake_light.emission_energy_multiplier),
			"Brake release restores the running light")
		first.free()
		second.free()


func _check_round_tire(wheel: MeshInstance3D) -> void:
	var tread := PackedVector3Array()
	for surface in wheel.mesh.get_surface_count():
		for vertex in wheel.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			if Vector2(vertex.y, vertex.z).length() > wheel.position.y - 0.01:
				tread.append(vertex)
	for step in 24:
		var down := Vector3.DOWN.rotated(Vector3.RIGHT, step * TAU / 24)
		var radius := 0.0
		for vertex in tread:
			radius = maxf(radius, down.dot(vertex))
		_check(absf(radius - wheel.position.y) < 0.005, "Tread stays within 5 mm of ground through rotation")


# Drive the actual surveyed triangles as well as the synthetic crest fixtures.
func _survey_contact() -> void:
	var data := preload("res://scenes/world/city_data.gd").new()
	var terrain := preload("res://scenes/world/terrain.gd").new()
	root.add_child(terrain)
	var north := Vector2(-0.164, -0.986).normalized()
	var east := north.orthogonal() * -1.0
	var market := Vector2(-1, 1).normalized()
	# Reference limits from the full-tile collider: max unloaded wheel samples,
	# peak travel (m), peak slip (m/s) and exit speed (m/s).
	for route in [
		[Vector2(-1849, -534), north, 26, 0.057, 0.415, 21.32],
		[Vector2(-1992, -510), north, 12, 0.043, 0.431, 19.50],
		[Vector2(-748, 748), market, 0, 0.017, 0.476, 16.61],
		# Cross both zebra bands at Broadway/Polk and Chestnut/Fillmore.
		[Vector2(-2399.41, -142.45), east, 0, 0.011, 0.466, 16.47],
		[Vector2(-2374.87, -128.13), north, 0, 0.022, 0.454, 17.38],
		[Vector2(-3679.77, -674.83), east, 0, 0.013, 0.456, 16.68],
		[Vector2(-3652.6, -661.38), north, 0, 0.011, 0.453, 17.04],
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
	terrain.free()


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


# The lab still reports its rainy default here, as it does when the city clock lights the road.
func _road_weather() -> void:
	const Presets := preload("res://scripts/core/environment_presets.gd")
	var lab := root.get_node("TuningLab")
	_check(lab.get_state().environment.preset == "sf_dusk_rain", "Lab preset stays rainy")
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	Presets.apply(sky, &"sf_midnight_neon")
	root.add_child(sky)
	var car = CAR.instantiate()
	car.position = Vector3(0, 0, 60)
	car.freeze = false
	root.add_child(car)
	car.linear_velocity = Vector3(0, 0, -15)
	for preset in [&"sf_midnight_neon", &"sf_dusk_rain", &"sf_golden_optimism"]:
		Presets.apply(sky, preset)
		lab.tuning_changed.emit(lab.get_state())
		await process_frame
		await physics_frame
		await physics_frame
		var wet := float(preset == &"sf_dusk_rain")
		_check(car.wetness == wet and Presets.road_wetness(sky.environment) == wet, "EV follows %s road" % preset)
		_check(car.water.count(0.0) == (0 if wet else 4), "Tire water on %s road" % preset)
	car.wetness = 1.0
	await process_frame
	await process_frame
	_check(car.wetness == 1.0, "Pinned wetness holds until the road changes")
	car.free()
	sky.free()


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
	var replay := preload("res://tools/traffic_pilot.gd").new(car)
	for tick in 45:
		var demand := replay.pedal(car, 8.0)
		if demand > 0:
			Input.action_press("vehicle_accelerate", demand)
		else:
			Input.action_release("vehicle_accelerate")
		await physics_frame
	_check(not car.brake and car.linear_velocity.z < -2, "Replay releases and reapplies W after braking")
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
	var rig := preload("res://scenes/player/rig.gd").new()
	rig.name = "Rig"
	player.add_child(rig)
	var eye := Camera3D.new()
	player.add_child(eye)
	var car = CAR.instantiate()
	car.position.z = 12
	root.add_child(car)
	_check(not car.get_node("Rig").visuals.wheels[0].get_parent().has_node("Autopilot"),
		"Player coupe has no autonomous marker")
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
	_check_driver(car, rig)
	_check(wanted.level == 2 and wanted.suspect() == car and witness.notices == 1,
		"Witnessed theft starts pursuit of the car")
	wall = _road(Transform3D(Basis.IDENTITY, Vector3(-1.6, 1, 12)), Vector3(0.2, 2, 2))
	await _press_f()
	_check(player.position.x > 1 and player.controls_enabled and player.visible
		and player.collision_layer == 2 and not player.has_meta("active_vehicle")
		and root.get_camera_3d() == eye, "Exit on free side and restore player")
	var neighbor = CAR.instantiate()
	neighbor.position = car.position + Vector3.RIGHT * 3.58
	root.add_child(neighbor)
	await physics_frame
	await physics_frame
	_check(car.prompt.visible and not neighbor.prompt.visible, "Re-entry beats theft between two doors")
	_check(rig.set_outfit("climbing-suit"), "Change before re-entry")
	await _press_f()
	_check_driver(car, rig)
	_check(car.driver == player and wanted.level == 2 and witness.notices == 1,
		"Report theft only on first entry")
	wall.free()
	neighbor.free()
	car.free()
	player.free()
	witness.free()
	wanted.free()


class Block extends Node3D:
	var data := preload("res://scenes/world/city_data.gd").new()
	var focus := Vector2(-2387, -200)


func _traffic_theft() -> void:
	var block := Block.new()
	root.add_child(block)
	var parking := preload("res://scenes/world/curb_parking.gd").new()
	parking.name = "CurbParking"
	block.add_child(parking)
	parking.set_process(false)
	var cars := preload("res://scenes/vehicles/street_cars.gd").new()
	block.add_child(cars)
	var traffic := cars.Traffic.new(null)
	block.add_child(traffic)
	traffic.set_physics_process(false)
	var wanted := preload("res://scripts/core/wanted/wanted.gd").new()
	block.add_child(wanted)
	var player := Pilot.new()
	player.add_to_group("player")
	player.add_child(Camera3D.new())
	block.add_child(player)
	for kind in [0, 1]:
		var motor := cars.Driver.new()
		motor.setup(kind, Color.RED)
		motor.position = Vector3(15 * kind, 0.035, 35)
		motor.speed = 6.0
		traffic.add_child(motor)
		traffic.cars.append(motor)
		traffic.reservations[motor.junction] = motor
		motor.departure = Vector2(15 * kind, 35)
		traffic.reservations[motor.departure] = motor
		player.position = motor.position + Vector3.LEFT * 1.8
		var coach := motor.coach
		for i in 4:
			await physics_frame
		_check(not cars._preview and cars.marker != motor.position, "Do not direct player into moving traffic")
		motor.speed = 0
		player.position = motor.position + Vector3.BACK * 2.8
		for i in 4:
			await physics_frame
		_check(not motor.held_at_door, "A pedestrian behind the bumper does not hold traffic")
		player.position = motor.position + Vector3.LEFT * 1.8
		for i in 4:
			await physics_frame
		var car := cars._preview
		_check(car and car.prompt.visible and "Occupied" in car.prompt.text
			and cars.marker == motor.position and motor.held_at_door, "Stopped driver and door locator")
		_check(not car._motorist().contacts.visible, "Seated motorists do not project footsteps onto the street")
		await _press_f()
		_check(car and car.driver == player and car.is_ancestor_of(coach)
			and traffic.cars.is_empty() and traffic.reservations.is_empty(), "Handoff preserves model and releases lane")
		var victim := get_first_node_in_group("npc") as CharacterBody3D
		_check(victim and victim.state == victim.State.FLEE and wanted.level == 2, "Displaced driver flees and reports theft")
		if victim:
			victim.state = victim.State.RECOVER
			player.position = victim.position + Vector3.LEFT
			_check(victim.interact(player) == "I saw you take that. Put it back.", "Driver remembers the thief")
			victim.free()
		await _press_f()
		wanted.level = 0
	block.free()


func _curb_theft() -> void:
	var block := Block.new()
	if block.data.osm:
		block.free()
		return
	root.add_child(block)
	var terrain := preload("res://scenes/world/terrain.gd").new()
	block.add_child(terrain)
	terrain.stream(block.data, block.focus)
	var parking := preload("res://scenes/world/curb_parking.gd").new()
	parking.name = "CurbParking"
	block.add_child(parking)
	var cars := preload("res://scenes/vehicles/street_cars.gd").new()
	block.add_child(cars)
	var wanted := preload("res://scripts/core/wanted/wanted.gd").new()
	block.add_child(wanted)
	var player := Pilot.new()
	player.collision_layer = 2
	player.collision_mask = 13
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.82
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	collider.position.y = capsule.height / 2
	player.add_child(collider)
	player.add_to_group("player")
	player.add_child(Camera3D.new())
	block.add_child(player)
	await process_frame
	await process_frame
	var models := {}
	for tile: StaticBody3D in parking.get_children():
		for row: MultiMeshInstance3D in tile.get_children():
			for space in row.spaces:
				if not models.has(space.model):
					models[space.model] = space
	_check(models.size() == 4, "All curb vehicle types nearby")
	for space in models.values():
		player.position = space.pose * Vector3(-1.75, 0.05, 0)
		for i in 3:
			await physics_frame
		_check(cars._preview and cars._preview.prompt.visible, "Reachable " + cars.TYPES[space.model])
	_check(wanted.level == 0 and cars._drivable.is_empty(), "Walking past cars is not theft")
	# Northbound sedan next to a gap on Polk.
	var point := Vector2(-2389.011, -229.087)
	var spot := parking.closest(Vector3(point.x, block.data.height_at(point), point.y))
	if not spot:
		_check(false, "Polk parking loaded")
		block.free()
		return
	var row := spot.row
	var count := row.spaces.size()
	var tile := row.get_parent() as StaticBody3D
	var shapes := tile.get_shape_owners().size()
	player.position = spot.pose * Vector3(-1.75, 0.05, 0)
	await physics_frame
	await physics_frame
	await physics_frame
	var car := cars._preview
	if not car or not car.prompt.visible:
		_check(false, "Street car prompt at clear door")
		block.free()
		return
	_check(car.prompt.text.begins_with("F   Steal sedan") and row.spaces.size() == count, "Preview keeps parked car")
	var local := preload("res://scripts/npc/resident.gd").new()
	local.configure(preload("res://scripts/npc/crowd.gd").STREET[0])
	local.position = spot.pose * Vector3(-4, 0.08, 0)
	block.add_child(local)
	local.look_at(player.position)
	await _press_f()
	_check(car.driver == player and wanted.suspect() == car and wanted.level == 2, "Witnessed curb theft")
	_check(car.has_node("Alarm"), "Spatial alarm at first entry")
	_check(local.memory.get(player.get_instance_id()) == "theft", "Bystander recognizes driver at door")
	_check(row.multimesh.visible_instance_count == count - 1 and tile.get_shape_owners().size() == shapes - 1,
		"Remove one mesh and one static shape")
	_check(not car.get_node("Body").disabled and car.get_node("Body").shape == parking.body_shape(spot),
		"Drivable car retains parked dimensions")
	local.free()
	Input.action_press("vehicle_accelerate")
	for i in 52:
		await physics_frame
	Input.action_release("vehicle_accelerate")
	Input.action_press("vehicle_brake")
	for i in 100:
		await physics_frame
		if car.linear_velocity.length() < 0.4:
			break
	Input.action_release("vehicle_brake")
	await _press_f()
	var parked := car.position
	_check(car.linear_velocity.length() < 0.75, "Exiting does not launch the sedan")
	player.velocity = Vector3.DOWN * 0.3
	player.move_and_slide()
	_check(player.is_on_floor(), "First on-foot step stays grounded")
	await physics_frame
	_check(not player in car.get_collision_exceptions(), "Restore driver collision after exit")
	print("Polk sedan displacement: ", parked - spot.pose.origin, " exit: ", player.controls_enabled)
	_check(parked.distance_to(spot.pose.origin) > 2 and player.controls_enabled, "Pull away and exit")
	var feet := player.position
	player.position.x += 500
	block.focus.x += 500
	await process_frame
	await process_frame
	await physics_frame
	await physics_frame
	_check(not is_instance_valid(car), "Stream out abandoned vehicle")
	player.position = feet
	block.focus.x -= 500
	await process_frame
	await process_frame
	await physics_frame
	await physics_frame
	_check(parking.closest(Vector3(point.x, parked.y, point.y)) == null, "Original bay stays empty")
	car = cars._drivable.get(spot)
	# The live suspension settles by a few millimetres on the first tick.
	_check(car and car.position.distance_to(parked) < 0.02 and car.prompt.text == "F   Enter sedan",
		"Recover same car at new position")
	_check(car and not car.freeze and car.brake, "Restored car brakes but can move on impact")
	await _press_f()
	_check(car and car.driver == player and not car.has_node("Alarm") and wanted.level == 2,
		"Return to car without another report")
	await _press_f()
	wanted.level = 0
	player.position = models[3].pose * Vector3(-1.75, 0.05, 0)
	for i in 3:
		await physics_frame
	var occupied_van := cars._preview.has_node("Motorist")
	await _press_f()
	var van := player.get_meta("active_vehicle", null) as RigidBody3D
	_check(van and van.vehicle_label == "van" and wanted.level == (2 if occupied_van else 0),
		"Only occupied vans report theft without bystanders")
	await _press_f()
	var hatch := parking.closest(Vector3(-2397.793, 42.09, -227.286))
	if not hatch or hatch.model != 0:
		_check(false, "Polk hatchback loaded")
		block.free()
		return
	player.position = hatch.pose * Vector3(-1.75, 0.05, 0)
	for i in 3:
		await physics_frame
	var batch := hatch.row.multimesh
	var parked_mesh := batch.mesh
	var occupied := hatch.row.spaces.size()
	await _press_f()
	var stolen := player.get_meta("active_vehicle", null) as RigidBody3D
	_check(stolen and stolen.vehicle_label == "hatchback" and batch.visible_instance_count == occupied - 1,
		"Taking a hatchback clears its entire parked instance")
	var source := parking.MODELS[0].instantiate()
	if stolen and source.has_node("Wheel0"):
		var body: MeshInstance3D = source.get_node("Coachwork")
		var vertices := 0
		for i in 4:
			var original: MeshInstance3D = source.get_node("Wheel%d" % i)
			vertices += original.mesh.surface_get_array_len(0)
			var wheel := stolen.get_node_or_null("Wheels/Wheel%d" % i) as MeshInstance3D
			_check(wheel and wheel.mesh == original.mesh and wheel.position.distance_to(original.position) < 0.03,
				"Drivable hatch retains wheel %d at the axle" % i)
		_check(parked_mesh.surface_get_array_len(body.mesh.get_surface_count()) == vertices,
			"Parked batch includes all wheel geometry")
		var shell := parking.body_mesh(hatch)
		_check(shell.multimesh.mesh.get_surface_count() == body.mesh.get_surface_count(),
			"Drivable shell omits the parked wheel batch")
		shell.free()
	source.free()
	block.free()


func _check_driver(car: Node3D, rig: Node3D) -> void:
	var outfit: String = rig.outfit_id
	var driver := car.get_node_or_null("Occupant") as Node3D
	if not driver or driver.outfit_id != outfit:
		_check(false, "Missing seated driver in " + outfit)
		return
	var skeleton := driver.skeleton as Skeleton3D
	var mesh: Mesh = skeleton.find_child("Mesh_0", true, false).mesh
	_check(mesh != rig.skeleton.find_child("Mesh_0", true, false).mesh, "Private seated mesh")
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for side in ["Left", "Right"]:
		var prefix := "mixamorig_" + str(side)
		var foot := _joint(car, skeleton, prefix + "Foot")
		var label := "%s %s" % [outfit, side]
		_check(foot.z < -1.0 and foot.y < 0.25, label + " foot reaches forward into footwell")
		var hand := skeleton.find_bone(prefix + "Hand")
		var sign_x := 1 if side == "Left" else -1
		var grip := Vector3(-sign_x * 0.137, 0.72, -1.014)
		var center := Vector3(0, 0.70, -1.005)
		var pivot := Vector3(0.804, 1.330, -0.033) if outfit == "casual" else Vector3(0.803, 1.390, -0.076)
		pivot.x *= sign_x
		var folded := 0
		var pads := 0
		var thumb := 0
		var beyond := 0
		for point in vertices:
			var offset := point - pivot
			var radius := Vector2(offset.x, offset.y + offset.z * 0.15).length()
			if absf(offset.z) < 0.045 and offset.y < -0.008 and radius < 0.019:
				pads += 1
			var near_side := -sign_x * offset.x
			# The upper face of the rim sits 17-19 mm toward the driver.
			if near_side > 0.014 and near_side < 0.021 and offset.z > 0.054 \
					and offset.y > -0.026 and offset.y < -0.008:
				thumb += 1
			if absf(offset.x) < 0.025 and offset.y < -0.018 and absf(offset.z) < 0.045:
				folded += 1
			if point.x * sign_x > 0.865:
				beyond += 1
		_check(folded > 10 and beyond == 0, label + " fingers curl back around the rim")
		_check(pads > 15 and thumb >= 4, label + " finger pads and thumb tip reach the rim")
		for angle: float in [-0.55, 0.55, 0.0]:
			car.steering_angle = angle
			car._physics_process(0)
			var expected := center + (grip - center).rotated(Vector3(0, 0.39, 1).normalized(), angle)
			var pose := skeleton.get_bone_global_pose(hand) * skeleton.get_bone_global_rest(hand).affine_inverse()
			var actual := car.to_local(skeleton.to_global(pose * pivot))
			_check(actual.distance_to(expected) < 0.002, label + " tracks wheel at " + str(angle))
		print(label, " folded finger vertices ", folded, " foot ", foot)


func _joint(car: Node3D, skeleton: Skeleton3D, bone: String) -> Vector3:
	var at := skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
	return car.to_local(skeleton.to_global(at))
