## Isolated native Market Street benchmark, not a populated-city test.
## godot --resolution 1920x1080 --disable-vsync --audio-driver Dummy --script tools/market_drive.gd
extends SceneTree

const END := Vector3(-1131.4, 0, 1132.2)
const DISTANCE := 1600.0
const BUDGET_US := 16670

var forward := END.normalized()
var right := forward.cross(Vector3.UP)
var car: RigidBody3D = preload("res://scenes/vehicles/hover_car.tscn").instantiate()
var tick := 0
var builds := 0
var misses := 0
var max_travel := 0.0
var max_slip := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2084)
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
	# Keep cross traffic out of the scripted line; the driver cannot avoid cars.
	var traffic := world.get_node_or_null("StreetTraffic")
	if traffic:
		traffic.process_mode = Node.PROCESS_MODE_DISABLED
	var player := preload("res://scenes/player/player.tscn").instantiate()
	root.add_child(player)
	car.basis = Basis.looking_at(forward)
	car.position.y = world.ground_height(Vector2.ZERO)
	car.owned = true
	root.add_child(car)
	car._enter(player)
	car.freeze = true
	var director := preload("res://scripts/core/traffic/street_director.gd").new()
	root.add_child(director)
	root.add_child(preload("res://scenes/ui/play_hud.tscn").instantiate())
	for i in 180:
		await physics_frame
	await process_frame
	var terrain := world.get_node("Terrain")
	while not terrain._pending.is_empty():
		await process_frame
	car.freeze = false
	print("Market drive (no streamed traffic): ", root.size, " wetness=", car.wetness, " start=", car.position)
	terrain.child_entered_tree.connect(func(_tile): builds += 1)
	var center: Vector2i = terrain._center
	var path := [center]
	var frames := PackedInt64Array()
	var hitches := 0
	var build_hitches := 0
	var slowest_build := 0
	physics_frame.connect(_drive)
	var previous := Time.get_ticks_usec()
	while car.position.dot(forward) < DISTANCE and tick < 3600:
		var before := builds
		var streaming: bool = not terrain._pending.is_empty()
		await process_frame
		var now := Time.get_ticks_usec()
		var elapsed := now - previous
		previous = now
		frames.append(elapsed)
		if center != terrain._center:
			center = terrain._center
			path.append(center)
		if elapsed > BUDGET_US:
			hitches += 1
		if streaming or builds != before:
			slowest_build = maxi(slowest_build, elapsed)
			if elapsed > BUDGET_US:
				build_hitches += 1
	physics_frame.disconnect(_drive)
	print(path)
	frames.sort()
	print("End ", car.position, " ticks=", tick, " crossings=", path.size() - 1, " builds=", builds,
		" misses=", misses, " max travel=", max_travel, " max slip=", max_slip)
	print("Frames=", frames.size(), " >16.67ms=", hitches, " on build=", build_hitches,
		" slowest build frame ms=", slowest_build / 1000.0)
	for p in [0.5, 0.95, 0.99, 0.999, 1.0]:
		print("p", p * 100, " ms=", frames[ceili(frames.size() * p) - 1] / 1000.0)
	car.free()
	director.free()
	OS.delay_msec(120)
	await process_frame
	quit(int(tick >= 3600 or builds == 0 or misses > 0))


func _drive() -> void:
	var heading := -car.basis.z.dot(right)
	var steer := clampf(heading * 6.0 + car.position.dot(right) * 0.18, -1, 1)
	Input.action_press("vehicle_accelerate")
	Input.action_press("vehicle_steer_left", maxf(steer, 0))
	Input.action_press("vehicle_steer_right", maxf(-steer, 0))
	if tick % 45 == 0:
		Input.action_press("vehicle_boost")
	elif tick % 45 == 15:
		Input.action_release("vehicle_boost")
	for i in 4:
		if not is_finite(car.clearance[i]):
			misses += 1
		max_travel = maxf(max_travel, absf(car.travel[i]))
	max_slip = maxf(max_slip, car.slip)
	tick += 1
