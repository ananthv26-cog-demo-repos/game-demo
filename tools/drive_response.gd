## Measures driving response: key press to drawn motion, steering, and acceleration.
## godot --resolution 1920x1080 --disable-vsync --audio-driver Dummy --script tools/drive_response.gd
## Add -- --track for a flat road without the city, --stolen for a car the player
## does not own, --mass=2380 for a heavier body. -1 means it never happened.
extends SceneTree

const MARKET := Vector3(-1131.4, 0, 1132.2)
const TRIALS := 24

var car: RigidBody3D
var home: Transform3D
var forward: Vector3
var frames: Array[PackedFloat64Array] = []
var ticks: Array[PackedFloat64Array] = []
var pressed_at := 0
var report := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2084)
	var track := "--track" in OS.get_cmdline_user_args()
	var player: CharacterBody3D = preload("res://scenes/player/player.tscn").instantiate()
	car = preload("res://scenes/vehicles/hover_car.tscn").instantiate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mass="):
			car.mass = float(arg.get_slice("=", 1))
			car.inertia = Vector3.ZERO
	if track:
		_flat_road()
		forward = Vector3.FORWARD
	else:
		await _city()
		forward = MARKET.normalized()
	root.add_child(player)
	home = Transform3D(Basis.looking_at(forward), car.position)
	car.transform = home
	car.owned = "--stolen" not in OS.get_cmdline_user_args()
	root.add_child(car)
	car._enter(player)
	for i in 120:
		await physics_frame
	process_frame.connect(_watch_frame)
	physics_frame.connect(_watch_tick)
	var handling := "--latency-only" not in OS.get_cmdline_user_args()
	for wet in ([true, false] if handling else []):
		car.wetness = float(wet)
		var surface := "wet" if wet else "dry"
		report[surface] = {
			"accelerate": await _accelerate(false),
			"accelerate_boost": await _accelerate(true),
			"steer_15mps": await _steer(15.0),
			"steer_28mps": await _steer(28.0),
			"reverse_then_accelerate_s": await _direction_change(),
			"parked_10s_then_accelerate_s": await _parked_start(),
		}
	car.wetness = 1.0
	report.key_to_motion_ms = await _latency()
	report.motion = await _smoothness()
	report.size = str(root.size)
	print(JSON.stringify(report, "  "))
	process_frame.disconnect(_watch_frame)
	physics_frame.disconnect(_watch_tick)
	_release_all()
	await process_frame
	await process_frame
	car.free()
	OS.delay_msec(120)
	await process_frame
	_end_stuck_exit()
	quit()


# Godot 4.4.1 sometimes waits forever on its worker threads while shutting down.
# The results are printed by then, so end this process if it is still here in 15 s.
func _end_stuck_exit() -> void:
	OS.create_process("sh", ["-c", "exec >/dev/null 2>&1; sleep 15; grep -q drive_response /proc/$0/cmdline && kill -9 $0",
		str(OS.get_process_id())])


func _flat_road() -> void:
	var road := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(400, 1, 6000)
	road.add_child(shape)
	road.position.y = -0.5
	root.add_child(road)


func _city() -> void:
	var sky := WorldEnvironment.new()
	sky.environment = preload("res://scenes/world/sf_cyberpunk_environment.tres")
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 82
	EnvironmentPresets.apply(sky, &"sf_dusk_rain", sun)
	root.add_child(sky)
	root.add_child(sun)
	var world := preload("res://scenes/world/sf_world.tscn").instantiate()
	root.add_child(world)
	# The scripted line cannot avoid other cars.
	var traffic := world.get_node_or_null("StreetTraffic")
	if traffic:
		traffic.process_mode = Node.PROCESS_MODE_DISABLED
	car.position.y = world.ground_height(Vector2.ZERO)
	for i in 180:
		await physics_frame
	var terrain := world.get_node("Terrain")
	while not terrain._pending.is_empty():
		await process_frame


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _release_all() -> void:
	for code in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT]:
		_key(code, false)


func _reset(speed := 0.0) -> void:
	_release_all()
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.transform = home
	for i in 40:
		await physics_frame
	car.linear_velocity = forward * speed
	await physics_frame


func _speed() -> float:
	return -car.global_basis.z.dot(car.linear_velocity)


func _accelerate(boost: bool) -> Dictionary:
	await _reset()
	_key(KEY_W, true)
	if boost:
		_key(KEY_SHIFT, true)
	var out := {}
	for tick in 900:
		await physics_frame
		var t := snappedf((tick + 1) / 60.0, 0.01)
		for kmh in [50, 100, 150]:
			var label := "0_%d_kmh_s" % kmh
			if label not in out and _speed() * 3.6 >= kmh:
				out[label] = t
		if tick == 119:
			out["m_after_2s"] = snappedf(car.position.distance_to(home.origin), 0.1)
	out["kmh_after_15s"] = snappedf(_speed() * 3.6, 0.1)
	return out


