extends Node3D
## Routine street sweeps, independent of dispatch, missions and wanted level.

const Unit := preload("air_unit.gd")
const CityData := preload("res://scenes/world/city_data.gd")
const CLEARANCE := Unit.TURN + 1.5
const BROADWAY := Vector2(-4321.45, 168.29)
const QUIET_RADIUS := 250.0
const LIMIT := 5
const RADIUS := 180.0
const SPACING := 95.0
const MIN_RUN := 58.0

var _last := Vector2.INF
@onready var world := get_parent()


func _physics_process(_delta: float) -> void:
	var focus: Vector2 = world.focus
	if focus.distance_squared_to(_last) < 20 * 20:
		return
	var arrival := focus.distance_to(_last) > RADIUS
	_last = focus
	for unit: Unit in get_children():
		if Geometry2D.get_closest_point_to_segment(focus, unit.a, unit.b).distance_to(focus) > RADIUS + 40:
			remove_child(unit)
			unit.queue_free()
	if get_child_count() == LIMIT:
		return
	var streets: Array[Dictionary] = []
	for road in world.roads_in(Rect2(focus, Vector2.ZERO).grow(RADIUS)):
		_collect(streets, road, focus)
	streets.sort_custom(func(left, right): return left.range_m < right.range_m)
	for street in streets:
		if get_child_count() == LIMIT:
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
	# The street survey includes narrow alleys. Check both flight lanes and the
	# hull against footprints even before the district's collision meshes load.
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
func _collect(streets: Array[Dictionary], road: PackedVector2Array, focus: Vector2) -> void:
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
		if length < MIN_RUN:
			continue
		var count := ceili(length / 200.0)
		for i in count:
			var p := a.lerp(b, float(i) / count)
			var q := a.lerp(b, float(i + 1) / count)
			var range_m := focus.distance_to((p + q) * 0.5)
			if range_m < RADIUS and minf(world.ground_height(p), world.ground_height(q)) > -2:
				streets.append({"a": p, "b": q, "range_m": range_m})
