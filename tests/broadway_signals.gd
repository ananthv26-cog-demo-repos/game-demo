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
	var foot := Foot.new()
	root.add_child(foot)
	foot.set_physics_process(false)
	for junction: Vector2 in [Lights.POLK, Lights.COLUMBUS]:
		var lights := stream.signals[junction]
		_check_clearance(foot, lights)
		_check(lights.hardware.heads[2].size() == 4 and lights.hardware.heads[3].size() == 4, "both ends of all four crossings")
		_check(lights.hardware.heads[0].size() == 2 and lights.hardware.heads[1].size() == 2,
				"vehicle signals face both directions on both roads")
		await _test_walker(lights)
		for cycle in 2:
			await _queue(stream, lights, cycle)
	_test_turn_priority(stream.signals[Lights.COLUMBUS])
	_test_blocked_turn(stream)
	_test_adjacent_crossing(stream)
	_test_feeder_priority(stream)
	_test_opposing_queue(stream)
	_test_exit_priority(stream)
	_test_opposing_turns(stream)
	foot.free()
	stream.free()
	city.free()
	print("Broadway signals: ", "failed" if failed else "passed")
	quit(int(failed))


func _check_clearance(foot: Foot, lights: Lights) -> void:
	var count := 0
	for rows in foot._cells.values():
		for row in rows:
			if row[4] != 0:
				continue
			var a := Vector2(row[0], row[1])
			var b := Vector2(row[2], row[3])
			if absf(lights.junction.distance_to((a + b) * 0.5) - 8.5) >= 0.05:
				continue
			count += 1
			var path := lights.crossing(a, b)
			for post in lights.hardware.get_children():
				var pole := Vector2(post.position.x, post.position.z)
				for i in range(1, path.size()):
					var near := Geometry2D.get_closest_point_to_segment(pole, path[i - 1], path[i])
					# Walker (0.28 m), pole (0.15 m) and waypoint tolerance (0.15 m).
					_check(near.distance_to(pole) > 0.58, "pole obstructs crossing at %s" % pole)
	_check(count >= 3, "surveyed crossings found")


func _test_walker(lights: Lights) -> void:
	var person := Walker.new()
	person.configure(Foot.Cast.STREET[0])
	person.lights = lights
	var middle := lights.junction + Vector2(-0.987, 0.159).normalized() * 8.5
	person.path = lights.crossing(middle + Vector2.UP * 8, middle + Vector2.DOWN * 8)
	person.position = Vector3(person.path[1].x, 0, person.path[1].y)
	root.add_child(person)
	person.set_physics_process(false)
	person._routine(4)
	lights.phase = Lights.SIDE_GO
	lights.walk_enabled = true
	lights.remaining = 10
	_check(person._routine(4).is_zero_approx(), "flashing hand forbids a new departure")
	lights.remaining = 15
	_check(lights.walk(false) and not lights.walk(true), "only parallel walking allowed")
	var blocker := Driver.new()
	blocker.setup(0, Color.WHITE)
	blocker.position = Vector3(middle.x, 0, middle.y)
	root.add_child(blocker)
	await physics_frame
	_check(person._routine(1).is_zero_approx(), "yield to a blocked crosswalk even during WALK")
	blocker.free()
	await physics_frame
	_check(not person._routine(1).is_zero_approx(), "WALK releases a waiting pedestrian")
	lights.remaining = 9
	_check(lights.turns_blocked(), "protect the walker after WALK ends")
	_check(not person._routine(1).is_zero_approx(), "finish crossing after WALK ends")
	lights.phase = Lights.ALL_RED
	lights.remaining = 0.01
	lights.advance(0.02, false, [])
	_check(lights.phase == Lights.ALL_RED, "a late walker holds cross traffic")
	person.free()
	lights.remaining = 0.01
	lights.advance(0.02, true, [])
	_check(lights.phase == Lights.ALL_RED, "a late turn holds WALK")
	lights.advance(0.02, false, [])


