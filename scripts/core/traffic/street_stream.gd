extends Node3D

const World := preload("res://scenes/world/sf_world.gd")
const Driver := preload("res://scripts/core/traffic/street_driver.gd")
const Walker := preload("res://scripts/npc/pedestrian.gd")
const Lights := preload("res://scripts/core/traffic/broadway_signal.gd")
const LIMIT := 40
const CELL := 128.0
const CORNER := 7.0
const STOP_HALF_WIDTH := 3.7
const CAR_RADIUS := 2.62 # Round up the coupe's half-diagonal for angled approaches.
const STOP_CENTER := 11.18 + CAR_RADIUS
const BRAKING_DISTANCE := 11.2
const QUEUE_SPEED := 3.0
const BUSY_COUNT := 3
const HEADWAY := 6.2 # Longest coupe plus a standing gap.
const EXIT_CLEARANCE := STOP_CENTER - CORNER + HEADWAY
const LANE_OFFSET := 1.85
# Endpoint pairs for the shaped crossings in bake_markings.CORRIDORS.
# Other bent routes may span several streets and must use the last leg.
const SHAPED_BLOCKS := [
	[Vector2(-2379.98, -147.56), Vector2(-2234.05, -165.01)],
	[Vector2(-3660.34, -679.94), Vector2(-3698.48, -881.02)],
	[Vector2(-3660.34, -679.94), Vector2(-3639.64, -572.31)],
	[Vector2(-4632.72, -1156.34), Vector2(-4488.77, -1180.31)],
	[Vector2(-4488.77, -1180.31), Vector2(-4342.2, -1204.78)],
	[Vector2(-4342.2, -1204.78), Vector2(-4186.2, -1228.47)],
	[Vector2(-4186.2, -1228.47), Vector2(-3991.8, -1261.91)],
	[Vector2(-3991.8, -1261.91), Vector2(-3768.6, -1299.26)],
	[Vector2(-3768.6, -1299.26), Vector2(-3608.7, -1276.89)],
	[Vector2(-3608.7, -1276.89), Vector2(-3445.21, -1150.48)],
	[Vector2(-3445.21, -1150.48), Vector2(-3295.03, -1168.73)],
	[Vector2(-3295.03, -1168.73), Vector2(-3275.32, -1062.9)],
]

var world: World
var exits: Dictionary[Vector2, Array] = {}
var cells: Dictionary[Vector2i, Array] = {}
var reservations: Dictionary[Vector2, Driver] = {}
var opposing: Dictionary[Vector2, Driver] = {}
var fork_stops: Dictionary[PackedVector2Array, float] = {}
var fork_exits: Dictionary[PackedVector2Array, float] = {}
var cars: Array[Driver] = []
var track := Curve2D.new()
var tram: Driver
var rng := RandomNumberGenerator.new()
var refresh := 0.0
var last_focus := Vector2.INF
var park_lanes: Dictionary[PackedVector2Array, bool] = {}
var signals: Dictionary[Vector2, Lights] = {}
var controlled: Dictionary[Vector2, bool] = {}


func _green(car: Driver) -> bool:
	var lights: Lights = signals.get(car.junction)
	return not lights or lights.aspect(car.on_broadway) == Lights.GREEN


func _eligible(car: Driver) -> bool:
	var exit := car.next_lane[-1]
	if not _green(car) or (car.turning and signals.has(car.junction) and signals[car.junction].turns_blocked()):
		return false
	# Columbus has a 31 m block. Don't queue back through either end of
	# it, or let a follower claim the junction while its leader is held.
	for other in cars:
		if other.approach == car.junction and other.junction == exit \
				and other.distance < STOP_CENTER - CORNER + 6.2:
			return false
		if other.approach == car.approach and other.junction == car.junction and other.distance > car.distance:
			return false
	return true


# Drain the short block before the queue behind it misses its green.
func _priority(car: Driver) -> float:
	var priority := car.waited
	if car.approach == Lights.COLUMBUS:
		for waiting in cars:
			if waiting.junction == car.approach and waiting.waited > 0 \
					and waiting.next_lane[-1] == car.junction:
				priority = maxf(priority, waiting.waited)
	return priority