func _steer(speed: float) -> Dictionary:
	await _reset(speed)
	_key(KEY_W, true)
	_key(KEY_A, true)
	var trace := PackedVector2Array()
	for tick in 60:
		await physics_frame
		trace.append(Vector2(car.steering_angle, car.angular_velocity.y))
	var path := rad_to_deg(forward.signed_angle_to(car.linear_velocity, Vector3.UP))
	_key(KEY_A, false)
	_key(KEY_D, true)
	var flip := 0
	for tick in 120:
		await physics_frame
		if car.angular_velocity.y < 0:
			flip = tick + 1
			break
	var peak := 0.0
	for point in trace:
		peak = maxf(peak, point.y)
	var out := {"peak_yaw_rad_s": snappedf(peak, 0.001), "reversal_ms": roundi(flip * 1000 / 60.0),
		"path_turned_1s_deg": snappedf(path, 0.1)}
	for i in trace.size():
		if trace[i].y >= peak * 0.9:
			out["yaw_90pct_ms"] = roundi((i + 1) * 1000 / 60.0)
			break
	out["sideslip_peak_mps"] = snappedf(car.slip, 0.01)
	return out


# Roll backwards, then hold the accelerator: how long until the car drives forward?
func _direction_change() -> float:
	await _reset(-5.0)
	_key(KEY_W, true)
	for tick in 300:
		await physics_frame
		if _speed() > 1.0:
			return snappedf((tick + 1) / 60.0, 0.01)
	return -1.0


func _parked_start() -> float:
	await _reset()
	for tick in 600:
		await physics_frame
	_key(KEY_W, true)
	for tick in 120:
		await physics_frame
		if _speed() > 1.0:
			return snappedf((tick + 1) / 60.0, 0.01)
	return -1.0


func _latency() -> Dictionary:
	var out := {}
	for kind in ["accelerate", "steer"]:
		var tick_ms := PackedFloat64Array()
		var draw_ms := PackedFloat64Array()
		for trial in TRIALS:
			await _reset(0.0 if kind == "accelerate" else 15.0)
			# Press from another thread so keys land at any point in a frame.
			var thread := Thread.new()
			thread.start(_press_later.bind(KEY_W if kind == "accelerate" else KEY_A, randi_range(20000, 60000)))
			var began := ticks.size()
			for i in 45:
				await physics_frame
			thread.wait_to_finish()
			var axis := 2 if kind == "accelerate" else 3
			var limit := 0.03 if kind == "accelerate" else 0.004
			for i in range(began, ticks.size()):
				if ticks[i][0] > pressed_at and ticks[i][axis] > limit:
					tick_ms.append((ticks[i][0] - pressed_at) / 1000.0)
					break
			for frame in frames:
				if frame[0] > pressed_at and frame[axis] > limit:
					draw_ms.append((frame[0] - pressed_at) / 1000.0)
					break
		out[kind] = {"to_physics": _spread(tick_ms), "to_frame": _spread(draw_ms), "trials": mini(tick_ms.size(), draw_ms.size())}
	return out


func _press_later(code: Key, wait_us: int) -> void:
	OS.delay_usec(wait_us)
	pressed_at = Time.get_ticks_usec()
	_key(code, true)


# How evenly the car advances on screen while cruising.
func _smoothness() -> Dictionary:
	await _reset(20.0)
	_key(KEY_W, true)
	for i in 30:
		await physics_frame
	var began := frames.size()
	for i in 240:
		await physics_frame
	var still := 0
	var times := PackedFloat64Array()
	var errors := PackedFloat64Array()
	for i in range(began + 1, frames.size()):
		var elapsed := (frames[i][0] - frames[i - 1][0]) / 1e6
		var step := frames[i][1] - frames[i - 1][1]
		times.append(elapsed * 1000)
		still += int(absf(step) < 0.001)
		errors.append(absf(step - frames[i][2] * elapsed) * 100)
	if times.is_empty():
		return {}
	return {"frame_ms": _spread(times), "frames_without_motion_pct": snappedf(100.0 * still / times.size(), 0.1),
		"step_error_cm": _spread(errors)}


func _spread(values: PackedFloat64Array) -> Dictionary:
	if values.is_empty():
		return {}
	values.sort()
	return {"p50": snappedf(values[values.size() / 2], 0.1),
		"p95": snappedf(values[mini(values.size() - 1, int(values.size() * 0.95))], 0.1)}


func _watch_tick() -> void:
	ticks.append(PackedFloat64Array([Time.get_ticks_usec(), 0, _speed(), absf(car.angular_velocity.y)]))


func _watch_frame() -> void:
	await RenderingServer.frame_post_draw
	frames.append(PackedFloat64Array([Time.get_ticks_usec(), car.global_position.dot(forward), _speed(),
		absf(car.angular_velocity.y)]))