func _test_turn_priority(lights: Lights) -> void:
	var driver := Driver.new()
	driver.junction = lights.junction
	driver.turning = true
	driver.on_broadway = true
	lights.phase = Lights.ALL_RED
	lights.remaining = 0.01
	lights.advance(0.02, false, [driver])
	_check(lights.leading_turn and not lights.walk(true), "first queued turn goes before WALK")
	lights.advance(5, true, [driver])
	_check(not lights.walk(true), "no departure during protected turn")
	lights.advance(0.02, false, [])
	_check(lights.walk(true) and lights.remaining > 14.9, "full WALK after protected turn")
	lights.advance(4, false, [])
	_check(not lights.walk(true) and lights.remaining + 4 >= 16.721 / 1.12,
			"reserve full crossing time even after a long turn and with no tracked walkers")
	driver.waited = 10
	lights.advance(lights.remaining, false, [driver])
	_check(lights.aspect(true) == Lights.GREEN and not lights.walk(true), "extend for held queue")
	lights.advance(Lights.DISCHARGE_TIME, false, [driver])
	_check(lights.aspect(true) == Lights.AMBER, "only one extension")
	lights.advance(3, false, [])
	lights.advance(1, false, [])
	_check(lights.walk(false), "cross street still gets WALK after queue extension")
	driver.on_broadway = false
	lights.advance(lights.remaining, false, [driver])
	_check(lights.extended and lights.phase == Lights.SIDE_GO, "waiting driver gets discharge time")
	lights.advance(0.02, true, [])
	_check(lights.phase == Lights.SIDE_WARN and lights.remaining == 3,
			"end unused extension with full amber once the queue has entered")
	lights.advance(4, true, [])
	_check(lights.phase == Lights.ALL_RED, "committed driver retains clearance")
	driver.free()


func _test_adjacent_crossing(stream: Stream) -> void:
	var driver := Driver.new()
	var lane := PackedVector2Array([Vector2(-946.8, -386.4), Vector2(-1013.49, -375.25)])
	stream._route(driver, lane, 0)
	driver.distance = driver.yield_at
	var person := Walker.new()
	person.path = PackedVector2Array([Vector2.ZERO, Vector2(-1006.45, -384.69),
			Vector2(-1003.76, -368.61), Vector2.ZERO])
	person.position = Vector3(person.path[2].x, 0, person.path[2].y)
	person.waypoint = 1
	person.direction = -1
	_check(stream._crossing_speed(driver, [person]) == 0, "restarting queue yields on the near stripe")
	person.position = Vector3(person.path[1].x, 0, person.path[1].y)
	_check(stream._crossing_speed(driver, [person]) > 0, "queue resumes once the lane is clear")
	var exit := driver.path.get_point_position(driver.path.point_count - 1)
	var forward := driver.junction.direction_to(exit)
	var crossing := exit + forward * 1.5
	for i in [1, 2]:
		person.path[i] = crossing + forward.orthogonal() * (7 if i == 1 else -7)
	person.position = Vector3(person.path[2].x, 0, person.path[2].y)
	driver.distance = driver.path.get_baked_length() - Stream.CAR_RADIUS
	_check(stream._crossing_speed(driver, [person]) == 0, "stop before the occupied exit stripe")
	var approach := Vector2(-1088.63, -400.49)
	stream._route(driver, PackedVector2Array([approach, Lights.COLUMBUS]), 0)
	driver.distance = driver.yield_at
	var middle := Lights.COLUMBUS + Lights.COLUMBUS.direction_to(approach) * 8.5
	person.path = stream.signals[Lights.COLUMBUS].crossing(middle + Vector2.UP, middle + Vector2.DOWN)
	person.position = Vector3(person.path[2].x, 0, person.path[2].y)
	_check(stream._crossing_speed(driver, [person]) == 0, "yield along the skew southwest crossing")
	person.free()
	driver.free()