func _admit_queues(delta: float) -> void:
	var leaders: Dictionary[Vector2, Driver] = {}
	var clearing_wait: Dictionary[Vector2, float] = {}
	for car in cars:
		if not controlled.has(car.junction):
			continue
		var gap := car.yield_at - car.distance
		if gap < BRAKING_DISTANCE and car.speed < 0.1:
			car.waited += delta
		if gap >= BRAKING_DISTANCE or reservations.has(car.junction):
			continue
		if not _eligible(car):
			# Keep the feeder head's place while the departing car pulls
			# past its bar. Don't reserve the box until the exit is clear.
			if car.waited > 0 and car.next_lane[-1] == Lights.COLUMBUS:
				for departing: Driver in [reservations.get(Lights.COLUMBUS), opposing.get(Lights.COLUMBUS)]:
					if departing and departing.approach == car.junction and departing.speed > 1.0 \
							and departing.distance > departing.yield_at:
						clearing_wait[car.junction] = maxf(clearing_wait.get(car.junction, 0.0), car.waited)
			continue
		if signals.has(car.junction) and signals[car.junction].leading_turn and not car.turning:
			continue
		var first: Driver = leaders.get(car.junction)
		var priority := _priority(car)
		var best := _priority(first) if first else -1.0
		if priority > best or (priority == best
				and gap < first.yield_at - first.distance):
			leaders[car.junction] = car
	for feeder in clearing_wait:
		if leaders.has(feeder) and leaders[feeder].waited < clearing_wait[feeder]:
			leaders.erase(feeder)
	reservations.merge(leaders)
	# Only reciprocal through lanes can share the box. Both retain their
	# own exit and pedestrian checks, and both must clear before a turn.
	for junction in leaders:
		var first := leaders[junction]
		if not signals.has(junction) or first.turning or first.waited == 0:
			continue
		for other in cars:
			if other.junction == junction and not other.turning and other.waited > 0 \
					and other.approach == first.next_lane[-1] and other.next_lane[-1] == first.approach \
					and _eligible(other):
				opposing[junction] = other
				break


func _init(city: World) -> void:
	world = city
	name = "StreetTraffic"
	add_to_group(&"road_traffic")
	rng.seed = 2084
	for junction: Vector2 in [Lights.POLK, Lights.COLUMBUS]:
		var lights := Lights.new()
		lights.junction = junction
		signals[junction] = lights
		controlled[junction] = true
		add_child(lights)
		lights.install(world)
	var file := FileAccess.open("res://assets/city/traffic.sfdata", FileAccess.READ)
	var size := file.get_32()
	var raw := file.get_buffer(file.get_length() - 4).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	var network: Array = JSON.parse_string(raw.get_string_from_utf8())
	for points in network[0]:
		var lane := PackedVector2Array()
		for p in points:
			lane.append(Vector2(p[0], p[1]))
		# The survey can encode one straight lane twice with a redundant
		# waypoint. Canonicalize within its centimetre precision.
		for i in range(lane.size() - 2, 0, -1):
			var closest := Geometry2D.get_closest_point_to_segment(lane[i], lane[i - 1], lane[i + 1])
			if lane[i].distance_to(closest) < 0.01:
				lane.remove_at(i)
		if exits.has(lane[0]) and lane in exits[lane[0]]:
			continue
		# A red queue can fill the entire short feeder blocks on Columbus.
		if lane[-1] == Lights.COLUMBUS and lane[0].distance_to(lane[-1]) < 55:
			controlled[lane[0]] = true
		add_lane(lane, false)
	for p in network[1]:
		track.add_point(Vector2(p[0], p[1]))
	for links: Array in exits.values():
		for lane: PackedVector2Array in links:
			_index_fork(lane)


func _lane_path(lane: PackedVector2Array) -> Curve2D:
	var path := Curve2D.new()
	path.bake_interval = 0.5
	var heading := lane[0].direction_to(lane[1])
	path.add_point(lane[0] + heading * CORNER - heading.orthogonal() * LANE_OFFSET)
	for i in range(1, lane.size() - 1):
		if lane[i].distance_to(lane[0]) > CORNER and lane[i].distance_to(lane[-1]) > CORNER:
			var tangent := lane[i - 1].direction_to(lane[i + 1])
			path.add_point(lane[i] - tangent.orthogonal() * LANE_OFFSET)
	var incoming := lane[-2].direction_to(lane[-1])
	path.add_point(lane[-1] - incoming * CORNER - incoming.orthogonal() * LANE_OFFSET)
	return path


