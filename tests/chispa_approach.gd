extends SceneTree
## Downtown leg of the Lombard → Chispa replay. Pass -- --impact to reproduce
## the old driver's late approach, then use the same queue recovery as the safe run.

const Pilot := preload("res://tools/traffic_pilot.gd")
const Driver := preload("res://scripts/core/traffic/street_driver.gd")
const Stream := preload("res://scripts/core/traffic/street_stream.gd")
const Walker := preload("res://scripts/npc/pedestrian.gd")
const JUNCTION := Vector2(-2246.34, 655.62)
const BEFORE := Vector2(-2254.97, 603.97)
const AFTER := Vector2(-2237.52, 708.42)
const WEST := Vector2(-2390.75, 679.75)
const STOP := Vector2(-2250.65, 637.26)
const CHISPA := preload("res://scenes/world/activities/chispa.tres")
const TRAFFIC_SEED := 2143
const DRIVE_TICKS := 1500
# Allow at most one 16.72 m crossing at the slowest walking pace (1.12 m/s).
const MAX_YIELD_TICKS := 15 * 60
const MAX_STOP_TICKS := 30 * 60
var failed := false


class Crossing:
	var curb: Vector2
	var remaining: float
	var held := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2084)
	var impact := "--impact" in OS.get_cmdline_user_args()
	print("Chispa: impact=", impact, " seed=", TRAFFIC_SEED, " ", RenderingServer.get_video_adapter_name(),
			" ", RenderingServer.get_current_rendering_method(), " ", ProjectSettings.get_setting("physics/3d/physics_engine"))
	var south := BEFORE.direction_to(JUNCTION)
	var start := JUNCTION - south * 78 - south.orthogonal() * 1.25
	var city := preload("res://scenes/world/sf_world.tscn").instantiate()
	city.focus = start
	city.waypoint = CHISPA.get_meta("position")
	root.add_child(city)
	var traffic := city.get_node("StreetTraffic")
	traffic.rng.seed = TRAFFIC_SEED
	_check(traffic.exits[BEFORE].has(PackedVector2Array([BEFORE, JUNCTION]))
			and traffic.exits[JUNCTION].has(PackedVector2Array([JUNCTION, AFTER])), "connected southbound lanes")
	# Start two competing approaches at the line before the southbound lead arrives.
	# Let the live stream handle reservations, departures and the rest of the fleet.
	_approach(traffic, WEST, 0)
	_approach(traffic, AFTER, 0)
	_approach(traffic, BEFORE, 14)
	var car := preload("res://scenes/vehicles/hover_car.tscn").instantiate()
	car.owned = true
	car.position = Vector3(start.x, city.ground_height(start) + 0.06, start.y)
	car.basis = Basis.looking_at(Vector3(south.x, 0, south.y))
	car.max_contacts_reported = 16
	car.contact_monitor = true
	root.add_child(car)
	var player := preload("res://scenes/player/player.tscn").instantiate()
	player.position = car.position - car.basis.x * 1.83 + Vector3.UP * 0.2
	root.add_child(player)
	if DisplayServer.get_name() != "headless":
		_daylight()
		root.add_child(preload("res://scenes/ui/play_hud.tscn").instantiate())
	for tick in 8:
		await physics_frame
	var enter := InputEventAction.new()
	enter.action = &"enter_exit_vehicle"
	enter.pressed = true
	Input.parse_input_event(enter)
	await physics_frame
	enter.pressed = false
	Input.parse_input_event(enter)
	await physics_frame
	_check(car.driver == player, "enter by the door")
	if not failed:
		await _drive(car, traffic, city.get_node("FootTraffic"), start, south, impact)
	for action in [&"vehicle_accelerate", &"vehicle_brake", &"vehicle_steer_left", &"vehicle_steer_right"]:
		Input.action_release(action)
	car.free()
	player.free()
	city.free()
	OS.delay_msec(120)
	await process_frame
	print("Chispa approach: ", "failed" if failed else "passed")
	quit(int(failed))


func _approach(traffic, origin: Vector2, gap: float) -> void:
	var lane := PackedVector2Array([origin, JUNCTION])
	_check(traffic.exits[origin].has(lane), "connected queue approach")
	var driver := Driver.new()
	traffic._route(driver, lane, 0)
	driver.distance = driver.yield_at - gap
	driver.cruise = 8.0
	driver.speed = 0.0 if gap == 0 else driver.cruise
	driver.setup(1, Driver.PAINT[0])
	traffic.add_child(driver)
	driver.place(traffic.world)
	traffic.cars.append(driver)


