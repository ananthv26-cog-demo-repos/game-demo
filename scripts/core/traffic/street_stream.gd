extends Node3D

const World := preload("res://scenes/world/sf_world.gd")
const Driver := preload("res://scripts/core/traffic/street_driver.gd")
const LIMIT := 40
const CELL := 128.0
const CORNER := 7.0
# Allow for curved approaches: path distance overstates bumper clearance.
const STOP_CENTER := 14.3 # 11.18 m outer edge + 2.4 m front overhang + bend allowance.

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
var park_lanes: Dictionary[PackedVector2Array, bool] = {}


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
	refresh -= delta
	if refresh <= 0.0 or world.focus.distance_to(last_focus) > 40.0:
		_stream(world.focus)
		refresh = 0.45
	# Resolve contenders before moving anyone. A follower must never own a
	# crossing while the car ahead waits for that same crossing.
	for car in cars:
		if car.stop_line - car.distance < 18 and not reservations.has(car.junction):
			var first := car
			for other in cars:
				if other.junction == car.junction and other.stop_line - other.distance < first.stop_line - first.distance:
					first = other
			reservations[car.junction] = first
	for car in cars:
		var remaining := car.stop_line - car.distance
		var target := car.cruise
		if remaining < 18 and (reservations.get(car.junction) != car or _yield_to_tram(car)):
			target = minf(target, sqrt(10.0 * maxf(0, remaining - (STOP_CENTER - CORNER))))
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
		var park := park_lanes.has(lane)
		if length < 44 and not (park and arrival and length >= 36):
			continue
		var offset := rng.randf_range(12, length - 32) if length >= 44 else length / 2 - CORNER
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
	car.path.add_point(end, -outgoing * handle)
