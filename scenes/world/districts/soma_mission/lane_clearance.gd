extends RefCounted
## Only drivable traffic edges, not every survey line (paths, rail, ramps).
const CELL := 64.0
const SETBACK := 8.1 # Includes 2 m beyond even the 6.05 m arterial curb.
const OFFSET := 1.85
const LANE := 1.25 # Coupe half-width and probe margin.
const BEND := 4.0 # Front corners sweep wider as the heading changes.
# Keep the walk continuous between the affected lots on these parking streets.
const WALKS := [
	[Vector2(-2345.77, 2740.09), Vector2(-2361.5, 2548.9)],
	[Vector2(-1964.37, 2455.8), Vector2(-1936.51, 2415.92)],
]
static var _cells := _index()


static func _index() -> Dictionary:
	var file := FileAccess.open("res://assets/city/traffic.sfdata", FileAccess.READ)
	var size := file.get_32()
	var bytes := file.get_buffer(file.get_length() - 4).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	var network: Array = JSON.parse_string(bytes.get_string_from_utf8())
	var cells := {}
	for lane: Array in network[0]:
		for i in range(1, lane.size()):
			var a := Vector2(lane[i-1][0], lane[i-1][1])
			var b := Vector2(lane[i][0], lane[i][1])
			if a == b:
				continue
			var width := BEND if lane.size() > 2 else LANE
			if [a,b] in WALKS or [b,a] in WALKS:
				width = SETBACK
			var road := [a, b, width]
			for cell in _keys(Rect2(a, b-a).abs().grow(SETBACK)):
				if not cells.has(cell):
					cells[cell] = []
				cells[cell].append(road)
	return cells


static func _keys(bounds: Rect2) -> Array[Vector2i]:
	var keys: Array[Vector2i] = []
	for x in range(floori(bounds.position.x/CELL), floori(bounds.end.x/CELL)+1):
		for y in range(floori(bounds.position.y/CELL), floori(bounds.end.y/CELL)+1):
			keys.append(Vector2i(x,y))
	return keys


static func fit(plan: PackedVector2Array, bounds: Rect2, setbacks: Dictionary) -> Array[PackedVector2Array]:
	var plans: Array[PackedVector2Array] = [plan]
	var minimum := 0.0
	var seen := {}
	for key in _keys(bounds):
		for road: Array in _cells.get(key, []):
			var a: Vector2 = road[0]
			var b: Vector2 = road[1]
			if not Rect2(a, b-a).abs().grow(SETBACK).intersects(bounds) or seen.has(road):
				continue
			seen[road] = true
			for i in range(plans.size()-1, -1, -1):
				if _blocked(plans[i], a, b, road[2]):
					if minimum == 0:
						minimum = _area(plan) * 0.25
					var parts := _inset(plans[i], a, b, minimum)
					plans.remove_at(i)
					plans.append_array(parts)
	if minimum > 0:
		for part in plans:
			if _area(part) <= minimum + 0.05:
				setbacks[part] = Geometry2D.convex_hull(plan + part)
	return plans


# Reserve the space between a compressed frontage and its original street edge.
# Cutting only the new footprint could leave a hole in a larger building behind it.
static func separate(plan: PackedVector2Array, setbacks: Dictionary) -> PackedVector2Array:
	if setbacks.is_empty() or setbacks.has(plan):
		return plan
	for front: PackedVector2Array in setbacks:
		var overlap := 0.0
		for piece in Geometry2D.intersect_polygons(plan, front):
			overlap += _area(piece)
		if overlap < 0.1:
			continue
		var pieces := Geometry2D.clip_polygons(plan, setbacks[front])
		if pieces.size() == 1 and _area(pieces[0]) >= _area(plan) * 0.5 \
				and not Geometry2D.triangulate_polygon(pieces[0]).is_empty():
			plan = pieces[0]
	return plan


static func _blocked(plan: PackedVector2Array, a: Vector2, b: Vector2, width: float) -> bool:
	# Keep the unused side of a one-way street intact. At bends the nose
	# can cross the centerline, so test both sides of the full envelope.
	if width == LANE:
		var offset := -a.direction_to(b).orthogonal() * OFFSET
		a += offset
		b += offset
	for i in plan.size():
		var pair := Geometry2D.get_closest_points_between_segments(a, b, plan[i-1], plan[i])
		if pair[0].distance_to(pair[1]) < width - 0.001:
			return true
	return false


static func _area(plan: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(2, plan.size()):
		area += (plan[i-1] - plan[0]).cross(plan[i] - plan[0])
	return absf(area) * 0.5


static func _inset(plan: PackedVector2Array, a: Vector2, b: Vector2, minimum: float) -> Array[PackedVector2Array]:
	var corridor := Geometry2D.offset_polyline(PackedVector2Array([a,b]), SETBACK,
			Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
	var pieces: Array[PackedVector2Array] = []
	var retained := 0.0
	for piece in Geometry2D.clip_polygons(plan, corridor[0]):
		var area := _area(piece)
		if area >= 5.0 and not Geometry2D.triangulate_polygon(piece).is_empty():
			pieces.append(piece)
			retained += area
	if retained >= minimum and not pieces.is_empty():
		return pieces
	# Don't leave a sliver or erase a shallow lot. Compress it towards the
	# rear, budgeting across all edges of a bend rather than per edge.
	var normal := a.direction_to(b).orthogonal()
	var front := INF
	var rear := -INF
	for p in plan:
		var distance := (p-a).dot(normal)
		front = minf(front, distance)
		rear = maxf(rear, distance)
	if -front > rear:
		normal = -normal
		var old_front := front
		front = -rear
		rear = -old_front
	var shift := SETBACK - front
	var compression := minf(shift / (rear - front), maxf(0, 1.0 - minimum / _area(plan)))
	plan = plan.duplicate()
	for i in plan.size():
		var depth := (plan[i]-a).dot(normal) - front
		plan[i] += normal * (shift - compression * depth)
	return [plan]
