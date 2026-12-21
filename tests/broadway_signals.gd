extends SceneTree

const Stream := preload("res://scripts/core/traffic/street_stream.gd")
const Lights := Stream.Lights
const Driver := Stream.Driver
const Walker := preload("res://scripts/npc/pedestrian.gd")
const Foot := preload("res://scripts/npc/foot_traffic.gd")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city := Stream.World.new()
	var stream := Stream.new(city)
	root.add_child(stream)
	# Use the baked network and real Jolt bodies without adding random arrivals.
	stream.refresh = INF
	stream.last_focus = city.focus
	for junction: Vector2 in [Lights.POLK, Lights.COLUMBUS]:
		var lights := stream.signals[junction]
		_check(lights.hardware.heads[2].size() == 8, "both ends of all four crossings")
		_check(lights.hardware.heads[0].size() == 2 and lights.hardware.heads[1].size() == 2,
				"vehicle signals face both directions on both roads")
		await _test_walker(lights)
		for cycle in 2:
			await _queue(stream, lights, cycle)
	stream.free()
	city.free()
	print("Broadway signals: ", "failed" if failed else "passed")
	quit(int(failed))


func _test_walker(lights: Lights) -> void:
	var person := Walker.new()
	person.configure(Foot.Cast.STREET[0])
	person.set_physics_process(false)
	person.lights = lights
	var middle := lights.junction + Vector2(-0.987, 0.159).normalized() * 8.5
	person.path = lights.crossing(middle + Vector2.UP * 8, middle + Vector2.DOWN * 8)
	person.position = Vector3(person.path[1].x, 0, person.path[1].y)
	root.add_child(person)
	person._routine(4)
	lights.phase = Lights.FINISH
	_check(person._routine(4).is_zero_approx(), "flashing hand forbids a new departure")
	lights.phase = Lights.WALK
	var blocker := Driver.new()
	blocker.setup(0, Color.WHITE)
	blocker.position = Vector3(middle.x, 0, middle.y)
	root.add_child(blocker)
	await physics_frame
	_check(person._routine(1).is_zero_approx(), "yield to a blocked crosswalk even during WALK")
	blocker.free()
	await physics_frame
	_check(not person._routine(1).is_zero_approx(), "WALK releases a waiting pedestrian")
	lights.phase = Lights.FINISH
	_check(not person._routine(1).is_zero_approx(), "finish crossing after WALK ends")
	person.free()
	lights.phase = Lights.ALL_RED
	lights.remaining = 0.01
	lights.advance(0.02, true)
	_check(lights.phase == Lights.ALL_RED, "a late turn holds WALK")
	lights.advance(0.02, false)


func _queue(stream: Stream, lights: Lights, cycle: int) -> void:
	var junction := lights.junction
	var queued := 0
	var turns := 0
	for outgoing: PackedVector2Array in stream.exits[junction]:
		var lane := outgoing.duplicate()
		lane.reverse()
		var turn := (lane[0].x > junction.x) == (cycle == 0)
		for index in (2 if absf(lane[-2].direction_to(junction).x) > 0.9 else 1):
			var car := Driver.new()
			for attempt in 100:
				stream._route(car, lane, 0)
				if car.turning == turn:
					break
			_check(car.turning == turn, "exercise both routes from each approach")
			turns += int(car.turning)
			car.setup(1, Color.WHITE)
			car.distance = car.yield_at - 2 - index * 7
			car.cruise = 9
			car.speed = 3
			stream.add_child(car)
			car.place(stream.world)
			stream.cars.push_front(car)
			queued += 1
	var phases := {}
	var passed := 0
	var previous: Driver
	for tick in 60 * 75:
		await physics_frame
		phases[lights.phase] = true
		if tick == 180:
			for car in stream.cars:
				_check(car.distance <= car.yield_at + 0.01 and car.speed < 0.1, "red queue behind bar")
		var holder: Driver = stream.reservations.get(junction)
		if holder and holder != previous:
			_check(lights.aspect(holder.on_broadway) == Lights.GREEN, "only green admits a new driver")
			_check(not lights.phase in [Lights.WALK, Lights.FINISH], "walkers have exclusive use")
			_check(lights.hardware.active[int(not holder.on_broadway)] == Lights.GREEN, "lamps agree")
		previous = holder
		for car in stream.cars.duplicate():
			if car.junction != junction:
				passed += 1
				stream.cars.erase(car)
				car.queue_free()
		if phases.has(Lights.ALL_RED) and lights.phase == Lights.WALK:
			break
	print(junction, " cycle ", cycle + 1, ": ", passed, "/", queued, " cleared, ", turns, " turns")
	_check(phases.size() == Lights.SECONDS.size(), "all phases including amber and clearance")
	_check(queued == 6 and passed == queued and turns > 0, "both approaches, turns and followers clear")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)