func _index_fork(lane: PackedVector2Array) -> void:
	# At shallow forks the two right-hand lanes cross well beyond the
	# junction. Keep them exclusive until even angled bumpers can pass.
	var approach := lane[-1].direction_to(lane[-2])
	for link: PackedVector2Array in exits[lane[-1]]:
		var exit := link[0].direction_to(link[1])
		var sine := exit.cross(approach)
		if sine <= 0.001 or exit.dot(approach) <= 0:
			continue
		var setback := 2 * (LANE_OFFSET + CAR_RADIUS) / sine
		var bend := minf(lane[-1].distance_to(lane[-2]), link[0].distance_to(link[1]))
		if setback > maxf(bend, STOP_CENTER):
			var inbound := _lane_path(lane)
			var outbound := _lane_path(link)
			# The first bend may still be inside the other lane. Measure both
			# distances from the junction along the same paths the drivers use.
			var clearance := maxf(_fork_clearance(inbound, outbound, true),
					_fork_clearance(outbound, inbound, false))
			# Don't extend a reservation into the next stop or follow parallel
			# roads beyond the original fork's conflict zone.
			var room := minf(inbound.get_baked_length(), outbound.get_baked_length())
			if clearance > setback or clearance - CORNER >= room - (STOP_CENTER - CORNER):
				setback = bend
			else:
				setback = maxf(bend, clearance)
		if setback > STOP_CENTER:
			fork_stops[lane] = maxf(fork_stops.get(lane, 0.0), setback)
			fork_exits[link] = maxf(fork_exits.get(link, 0.0), setback)


func _fork_clearance(path: Curve2D, other: Curve2D, reverse: bool) -> float:
	var length := path.get_baked_length()
	var distance := 0.0
	while distance < length:
		var point := path.sample_baked(length - distance if reverse else distance)
		if point.distance_to(other.get_closest_point(point)) > 2 * CAR_RADIUS:
			return CORNER + distance
		distance += path.bake_interval
	return CORNER + length


func add_lane(lane: PackedVector2Array, park := true) -> void:
	if park:
		park_lanes[lane] = true
	if not exits.has(lane[0]):
		exits[lane[0]] = []
	exits[lane[0]].append(lane)
	var cell := Vector2i((lane[0].lerp(lane[-1], 0.5) / CELL).floor())
	if not cells.has(cell):
		cells[cell] = []
	cells[cell].append(lane)


func _physics_process(delta: float) -> void:
	for lights: Lights in signals.values():
		var owner_car: Driver = reservations.get(lights.junction)
		# A blocked driver still at the bar must not hold WALK indefinitely.
		if owner_car and lights.leading_turn and lights.turn_time >= 2.0 \
				and owner_car.speed < 0.1 and owner_car.distance <= owner_car.yield_at + 0.01:
			_release(owner_car)
			owner_car = null
		lights.advance(delta, owner_car != null, cars)
		# Only the holder already past the bar or too close to stop on
		# amber may finish. Never strand the next phase behind a red owner.
		for holder: Driver in [owner_car, opposing.get(lights.junction)]:
			if holder and not _green(holder):
				var gap := holder.yield_at - holder.distance
				if gap >= holder.speed * holder.speed / 10.0:
					_release(holder)
	refresh -= delta
	if refresh <= 0.0 or world.focus.distance_to(last_focus) > 40.0:
		_stream(world.focus)
		refresh = 0.45
	_admit_queues(delta)
	_admit(delta)
	var crossings: Array[Walker] = []
	var foot := world.get_node_or_null("FootTraffic")
	if foot:
		for person: Walker in foot.get_children():
			if person.collision_layer != 0 and person.is_crossing():
				crossings.append(person)
	for car in cars:
		var remaining := car.stop_line - car.distance
		var to_stop := car.yield_at - car.distance
		var target := car.cruise
		var admitted: bool = reservations.get(car.junction) == car or opposing.get(car.junction) == car
		if to_stop < BRAKING_DISTANCE and (not admitted or _yield_to_tram(car)):
			target = minf(target, sqrt(10.0 * maxf(0, to_stop)))
		elif car.turning and remaining < 12:
			var corner_speed := 4.7 if signals.has(car.junction) else 4.0
			target = minf(target, corner_speed + maxf(0, remaining) * 0.45)
		var to_exit := car.path.get_baked_length() - car.distance - CAR_RADIUS
		if to_exit < BRAKING_DISTANCE and _crossing_occupied(car):
			target = minf(target, sqrt(10.0 * maxf(0, to_exit)))
		if to_stop < BRAKING_DISTANCE and not crossings.is_empty():
			target = minf(target, _crossing_speed(car, crossings))
		car.advance(world, delta, target)
		if car.departure != Vector2.INF and car.distance >= car.clear_at:
			reservations.erase(car.departure)
			car.departure = Vector2.INF
		if car.distance >= car.path.get_baked_length():
			if fork_exits.has(car.next_lane) and reservations.get(car.junction) == car:
				car.departure = car.junction
				car.clear_at = fork_exits[car.next_lane] - CORNER
			else:
				_release(car)
			_route(car, car.next_lane, car.distance - car.path.get_baked_length())
	if tram:
		tram.shuttle(world, delta)


