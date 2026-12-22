extends RefCounted

const Tile := preload("res://scenes/world/street_face_tile.gd")
const Faces := preload("res://scenes/world/street_faces.gd")
const Streets := preload("streets.gd")
# Lane offset 1.85 m + half coupe 1.025 m + pedestrian space.
const SETBACK := 4.65
const COIT := Vector2(-981, -875)
# Union runs east from the diagonal Columbus crossing. Leave room for the
# back corner of the office as well as the sidewalk along Columbus.
const SQUARE := Vector2(-1365.14, -638.78) + Streets.EAST * 46.5
const FRONTAGE := Rect2(-15, 8, 48, 18) # East and south from SQUARE.
# Packed because Godot 4.4 returns elements of a constant Array through one shared slot,
# which races when a worker and another thread read it at once.
const PAINTS: PackedStringArray = ["ffe0ad", "ef8374", "74c5c1", "a3c6dd", "f1b565", "9db389", "be9cb7", "f0e4d4"]
enum Style { CLAPBOARD, ITALIANATE, LODGING, DECO, SOLAR, BAY, SHOPHOUSE }
# Survey parcels replaced by the Fog Court shop, bridge piers and terraced roof.
const FOG_COURT: PackedStringArray = [
	"201006.0025902", "201006.0143466", "201006.0045687", "201006.0027966",
	"201006.0027691", "201006.0144262", "201006.0166843"
]
const PITCH: PackedFloat64Array = [2.22, 1.78, 2.17, 3.52, 4.37, 2.4, 2.4]
# About 1.5 ms each for Jolt to index on the main thread.
const COLLISION_VERTICES := 1500 * 3
var finish := Faces.material()
var frontages: Array[Faces.Lot] = []
var material := ShaderMaterial.new()
var street: Streets
var lanes: Array = []
var _corridors: Dictionary[Vector2i, Array] = {}


func _init(roads: Streets) -> void:
	street = roads
	material.shader = preload("blocks.gdshader")
	material.set_shader_parameter("paint", preload("res://assets/textures/concrete/diff.jpg"))
	material.set_shader_parameter("bump", preload("res://assets/textures/concrete/nor_gl.png"))
	material.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	material.set_shader_parameter("brick", preload("res://assets/textures/factory_brick/diff.jpg"))
	material.set_shader_parameter("brick_normal", preload("res://assets/textures/factory_brick/nor_gl.jpg"))
	material.set_shader_parameter("brick_arm", preload("res://assets/textures/factory_brick/arm.jpg"))
	material.set_shader_parameter("rooms", preload("res://assets/textures/interiors/rooms.jpg"))
	material.set_shader_parameter("shops", preload("res://assets/textures/interiors/shops.jpg"))
	material.set_shader_parameter("steel", preload("res://assets/textures/metal/metal.jpg"))


func reserved(p: Vector2) -> bool:
	var local := p - Streets.TOP
	var x := local.dot(Streets.EAST)
	var z := local.dot(Streets.HYDE)
	if x > 0 and x < 147 and absf(z) < 31:
		return true
	local = p - SQUARE
	return (FRONTAGE.grow(1).has_point(Vector2(local.dot(Streets.EAST), -local.dot(Streets.HYDE)))
		or p.distance_to(COIT) < 23)


static func _bounds(points: PackedVector2Array) -> Rect2:
	var area := Rect2(points[0], Vector2.ZERO)
	for point in points:
		area = area.expand(point)
	return area


# Run once on the block worker. A corridor can cross several centroid tiles.
func _index_lanes() -> void:
	var region := Rect2()
	for district in street.data.districts:
		if district.id == "north_beach_russian_hill":
			region = _bounds(district.boundary).grow(Streets.CityData.CELL)
	var seen := {}
	for exits in lanes:
		for lane: PackedVector2Array in exits:
			if seen.has(lane) or not region.intersects(_bounds(lane), true):
				continue
			var reverse := lane.duplicate()
			reverse.reverse()
			seen[reverse] = true
			for shape in Geometry2D.offset_polyline(lane, SETBACK, Geometry2D.JOIN_MITER, Geometry2D.END_SQUARE):
				var bounds := _bounds(shape)
				for cell in Streets.CityData._cells(bounds):
					if not _corridors.has(cell):
						_corridors[cell] = []
					_corridors[cell].append([bounds, shape])
	lanes = []


