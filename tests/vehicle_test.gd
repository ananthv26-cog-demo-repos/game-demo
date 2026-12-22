extends SceneTree

const CAR := preload("res://scenes/vehicles/hover_car.tscn")
const Streets := preload("res://scenes/world/districts/north_beach_russian_hill/streets.gd")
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
	_headlights()
	await _tire_tracks()
	await _doors()
	await _rollover()
	await _curb_theft()
	await _traffic_theft(false)
	await _traffic_theft(true)
	await _impact_recovery()
	await _road_weather()
	await _arrow_controls()
	var dry: Dictionary = await _measure(false)
	var wet: Dictionary = await _measure(true)
	_check(dry.stop > 8 and wet.stop > dry.stop * 1.25 and wet.stop < 32, "Wet braking distance")
	_check(dry.turn > wet.turn * 1.08 and wet.turn > 1, "Wet cornering grip")
	print("Jolt hill suite: dry ", dry, " wet ", wet)
	await _survey_contact()
	await _pavement_contact()
	await _lombard_curbs()
	if trace:
		trace.close()
	# Fixed simulation time can outrun the real-time audio thread's last mix.
	if ResourceLoader.exists("res://scripts/audio/vehicle_audio.gd"):
		OS.delay_msec(120)
		await process_frame
	quit(int(failed))


func _tire_tracks() -> void:
	var tracks := preload("res://scenes/world/grass_tracks.gd").new()
	const Dynamics := preload("res://scenes/vehicles/ev_dynamics.gd")
	var car: Dynamics = CAR.instantiate()
	car.position.z = 20
	car.freeze = false
	root.add_child(car)
	for i in 12:
		await physics_frame
	var focus := Vector2(0, 20)
	tracks.advance(self, focus, 0.05)
	for offset: Vector3 in car.REST:
		_check(tracks.remaining(car.to_global(offset)) > 1.0, "Grounded tire presses grass")
	_check(tracks.remaining(car.position) == 0.0, "Grass between tires stays upright")
	var start := car.position
	car.linear_velocity.z = 12
	for i in 6:
		await physics_frame
	tracks.advance(self, focus, 0.1)
	var mid := start.lerp(car.position, 0.5) + Vector3(car.TRACK, 0, car.REAR)
	_check(tracks.remaining(mid) > 1.0, "Fast wheels leave an unbroken track")
	car.position.y = 4
	for i in 5:
		await physics_frame
	tracks.advance(self, focus, 2.0)
	_check(tracks.remaining(mid) == 0 and tracks.remaining(car.to_global(car.REST[0])) == 0,
		"Tracks fade and unloaded tires do not stamp")
	car.free()
	var driver := preload("res://scripts/core/traffic/street_driver.gd").new()
	driver.setup(0, Color.WHITE)
	driver.position = Vector3(-3, 0.035, 20)
	root.add_child(driver)
	tracks.advance(self, focus, 0.05)
	var wheel: Node3D = driver.visuals.wheels[0]
	var tread := wheel.global_position
	tread.y = 0.0
	_check(tracks.remaining(tread) > 1.0, "Street traffic presses at the tire, not the chassis")
	driver.position.x += 6
	tracks.advance(self, focus, 0.05)
	_check(tracks.remaining(tread + 3 * Vector3.RIGHT) == 0, "No track across a traffic respawn")
	driver.free()
	tracks.clear()


