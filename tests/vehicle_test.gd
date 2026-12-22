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
	_rounded_lane()
	await _doors()
	await _impact_recovery()
	var dry: Dictionary = await _measure(false)
	var wet: Dictionary = await _measure(true)
	_check(dry.stop > 8 and wet.stop > dry.stop * 1.25 and wet.stop < 32, "Wet braking distance")
	_check(dry.turn > wet.turn * 1.08 and wet.turn > 1, "Wet cornering grip")
	print("Jolt hill suite: dry ", dry, " wet ", wet)
	await _survey_contact()
	await _lombard_curbs()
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


func _lombard_curbs() -> void:
	var streets := Streets.new(Streets.CityData.new())
	var terrain := preload("res://scenes/world/terrain.gd").new()
	root.add_child(terrain)
	terrain.stream(streets.data, Streets.TOP)
	var path := streets.crooked()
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
	car._enter(pilot)
	car.transform = _pose(start)
	car.linear_velocity = _vec(start.lv)
	car.angular_velocity = _vec(start.av)
	car.steering_angle = start.steering_angle
	car.wetness = start.wetness
	var ticks := 0
	var peak := 0.0
	for run in capture.inputs_w_s_ticks:
		_drive_inputs(run[0], run[1])
		for tick in int(run[2]):
			await physics_frame
			ticks += 1
			var p := Vector2(car.position.x, car.position.z)
			peak = maxf(peak, p.distance_to(path.get_closest_point(p)))
	_drive_inputs(0, 0)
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
	Input.action_press("vehicle_steer_right")
	var escaped := -1
	for tick in 180:
		await physics_frame
		var p := Vector2(car.position.x, car.position.z)
		if car.get_contact_count() == 0 and car.position.distance_to(stopped) > 3.0 \
				and car.linear_velocity.dot(car.basis.z) > 1.0 and p.distance_to(path.get_closest_point(p)) < 1.2:
			escaped = tick + 1
			break
	Input.action_release("vehicle_brake")
	Input.action_release("vehicle_steer_right")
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
