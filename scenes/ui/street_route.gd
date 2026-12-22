extends RefCounted
## Route over StreetTraffic's land-checked surface lanes, not the atlas artwork.
## Keep every surveyed bend. Only the pedestrian graph ignores one-way rules.

const SIDEWALK := 13.0
const CURB := 6.5
const DIVIDED_WIDTH := 26.0
const CityData := preload("res://scenes/world/city_data.gd")
const Dynamics := preload("res://scenes/vehicles/ev_dynamics.gd")
const TURN_RADIUS := (Dynamics.REAR - Dynamics.FRONT) / tan(0.55)
# The marked curb is red for the first 16 m (ground.gdshader). Leave
# room for the full EV and a few metres of stopping error either way.
const STOP_MARGIN := 19.0
const STOP_WINDOW := 5.5
# The two atlas storefronts share 16th's marked parking lanes.
const PARKING_OFFSET := 4.65
const PARKING_INNER := 3.36
const ROAD_HALF_WIDTH := 6.05
const START := 0
const END := 1

enum Curb { NONE, PULL_OVER, EASE_LEFT, ALIGN, BRAKE, EXIT, OCCUPIED }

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
var keep_right := false
var curb := Curb.NONE

var _car := AStar2D.new()
var _walk := AStar2D.new()
var _ids: Dictionary[Vector2, int] = {}
var _segments: Array[PackedVector2Array] = []
var _opposite: Dictionary[Vector2, PackedVector2Array] = {}
var _city: CityData
var _bends: Dictionary[Vector2, PackedVector2Array] = {}
var _turns: Dictionary[Vector2, float] = {}
var _last_search := Vector2.INF
var _end := PackedVector2Array()


func _init(exits: Dictionary, city: CityData) -> void:
	_city = city
	for lanes: Array in exits.values():
		for lane: PackedVector2Array in lanes:
			# Only an internal lane bend forces the car through the corner.
			# A junction may also have a straight-through movement.
			for i in range(1, lane.size() - 1):
				var incoming := lane[i - 1].direction_to(lane[i])
				var outgoing := lane[i].direction_to(lane[i + 1])
				if not exits.has(lane[i]) and incoming.dot(outgoing) < 0.5:
					_bends[lane[i]] = PackedVector2Array([lane[i - 1], lane[i + 1]])
			# Only pair lanes sharing both junctions. Nearby parallel streets
			# and standalone one-ways must still detect wrong-way travel.
			for reverse: PackedVector2Array in exits.get(lane[-1], []):
				if reverse[-1] == lane[0] and reverse[1] != lane[-2]:
					for j in range(1, lane.size() - 1):
						_opposite[lane[j]] = reverse
					break
			for i in range(1, lane.size()):
				var a := _id(lane[i - 1])
				var b := _id(lane[i])
				if a == b:
					continue
				_car.connect_points(a, b, false)
				if not _walk.are_points_connected(a, b):
					_walk.connect_points(a, b)
					_segments.append(PackedVector2Array([lane[i - 1], lane[i]]))
	# Traffic omits short links to fit NPC turn radii. Pedestrians can
	# still cross those surveyed gaps between two known surface streets.
	for road in city.roads_in(CityData.FRAME):
		if road.size() != 2 or not _ids.has(road[0]) or not _ids.has(road[1]):
			continue
		var a := _ids[road[0]]
		var b := _ids[road[1]]
		var length := road[0].distance_to(road[1])
		if length > 23 or a == b or _walk.are_points_connected(a, b):
			continue
		var dry := true
		for step in range(0, ceili(length), 2):
			if city.height_at(road[0].move_toward(road[1], step)) <= -2:
				dry = false
				break
		if dry:
			_walk.connect_points(a, b)


func _id(point: Vector2) -> int:
	if not _ids.has(point):
		var id := _ids.size() + 2
		_ids[point] = id
		_car.add_point(id, point)
		_walk.add_point(id, point)
	return _ids[point]


func _nearest(point: Vector2, best: float, heading := Vector2.ZERO) -> PackedVector2Array:
	var result := PackedVector2Array()
	for edge in _segments:
		var p := Geometry2D.get_closest_point_to_segment(point, edge[0], edge[1])
		var distance := point.distance_to(p)
		if not heading.is_zero_approx() and distance < best:
			# Do not snap to crossing traffic while entering an intersection.
			var alignment := absf(heading.dot(edge[0].direction_to(edge[1])))
			distance += (1.0 - alignment) * 9.0
		if distance < best:
			best = distance
			result = [edge[0], edge[1], p]
	return result


func _driving_start(origin: Vector2, forward: Vector2) -> PackedVector2Array:
	var edge := _nearest(origin, 9.0, forward)
	if edge.is_empty():
		return edge
	var from := 0 if (edge[1] - edge[0]).dot(forward) >= 0 else 1
	if _car.are_points_connected(_ids[edge[from]], _ids[edge[1 - from]], false):
		return edge
	var other: PackedVector2Array = _opposite.get(edge[0], _opposite.get(edge[1], PackedVector2Array()))
	if other.is_empty() or other[0].direction_to(other[-1]).dot(forward) < 0.75:
		return edge
	var best := DIVIDED_WIDTH
	for i in range(1, other.size()):
		var p := Geometry2D.get_closest_point_to_segment(origin, other[i - 1], other[i])
		if origin.distance_to(p) < best and other[i - 1].direction_to(other[i]).dot(forward) > 0.5:
			best = origin.distance_to(p)
			edge = [other[i - 1], other[i], p]
	return edge