func _headlights() -> void:
	var clock := preload("res://scenes/world/city_clock.gd").new()
	clock.add_to_group(&"city_clock")
	root.add_child(clock)
	clock.set_time(4, 22 * 60)
	var car := CAR.instantiate()
	var left := car.get_node("Rig/Left") as SpotLight3D
	var right := car.get_node("Rig/Right") as SpotLight3D
	var day := _beam(left)
	root.add_child(car)
	var night := _beam(left)
	for lamp: SpotLight3D in [left, right]:
		_check(lamp.spot_range >= 35 and lamp.spot_attenuation < 0.5,
			"EV spawned at night carries both beams down the lane")
		_check(lamp.rotation.x < day.x and lamp.light_volumetric_fog_energy < day.w,
			"Longer beams dip and scatter less in fog")
	clock.set_time(4, 6 * 60)
	_check(left.spot_attenuation > night.z and left.spot_attenuation < day.z,
		"Headlights fade through dawn")
	clock.set_time(4, 12 * 60)
	_check(_beam(left).is_equal_approx(day) and _beam(right).is_equal_approx(day),
		"Noon restores the scene's daylight beams")
	clock.set_time(4, 22 * 60)
	_check(_beam(left).is_equal_approx(night) and _beam(right).is_equal_approx(night),
		"Night beams return without drift")
	var lighting := WorldEnvironment.new()
	lighting.environment = preload("res://scenes/world/sf_cyberpunk_environment.tres")
	root.add_child(lighting)
	EnvironmentPresets.apply(lighting, &"sf_golden_optimism")
	clock.set_time(4, 23 * 60)
	_check(_beam(left).is_equal_approx(day), "Fixed golden-hour preview ignores clock night")
	EnvironmentPresets.apply(lighting, &"sf_midnight_neon")
	clock.set_time(4, 18 * 60)
	_check(_beam(left).is_equal_approx(night), "Fixed midnight preview ignores clock dusk")
	lighting.free()
	car.free()
	clock.free()


func _beam(lamp: SpotLight3D) -> Vector4:
	return Vector4(lamp.rotation.x, lamp.spot_range, lamp.spot_attenuation, lamp.light_volumetric_fog_energy)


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
		if kind == 1:
			var shell: MeshInstance3D = parts.wheels[0].get_parent().get_node("Coachwork")
			var lacquer := 0
			for i in shell.mesh.get_surface_count():
				var finish := shell.get_active_material(i) as StandardMaterial3D
				if finish and finish.roughness_texture == preload("res://assets/textures/metal/finishes.png"):
					lacquer += 1
					_check(finish.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GREEN,
						"tinted panels use the lacquer channel")
			_check(lacquer == 2, "lacquer only on the two painted surfaces")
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
	await _chestnut_queue(data, terrain)
	terrain.free()


class RoadWorld extends Node3D:
	var data := preload("res://scenes/world/city_data.gd").new()


func _pavement_contact() -> void:
	var world := RoadWorld.new()
	world.add_to_group(&"sf_world")
	root.add_child(world)
	var terrain := preload("res://scenes/world/terrain.gd").new()
	world.add_child(terrain)
	var streets := Streets.new(world.data)
	var top := Streets.TOP
	streets.road(world, streets.line(top - Streets.HYDE * 432, top + Streets.HYDE * 505), false, true)
	streets.road(world, streets.line(Vector2(-2339.02, -792.79), top))
	streets.road(world, streets.crooked(), true)
	for site in [
		[&"16th", Vector2(-2137.198, 3279.416), Vector2(-0.99664, 0.081903)],
		[&"Hyde", Vector2(-2203.418, -863.347), -Streets.HYDE],
		[&"Lombard west", top - Streets.EAST * 15, Streets.EAST],
		[&"Lombard shoulder", Vector2(-2288.084, -798.254), Streets.EAST],
		[&"Onto brick", top + Streets.EAST * 5.6, Streets.EAST],
		[&"Off brick", top + Streets.EAST * 5.6, -Streets.EAST],
	]:
		var p: Vector2 = site[1]
		var f: Vector2 = site[2]
		terrain.stream(world.data, p)
		var car = CAR.instantiate()
		car.owned = true
		car.position = streets.at(p, 0.15)
		car.basis = Basis.looking_at(streets.at(p + f) - streets.at(p - f))
		car.freeze = false
		car.brake = true
		car.handbrake = true
		world.add_child(car)
		for tick in 360:
			await physics_frame
		await process_frame
		var faces := PackedVector3Array()
		for road in world.get_children():
			if not road is MeshInstance3D:
				continue
			var arrays: Array = road.mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			# avenue.gdshader raises the brick entrance above its collision mesh.
			if arrays[Mesh.ARRAY_TEX_UV2] != null:
				var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
				for i in vertices.size():
					vertices[i].y += uv2[i].x
			for k in range(0, indices.size(), 3):
				if vertices[indices[k]].distance_to(car.position) < 6:
					for j in 3:
						faces.append(vertices[indices[k + j]])
		var depths := _tire_depths(car, world.data, faces)
		var rig := car.get_node("Rig") as Node3D
		_check(rig.transform == Transform3D.IDENTITY, "Cabin stays fixed to the driver's seat")
		print(site[0], " EV depth (m): ", depths)
		for i in 4:
			var squash := clampf(car.loads[i] * 0.000003, 0, 0.021)
			_check(squash > 0.008 and absf(depths[i] - squash) < 0.004,
				"%s wheel %d depth %.4f vs squash %.4f" % [site[0], i, depths[i], squash])
		if site[0] == &"Hyde":
			car.freeze = true
			await physics_frame
			await physics_frame
			car.loads.fill(0.0)
			car.clearance.fill(0.025)
			for i in 4:
				car.travel[i] += car.clearance[i]
			var travel: PackedFloat32Array = car.travel.duplicate()
			await physics_frame
			await process_frame
			_check(car.travel == travel, "Visual fit leaves suspension travel untouched")
			for depth in _tire_depths(car, world.data, faces):
				_check(absf(depth + 0.025) < 0.004, "Unloaded tread retains its 25 mm air gap")
		car.free()
	world.free()


