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
var cars: Array[Driver] = []
var track := Curve2D.new()
var tram: Driver
var rng := RandomNumberGenerator.new()
var refresh := 0.0
var last_focus := Vector2.INF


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
		if not exits.has(lane[0]):
			exits[lane[0]] = []
		exits[lane[0]].append(lane)
		var cell := Vector2i((lane[0].lerp(lane[-1], 0.5) / CELL).floor())
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(lane)
	for p in network[1]:
		track.add_point(Vector2(p[0], p[1]))


func _physics_process(delta: float) -> void:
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
				if other.junction == car.junction and other.stop_line - other.distance < first.stop_line - first.distance:
					first = other
			reservations[car.junction] = first
	for car in cars:
		var remaining := car.stop_line - car.distance
		var to_stop := car.yield_at - car.distance
		var target := car.cruise
		if to_stop < BRAKING_DISTANCE and (reservations.get(car.junction) != car or _yield_to_tram(car)):
			target = minf(target, sqrt(10.0 * maxf(0, to_stop)))
		elif car.turning and remaining < 12:
			target = minf(target, 4.0 + maxf(0, remaining) * 0.45)
		car.advance(world, delta, target)
		if car.distance >= car.path.get_baked_length():
			_release(car)
			_route(car, car.next_lane, car.distance - car.path.get_baked_length())
	if tram:
		tram.shuttle(world, delta)


func _yield_to_tram(car: Driver) -> bool:
	if not tram or car.stop_line - car.distance < 2:
		return false
	var to_crossing := car.junction - tram.xz()
	var forward := -Vector2(tram.basis.z.x, tram.basis.z.z)
	return (absf(to_crossing.cross(forward)) < 4
			and to_crossing.dot(forward) > -7 and to_crossing.dot(forward) < 18)


func _release(car: Driver) -> void:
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
		if length < 44:
			continue
		var offset := rng.randf_range(12, length - 32)
		var p := lane[0].lerp(lane[-1], (offset + CORNER) / length)
		var radius := p.distance_to(focus)
		if radius < (16 if arrival else 138) or radius > 220:
			continue
		if not arrival and (lane[-1] - lane[0]).dot(focus - p) < 0:
			continue
		var car := Driver.new()
		_route(car, lane, offset)
		p = car.path.sample_baked(offset)
		radius = p.distance_to(focus)
		if radius < (16 if arrival else 138) or radius > 220 or not _clear(p):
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


func _clear(p: Vector2) -> bool:
	if tram and tram.xz().distance_to(p) < 12:
		return false
	for car in cars:
		if car.xz().distance_to(p) < 14:
			return false
	return true


func _route(car: Driver, lane: PackedVector2Array, offset: float) -> void:
	car.junction = lane[-1]
	var incoming := lane[-2].direction_to(lane[-1])
	var best := -INF
	for candidate: PackedVector2Array in exits[car.junction]:
		if candidate[-1] == lane[0]:
			continue
		var score := incoming.dot(candidate[0].direction_to(candidate[1])) + rng.randf_range(0, 1.55)
		if score > best:
			car.next_lane = candidate
			best = score
	var outgoing := car.next_lane[0].direction_to(car.next_lane[1])
	car.turning = incoming.dot(outgoing) < 0.8
	car.distance = offset
	car.path = Curve2D.new()
	car.path.bake_interval = 0.5
	var heading := lane[0].direction_to(lane[1])
	car.path.add_point(lane[0] + heading * CORNER - heading.orthogonal() * 1.85)
	for i in range(1, lane.size() - 1):
		if lane[i].distance_to(lane[0]) > CORNER and lane[i].distance_to(lane[-1]) > CORNER:
			var tangent := lane[i - 1].direction_to(lane[i + 1])
			car.path.add_point(lane[i] - tangent.orthogonal() * 1.85)
	var start := car.junction - incoming * CORNER - incoming.orthogonal() * 1.85
	var end := car.junction + outgoing * CORNER - outgoing.orthogonal() * 1.85
	var handle := start.distance_to(end) * 0.38
	car.path.add_point(start, Vector2.ZERO, incoming * handle)
	car.stop_line = car.path.get_baked_length()
	car.yield_at = _yield_offset(car, incoming, lane[0])
	car.path.add_point(end, -outgoing * handle)


func _yield_offset(car: Driver, incoming: Vector2, origin: Vector2) -> float:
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
	var offset := car.stop_line - (STOP_CENTER - CORNER)
	while offset > 0:
		var delta := car.junction - car.path.sample_baked(offset)
		var outside := absf(delta.cross(incoming)) > STOP_HALF_WIDTH + CAR_RADIUS
		var clearance := delta.length() if outside else delta.dot(incoming)
		if shaped:
			clearance = minf(clearance, delta.dot(chord))
		if clearance >= STOP_CENTER - 0.002: # Allow millimeter rounding on straight roads.
			return offset
		offset -= car.path.bake_interval
	return 0.0
