extends RefCounted
## Route over StreetTraffic's land-checked surface lanes, not the atlas artwork.
## Keep every surveyed bend. Only the pedestrian graph ignores one-way rules.

const SIDEWALK := 13.0
const CURB := 6.5
const START := 0
const END := 1

var path := PackedVector2Array()
var destination := Vector2.INF
var driving := false
var remaining := INF
var turn_distance := INF
var turn := 0.0
var course := Vector2.ZERO
var rerouted := 0.0
var arrived := false
var final_leg := false

var _car := AStar2D.new()
var _walk := AStar2D.new()
var _ids: Dictionary[Vector2, int] = {}
var _segments: Array[PackedVector2Array] = []
var _last_search := Vector2.INF


func _init(exits: Dictionary) -> void:
	for lanes: Array in exits.values():
		for lane: PackedVector2Array in lanes:
			for i in range(1, lane.size()):
				var a := _id(lane[i - 1])
				var b := _id(lane[i])
				if a == b:
					continue
				_car.connect_points(a, b, false)
				if not _walk.are_points_connected(a, b):
					_walk.connect_points(a, b)
					_segments.append(PackedVector2Array([lane[i - 1], lane[i]]))


func _id(point: Vector2) -> int:
	if not _ids.has(point):
		var id := _ids.size() + 2
		_ids[point] = id
		_car.add_point(id, point)
		_walk.add_point(id, point)
	return _ids[point]


func _nearest(point: Vector2, best: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for edge in _segments:
		var p := Geometry2D.get_closest_point_to_segment(point, edge[0], edge[1])
		var distance := point.distance_to(p)
		if distance < best:
			best = distance
			result = [edge[0], edge[1], p]
	return result


func _plan(origin: Vector2, forward: Vector2) -> PackedVector2Array:
	var start := _nearest(origin, CURB if driving else SIDEWALK)
	var end := _nearest(destination, SIDEWALK)
	if start.is_empty() or end.is_empty():
		return []
	var graph := _car if driving else _walk
	graph.add_point(START, start[2])
	graph.add_point(END, end[2])
	var blocked := false
	# Snap to the middle of a block without forcing a trip to its far end.
	# Prefer the car's current direction, including at the first intersection.
	if (start[1] - start[0]).dot(forward) < 0:
		start = [start[1], start[0], start[2]]
	var a := _ids[start[0]]
	var b := _ids[start[1]]
	var ahead := graph.are_points_connected(a, b, false)
	if ahead:
		graph.connect_points(START, b, false)
	if graph.are_points_connected(b, a, false):
		if driving and ahead:
			graph.disconnect_points(b, a, false)
			blocked = true
		else:
			graph.connect_points(START, a, false)
	for i in 2:
		var u := _ids[end[i]]
		var v := _ids[end[1 - i]]
		if graph.are_points_connected(u, v, false):
			graph.connect_points(u, END, false)
			if (a == u and b == v or b == u and a == v) and (
					end[2] - start[2]).dot(end[1 - i] - end[i]) >= 0:
				graph.connect_points(START, END, false)
	var points := graph.get_point_path(START, END)
	if blocked:
		graph.connect_points(b, a, false)
	graph.remove_point(START)
	graph.remove_point(END)
	return points


func update(origin: Vector2, pin: Vector2, car: bool, forward: Vector2, delta: float) -> void:
	var changed := destination != pin or driving != car
	destination = pin
	driving = car
	rerouted = 0.0 if changed else maxf(0, rerouted - delta)
	turn = 0
	turn_distance = INF
	course = Vector2.ZERO
	remaining = origin.distance_to(pin)
	arrived = not car and remaining <= (4.5 if arrived and not changed else 3.0)
	final_leg = remaining <= (15.0 if car else 17.0)
	if final_leg or not pin.is_finite():
		path.clear()
		_last_search = Vector2.INF
		if final_leg and not car and not arrived:
			course = origin.direction_to(pin)
		return
	if changed or (path.is_empty() and origin.distance_to(_last_search) > 2.0) or (
			not path.is_empty() and not _advance(origin)):
		if not changed and _last_search.is_finite():
			rerouted = 3.0
		_last_search = origin
		path = _plan(origin, forward)
		if not path.is_empty():
			_advance(origin)
	if path.is_empty():
		remaining = INF
		return
	remaining = 0.0
	for i in range(1, path.size()):
		var direction := path[i - 1].direction_to(path[i])
		if i == 1:
			course = direction
		remaining += path[i - 1].distance_to(path[i])
		if turn == 0 and i + 1 < path.size():
			var angle := direction.angle_to(path[i].direction_to(path[i + 1]))
			# Split carriageways jog around islands. Keep the polyline but
			# don't announce every short deflection as a side street.
			if absf(angle) > deg_to_rad(42) and _is_turn(i):
				turn = angle
				turn_distance = remaining
	if not car:
		remaining += path[-1].distance_to(pin)
		if course.is_zero_approx():
			course = origin.direction_to(pin)
			remaining = origin.distance_to(pin)


func _is_turn(i: int) -> bool:
	var before := i - 1
	var after := i + 1
	while before > 0 and path[before].distance_to(path[i]) < 22:
		before -= 1
	while after < path.size() - 1 and path[after].distance_to(path[i]) < 22:
		after += 1
	var incoming := path[before].direction_to(path[i])
	return absf(incoming.angle_to(path[i].direction_to(path[after]))) > deg_to_rad(35)


## Trim only the local prefix so passing a parallel street never skips a block.
func _advance(origin: Vector2) -> bool:
	var best := CURB if driving else SIDEWALK
	var first := -1
	var closest := Vector2.ZERO
	var distance := 0.0
	for i in range(1, path.size()):
		var p := Geometry2D.get_closest_point_to_segment(origin, path[i - 1], path[i])
		if origin.distance_to(p) < best:
			best = origin.distance_to(p)
			first = i - 1
			closest = p
		distance += path[i - 1].distance_to(path[i])
		if distance > 40.0:
			break
	if first < 0:
		return false
	if first > 0:
		path = path.slice(first)
	path[0] = closest
	while path.size() > 2 and path[0].distance_to(path[1]) < 0.1:
		path.remove_at(0)
	return true