func _test_feeder_priority(stream: Stream) -> void:
	var feeder := Vector2(-1082.52, -363.94)
	var west := Vector2(-1223.48, -341.44)
	var departing := Driver.new()
	departing.approach = feeder
	departing.junction = Lights.COLUMBUS
	departing.yield_at = 10
	departing.distance = 11
	departing.speed = 2
	var head := Driver.new()
	head.approach = west
	head.junction = feeder
	head.next_lane = PackedVector2Array([feeder, Lights.COLUMBUS])
	head.waited = 29
	var side := Driver.new()
	side.approach = Vector2(-1075.97, -324.77)
	side.junction = feeder
	side.next_lane = PackedVector2Array([feeder, west])
	side.turning = true
	stream.cars.assign([side, head, departing])
	stream.reservations[Lights.COLUMBUS] = departing
	stream._admit_queues(0)
	_check(not stream.reservations.has(feeder), "wait for the full exit without queue jumping")
	var primary := Driver.new()
	primary.approach = Vector2(-1013.49, -375.25)
	primary.junction = Lights.COLUMBUS
	stream.reservations[Lights.COLUMBUS] = primary
	stream.opposing[Lights.COLUMBUS] = departing
	stream._admit_queues(0)
	_check(not stream.reservations.has(feeder), "paired departure preserves its own feeder priority")
	stream._release(primary)
	primary.free()
	departing.speed = 0
	stream._admit_queues(0)
	_check(stream.reservations.get(feeder) == side, "stalled exit must not hold side traffic")
	stream.reservations.erase(feeder)
	departing.speed = 3
	departing.distance = 13.1
	stream._admit_queues(0)
	_check(stream.reservations.get(feeder) == head, "oldest waiting feeder car resumes first")
	stream.reservations.clear()
	stream.cars.clear()
	departing.free()
	head.free()
	side.free()


func _test_opposing_queue(stream: Stream) -> void:
	var lights := stream.signals[Lights.POLK]
	lights.phase = Lights.SIDE_GO
	lights.leading_turn = false
	lights.walk_enabled = false
	var north := Vector2(-2397.6, -253.34)
	var south := Vector2(-2363.02, -45.8)
	var a := Driver.new()
	var b := Driver.new()
	for car: Driver in [a, b]:
		car.junction = lights.junction
		car.approach = north if car == a else south
		car.next_lane = PackedVector2Array([lights.junction, south if car == a else north])
		car.waited = 27 if car == a else 26
		stream.cars.append(car)
	b.turning = true
	stream._admit_queues(0)
	_check(stream.opposing.is_empty(), "no pairing through a turn")
	stream._release(a)
	b.turning = false
	var blocker := Driver.new()
	blocker.approach = lights.junction
	blocker.junction = north
	stream.cars.append(blocker)
	stream._admit_queues(0)
	_check(stream.opposing.is_empty(), "opposing queue still checks its own exit")
	stream._release(a)
	stream.cars.erase(blocker)
	blocker.free()
	stream._admit_queues(0)
	_check(stream.reservations.get(lights.junction) == a and stream.opposing.get(lights.junction) == b,
			"both through queues start on the same green")
	stream._release(a)
	_check(stream.reservations.get(lights.junction) == b and stream.opposing.is_empty(),
			"last through car still holds the junction")
	stream._release(b)
	stream.cars.clear()
	a.free()
	b.free()


func _test_exit_priority(stream: Stream) -> void:
	var lights := stream.signals[Lights.COLUMBUS]
	var exit := Vector2(-1082.52, -363.94)
	var waiting := Driver.new()
	waiting.on_broadway = true
	waiting.approach = Vector2(-1013.49, -375.25)
	waiting.junction = lights.junction
	waiting.next_lane = PackedVector2Array([lights.junction, exit])
	waiting.waited = 4
	var clearing := Driver.new()
	clearing.approach = lights.junction
	clearing.junction = exit
	clearing.next_lane = PackedVector2Array([exit, Vector2(-1223.48, -341.44)])
	var side := Driver.new()
	side.junction = exit
	side.approach = Vector2(-1075.97, -324.77)
	side.next_lane = clearing.next_lane
	side.waited = 5
	stream.cars.assign([side, clearing, waiting])
	lights.phase = Lights.SIDE_GO
	stream._admit_queues(0)
	_check(stream.reservations.get(exit) == side, "older side driver retains priority")
	stream._release(side)
	waiting.waited = 12
	stream._admit_queues(0)
	_check(stream.reservations.get(exit) == clearing and not stream.reservations.has(lights.junction),
			"drain the short block before the next green without admitting on red")
	stream._release(clearing)
	lights.phase = Lights.BROADWAY_GO
	stream._admit_queues(0)
	_check(stream.reservations.get(exit) == clearing and not stream.reservations.has(lights.junction),
			"clear the exit first, without admitting into a blocked lane")
	stream._release(clearing)
	stream.cars.clear()
	waiting.free()
	clearing.free()
	side.free()