# Only compete at the head of a lane, and leave room beyond the far crosswalk.
func _clear_exit(car: Driver) -> bool:
	for other in cars:
		if other.distance > car.distance and other.incoming_lane == car.incoming_lane:
			return false
		if other.incoming_lane != car.next_lane:
			continue
		if other.distance < EXIT_CLEARANCE and other.speed < QUEUE_SPEED:
			return false
		# A short link has no second queue slot. Follow only once its
		# leading car can cross the next junction.
		if other.yield_at < 2 * HEADWAY and reservations.get(other.junction) != other:
			return false
	return true


# Look through the turn: a bumper probe alone sees an approaching
# pedestrian too late to stop short of the far crosswalk.
func _crossing_occupied(car: Driver) -> bool:
	var foot := world.get_node_or_null("FootTraffic")
	if not foot or not car.path:
		return false
	var exit := car.path.get_point_position(car.path.point_count - 1)
	exit += car.junction.direction_to(exit) * 2.0
	for person: Walker in foot.get_children():
		# A waiting walker checks this car before stepping off the curb.
		if person.collision_layer == 0 or person.waiting_at_curb():
			continue
		var here := Vector2(person.position.x, person.position.z)
		if here.distance_squared_to(exit) > 64:
			continue
		var ahead := here + Vector2(person.velocity.x, person.velocity.z) * 2.0
		if exit.distance_squared_to(Geometry2D.get_closest_point_to_segment(exit, here, ahead)) < 6.25:
			return true
	return false


func _admit(delta: float) -> void:
	# Accumulate approach time even when the exit is blocked, but never hold the box.
	var leaders: Dictionary[Vector2, Driver] = {}
	for car in cars:
		var gap := car.yield_at - car.distance
		if controlled.has(car.junction) or gap >= BRAKING_DISTANCE:
			continue
		car.waited += delta
		if reservations.has(car.junction) or not _clear_exit(car):
			continue
		var first: Driver = leaders.get(car.junction)
		if not first or car.waited > first.waited or (car.waited == first.waited
				and gap < first.yield_at - first.distance):
			leaders[car.junction] = car
	if leaders.is_empty():
		return
	# The player's right of way covers the whole fork, not just the diagonal.
	for car in cars:
		if car.fork_approach and leaders.has(car.junction) \
				and car.yield_at - car.distance < BRAKING_DISTANCE and _player_crossing(car):
			leaders.erase(car.junction)
	reservations.merge(leaders)


# A bumper probe misses a walker approaching from the side while a queue
# starts moving. Reserve the remaining crossing, not just the next footstep.
func _crossing_speed(car: Driver, crossings: Array[Walker]) -> float:
	var bar := car.path.sample_baked(car.yield_at)
	var entry := car.path.sample_baked(car.stop_line)
	var end := car.path.get_point_position(car.path.point_count - 1)
	var exit := end + car.junction.direction_to(end) * (STOP_CENTER - CORNER)
	var limit := INF
	for person in crossings:
		var here := Vector2(person.position.x, person.position.z)
		if here.distance_squared_to(car.junction) > 20 * 20:
			continue
		var curb := person.path[person.waypoint]
		if car.distance < car.stop_line and _paths_overlap(bar, entry, here, curb):
			return sqrt(10.0 * maxf(0, car.yield_at - car.distance))
		if _paths_overlap(end, exit, here, curb):
			limit = sqrt(10.0 * maxf(0, car.path.get_baked_length() - CAR_RADIUS - car.distance))
	return limit


