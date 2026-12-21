## Native camera, HUD and menu smoothness benchmark on Market Street, without streamed traffic.
## godot --resolution 1920x1080 --disable-vsync --audio-driver Dummy --script tools/motion_smoothness.gd -- [--fps N] [--out DIR]
extends SceneTree

const MarketDrive := Vector3(-1131.4, 0, 1132.2)
const SECONDS := 12.0
const HUD_FRAMES := 240

var forward := MarketDrive.normalized()
var right := forward.cross(Vector3.UP)
var car: RigidBody3D = preload("res://scenes/vehicles/hover_car.tscn").instantiate()
var player: CharacterBody3D
var world: Node3D
var hud: CanvasLayer
var out := ""
var report := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2084)
	var args := OS.get_cmdline_user_args()
	if "--fps" in args:
		Engine.max_fps = int(args[args.find("--fps") + 1])
	if "--out" in args:
		out = args[args.find("--out") + 1]
		DirAccess.make_dir_recursive_absolute(out)
	_build()
	for i in 240:
		await physics_frame
	var terrain := world.get_node("Terrain")
	while not terrain._pending.is_empty():
		await process_frame
	car._enter(player)
	physics_frame.connect(_drive)
	for i in 240:
		await physics_frame
	await _measure("drive", car, car.get_node("Chase"))
	await _measure_hud("drive")
	await _measure_steering()
	physics_frame.disconnect(_drive)
	for action in ["vehicle_accelerate", "vehicle_steer_left", "vehicle_steer_right"]:
		Input.action_release(action)
	car._release(Vector3(0, world.ground_height(Vector2.ZERO) + 0.1, 0))
	car.freeze = true
	for i in 240:
		await physics_frame
	while not terrain._pending.is_empty():
		await process_frame
	player.camera.yaw = atan2(-forward.x, -forward.z)
	Input.action_press("move_forward")
	for i in 60:
		await physics_frame
	await _measure("walk", player, player.camera)
	Input.action_release("move_forward")
	await _measure_menus()
	await _measure_latency()
	report.settings = {"size": str(root.size), "max_fps": Engine.max_fps,
		"gpu": RenderingServer.get_video_adapter_name(), "physics_interpolation": physics_interpolation,
		"physics_hz": Engine.physics_ticks_per_second}
	print(JSON.stringify(report, "  "))
	if out:
		FileAccess.open(out.path_join("summary.json"), FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	quit()


func _build() -> void:
	var sky := WorldEnvironment.new()
	sky.environment = preload("res://scenes/world/sf_cyberpunk_environment.tres")
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 82
	EnvironmentPresets.apply(sky, &"sf_dusk_rain", sun)
	root.add_child(sky)
	root.add_child(sun)
	world = preload("res://scenes/world/sf_world.tscn").instantiate()
	root.add_child(world)
	# Keep cross traffic out of the scripted line; the driver cannot avoid cars.
	var traffic := world.get_node_or_null("StreetTraffic")
	if traffic:
		traffic.process_mode = Node.PROCESS_MODE_DISABLED
	player = preload("res://scenes/player/player.tscn").instantiate()
	root.add_child(player)
	player.position = Vector3(3, world.ground_height(Vector2(3, 0)) + 0.1, 0)
	car.basis = Basis.looking_at(forward)
	car.position.y = world.ground_height(Vector2.ZERO)
	car.owned = true
	root.add_child(car)
	hud = preload("res://scenes/ui/play_hud.tscn").instantiate()
	root.add_child(hud)


func _shown(node: Node3D) -> Transform3D:
	return node.get_global_transform_interpolated() if physics_interpolation else node.global_transform


## Compare each rendered step with the motion expected from the time it covered.
func _measure(label: String, actor: Node3D, view: Camera3D) -> void:
	var map := hud.get_node("Readouts/Minimap")
	var readouts := hud.get_node("Readouts")
	var rows: Array[PackedFloat64Array] = []
	var elapsed := 0.0
	var last := Time.get_ticks_usec()
	var tick := Engine.get_physics_frames()
	while elapsed < SECONDS:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var wall := (now - last) / 1000.0
		last = now
		elapsed += wall / 1000.0
		var ticks := Engine.get_physics_frames()
		var eye := _shown(view)
		var body := _shown(actor)
		var local := eye.affine_inverse() * body.origin
		rows.append(PackedFloat64Array([wall, root.get_process_delta_time() * 1000.0, ticks - tick,
			eye.origin.x, eye.origin.y, eye.origin.z, local.x, local.y, local.z,
			map.origin.x, map.origin.y, readouts.mph]))
		tick = ticks
	report[label] = _summary(rows)
	if out:
		var file := FileAccess.open(out.path_join(label + ".csv"), FileAccess.WRITE)
		file.store_line("frame_ms,delta_ms,ticks,eye_x,eye_y,eye_z,body_x,body_y,body_z,map_x,map_y,mph")
		for row in rows:
			file.store_line(",".join(Array(row).map(func(v): return "%.5f" % v)))


func _summary(rows: Array[PackedFloat64Array]) -> Dictionary:
	var frames := PackedFloat64Array()
	var eye := PackedFloat64Array()
	var map := PackedFloat64Array()
	var held := 0
	var flips := 0
	for i in range(1, rows.size()):
		var a := rows[i - 1]
		var b := rows[i]
		frames.append(b[0])
		var step := Vector3(b[3] - a[3], b[4] - a[4], b[5] - a[5]).length()
		held += int(step < 0.0001)
		eye.append(step / b[1] * 1000.0)
		map.append(Vector2(b[9] - a[9], b[10] - a[10]).length() / b[1] * 1000.0)
		if i > 1:
			flips += int((b[11] - a[11]) * (a[11] - rows[i - 2][11]) < 0)
	return {"frames": frames.size(), "fps": frames.size() / (_sum(frames) / 1000.0),
		"frame_ms": _percentiles(frames), "frozen_view_percent": 100.0 * held / frames.size(),
		"camera_speed_error_percent": _error(eye), "minimap_speed_error_percent": _error(map),
		"mph_reversals": flips}


func _sum(values: PackedFloat64Array) -> float:
	var total := 0.0
	for value in values:
		total += value
	return total


# RMS of each step's apparent speed against its half-second neighborhood.
func _error(speeds: PackedFloat64Array) -> float:
	var total := 0.0
	var count := 0
	for i in range(15, speeds.size() - 15):
		var mean := _sum(speeds.slice(i - 15, i + 16)) / 31.0
		if mean > 0.2:
			total += pow(speeds[i] / mean - 1.0, 2)
			count += 1
	return 100.0 * sqrt(total / maxi(count, 1))


func _percentiles(values: PackedFloat64Array) -> Dictionary:
	var sorted := values.duplicate()
	sorted.sort()
	var result := {}
	for p in [50, 95, 99, 100]:
		result["p%d" % p] = sorted[ceili(sorted.size() * p / 100.0) - 1]
	return result


## CPU cost of the HUD: its script, then the frame it rebuilds, against a hidden HUD.
func _measure_hud(label: String) -> void:
	var readouts := hud.get_node("Readouts")
	var process := PackedFloat64Array()
	for i in HUD_FRAMES:
		await process_frame
		var start := Time.get_ticks_usec()
		readouts._process(0.0)
		process.append((Time.get_ticks_usec() - start) / 1000.0)
	report[label + "_hud_process_ms"] = _percentiles(process)
	var drawn := PackedFloat64Array()
	for control: CanvasItem in [readouts, readouts.get_node("Minimap")]:
		control.draw.connect(func(): drawn.append(Time.get_ticks_usec()))
	for i in HUD_FRAMES:
		await process_frame
	report[label + "_hud_redraws_per_frame"] = drawn.size() / float(HUD_FRAMES)


## Longest frame while each menu opens, for the first and a repeated visit.
func _measure_menus() -> void:
	var economy := root.get_node("Economy")
	var atlas := world.get_node("DistrictMap/Atlas") if world.has_node("DistrictMap/Atlas") else world.get_node("DistrictMap").get_child(0)
	for i in 120:
		await process_frame
	report.idle_frame_ms = _percentiles(await _frames(120))
	for visit in ["first", "second"]:
		atlas.toggle()
		report["map_open_" + visit] = _percentiles(await _frames(30))
		for step in [["zoom", 3.5], ["zoom", 18.0]]:
			atlas.zoom = step[1]
			atlas.queue_redraw()
			report["map_zoom_%d_%s" % [step[1], visit]] = _percentiles(await _frames(30))
		atlas.toggle()
		await _frames(30)
		economy._menu.open(economy.bag, "", "Inventory")
		report["inventory_open_" + visit] = _percentiles(await _frames(30))
		economy._menu.hide()
		await _frames(30)


## Time from an input event to the first rendered frame that shows it.
func _measure_latency() -> void:
	var look := PackedFloat64Array()
	var walk := PackedFloat64Array()
	for i in 40:
		# Land events at varied points in the physics tick.
		for j in 20 + i % 7:
			await process_frame
		var before := _shown(player.camera).basis
		var start := Time.get_ticks_usec()
		player.camera.yaw += 0.05
		while _shown(player.camera).basis.is_equal_approx(before) and Time.get_ticks_usec() - start < 500000:
			await RenderingServer.frame_post_draw
		look.append((Time.get_ticks_usec() - start) / 1000.0)
	for i in 20:
		for j in 80 + i % 7:
			await process_frame
		var before := _shown(player).origin
		var start := Time.get_ticks_usec()
		Input.action_press("move_forward" if i % 2 else "move_back")
		while _shown(player).origin.distance_to(before) < 0.01 and Time.get_ticks_usec() - start < 500000:
			await RenderingServer.frame_post_draw
		walk.append((Time.get_ticks_usec() - start) / 1000.0)
		Input.action_release("move_forward")
		Input.action_release("move_back")
	report.look_latency_ms = _percentiles(look)
	report.walk_latency_ms = _percentiles(walk)


func _frames(count: int) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	var last := Time.get_ticks_usec()
	for i in count:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		result.append((now - last) / 1000.0)
		last = now
	return result


## Time from a full steering press to the first frame where the car has turned 0.01 rad.
func _measure_steering() -> void:
	var delays := PackedFloat64Array()
	for i in 12:
		for j in 150 + i % 7:
			await process_frame
		physics_frame.disconnect(_drive)
		Input.action_release("vehicle_accelerate")
		var side := "vehicle_steer_left" if i % 2 else "vehicle_steer_right"
		Input.action_release("vehicle_steer_left")
		Input.action_release("vehicle_steer_right")
		var before := _shown(car).basis.z
		var start := Time.get_ticks_usec()
		Input.action_press(side)
		while _shown(car).basis.z.angle_to(before) < 0.01 and Time.get_ticks_usec() - start < 800000:
			await RenderingServer.frame_post_draw
		delays.append((Time.get_ticks_usec() - start) / 1000.0)
		physics_frame.connect(_drive)
	report.steer_latency_ms = _percentiles(delays)


func _drive() -> void:
	var heading := -car.basis.z.dot(right)
	var steer := clampf(heading * 6.0 + car.position.dot(right) * 0.18, -1, 1)
	Input.action_press("vehicle_accelerate")
	Input.action_press("vehicle_steer_left", maxf(steer, 0))
	Input.action_press("vehicle_steer_right", maxf(-steer, 0))