func _test_opposing_turns(stream: Stream) -> void:
	var lights := stream.signals[Lights.COLUMBUS]
	lights.phase = Lights.SIDE_GO
	lights.walk_enabled = true
	lights.leading_turn = false
	lights.extended = false
	lights.remaining = 1.5
	var exit := Vector2(-1013.49, -375.25)
	var first := Driver.new()
	var second := Driver.new()
	for car: Driver in [first, second]:
		car.junction = lights.junction
		car.approach = Vector2(-1088.63, -400.49) if car == first else Vector2(-1012.8, -335.14)
		car.next_lane = PackedVector2Array([lights.junction, exit])
		car.turning = true
		car.waited = 11 if car == first else 9
		stream.cars.append(car)
	var walker := Walker.new()
	lights.crossing_now.append(walker)
	stream._admit_queues(0)
	_check(not stream.reservations.has(lights.junction), "both turns wait for the crossing")
	lights.crossing_now.clear()
	walker.free()
	stream._admit_queues(0)
	_check(stream.reservations.get(lights.junction) == first, "older turn enters after clearance")
	first.distance = 2
	lights.advance(1.5, true, stream.cars)
	lights.advance(Lights.DISCHARGE_TIME, true, stream.cars)
	_check(lights.aspect(false) == Lights.GREEN and not lights.walk(false),
			"hold green without reopening WALK for the second turn")
	stream._release(first)
	first.approach = lights.junction
	first.junction = exit
	first.next_lane = PackedVector2Array([exit, Vector2(-946.8, -386.4)])
	stream._admit_queues(0)
	_check(not stream.reservations.has(lights.junction), "second turn still needs a clear exit")
	first.distance = 14
	lights.advance(2, false, stream.cars)
	stream._admit_queues(0)
	_check(stream.reservations.get(lights.junction) == second, "opposing turn enters on the same green")
	second.distance = 0.1
	lights.advance(0.02, true, stream.cars)
	_check(lights.phase == Lights.SIDE_WARN and lights.remaining == 3, "unused time returns to full amber")
	stream.reservations.clear()
	stream.cars.clear()
	first.free()
	second.free()


func _test_blocked_turn(stream: Stream) -> void:
	var lights := stream.signals[Lights.COLUMBUS]
	var driver := Driver.new()
	driver.junction = lights.junction
	driver.on_broadway = true
	driver.turning = true
	driver.distance = driver.yield_at + 0.001
	lights.phase = Lights.BROADWAY_GO
	lights.remaining = 16
	lights.leading_turn = true
	lights.extended = false
	lights.walk_enabled = false
	lights.turn_time = 0
	stream.reservations[lights.junction] = driver
	for i in 180:
		stream._physics_process(1.0 / 60)
	_check(not stream.reservations.has(lights.junction), "blocked turn at the bar yields its slot")
	_check(lights.walk(true), "blocked turn cannot freeze WALK")
	stream.reservations.erase(lights.junction)
	driver.free()


func _queue(stream: Stream, lights: Lights, cycle: int) -> void:
	lights.phase = Lights.ALL_RED
	lights.remaining = 1.0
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
	var stopped := {}
	var longest := 0
	for tick in 60 * 75:
		await physics_frame
		phases[lights.phase] = true
		if tick == 180:
			for car in stream.cars:
				if not car.on_broadway:
					_check(car.distance <= car.yield_at + 0.01 and car.speed < 0.1, "red queue behind bar")
		var holder: Driver = stream.reservations.get(junction)
		if holder and holder != previous:
			_check(lights.aspect(holder.on_broadway) == Lights.GREEN, "only green admits a new driver")
			_check(not holder.turning or not lights.turns_blocked(), "only protected turns")
			_check(lights.hardware.active[int(not holder.on_broadway)] == Lights.GREEN, "lamps agree")
		previous = holder
		for car in stream.cars.duplicate():
			stopped[car] = stopped.get(car, 0) + 1 if car.speed < 0.1 else 0
			longest = maxi(longest, stopped[car])
			if car.junction != junction:
				passed += 1
				stream.cars.erase(car)
				car.queue_free()
		if phases.has(Lights.SIDE_WARN) and lights.phase == Lights.ALL_RED and stream.cars.is_empty():
			break
	print(junction, " cycle ", cycle + 1, ": ", passed, "/", queued, " cleared, ", turns, " turns; max stopped ticks ", longest)
	_check(longest <= 1800, "no continuous stop over 30 s")
	_check(phases.size() == Lights.SECONDS.size(), "all phases including amber and clearance")
	_check(queued == 6 and passed == queued and turns > 0, "both approaches, turns and followers clear")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)