func _paths_overlap(a: Vector2, b: Vector2, here: Vector2, curb: Vector2) -> bool:
	var near := Geometry2D.get_closest_points_between_segments(a, b, here, curb)
	return near[0].distance_to(near[1]) < 2.5


func _player_crossing(car: Driver) -> bool:
	# The driven EV doesn't reserve junctions. Its heading on a bend
	# can point through the junction rather than the middle of the fork.
	var player := get_tree().get_first_node_in_group(&"player")
	if not player or not player.has_meta(&"active_vehicle"):
		return false
	var vehicle := player.get_meta(&"active_vehicle") as RigidBody3D
	if not is_instance_valid(vehicle):
		return false
	var motion := Vector2(vehicle.linear_velocity.x, vehicle.linear_velocity.z)
	if motion.dot(Vector2(car.basis.z.x, car.basis.z.z)) < 1.0:
		return false
	var start := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	var stop := car.path.sample_baked(car.yield_at)
	# A stopped driver accelerating at 2.6 m/s² takes ~4 s to cross 20 m.
	var closest := Geometry2D.get_closest_points_between_segments(
			start, start + motion * 4.0, car.junction, stop)
	return closest[0].distance_to(closest[1]) < 2 * CAR_RADIUS


func _yield_to_tram(car: Driver) -> bool:
	if not tram or car.stop_line - car.distance < 2:
		return false
	var to_crossing := car.junction - tram.xz()
	var forward := -Vector2(tram.basis.z.x, tram.basis.z.z)
	return (absf(to_crossing.cross(forward)) < 4
			and to_crossing.dot(forward) > -7 and to_crossing.dot(forward) < 18)


func _release(car: Driver) -> void:
	if car.departure != Vector2.INF:
		reservations.erase(car.departure)
	if reservations.get(car.junction) == car:
		reservations.erase(car.junction)
		if opposing.has(car.junction):
			reservations[car.junction] = opposing[car.junction]
			opposing.erase(car.junction)
	elif opposing.get(car.junction) == car:
		opposing.erase(car.junction)


func surrender(car: Driver) -> void:
	_release(car)
	cars.erase(car)
	remove_child(car)
	car.queue_free()