func _turn_fits(p: Vector2, incoming: Vector2, outgoing: Vector2, walls: Array[PackedVector2Array]) -> bool:
	var angle := incoming.angle_to(outgoing)
	var radius := incoming.orthogonal() * signf(angle) * TURN_RADIUS
	# Sweep the full chassis about the rear axle, on the street center
	# and the right-hand lane used by StreetTraffic.
	for offset: float in [0.0, 1.85]:
		var setback := (TURN_RADIUS + signf(angle) * offset) * tan(absf(angle) / 2)
		var center := p - incoming * setback - incoming.orthogonal() * offset - radius
		var clear := true
		for step in 9:
			var at := angle * step / 8.0
			var axis := incoming.rotated(at)
			var side := axis.orthogonal() * 1.07
			var body := center + radius.rotated(at) + axis * (Dynamics.REAR + 0.21)
			var nose := body + axis * 2.42
			var tail := body - axis * 2.42
			var box := PackedVector2Array([nose + side, nose - side, tail - side, tail + side])
			for wall in walls:
				if not Geometry2D.intersect_polygons(box, wall).is_empty():
					clear = false
					break
			if not clear:
				break
		if clear:
			return true
	return false


func _blocked_bend(points: PackedVector2Array) -> bool:
	# Check only bends the route uses. Footprints live in compressed city
	# tiles indexed by centroid, so include buildings across tile boundaries.
	for p in points:
		if not _bends.has(p):
			continue
		var neighbors := _bends[p]
		_bends.erase(p)
		var walls: Array[PackedVector2Array] = []
		for cell in CityData._cells(Rect2(p, Vector2.ZERO).grow(64)):
			for lot in _city.footprints_in_cell(cell):
				if CityData.distance_to(p, lot.rings[0]) < 15:
					walls.append(lot.rings[0])
		var changed := false
		for i in 2:
			var a := neighbors[i]
			var b := neighbors[1 - i]
			if _car.are_points_connected(_ids[a], _ids[p], false) and not _turn_fits(
					p, a.direction_to(p), p.direction_to(b), walls):
				_car.disconnect_points(_ids[a], _ids[p], false)
				changed = true
		if changed:
			return true
	return false


func _plan(origin: Vector2, forward: Vector2) -> PackedVector2Array:
	var start := _driving_start(origin, forward) if driving else _nearest(origin, SIDEWALK)
	var end := _end
	if start.is_empty() or end.is_empty():
		return []
	var points := _path_between(start, end, forward)
	while driving and _blocked_bend(points):
		points = _path_between(start, end, forward)
	return points


func _path_between(start: PackedVector2Array, end: PackedVector2Array, forward: Vector2) -> PackedVector2Array:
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


func _destination_edge() -> PackedVector2Array:
	var edge := _nearest(destination, SIDEWALK)
	if driving and not edge.is_empty():
		var inset := STOP_MARGIN + STOP_WINDOW
		if edge[0].distance_to(edge[1]) < 2 * inset:
			return []
		edge[2] = Geometry2D.get_closest_point_to_segment(destination,
				edge[0].move_toward(edge[1], inset), edge[1].move_toward(edge[0], inset))
	return edge


func _approach_curb(origin: Vector2, forward: Vector2, speed: float, occupied: Callable) -> void:
	var axis := _end[0].direction_to(_end[1])
	if axis.dot(forward) < 0:
		axis = -axis
	var along := axis.dot(_end[2] - origin)
	var across := axis.cross(origin - _end[2])
	if occupied.is_valid() and along >= -STOP_WINDOW and along < 30 and absf(across) < ROAD_HALF_WIDTH \
			and axis.dot(forward) > 0.7:
		var lateral := Vector2(-axis.y, axis.x) * PARKING_OFFSET
		if occupied.call(_end[2] + lateral, axis):
			# Try the next bay, or the one just before it when approaching
			# a red corner. Never send the driver back to a missed space.
			var available := false
			for step in [8.0, -8.0]:
				var candidate := _end[2] + axis * float(step)
				var inset := STOP_MARGIN + STOP_WINDOW
				if axis.dot(candidate - origin) < 0 or candidate.distance_to(_end[0]) < inset \
						or candidate.distance_to(_end[1]) < inset or occupied.call(candidate + lateral, axis):
					continue
				_end[2] = candidate
				along = axis.dot(candidate - origin)
				path.clear()
				_last_search = Vector2.INF
				available = true
				break
			if not available:
				curb = Curb.OCCUPIED
				remaining = maxf(along, 0)
				return
	if along < -STOP_WINDOW or along > 12 or absf(across) > ROAD_HALF_WIDTH or axis.dot(forward) < 0.7:
		return
	# Project the EV's box onto the road normal. A nose over the curb
	# isn't a parking space, even if the vehicle centre is on asphalt.
	var half_width := 1.07 * axis.dot(forward) + 2.63 * absf(axis.cross(forward))
	var over_curb := across + half_width > ROAD_HALF_WIDTH
	var in_traffic := across - half_width < PARKING_INNER
	if over_curb and in_traffic:
		curb = Curb.ALIGN
	elif across < PARKING_INNER + 1.07:
		curb = Curb.PULL_OVER
	elif across > ROAD_HALF_WIDTH - 1.07:
		curb = Curb.EASE_LEFT
	elif over_curb or in_traffic:
		curb = Curb.ALIGN
	elif along <= STOP_WINDOW:
		curb = Curb.EXIT if speed < 0.75 else Curb.BRAKE
	else:
		return
	remaining = Vector2(maxf(0, along), PARKING_OFFSET - across).length()
	final_leg = curb == Curb.EXIT