# Compare against actual road triangles, not the sampler used to pose the rig.
func _tire_depths(car: Node3D, data, faces: PackedVector3Array) -> Array:
	var depths := [-INF, -INF, -INF, -INF]
	var crown := -INF
	for hub: MeshInstance3D in car.get_node("Rig").find_children("*", "MeshInstance3D", true, false):
		for s in hub.mesh.get_surface_count():
			if hub.mesh.surface_get_material(s).resource_name not in ["Tireside", "Tiretread"]:
				continue
			var arrays := hub.mesh.surface_get_arrays(s)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			# The split meshes retain vertices belonging to other wheels.
			for index in arrays[Mesh.ARRAY_INDEX]:
				var point := hub.to_global(vertices[index])
				var local := car.to_local(point)
				crown = maxf(crown, local.y)
				if local.y > 0.25:
					continue
				var i := int(local.x > 0) + 2 * int(local.z > 0)
				var height: float = data.height_at(Vector2(point.x, point.z))
				for k in range(0, faces.size(), 3):
					var hit = Geometry3D.segment_intersects_triangle(point + Vector3.UP,
						point - Vector3.UP, faces[k], faces[k + 1], faces[k + 2])
					if hit != null:
						height = maxf(height, hit.y)
				depths[i] = maxf(depths[i], height - point.y)
	_check(crown < 0.925, "Parked tread stays under the fender (%.4f m)" % crown)
	return depths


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