static func _area(ring: PackedVector2Array) -> float:
	var twice_area := 0.0
	for i in range(2, ring.size()):
		twice_area += (ring[i - 1] - ring[0]).cross(ring[i] - ring[0])
	return absf(twice_area) * 0.5


func _setback(ring: PackedVector2Array, bounds: Rect2) -> PackedVector2Array:
	for cell in Streets.CityData._cells(bounds):
		for road in _corridors.get(cell, []):
			if not bounds.intersects(road[0]) or Geometry2D.intersect_polygons(ring, road[1]).is_empty():
				continue
			var fitted := _clip(ring, road[1])
			# On a very shallow parcel narrow the verge, not the traffic lane.
			if _area(fitted) < 14.0:
				var narrow := Geometry2D.offset_polygon(road[1], -1.0, Geometry2D.JOIN_MITER)
				if narrow.size() == 1:
					fitted = _clip(ring, narrow[0])
			if not fitted.is_empty():
				ring = fitted
	return ring


# Keep one building, not disconnected slivers of a projecting bay.
static func _clip(ring: PackedVector2Array, road: PackedVector2Array) -> PackedVector2Array:
	var largest := PackedVector2Array()
	for part in Geometry2D.clip_polygons(ring, road):
		if _area(part) > _area(largest) and not Geometry2D.triangulate_polygon(part).is_empty():
			largest = part
	return largest


func build(records: Array[Dictionary]) -> Array:
	if not lanes.is_empty():
		_index_lanes()
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	frontages = []
	for record in records:
		if record.id in FOG_COURT:
			continue
		var ring: PackedVector2Array = record.rings[0].duplicate()
		if ring.size() < 4:
			continue
		var bounds := Rect2(ring[0], Vector2.ZERO)
		var omit := false
		for point in ring:
			bounds = bounds.expand(point)
			if reserved(point):
				omit = true
				break
		if omit or bounds.get_area() < 14.0:
			continue
		var p := bounds.get_center()
		if street.data.district_at(p).get("id") != "north_beach_russian_hill":
			continue
		if street.data.height_at(p) < -1.0:
			continue
		var seed_value := absi(hash(record.id))
		var hill := p.x < -1720
		var large := bounds.get_area() > 420
		var floors := 2 + seed_value % (4 if hill or large else 2)
		var style := Style.CLAPBOARD
		var era := (seed_value / 103) % 16
		if era == 0:
			style = Style.SOLAR
		elif large and not hill:
			style = Style.LODGING
		elif era < (5 if hill else 3):
			style = Style.DECO
		elif era < (10 if hill else 7):
			style = Style.ITALIANATE
		elif era >= 13:
			style = Style.SHOPHOUSE
		if p.y > -360 and bounds.get_area() > 550:
			floors += 3 + seed_value % 7
		ring = _setback(ring, bounds)
		bounds = _bounds(ring)
		var grades := _wall_grades(ring, street.data.height_at(bounds.get_center()))
		if ring[0].is_equal_approx(ring[-1]):
			ring.resize(ring.size() - 1)
		if Geometry2D.is_polygon_clockwise(ring):
			ring.reverse()
		var paint := Color(PAINTS[(seed_value / 7) % PAINTS.size()]).srgb_to_linear()
		mesh.set_color(paint)
		_extrude(mesh, ring, grades.y + 0.12, grades.x - 1.0, floors * 3.4, style)
		var lot := Faces.Lot.new(ring, bounds, grades.y + 0.12 + floors * 3.4, paint, seed_value)
		if style != Style.SHOPHOUSE:
			lot.shell_upper = grades.y + 0.12 + 3.4
		frontages.append(lot)
	return mesh.commit_to_arrays() if not frontages.is_empty() else []


func _wall_grades(ring: PackedVector2Array, center: float) -> Vector2:
	var grades := Vector2(center, center)
	# Terrain height is linear between crossings of grid lines and triangle diagonals.
	for i in ring.size():
		var a := ring[i - 1]
		var b := ring[i]
		var y := street.data.height_at(a)
		grades.x = minf(grades.x, y)
		grades.y = maxf(grades.y, y)
		for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
			var start := a.dot(axis) / Streets.CityData.STEP
			var end := b.dot(axis) / Streets.CityData.STEP
			for line in range(floori(minf(start, end)) + 1, ceili(maxf(start, end))):
				y = street.data.height_at(a.lerp(b, inverse_lerp(start, end, line)))
				grades.x = minf(grades.x, y)
				grades.y = maxf(grades.y, y)
	return grades


