extends Node3D

const World := preload("res://scenes/world/sf_world.gd")
const Driver := preload("res://scripts/core/traffic/street_driver.gd")
const LIMIT := 40
const CELL := 128.0
const CORNER := 7.0
const STOP_HALF_WIDTH := 3.7
const CAR_RADIUS := 2.62 # Round up the coupe's half-diagonal for angled approaches.
const STOP_CENTER := 11.18 + CAR_RADIUS
const BRAKING_DISTANCE := 11.2
const LANE_OFFSET := 1.85
const COARSE_RANGE_SQ := 72.0 * 72.0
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
var fork_stops: Dictionary[PackedVector2Array, float] = {}
var fork_exits: Dictionary[PackedVector2Array, float] = {}
var cars: Array[Driver] = []
var track := Curve2D.new()
var tram: Driver
var rng := RandomNumberGenerator.new()
var refresh := 0.0
var last_focus := Vector2.INF
var park_lanes: Dictionary[PackedVector2Array, bool] = {}
var _step_phase := 0


func _init(city: World) -> void:
	world = city
	name = "StreetTraffic"
	rng.seed = 2084
	var file := FileAccess.open("res://assets/city/traffic.sfdata", FileAccess.READ)
	var size := file.get_32()
	var raw := file.get_buffer(file.get_length() - 4).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	var network: Array = JSON.parse_string(raw.get_string_from_utf8())
	for points in network[0]:
		var lane := PackedVector2Array()
		for p in points:
			lane.append(Vector2(p[0], p[1]))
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
	_step_phase = (_step_phase + 1) % 3
	refresh -= delta
	if refresh <= 0.0 or world.focus.distance_to(last_focus) > 40.0:
		_stream(world.focus)
		refresh = 0.45
	# Resolve contenders before moving anyone. A follower must never own a
	# crossing while the car ahead waits for that same crossing.
	for car in cars:
		if car.yield_at - car.distance < BRAKING_DISTANCE and not reservations.has(car.junction):
			var first := car
			for other in cars:
				# Compare distance to each lane's own stop, not to the corner:
				# an approach set further back must still get a turn.
				if other.junction == car.junction and other.yield_at - other.distance < first.yield_at - first.distance:
					first = other
			if not first.fork_approach or not _player_crossing(first):
				reservations[car.junction] = first
	for car in cars:
		var remaining := car.stop_line - car.distance
		var to_stop := car.yield_at - car.distance
		var target := car.cruise
		if to_stop < BRAKING_DISTANCE and (reservations.get(car.junction) != car or _yield_to_tram(car)):
			target = minf(target, sqrt(10.0 * maxf(0, to_stop)))
		elif car.turning and remaining < 12:
			target = minf(target, 4.0 + maxf(0, remaining) * 0.45)
		var distance_sq := car.xz().distance_squared_to(world.focus)
		car.update_detail(distance_sq)
		car.step(world, delta, target, distance_sq > COARSE_RANGE_SQ and remaining > 22.0, _step_phase)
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
					nearby.append([mid.distance_to(focus) + rng.randf_range(0, 35), lane])
					if mid.distance_to(focus) < 120 and lane[0].distance_to(lane[-1]) > 95:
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
		car.update_detail(car.xz().distance_squared_to(focus))
		cars.append(car)
		if cars.size() == LIMIT:
			break


func _clear(p: Vector2, gap := 14.0) -> bool:
	if tram and tram.xz().distance_to(p) < 12:
		return false
	for car in cars:
		if car.xz().distance_to(p) < gap:
			return false
	return true


func _route(car: Driver, lane: PackedVector2Array, offset: float) -> void:
	car.junction = lane[-1]
	var incoming := lane[-2].direction_to(lane[-1])
	var best := -INF
	var junction_exits: Array = exits[car.junction]
	var park_access := junction_exits.size() > 2 and junction_exits.any(func(link): return park_lanes.has(link))
	for candidate: PackedVector2Array in junction_exits:
		if candidate[-1] == lane[0]:
			continue
		var score := incoming.dot(candidate[0].direction_to(candidate[1])) + rng.randf_range(0, 1.55)
		# Prefer the through lanes at the park entrance. The short connector
		# cannot hold even one car between the two junction stop zones.
		if park_access and candidate[0].distance_to(candidate[-1]) < STOP_CENTER * 2 + 4.8:
			score -= 4
		if score > best:
			car.next_lane = candidate
			best = score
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