func _drive(car, traffic, foot, start: Vector2, south: Vector2, impact: bool) -> void:
	var pilot := Pilot.new(car)
	var previous: Vector3 = car.position
	var queued := 0
	var hit := false
	var resumed := false
	var lead: Driver
	var fastest := 0.0
	var max_step := 0.0
	var control := "--elapsed-control" in OS.get_cmdline_user_args()
	var crossings: Dictionary[Walker, Crossing] = {}
	var yield_ticks := 0
	var moving := 0
	var stopped := 0
	var longest := 0
	var lead_stopped := 0
	var longest_lead := 0
	for tick in DRIVE_TICKS + MAX_YIELD_TICKS:
		if tick >= DRIVE_TICKS + (0 if control else mini(yield_ticks, MAX_YIELD_TICKS)):
			break
		if tick == DRIVE_TICKS:
			print("Elapsed control: not clear at tick ", tick, "; verified yield ticks=", yield_ticks)
		var pos := Vector2(car.position.x, car.position.z)
		var speed: float = -car.basis.z.dot(car.linear_velocity)
		max_step = maxf(max_step, car.position.distance_to(previous))
		previous = car.position
		fastest = maxf(fastest, speed)
		if not lead:
			for other: Driver in traffic.cars:
				if other.junction == JUNCTION and other.xz().distance_to(STOP) < 6 and other.speed < 0.1:
					lead = other
					_check(traffic.reservations.has(JUNCTION) and traffic.reservations[JUNCTION] != lead,
							"lead yields to another driver")
					print("QUEUE tick=", tick, " id=", lead.get_instance_id(), " at=", lead.xz(),
							" reservation=", traffic.reservations.get(JUNCTION), " pedestrians=", foot.get_child_count())
					break
		var still: bool = car.linear_velocity.length() < 0.1
		stopped = stopped + 1 if still else 0
		lead_stopped = lead_stopped + 1 if lead and lead.speed < 0.1 else 0
		longest = maxi(longest, stopped)
		longest_lead = maxi(longest_lead, lead_stopped)
		_check(maxi(longest, longest_lead) <= MAX_STOP_TICKS, "continuous stop exceeded 30 s")
		yield_ticks += _completed_yields(traffic, foot, crossings, still, tick)
		for body in car.get_colliding_bodies():
			if not hit or body != lead:
				print("CONTACT tick=", tick, " EV=", pos, " body=", body.get_path(),
						" id=", body.get_instance_id(), " at=", body.global_position, " layer=", body.collision_layer)
			_check(impact and not resumed and body == lead and pos.distance_to(STOP) < 0.3,
					"only expected lead contact")
			hit = true
		_check(car.get_collision_exceptions().is_empty(), "no collision exceptions")
		if failed:
			break
		if queued > 0 and speed > 1:
			resumed = true
		if lead and lead.speed < 0.1 and absf(speed) < 0.15 and pos.distance_to(STOP) < 6:
			queued += 1
		var offset := (pos - start).dot(south.orthogonal())
		var heading := Vector2(car.basis.z.x, car.basis.z.z).dot(south.orthogonal())
		var steer := offset * 0.17 - heading * 4.0
		var pedal := pilot.pedal(car, 15.0)
		if queued > 0 and lead.speed < 0.1 and not resumed:
			_check(pilot.yielding and is_zero_approx(pedal), "wait without a reverse retry")
		if impact and not hit:
			pedal = clampf(0.16 + (15.0 - speed) * 0.35, -1, 1)
		_action(&"vehicle_steer_right", steer)
		_action(&"vehicle_steer_left", -steer)
		_action(&"vehicle_accelerate", pedal)
		_action(&"vehicle_brake", -pedal)
		if tick % 30 == 0:
			print("tick=%d EV=%s speed=%.2f gap=%.2f pedal=%.2f brake=%s contacts=%d" % [
					tick, pos, speed, pilot.clearance, pedal, car.brake, car.get_contact_count()])
		if (pos - JUNCTION).dot(south) > 24:
			print("CLEAR tick=", tick, " EV=", pos, " speed=", speed, " queued ticks=", queued,
					" max step=", max_step, " pedestrians=", foot.get_child_count(), " cars=", traffic.cars.size(),
					" moving=", moving, " yielding=", yield_ticks, " other stopped=", tick - moving - yield_ticks,
					" longest EV stop=", longest, " longest lead stop=", longest_lead)
			_check(speed > 3 and absf(offset) < 0.75 and max_step < 0.4, "continuous southbound recovery")
			_check(fastest > 14 and queued > 60 and resumed and hit == impact, "approach and wait for real traffic")
			_check(lead and lead.xz().y > pos.y and foot.get_child_count() > 0, "follow through populated crossing")
			return
		moving += int(not still)
		await physics_frame
	_check(false, "did not clear the junction")


func _completed_yields(traffic: Stream, foot: Node, crossings: Dictionary[Walker, Crossing],
		still: bool, tick: int) -> int:
	var holder: Driver = traffic.reservations.get(JUNCTION)
	var held := still and holder != null and holder.speed < 0.1 \
			and not holder.test_move(holder.global_transform, -holder.basis.z * 1.15)
	var completed := 0
	for person: Walker in foot.get_children():
		var here := Vector2(person.position.x, person.position.z)
		var crossing: Crossing = crossings.get(person)
		if not crossing:
			if not person.is_crossing() or here.distance_to(JUNCTION) > 20:
				continue
			if here.distance_to(person.path[person.waypoint - person.direction]) > 0.2:
				continue
			crossing = Crossing.new()
			crossing.curb = person.path[person.waypoint]
			crossing.remaining = here.distance_to(crossing.curb)
			crossings[person] = crossing
		for i in person.get_slide_collision_count():
			_check(not (person.get_slide_collision(i).get_collider() is Driver), "walker hit traffic")
		var gap := here.distance_to(crossing.curb)
		if not person.is_crossing():
			if gap < 0.15 and person.collision_layer != 0:
				print("Crossing cleared tick=", tick, " gap=", gap, " held=", crossing.held)
				completed += crossing.held
			crossings.erase(person)
		elif gap < crossing.remaining:
			crossing.remaining = gap
			if held and person.collision_layer != 0 and traffic._crossing_speed(holder, [person]) < 0.1:
				crossing.held += 1
				held = false
	return completed


func _action(key: StringName, strength: float) -> void:
	if strength > 0.01:
		Input.action_press(key, minf(1, strength))
	else:
		Input.action_release(key)


func _daylight() -> void:
	var sky := WorldEnvironment.new()
	sky.environment = preload("res://scenes/world/sf_cyberpunk_environment.tres")
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 165
	EnvironmentPresets.apply(sky, &"sf_golden_optimism", sun)
	root.add_child(sky)
	root.add_child(sun)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error("FAIL: " + label)