func _stream(focus: Vector2) -> void:
	var arrival := focus.distance_to(last_focus) > 200.0
	last_focus = focus
	for i in range(cars.size() - 1, -1, -1):
		var car := cars[i]
		if car.xz().distance_to(focus) > 240:
			_release(car)
			car.queue_free()
			cars.remove_at(i)
	if tram and tram.xz().distance_to(focus) > 310:
		tram.queue_free()
		tram = null
	var stop := track.get_closest_offset(focus)
	if not tram and track.sample_baked(stop).distance_to(focus) < 210:
		var sign := 1 if stop > track.get_baked_length() / 2 else -1
		var offset := stop - sign * (57 if arrival else 190)
		if _clear(track.sample_baked(offset)):
			tram = Driver.new()
			tram.path = track
			tram.distance = offset
			tram.direction = sign
			tram.setup(2, Color.WHITE)
			add_child(tram)
			tram.place(world)
			if tram.test_move(tram.global_transform, Vector3.ZERO, null, 0.01, true):
				tram.free()
				tram = null
	if cars.size() >= LIMIT:
		return
	var nearby: Array = []
	var cell := Vector2i((focus / CELL).floor())
	for x in range(-2, 3):
		for z in range(-2, 3):
			for lane in cells.get(cell + Vector2i(x, z), []):
				var mid: Vector2 = lane[0].lerp(lane[-1], 0.5)
				if mid.distance_to(focus) < 230:
					var rank := mid.distance_to(focus) + rng.randf_range(0, 35) if arrival else rng.randf()
					if not arrival:
						var next := _forced_exit(lane)
						# Keep a fallback when the district has few entry lanes.
						if next != Vector2.INF and _traffic_load(next) >= BUSY_COUNT:
							rank += 1.0
					nearby.append([rank, lane])
					if arrival and mid.distance_to(focus) < 120 and lane[0].distance_to(lane[-1]) > 95:
						nearby.append([mid.distance_to(focus) + 35, lane])
	nearby.sort_custom(func(a, b): return a[0] < b[0])
	for entry in nearby:
		var lane: PackedVector2Array = entry[1]
		var length := lane[0].distance_to(lane[-1])
		var park := park_lanes.has(lane)
		if length < 44 and not (park and arrival and length >= 36):
			continue
		var offset := rng.randf_range(12, length - 32) if length >= 44 else length / 2 - CORNER
		if offset + CORNER < fork_exits.get(lane, 0.0):
			continue
		var p := lane[0].lerp(lane[-1], (offset + CORNER) / length)
		var radius := p.distance_to(focus)
		if radius < (16 if arrival else 138) or radius > 220:
			continue
		if not arrival and (lane[-1] - lane[0]).dot(focus - p) < 0:
			continue
		if not arrival and _busy(lane):
			continue
		var car := Driver.new()
		_route(car, lane, offset)
		if car.fork_approach and car.yield_at - offset < BRAKING_DISTANCE:
			car.free()
			continue
		p = car.path.sample_baked(offset)
		radius = p.distance_to(focus)
		# A single access road cannot absorb the downtown grid's arrival rate.
		var gap := 30.0 if not arrival and park else 14.0
		if radius < (16 if arrival else 138) or radius > 220 or not _clear(p, gap):
			car.free()
			continue
		car.cruise = rng.randf_range(7.4, 11.8)
		car.speed = car.cruise * 0.8
		car.setup(rng.randi_range(0, 1), Driver.PAINT[rng.randi() % Driver.PAINT.size()])
		add_child(car)
		car.place(world)
		if car.test_move(car.global_transform, Vector3.ZERO, null, 0.01, true):
			car.free()
			continue
		cars.append(car)
		if cars.size() == LIMIT:
			break


# Distribute incoming trips across the stream boundary instead of feeding
# the same queue every time a car leaves the simulation.
func _busy(lane: PackedVector2Array) -> bool:
	var count := 0
	for car in cars:
		if car.junction == lane[-1]:
			count += 1
			if count >= BUSY_COUNT or (car.incoming_lane == lane and car.speed < QUEUE_SPEED):
				return true
	return false


# A bend or a one-way street can leave no choice before the next queue.
func _forced_exit(lane: PackedVector2Array) -> Vector2:
	if controlled.has(lane[-1]):
		return Vector2.INF
	var next := Vector2.INF
	for link: PackedVector2Array in exits.get(lane[-1], []):
		if link[-1] == lane[0]:
			continue
		if next != Vector2.INF and next != link[-1]:
			return Vector2.INF
		next = link[-1]
	return Vector2.INF if controlled.has(next) else next


func _traffic_load(junction: Vector2) -> int:
	var count := 0
	for other in cars:
		if other.junction == junction or other.next_lane[-1] == junction:
			count += 1
	return count


# A diagonal junction can put a crosswalk's waiting area in another street.
func curb_clear(point: Vector2) -> bool:
	var cell := Vector2i((point / CELL).floor())
	for x in range(-1, 2):
		for z in range(-1, 2):
			for lane: PackedVector2Array in cells.get(cell + Vector2i(x, z), []):
				for i in range(1, lane.size()):
					var nearest := Geometry2D.get_closest_point_to_segment(point, lane[i - 1], lane[i])
					if point.distance_squared_to(nearest) < STOP_HALF_WIDTH * STOP_HALF_WIDTH:
						return false
	return true


func _clear(p: Vector2, gap := 14.0) -> bool:
	if tram and tram.xz().distance_to(p) < 12:
		return false
	for car in cars:
		if car.xz().distance_to(p) < gap:
			return false
	return true