func install(arrays: Array, cell: Vector2i) -> Node3D:
	var tile := MeshInstance3D.new()
	if not arrays.is_empty():
		tile.mesh = ArrayMesh.new()
		tile.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		tile.material_override = material
		tile.add_child(Tile.new(frontages, cell, true, finish))
	return tile


func split_collision(arrays: Array) -> Array[PackedVector3Array]:
	var parts: Array[PackedVector3Array] = []
	if not arrays.is_empty():
		var faces: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for start in range(0, faces.size(), COLLISION_VERTICES):
			parts.append(faces.slice(start, start + COLLISION_VERTICES))
	return parts


func add_collision(body: StaticBody3D, faces: PackedVector3Array) -> void:
	var collider := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	collider.shape = shape
	body.add_child(collider)


func _extrude(mesh: SurfaceTool, ring: PackedVector2Array, base: float, bottom: float, height: float, style: Style) -> void:
	for i in ring.size():
		var a := ring[i - 1]
		var b := ring[i]
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		if style in [Style.CLAPBOARD, Style.ITALIANATE] and length > 5.8 and length < 19 and _faces_road(a, b):
			_wall(mesh, a, b, base, bottom, 3.4, style)
			var count := 2 if length > 10 else 1
			for bay in count:
				var left := a.lerp(b, float(bay) / count)
				var right := a.lerp(b, float(bay + 1) / count)
				_project(mesh, left, right, base, height, style)
		else:
			_wall(mesh, a, b, base, bottom, height, style)
	mesh.set_normal(Vector3.UP)
	mesh.set_tangent(Plane(1, 0, 0, -1))
	mesh.set_uv2(Vector2.ZERO)
	for i in Geometry2D.triangulate_polygon(ring):
		mesh.set_uv(ring[i])
		mesh.add_vertex(Vector3(ring[i].x, base + height, ring[i].y))


func _faces_road(a: Vector2, b: Vector2) -> bool:
	var mid := (a + b) * 0.5
	var facing := a.direction_to(b).orthogonal()
	var probe := mid + facing * 11
	for path in street.data.roads_in(Rect2(probe, Vector2.ZERO).grow(7)):
		for i in range(1, path.size()):
			var point := Geometry2D.get_closest_point_to_segment(probe, path[i - 1], path[i])
			if point.distance_squared_to(probe) < 49 and absf(path[i - 1].direction_to(path[i]).dot(facing)) < 0.35:
				return true
	return false


func _project(mesh: SurfaceTool, a: Vector2, b: Vector2, base: float, height: float, style: Style) -> void:
	var dir := a.direction_to(b)
	var out := dir.orthogonal() * 0.93
	var inset := dir * (0.91 if style == Style.CLAPBOARD else 0.15)
	var left := a.lerp(b, 0.22)
	var right := a.lerp(b, 0.78)
	var points := [left, left + inset + out, right - inset + out, right]
	_wall(mesh, a, left, base, base + 3.4, height, style)
	for i in 3:
		_wall(mesh, points[i], points[i + 1], base, base + 3.4, height, Style.BAY)
	_wall(mesh, right, b, base, base + 3.4, height, style)
	for side: int in [-1, 1]:
		mesh.set_normal(Vector3.UP * side)
		mesh.set_tangent(Plane(dir.x, 0, dir.y, -side))
		var y := base + (height if side > 0 else 3.4)
		for j in [0, 1, 2, 2, 3, 0]:
			var p: Vector2 = points[j if side > 0 else 3 - j]
			mesh.set_uv(p)
			mesh.add_vertex(Vector3(p.x, y, p.y))


func _wall(mesh: SurfaceTool, a: Vector2, b: Vector2, base: float, bottom: float, height: float, style: Style) -> void:
	var dir := a.direction_to(b)
	mesh.set_normal(Vector3(dir.y, 0, -dir.x))
	mesh.set_tangent(Plane(dir.x, 0, dir.y, 1))
	var width := maxf(1, roundf(a.distance_to(b) / 2.4)) * 2.4
	var windows := maxf(1, roundf(a.distance_to(b) / PITCH[style]))
	for corner in [0, 1, 2, 2, 3, 0]:
		var left: bool = corner == 0 or corner == 3
		var p := a if left else b
		var y := base + height if corner >= 2 else bottom
		mesh.set_uv(Vector2(0 if left else width, y - base))
		mesh.set_uv2(Vector2(style, 0 if left else windows))
		mesh.add_vertex(Vector3(p.x, y, p.y))
