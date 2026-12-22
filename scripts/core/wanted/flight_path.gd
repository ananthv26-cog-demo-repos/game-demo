extends RefCounted
## Test the whole flight segment against both the survey and loaded world.

const CityData := preload("res://scenes/world/city_data.gd")
const HULL := 1.5

var _area := Rect2()
var _rings: Array[PackedVector2Array] = []
var _query := PhysicsShapeQueryParameters3D.new()


func _init() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = HULL
	_query.shape = sphere
	_query.collision_mask = 1


func _load_lots(data: CityData, bounds: Rect2) -> void:
	_area = bounds.grow(24)
	_rings.clear()
	for cell in CityData._cells(_area.grow(64)):
		for lot in data.footprints_in_cell(cell):
			var ring: PackedVector2Array = lot.rings[0]
			var box := Rect2(ring[0], Vector2.ZERO)
			for point in ring:
				box = box.expand(point)
			if _area.intersects(box):
				_rings.append(ring)


func clear(world: Node3D, start: Vector3, end: Vector3) -> bool:
	var a := Vector2(start.x, start.z)
	var b := Vector2(end.x, end.z)
	var bounds := Rect2(a, Vector2.ZERO).expand(b).grow(HULL)
	if not _area.encloses(bounds):
		_load_lots(world.data, bounds)
	for ring in _rings:
		if Geometry2D.is_point_in_polygon(a, ring):
			return false
		for i in ring.size():
			var pair := Geometry2D.get_closest_points_between_segments(a, b, ring[i - 1], ring[i])
			if pair[0].distance_squared_to(pair[1]) < HULL * HULL:
				return false
	var space := world.get_world_3d().direct_space_state
	_query.transform.origin = start
	_query.motion = Vector3.ZERO
	if not space.intersect_shape(_query, 1).is_empty():
		return false
	_query.motion = end - start
	return space.cast_motion(_query)[0] >= 1.0