func _route(car: Driver, lane: PackedVector2Array, offset: float) -> void:
	car.junction = lane[-1]
	car.incoming_lane = lane
	car.approach = lane[0]
	car.waited = 0
	var incoming := lane[-2].direction_to(lane[-1])
	car.on_broadway = absf(incoming.x) > 0.9
	var best := -INF
	var chosen := PackedVector2Array()
	var junction_exits: Array = exits[car.junction]
	var park_access := junction_exits.size() > 2 and junction_exits.any(func(link): return park_lanes.has(link))
	for candidate: PackedVector2Array in junction_exits:
		if candidate[-1] == lane[0]:
			continue
		# Prefer a less loaded destination without forcing turns or changing cruise speed.
		var score := incoming.dot(candidate[0].direction_to(candidate[1])) + rng.randf_range(0, 1.55)
		if controlled.has(car.junction) or controlled.has(candidate[-1]):
			for other in cars:
				if other.junction == candidate[-1]:
					score -= 0.4
		else:
			var demand := _traffic_load(candidate[-1])
			var next := _forced_exit(candidate)
			if next != Vector2.INF:
				demand = maxi(demand, _traffic_load(next))
			score -= 0.4 * demand
		# Account for traffic already committed to the short block, before
		# the queue reaches its only safe holding space.
		if candidate[-1] == Lights.COLUMBUS or car.junction == Lights.COLUMBUS:
			for other in cars:
				if (candidate[-1] == Lights.COLUMBUS and other.next_lane == candidate) or (
						other.approach == car.junction and other.junction == candidate[-1]):
					score -= 1.4
		# Prefer the through lanes at the park entrance. The short connector
		# cannot hold even one car between the two junction stop zones.
		if park_access and candidate[0].distance_to(candidate[-1]) < STOP_CENTER * 2 + 4.8:
			score -= 4
		if score > best:
			chosen = candidate
			best = score
	car.next_lane = chosen
	var outgoing := car.next_lane[0].direction_to(car.next_lane[1])
	car.turning = incoming.dot(outgoing) < 0.8
	car.distance = offset
	car.path = _lane_path(lane)
	var start := car.path.get_point_position(car.path.point_count - 1)
	var end := car.junction + outgoing * CORNER - outgoing.orthogonal() * LANE_OFFSET
	var handle := start.distance_to(end) * 0.38
	car.path.set_point_out(car.path.point_count - 1, incoming * handle)
	car.stop_line = car.path.get_baked_length()
	car.fork_approach = fork_stops.has(lane)
	car.yield_at = _yield_offset(car, incoming, lane[0], fork_stops.get(lane, STOP_CENTER))
	car.path.add_point(end, -outgoing * handle)
	if car.junction == Lights.COLUMBUS and not car.on_broadway:
		# Leave the near end of the skew crossing clear of the front bumper.
		car.yield_at = maxf(0, car.yield_at - 2.5)


func _yield_offset(car: Driver, incoming: Vector2, origin: Vector2, setback: float) -> float:
	# The westbound lane splits at the harbor entrance; the last two-way
	# block continues around the corner. Use the painted chord at arrival.
	if origin == Vector2(-3648.84, -1310.76) and car.junction == Vector2(-3768.6, -1299.26):
		origin = Vector2(-3608.7, -1276.89)
	elif [origin, car.junction] in [
		[Vector2(-3275.32, -1062.9), Vector2(-3445.21, -1150.48)],
		[Vector2(-3445.21, -1150.48), Vector2(-3275.32, -1062.9)],
	]:
		origin = Vector2(-3295.03, -1168.73)
	var shaped := [origin, car.junction] in SHAPED_BLOCKS or [car.junction, origin] in SHAPED_BLOCKS
	var chord := origin.direction_to(car.junction)
	# Arc length overstates clearance on bends. Walk back to the outside of
	# the stripe, without extending it across the previous block on doglegs.
	var offset := car.stop_line - (setback - CORNER)
	while offset > 0:
		var delta := car.junction - car.path.sample_baked(offset)
		var outside := absf(delta.cross(incoming)) > STOP_HALF_WIDTH + CAR_RADIUS
		var clearance := delta.length() if outside else delta.dot(incoming)
		if shaped:
			clearance = minf(clearance, delta.dot(chord))
		if clearance >= setback - 0.002: # Allow millimeter rounding on straight roads.
			return offset
		offset -= car.path.bake_interval
	return 0.0