func _arrow(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _arrow_controls() -> void:
	var pilot := Pilot.new()
	root.add_child(pilot)
	for pedal in [KEY_UP, KEY_DOWN]:
		for turn in [KEY_LEFT, KEY_RIGHT]:
			var car = CAR.instantiate()
			car.owned = true
			car.position = Vector3(0, 0, 60)
			root.add_child(car)
			car._enter(pilot)
			_arrow(pedal, true)
			_arrow(turn, true)
			for tick in 60:
				await physics_frame
			var forward: Vector3 = -car.basis.z
			print("Arrow drive: reverse=", pedal == KEY_DOWN, " left=", turn == KEY_LEFT,
				" nose x=", forward.x, " z=", car.position.z)
			_check((60 - car.position.z) * (1 if pedal == KEY_UP else -1) > 1.5,
				"Arrow drives in the requested direction")
			_check(forward.x * (-1 if turn == KEY_LEFT else 1) > 0.15,
				"Arrow turns the nose the same way in forward and reverse")
			if pedal == KEY_DOWN:
				# A moving obstacle can push the EV forward against held reverse.
				car.linear_velocity = forward * 8
				for tick in 3:
					await physics_frame
				_check(car.steer == (1 if turn == KEY_LEFT else -1),
					"Forward push restores forward steering despite held Down")
				car.linear_velocity = -forward * 5
				for tick in 3:
					await physics_frame
			_arrow(pedal, false)
			for tick in 15:
				await physics_frame
			_check(car.angular_velocity.y * (1 if turn == KEY_LEFT else -1) > 0.1,
				"Steering stays consistent when the driver lifts off")
			_arrow(turn, false)
			car.free()
			await physics_frame

	var barrier := _road(Transform3D(Basis.IDENTITY, Vector3(0, 1, 30)), Vector3(6, 2, 0.5))
	for wet in [false, true]:
		for pedal in [KEY_DOWN, KEY_UP]:
			var car = CAR.instantiate()
			car.owned = true
			car.position = Vector3(0, 0, 34)
			car.rotation.y = 0.0 if pedal == KEY_DOWN else PI
			root.add_child(car)
			car.wetness = float(wet)
			car._enter(pilot)
			car.linear_velocity = Vector3.FORWARD * 9
			_arrow(pedal, true)
			var hit := -1
			var clear := -1
			var impact_z := 0.0
			for tick in 90:
				await physics_frame
				if hit < 0 and car.get_contact_count() > 0:
					hit = tick
					impact_z = car.position.z
				if hit >= 0 and car.position.z > impact_z + 1 and car.linear_velocity.z > 2:
					clear = tick - hit
					break
			print("Wall impact: front=", pedal == KEY_DOWN, " wet=", wet, " ticks to clear 1 m=", clear)
			_check(hit > 0 and clear > 0 and clear <= 45 and not car.brake,
				"Held arrow drives away from the wall without a second press")
			_arrow(pedal, false)
			car.free()
			await physics_frame
	barrier.free()
	pilot.free()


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
	var impact := car.get_node_or_null("VehicleAudio/Impact") as AudioStreamPlayer3D
	_check(impact != null and impact.position.z < 0, "crush heard ahead at barrier")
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


func _lombard_curbs() -> void:
	var streets := Streets.new(Streets.CityData.new())
	var terrain := preload("res://scenes/world/terrain.gd").new()
	root.add_child(terrain)
	terrain.stream(streets.data, Streets.TOP)
	var path := streets.crooked()
	for distance in range(8, 21):
		var lane := Streets.TOP - Streets.HYDE * distance - Streets.EAST * 2.75
		var west := streets.data.height_at(lane - Streets.EAST * 0.9)
		var east := streets.data.height_at(lane + Streets.EAST * 0.9)
		_check(absf(east - west) < 1.8 * 0.03, "Keep Hyde's west lane below 3% cross slope")
	# Guard against making curb tests pass by cutting across the gardens.
	var bends := [Vector2(-2172.14, -830.33), Vector2(-2156.17, -818.52),
		Vector2(-2143.64, -834.51), Vector2(-2128.34, -823.57),
		Vector2(-2114.35, -839.43), Vector2(-2099.24, -828.12),
		Vector2(-2084.89, -844.66), Vector2(-2071.07, -833.11)]
	_check(path.sample_baked(0).is_equal_approx(Streets.TOP)
			and path.sample_baked(path.get_baked_length()).is_equal_approx(Streets.BASE)
			and absf(path.get_baked_length() - 200.84) < 0.1, "Preserve the surveyed Lombard route")
	for bend in bends:
		_check(path.get_closest_point(bend).distance_to(bend) < 0.1, "Keep Lombard bend at %s" % bend)
	streets.road(terrain, path, true)
	await physics_frame
	await physics_frame
	# Turn in early on the two lines that high-centered on the brick edge.
	for wet in [true, false]:
		await _clip_curb(streets, path, Vector2(-2171, -827), 9.0, 24, wet)
		await _clip_curb(streets, path, Vector2(-2112, -835), 13.5, 16, wet)
		await _back_into_first_turn(streets, path, wet)
	await _replay_lombard_reverse(path)
	await _coast_into_curb(path)
	await _lombard_descent(streets, path)
	terrain.free()


# Start at the reported brake release (tick 1429), not before it. Heading
# was not logged; 48.25 degrees from +X reproduces the old stop within 2 cm.
func _coast_into_curb(path: Curve2D) -> void:
	var release := Vector3(-2134.533, 69.669, -828.029)
	var ray := PhysicsRayQueryParameters3D.create(release + Vector3.UP, release - Vector3.UP, 1)
	var deck := root.world_3d.direct_space_state.intersect_ray(ray)
	_check(not deck.is_empty(), "Brick deck at brake release")
	if deck.is_empty():
		return
	var pilot := Pilot.new()
	var heading := Vector2.RIGHT.rotated(deg_to_rad(48.25))
	var car := _spawn_on_deck(release, deck.normal, heading, 3.21 / 3.6, true, pilot)
	for tick in 900:
		await physics_frame
		if tick == 2:
			_check(Array(car.loads).min() > 0, "All tires loaded after brake release")
	var stop := car.position
	var p := Vector2(stop.x, stop.z)
	_check(car.linear_velocity.length() < 0.1 and Array(car.loads).min() > 0
			and p.distance_to(path.get_closest_point(p)) < 2.1 and car.get_contact_count() > 0,
		"Unsteered coast stops against the curb with four loaded tires")
	_drive_inputs(-1, 0)
	var ticks := 0
	while ticks < 180 and stop.distance_to(car.position) <= 3:
		await physics_frame
		ticks += 1
	_drive_inputs(0, 0)
	print("Lombard estimated brake release: stop=", stop, " reverse ticks=", ticks)
	_check(stop.distance_to(car.position) > 3 and car.linear_velocity.dot(car.basis.z) > 1
			and car.get_contact_count() == 0, "Straight reverse clears the coast stop in three seconds")
	car.free()
	pilot.free()


# QA's low-speed digital driver, looking 4.5 m ahead. No recovery manoeuvres.
func _lombard_descent(streets: Streets, path: Curve2D) -> void:
	var pilot := Pilot.new()
	var car := _launch_on_brick(streets, path, 1.5, 0, 0, true, pilot)
	if not car:
		pilot.free()
		return
	for tick in 60:
		await physics_frame
	var length := path.get_baked_length()
	var progress := 0.0
	var slow := 0
	var contact := false
	for tick in 3600:
		await physics_frame
		progress = path.get_closest_offset(Vector2(car.position.x, car.position.z))
		if progress > length - 0.5:
			break
		for body in car.get_colliding_bodies():
			contact = contact or body.get_parent().name == "RetainingCurbs"
		var speed := -car.basis.z.dot(car.linear_velocity)
		slow = slow + 1 if tick >= 60 and absf(speed) < 0.3 else 0
		if slow >= 120:
			break
		var target := path.sample_baked(minf(length, progress + 4.5))
		var local := car.to_local(Vector3(target.x, car.position.y, target.y))
		var angle := atan(2 * 3.02 * sin(atan2(local.x, -local.z)) / 4.5)
		var error: float = angle + car.steering_angle
		_drive_inputs(1 if speed < 3.3 else (-1 if speed > 4.0 else 0),
			1 if error > 0.04 else (-1 if error < -0.04 else 0))
	_drive_inputs(0, 0)
	print("Lombard wet 3.5 m/s descent: progress=", progress, " curb contact=", contact)
	_check(progress > length - 0.5 and not contact,
		"Wet 3.5 m/s descent without stops or curb contact (%.1f / %.1f m)" % [progress, length])
	car.free()
	pilot.free()


func _vec(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _pose(state: Dictionary) -> Transform3D:
	return Transform3D(Basis(_vec(state.bx), _vec(state.by), _vec(state.bz)), _vec(state.origin))


func _drive_inputs(throttle: int, steering: int) -> void:
	for action in [["vehicle_accelerate", throttle > 0], ["vehicle_brake", throttle < 0],
			["vehicle_steer_left", steering < 0], ["vehicle_steer_right", steering > 0]]:
		if action[1]:
			Input.action_press(action[0])
		else:
			Input.action_release(action[0])


# Wet free-roam capture at 60 Hz: clip the upper bend, reverse with changing
# steering, then repeatedly try to escape. The old taper left one loaded tire.
func _replay_lombard_reverse(path: Curve2D) -> void:
	var capture = JSON.parse_string(FileAccess.get_file_as_string("res://tests/lombard_reverse.json"))
	if not capture is Dictionary or not capture.has_all(["start", "inputs_w_s_ticks", "nose_on_curb"]):
		_check(false, "Load the Lombard reverse capture")
		return
	var start: Dictionary = capture.start
	var pilot := Pilot.new()
	root.add_child(pilot)
	var car = CAR.instantiate()
	car.owned = true
	root.add_child(car)
	car.freeze = false
	car.transform = _pose(start)
	car.linear_velocity = _vec(start.lv)
	car.angular_velocity = _vec(start.av)
	car.steering_angle = start.steering_angle
	car.wetness = start.wetness
	var ticks := 0
	var peak := 0.0
	# Reconstruct the original wheel and brake commands. Replaying the old
	# keys through nose-relative steering would miss the captured curb entirely.
	var stopping := false
	for run in capture.inputs_w_s_ticks:
		if car.throttle != run[0]:
			stopping = -car.basis.z.dot(car.linear_velocity) * run[0] < -0.6
		car.throttle = run[0]
		car.steer = -run[1]
		for tick in int(run[2]):
			car.brake = stopping or (run[0] == 0 and absf(car.basis.z.dot(car.linear_velocity)) < 0.65)
			await physics_frame
			ticks += 1
			var p := Vector2(car.position.x, car.position.z)
			peak = maxf(peak, p.distance_to(path.get_closest_point(p)))
	car._enter(pilot)
	await physics_frame
	_check(ticks == 2317 and peak < 2.1, "Stay on deck through the captured reverse at (-2178, -821)")
	var from: Vector3 = car.position
	_drive_inputs(1, 0)
	for tick in 180:
		await physics_frame
		if from.distance_to(car.position) > 3:
			break
	_drive_inputs(0, 0)
	print("Lombard reverse replay: ticks=", ticks, " peak offset=", peak, " drive m=", from.distance_to(car.position))
	_check(from.distance_to(car.position) > 3 and -car.linear_velocity.dot(car.basis.z) > 1,
		"Normal throttle drives away after the captured reverse")
	car.free()
	pilot.free()
	for wet in [true, false]:
		await _reverse_off_shoulder(path, _pose(capture.nose_on_curb), wet)


# Saved at rest after backing out of the upper clip with S+D for another
# second, then S for 2.5 seconds and driving onto the opposite curb.
func _reverse_off_shoulder(path: Curve2D, pose: Transform3D, wet: bool) -> void:
	var pilot := Pilot.new()
	root.add_child(pilot)
	var car = CAR.instantiate()
	car.owned = true
	car.transform = pose
	root.add_child(car)
	car._enter(pilot)
	car.wetness = float(wet)
	for tick in 20:
		await physics_frame
	_check(car.loads[0] > 0 and car.loads[1] > 0, "Both front tires supported at (-2180, -826)")
	var start: Vector3 = car.position
	_drive_inputs(-1, 0)
	for tick in 180:
		await physics_frame
		if start.distance_to(car.position) > 3:
			break
	_drive_inputs(0, 0)
	var p := Vector2(car.position.x, car.position.z)
	_check(start.distance_to(car.position) > 3 and car.linear_velocity.dot(car.basis.z) > 1
			and p.distance_to(path.get_closest_point(p)) < 1.2,
		"Straight reverse clears the first shoulder within three seconds, wet=%s" % wet)
	car.free()
	pilot.free()


func _launch_on_brick(streets: Streets, path: Curve2D, s: float, angle: float,
		speed: float, wet: bool, pilot: Pilot) -> RigidBody3D:
	var tangent := path.sample_baked(maxf(s - 2, 0)).direction_to(path.sample_baked(s + 2))
	var heading := tangent.rotated(deg_to_rad(angle))
	var at: Vector3 = streets.at(path.sample_baked(s))
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3, at - Vector3.UP, 1)
	var deck := root.world_3d.direct_space_state.intersect_ray(ray)
	_check(not deck.is_empty(), "Brick deck at %.2f m" % s)
	if deck.is_empty():
		return null
	return _spawn_on_deck(deck.position + Vector3.UP * 0.025, deck.normal, heading, speed, wet, pilot)


func _spawn_on_deck(origin: Vector3, normal: Vector3, heading: Vector2, speed: float,
		wet: bool, pilot: Pilot) -> RigidBody3D:
	var forward := Vector3(heading.x, 0, heading.y)
	forward.y = -normal.dot(forward) / normal.y
	root.add_child(pilot)
	var car = CAR.instantiate()
	car.owned = true
	car.position = origin
	car.basis = Basis.looking_at(forward, normal)
	car.max_contacts_reported = 8
	car.contact_monitor = true
	root.add_child(car)
	car._enter(pilot)
	car.linear_velocity = forward.normalized() * speed
	car.wetness = float(wet)
	return car


func _back_into_first_turn(streets: Streets, path: Curve2D, wet: bool) -> void:
	# Reversing uphill can put the right rear over the old curb taper.
	var pilot := Pilot.new()
	var s := path.get_closest_offset(Vector2(-2171, -827)) - 9.0
	var car := _launch_on_brick(streets, path, s, -19, -2.5, wet, pilot)
	if not car:
		pilot.free()
		return
	var turn := path.get_closest_offset(Vector2(-2178, -821))
	Input.action_press("vehicle_brake")
	for tick in 120:
		await physics_frame
		if path.get_closest_offset(Vector2(car.position.x, car.position.z)) <= turn:
			break
	Input.action_release("vehicle_brake")
	# W brakes while rolling backwards; release and press again to drive.
	Input.action_press("vehicle_accelerate")
	for tick in 45:
		await physics_frame
	Input.action_release("vehicle_accelerate")
	await physics_frame
	var stopped := car.position
	var p := Vector2(stopped.x, stopped.z)
	_check(p.distance_to(Vector2(-2178, -821)) < 2 and p.distance_to(path.get_closest_point(p)) < 2.1,
		"Rear stays on the deck when backing through the first turn")
	Input.action_press("vehicle_accelerate")
	for tick in 180:
		await physics_frame
		if stopped.distance_to(car.position) > 3:
			break
	Input.action_release("vehicle_accelerate")
	_check(stopped.distance_to(car.position) > 3 and -car.linear_velocity.dot(car.basis.z) > 1,
		"Drive forward after reversing onto the first curb")
	car.free()
	pilot.free()


func _clip_curb(streets: Streets, path: Curve2D, bend: Vector2, approach: float, angle: float, wet: bool) -> void:
	var pilot := Pilot.new()
	var s := path.get_closest_offset(bend) - approach
	var car := _launch_on_brick(streets, path, s, angle, 4.9, wet, pilot)
	if not car:
		pilot.free()
		return
	Input.action_press("vehicle_steer_right")
	var impact := -1
	var speed := 0.0
	var contained := true
	var elapsed := 0
	for tick in 180:
		var before: float = car.linear_velocity.length()
		await physics_frame
		var p := Vector2(car.position.x, car.position.z)
		contained = contained and p.distance_to(path.get_closest_point(p)) < 2.1
		if impact < 0 and car.get_contact_count() > 0:
			impact = tick
			speed = before
		elapsed = tick - impact
		if tick == 90:
			Input.action_release("vehicle_steer_right")
		if tick > 90 and car.linear_velocity.length() < 0.05:
			break
	_check(impact > 0 and absf(speed - 5.0) < 0.5, "Curb strike near 5 m/s at %s" % bend)
	_check(contained and car.linear_velocity.length() < 0.1, "Curb holds the EV at %s" % bend)
	var stopped: Vector3 = car.position
	Input.action_press("vehicle_brake")
	Input.action_press("vehicle_steer_left")
	var escaped := -1
	for tick in 180:
		await physics_frame
		var p := Vector2(car.position.x, car.position.z)
		if car.get_contact_count() == 0 and car.position.distance_to(stopped) > 3.0 \
				and car.linear_velocity.dot(car.basis.z) > 1.0 and p.distance_to(path.get_closest_point(p)) < 1.2:
			escaped = tick + 1
			break
	Input.action_release("vehicle_brake")
	Input.action_release("vehicle_steer_left")
	print("Lombard ", bend, " wet=", wet, " impact m/s=", speed, " stop=", stopped,
		" ticks to rest=", elapsed, " reverse ticks=", escaped)
	_check(escaped > 0 and elapsed + escaped <= 180, "Back clear within three seconds of impact at %s" % bend)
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


func _rollover() -> void:
	var player := Pilot.new()
	player.add_to_group("player")
	player.collision_layer = 2
	player.collision_mask = 15
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.32
	shape.shape.height = 1.82
	shape.position.y = 0.91
	player.add_child(shape)
	player.add_child(Camera3D.new())
	root.add_child(player)
	for roll in [PI / 2, PI, -PI / 2]:
		var car := CAR.instantiate() as RigidBody3D
		car.transform = Transform3D(HILL * Basis(Vector3.BACK, roll), HILL * Vector3(0, 1.12, -30))
		root.add_child(car)
		car._enter(player)
		await physics_frame
		_check("Flip car" in car.driving_hint(), "Rollover shows recovery control")
		if roll < 0:
			var obstacle := _road(Transform3D(HILL, HILL * Vector3(1.43, 0.65, -30)), Vector3(0.2, 1, 1))
			await physics_frame
			_check(not car._right_car(), "Never flip into an occupied space")
			obstacle.free()
			var event := InputEventKey.new()
			event.physical_keycode = KEY_R
			event.pressed = true
			Input.parse_input_event(event)
			for i in 45:
				await physics_frame
			_check(car.global_basis.y.dot(HILL.y) > 0.99 and car.driver == player
				and car.linear_velocity.length() < 0.75, "R rights the occupied EV on the grade")
		await _press_f()
		_check(not car.driver and player.visible and player.controls_enabled
			and not player.has_meta("active_vehicle") and player.collision_layer == 2
			and absf(player.position.dot(HILL.y)) < 0.09, "F lands on the hill after a rollover")
		car.free()
	var moving := CAR.instantiate() as RigidBody3D
	moving.position.z = 60
	root.add_child(moving)
	moving._enter(player)
	moving.linear_velocity = Vector3.FORWARD * 8.0
	await _press_f()
	_check(moving.driver == player and moving.brake, "F brakes before exit at speed")
	for i in 150:
		await physics_frame
		if not moving.driver:
			break
	_check(not moving.driver and player.controls_enabled, "One press exits when stopped")
	moving.free()
	player.free()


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
	var latch := car.get_node("VehicleAudio/Latch") as AudioStreamPlayer3D
	_check(latch.position.x < 0, "entry latch on driver approach side")
	_check_driver(car, rig)
	_check(wanted.level == 2 and wanted.suspect() == car and witness.notices == 1,
		"Witnessed theft starts pursuit of the car")
	wall = _road(Transform3D(Basis.IDENTITY, Vector3(-1.6, 1, 12)), Vector3(0.2, 2, 8))
	await _press_f()
	_check(player.position.x > 1 and player.controls_enabled and player.visible
		and player.collision_layer == 2 and not player.has_meta("active_vehicle")
		and root.get_camera_3d() == eye, "Exit on free side and restore player")
	_check(latch.position.x > 0, "exit latch on unobstructed side")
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
	var other_wall := _road(Transform3D(Basis.IDENTITY, Vector3(1.6, 1, 12)), Vector3(0.2, 2, 8))
	var bench := _road(Transform3D(Basis.IDENTITY, Vector3(0, 0.25, 9.2)), Vector3(7, 0.5, 0.2))
	var rail := _road(Transform3D(Basis.IDENTITY, Vector3(0, 0.25, 14.4)), Vector3(7, 0.5, 0.1))
	await physics_frame
	var landing: Vector3 = car._emergency_landing()
	_check(not landing.is_finite() or (landing.z > 9.2 and landing.z < 14.4),
		"Emergency exit must not cross a low barrier")
	Input.action_press("vehicle_brake")
	await _press_f()
	for i in 10:
		await physics_frame
	_check(car.driver == player and car.brake and car.linear_velocity.length() < 0.2,
		"Blocked F does not turn a held brake into reverse")
	Input.action_release("vehicle_brake")
	bench.free()
	rail.free()
	var latches := []
	car.door_used.connect(func(side, _entering): latches.append(side))
	await _press_f()
	_check(not car.driver and absf(player.position.z - 12) > 2.5, "Exit at a free end with both doors blocked")
	_check(latches.is_empty(), "Climbing past the bumper does not use a door latch")
	other_wall.free()
	wall.free()
	neighbor.free()
	car.free()
	player.free()
	witness.free()
	wanted.free()


class Block extends Node3D:
	var data := preload("res://scenes/world/city_data.gd").new()
	var focus := Vector2(-2387, -200)


func _traffic_theft(osm: bool) -> void:
	var block := Block.new()
	block.data.osm = osm
	root.add_child(block)
	var parking := preload("res://scenes/world/curb_parking.gd").new()
	parking.name = "CurbParking"
	block.add_child(parking)
	parking.set_process(false)
	var cars := preload("res://scenes/vehicles/street_cars.gd").new()
	block.add_child(cars)
	var world := cars.Traffic.World.new()
	var traffic := cars.Traffic.new(world)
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
		var coach := motor.model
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
	world.free()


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