func update(origin: Vector2, pin: Vector2, car: bool, forward: Vector2, delta: float, speed := 0.0,
		occupied := Callable()) -> void:
	var changed := destination != pin or driving != car
	destination = pin
	driving = car
	rerouted = 0.0 if changed else maxf(0, rerouted - delta)
	turn = 0
	turn_distance = INF
	course = Vector2.ZERO
	remaining = origin.distance_to(pin)
	arrived = not car and remaining <= (4.5 if arrived and not changed else 3.0)
	final_leg = not car and remaining <= 17.0
	curb = Curb.NONE
	keep_right = false
	if changed:
		_end = _destination_edge() if pin.is_finite() else PackedVector2Array()
	if car and not _end.is_empty():
		_approach_curb(origin, forward, speed, occupied)
	if final_leg or curb != Curb.NONE or not pin.is_finite():
		path.clear()
		_last_search = Vector2.INF
		if final_leg and not car and not arrived:
			course = origin.direction_to(pin)
		return
	if changed or (path.is_empty() and origin.distance_to(_last_search) > 2.0) or (
			not path.is_empty() and not _advance(origin, forward)):
		if not changed and _last_search.is_finite():
			rerouted = 3.0
		_last_search = origin
		path = _plan(origin, forward)
		_find_turns()
		if not path.is_empty():
			_advance(origin, forward)
	if path.is_empty():
		remaining = INF
		return
	remaining = 0.0
	for i in range(1, path.size()):
		if turn == 0 and remaining < 28:
			course = path[0].direction_to(path[i - 1].move_toward(path[i], 28 - remaining))
		remaining += path[i - 1].distance_to(path[i])
		if turn == 0 and _turns.has(path[i]):
			turn = _turns[path[i]]
			turn_distance = remaining
	if not car:
		remaining += path[-1].distance_to(pin)
		if course.is_zero_approx():
			course = origin.direction_to(pin)
			remaining = origin.distance_to(pin)


func _find_turns() -> void:
	# Classify once, before trimming the approach. Across a split junction
	# compare the streets entering and leaving it, not the island's zigzag.
	_turns.clear()
	var through := 0
	for i in range(1, path.size() - 1):
		var incoming := path[i - 1].direction_to(path[i])
		var outgoing := path[i].direction_to(path[i + 1])
		if i <= through:
			continue
		# A pair of short links around an island rejoins our line.
		# A short cross street to a parallel road does not.
		if i + 3 < path.size():
			var first := path[i + 1] - path[i]
			var second := path[i + 2] - path[i + 1]
			var leaving := path[i + 2].direction_to(path[i + 3])
			if first.length() < 30 and second.length() < 30 and incoming.dot(first) > 0 \
					and incoming.dot(second) > 0 and absf(incoming.cross(first + second)) < CURB \
					and absf(incoming.angle_to(leaving)) < deg_to_rad(35):
				through = i + 2
				continue
		var angle := incoming.angle_to(outgoing)
		if absf(angle) > deg_to_rad(42):
			_turns[path[i]] = angle


## Trim only the local prefix so passing a parallel street never skips a block.
func _advance(origin: Vector2, forward: Vector2) -> bool:
	var best := DIVIDED_WIDTH
	var first := -1
	var closest := Vector2.ZERO
	var distance := 0.0
	for i in range(1, path.size()):
		var p := Geometry2D.get_closest_point_to_segment(origin, path[i - 1], path[i])
		var offset := origin.distance_to(p)
		var axis := path[i - 1].direction_to(path[i])
		# Allow lateral drift through wide junctions, but still reroute
		# past the far curb of a missed turn.
		var alongside := axis.dot(forward) > 0.5 and axis.dot(origin - path[i]) < CURB
		var entering := axis.dot(origin - path[i - 1]) < 0 and absf(axis.cross(origin - p)) < CURB
		var divided := driving and alongside and _opposite.has(path[i])
		if offset < best and (offset < SIDEWALK or divided) and (not driving or offset < CURB or alongside or entering):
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
	if driving and _opposite.has(path[1]):
		var tangent := path[0].direction_to(path[1])
		keep_right = tangent.dot(forward) > 0.75 and tangent.cross(origin - closest) < -CURB
	return true
