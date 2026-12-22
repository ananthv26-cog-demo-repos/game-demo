extends Node3D
## One local fleet for routine street sweeps and police dispatch.

const Unit := preload("air_unit.gd")
const CityData := preload("res://scenes/world/city_data.gd")
const CLEARANCE := Unit.TURN + Unit.FlightPath.HULL
const BROADWAY := Vector2(-4321.45, 168.29)
const QUIET_RADIUS := 250.0
const LIMIT := 5
const RADIUS := 180.0
const SPACING := 95.0
const MIN_RUN := 58.0

var _last := Vector2.INF
var responders: Array[Unit] = []
@onready var world := get_parent()


func witnessed(at: Vector3) -> bool:
	for unit: Unit in get_children():
		if unit.sees(at):
			return true
	return false


func dispatch(at: Vector3, count: int) -> void:
	for unit in responders.duplicate():
		if unit.global_position.distance_to(at) > 60.0:
			unit.recall()
			responders.erase(unit)
	while responders.size() < count:
		var nearest: Unit
		var best := INF
		for unit: Unit in get_children():
			if unit in responders:
				continue
			var distance := unit.global_position.distance_to(at)
			if distance > 45.0:
				continue
			var sees := unit.sees(at)
			if not sees and not unit.can_reach(at):
				continue
			var score := distance if sees else distance + 45.0
			if score < best:
				nearest = unit
				best = score
		if not nearest:
			nearest = _backup(at)
		if not nearest:
			break
		responders.append(nearest)
	for i in responders.size():
		responders[i].pursue(at, i)


func recall() -> void:
	for unit in responders:
		unit.recall()
	responders.clear()


func _backup(at: Vector3) -> Unit:
	var focus := Vector2(at.x, at.z)
	var streets: Array[Dictionary] = []
	for road in world.roads_in(Rect2(focus, Vector2.ZERO).grow(45)):
		# A local response loop only needs room for the two turns and a straight.
		_collect(streets, road, focus, Unit.TURN * 4)
	for street in streets:
		var near := Geometry2D.get_closest_point_to_segment(focus, street.a, street.b)
		street.range_m = near.distance_to(focus)
	streets.sort_custom(func(left, right): return left.range_m < right.range_m)
	for street in streets:
		if street.range_m > 40:
			break
		if not _clear_corridor(street.a, street.b):
			continue
		var unit := Unit.new()
		unit.setup(world, street.a, street.b, focus, false)
		# Separate flight levels when multiple units share a corridor.
		unit.cruise_height = 13.0 + responders.size() * 3.5
		if not unit.enter_from(at, get_viewport().get_camera_3d(), responders.size()):
			unit.free()
			continue
		add_child(unit)
		unit.reset_physics_interpolation()
		# Dispatch may enter the enclave, but routine patrols must stay out.
		unit.depart = not _outside_quiet_zone(unit.a, unit.b)
		return unit
	return null


func _physics_process(_delta: float) -> void:
	var focus: Vector2 = world.focus
	if focus.distance_squared_to(_last) < 20 * 20:
		return
	var arrival := focus.distance_to(_last) > RADIUS
	_last = focus
	for unit: Unit in get_children():
		if unit in responders or unit.returning:
			continue
		if Geometry2D.get_closest_point_to_segment(focus, unit.a, unit.b).distance_to(focus) > RADIUS + 40:
			remove_child(unit)
			unit.queue_free()
	if get_child_count() >= LIMIT:
		return
	var streets: Array[Dictionary] = []
	for road in world.roads_in(Rect2(focus, Vector2.ZERO).grow(RADIUS)):
		_collect(streets, road, focus)
	streets.sort_custom(func(left, right): return left.range_m < right.range_m)
	for street in streets:
		if get_child_count() >= LIMIT:
			break
		if not _clear(street.a, street.b):
			continue
		var unit := Unit.new()
		unit.setup(world, street.a, street.b, focus, arrival)
		add_child(unit)


func _outside_quiet_zone(a: Vector2, b: Vector2) -> bool:
	# The turn, both flight lanes and the hull fit inside this padded segment.
	var nearest := Geometry2D.get_closest_point_to_segment(BROADWAY, a, b)
	return nearest.distance_to(BROADWAY) >= QUIET_RADIUS + CLEARANCE


func _clear(a: Vector2, b: Vector2) -> bool:
	if not _outside_quiet_zone(a, b):
		return false
	for unit: Unit in get_children():
		var pair := Geometry2D.get_closest_points_between_segments(a, b, unit.a, unit.b)
		if pair[0].distance_to(pair[1]) < SPACING:
			return false
	return _clear_corridor(a, b)


func _clear_corridor(a: Vector2, b: Vector2) -> bool:
	# The street survey includes narrow alleys. Check both flight lanes and the
	# hull against footprints even before the district's collision meshes load.
	var nose := a.direction_to(b) * Unit.FlightPath.HULL
	a -= nose
	b += nose
	var bounds := Rect2(a, Vector2.ZERO).expand(b).grow(CLEARANCE)
	var side := a.direction_to(b).orthogonal() * CLEARANCE
	var corridor := PackedVector2Array([a + side, b + side, b - side, a - side])
	# Lots are indexed by centroid, which can lie across a cell boundary.
	for cell in CityData._cells(bounds.grow(64.0)):
		for lot in world.data.footprints_in_cell(cell):
			var ring: PackedVector2Array = lot.rings[0]
			var box := Rect2(ring[0], Vector2.ZERO)
			for point in ring:
				box = box.expand(point)
			if bounds.intersects(box) and not Geometry2D.intersect_polygons(corridor, ring).is_empty():
				return false
	return true


# Join short survey edges on straight stretches, but never cut across a bend.
func _collect(streets: Array[Dictionary], road: PackedVector2Array, focus: Vector2,
		minimum := MIN_RUN) -> void:
	var start := 0
	while start + 1 < road.size():
		var a := road[start]
		var end := start + 1
		var direction := a.direction_to(road[end])
		while end + 1 < road.size() and a.distance_to(road[end]) < MIN_RUN:
			var offset := road[end + 1] - a
			if absf(direction.cross(offset)) > 1.0 or direction.dot(offset) < a.distance_to(road[end]):
				break
			end += 1
		start = end
		var b := road[end]
		var length := a.distance_to(b)
		if length < minimum:
			continue
		var count := ceili(length / 200.0)
		for i in count:
			var p := a.lerp(b, float(i) / count)
			var q := a.lerp(b, float(i + 1) / count)
			var range_m := focus.distance_to((p + q) * 0.5)
			if range_m < RADIUS and minf(world.ground_height(p), world.ground_height(q)) > -2:
				streets.append({"a": p, "b": q, "range_m": range_m})
