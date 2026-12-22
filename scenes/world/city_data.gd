extends RefCounted

const FRAME := Rect2(-8192, -4096, 9216, 9216)
const STEP := 4
const ASPHALT_HALF_WIDTH := 5.65
const SIDE := 2305
const CELL := 256
const CLOCK_TOWER := Vector2(101.145, -106.867)
const FERRY_HALL := Vector2(115.313, -118.991)
const MARKET := Vector2(46, -70)
const MARKET_SIXTH := Vector2(-1360.01, 1367.78)
const BAY_WALK := Vector2(-4321.45, 168.29)
const DISTRICTS := preload("res://scenes/world/districts.json")

var brick_entries: Array[BrickEntry] = []
var districts: Array[Dictionary] = []
var transit: Array[PackedVector2Array] = []
var asphalt_strips: Array[AsphaltStrip] = []
var osm := false
var _heights: PackedByteArray
var _streets: Dictionary[Vector2i, Array] = {}
var _blocks: Dictionary[Vector2i, int] = {}
var _file_lock := Mutex.new()
var _file := FileAccess.open("res://assets/city/city.sfdata", FileAccess.READ)


func _init() -> void:
	for row: Dictionary in DISTRICTS.data:
		var entry := row.duplicate()
		entry.boundary = _path(row.boundary)
		entry.position = Vector2(row.position[0], row.position[1])
		entry.label = Vector2(row.label[0], row.label[1])
		entry.color = Color(row.color)
		districts.append(entry)
	_heights = _unpack()
	_cut_station_wells()
	preload("districts/golden_gate_marina/tidal_basin.gd").restore(_heights, FRAME, STEP, SIDE)
	var network: Dictionary = JSON.parse_string(_unpack().get_string_from_utf8())
	osm = network.osm
	if not osm:
		_grade_plaza()
		_grade_block(Vector2(-2177.25, -716.55), Vector2(-2194.49, -819.92))
	for route in network.transit:
		transit.append(_path(route))
	for line in network.roads:
		var path := _path(line)
		var bounds := Rect2(path[0], Vector2.ZERO)
		for point in path:
			bounds = bounds.expand(point)
		for cell in _cells(bounds):
			if not _streets.has(cell):
				_streets[cell] = []
			_streets[cell].append([bounds, path])
	while _file.get_position() < _file.get_length():
		var cell := Vector2i(_file.get_32(), _file.get_32())
		_blocks[cell] = _file.get_position()
		_file.get_32()
		var length := _file.get_32()
		_file.seek(_file.get_position() + length)


# The survey includes shrubs and a depression where the Breakwater access
# road meets the entry ramp. Grade the same samples the tires and NPCs use.
func _grade_plaza() -> void:
	for z in range(-1328, -1240, STEP):
		for x in range(-6608, -6488, STEP):
			var dx := maxf(0, absf(x + 6549) - 48)
			var dz := maxf(0, absf(z + 1287) - 28)
			var blend := 1.0 - smoothstep(0, 10, maxf(dx, dz))
			var cell := Vector2i((Vector2(x, z) - FRAME.position) / STEP)
			var grade := lerpf(sample(cell.x, cell.y), 0.32, blend)
			_heights.encode_s16(2 * (cell.x + cell.y * SIDE), roundi(100 * grade))


# The Hyde park embankment bleeds into the surveyed road at 4 m resolution.
# Preserve the climb, with a 2% crown and a blend into both junctions and lots.
func _grade_block(start: Vector2, end: Vector2) -> void:
	var axis := start.direction_to(end)
	var length := start.distance_to(end)
	var first := Vector2i(((start.min(end) - FRAME.position - Vector2.ONE * 16) / STEP).floor())
	var last := Vector2i(((start.max(end) - FRAME.position + Vector2.ONE * 16) / STEP).ceil())
	var grades: Dictionary[int, int] = {}
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var delta := FRAME.position + Vector2(x, z) * STEP - start
			var along := delta.dot(axis)
			var east := axis.cross(delta)
			var lateral := absf(east)
			# Only taper toward Lombard's flared mouth, keeping Hyde's west lane crowned.
			var setback := 3 * STEP * smoothstep(-0.5 * STEP, 0.5 * STEP, east)
			var run := minf(along, length - along - setback)
			var weight := smoothstep(0, 11, run) * (1 - smoothstep(9, 16, lateral))
			if weight > 0:
				var bed := height_at(start + along * axis) - 0.02 * lateral
				grades[2 * (x + z * SIDE)] = roundi(100 * lerpf(sample(x, z), bed, weight))
	# Sample the original centerline before writing any grid point.
	for offset in grades:
		_heights.encode_s16(offset, grades[offset])


func _cut_station_wells() -> void:
	# Lower only the grid samples under the two 16th St aprons. Allow for the
	# 4 m terrain triangles sloping back up under the edges of each landing.
	const SUBGRADE_CM := 50
	for corner in [Vector2(-2156, 3248), Vector2(-2200, 3300)]:
		var start := Vector2i((corner - FRAME.position) / STEP)
		for row in 3:
			for column in 2:
				var index := start.x + column + (start.y + row) * SIDE
				_heights.encode_s16(2 * index, SUBGRADE_CM)


func _unpack() -> PackedByteArray:
	var size := _file.get_32()
	return _file.get_buffer(_file.get_32()).decompress(size, FileAccess.COMPRESSION_DEFLATE)


static func _path(coords: Array) -> PackedVector2Array:
	var path := PackedVector2Array()
	for pair in coords:
		path.append(Vector2(pair[0], pair[1]))
	return path


static func _cells(area: Rect2) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(floori(area.position.x / CELL), floori(area.end.x / CELL) + 1):
		for z in range(floori(area.position.y / CELL), floori(area.end.y / CELL) + 1):
			cells.append(Vector2i(x, z))
	return cells


func roads_in(area: Rect2) -> Array[PackedVector2Array]:
	var roads: Array[PackedVector2Array] = []
	var seen := {}
	for cell in _cells(area):
		for record in _streets.get(cell, []):
			if record[0].intersects(area, true) and not seen.has(record[1]):
				seen[record[1]] = true
				roads.append(record[1])
	return roads


## Safe on worker threads. Indexed by polygon centroid. First ring is the exterior, others are courtyards.
func footprints_in_cell(cell: Vector2i) -> Array[Dictionary]:
	return parse_footprints(footprint_record(cell))


## Safe on worker threads: lookups take turns on one file cursor. Empty outside the survey.
func footprint_record(cell: Vector2i) -> Array:
	if not _blocks.has(cell):
		return []
	_file_lock.lock()
	_file.seek(_blocks[cell])
	var size := _file.get_32()
	var record := [size, _file.get_buffer(_file.get_32())]
	_file_lock.unlock()
	return record


## Safe on a worker thread.
static func parse_footprints(record: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if record:
		var bytes: PackedByteArray = record[1].decompress(record[0], FileAccess.COMPRESSION_DEFLATE)
		for lot in JSON.parse_string(bytes.get_string_from_utf8()):
			result.append({"id": lot[0], "rings": lot[1].map(_path)})
	return result


## Only the flared entrance has a shader offset above the brick collider.
class BrickEntry:
	var faces := PackedVector3Array()
	var bounds: AABB

	func add_vertex(point: Vector3) -> void:
		if faces.is_empty():
			bounds = AABB(point, Vector3.ZERO)
		bounds = bounds.expand(point)
		faces.append(point)

	func height_at(point: Vector3) -> float:
		const RANGE := Vector3.UP * 0.15
		if not bounds.grow(RANGE.y).has_point(point):
			return -INF
		for k in range(0, faces.size(), 3):
			var hit = Geometry3D.segment_intersects_triangle(point + RANGE,
				point - RANGE, faces[k], faces[k + 1], faces[k + 2])
			if hit != null:
				return hit.y
		return -INF


func sample(x: int, z: int) -> float:
	if x < 0 or z < 0 or x >= SIDE or z >= SIDE:
		return -7.0
	return _heights.decode_s16(2 * (x + z * SIDE)) * 0.01


## Interpolate on the same diagonal as the visible mesh and Jolt triangles.
func height_at(xz: Vector2) -> float:
	var grid := (xz - FRAME.position) / STEP
	var cell := Vector2i(grid.floor())
	var weight := grid - Vector2(cell)
	var a := sample(cell.x, cell.y)
	var b := sample(cell.x + 1, cell.y)
	var c := sample(cell.x, cell.y + 1)
	var d := sample(cell.x + 1, cell.y + 1)
	if weight.x + weight.y <= 1:
		return a + (b - a) * weight.x + (c - a) * weight.y
	return d + (c - d) * (1 - weight.x) + (b - d) * (1 - weight.y)


static func asphalt_lift(lateral: float) -> float:
	return lerpf(0.044, 0.015, smoothstep(2.5, 3.5, absf(lateral)))


## Regular vertex grid of a straight road overlay, including the road crown.
class AsphaltStrip:
	var origin: Vector2
	var axis: Vector2
	var stride: int
	var heights: PackedFloat32Array

	func _init(start: Vector2, end: Vector2, columns: int, samples: PackedFloat32Array) -> void:
		origin = start
		axis = end - start
		stride = columns
		heights = samples

	func height_at(p: Vector2) -> float:
		var offset := p - origin
		var along := axis.dot(offset) / axis.length_squared()
		if along < 0 or along > 1:
			return -INF
		var across := axis.cross(offset) / axis.length()
		if absf(across) > ASPHALT_HALF_WIDTH:
			return -INF
		var rows := heights.size() / stride
		var x := (0.5 + across / (2 * ASPHALT_HALF_WIDTH)) * (stride - 1)
		var y := along * (rows - 1)
		var col := mini(floori(x), stride - 2)
		var row := mini(floori(y), rows - 2)
		var k := row * stride + col
		x -= col
		y -= row
		# The mesh joins the top left and bottom right corners of each quad.
		var edge := heights[k + 1] if x > y else heights[k + stride]
		return heights[k] * (1 - maxf(x, y)) + edge * absf(x - y) + heights[k + stride + 1] * minf(x, y)


func pavement_height(xz: Vector2, strips: Array[AsphaltStrip] = asphalt_strips) -> float:
	var height := height_at(xz)
	for strip in strips:
		height = maxf(height, strip.height_at(xz))
	return height


func district_at(xz: Vector2) -> Dictionary:
	for district in districts:
		if Geometry2D.is_point_in_polygon(xz, district.boundary):
			return district
	return {}


## Project the shared carriageway nodes onto Market from Steuart. The split at 1,562 m has no side street.
static func market_junctions() -> Vector3:
	var axis := MARKET_SIXTH.normalized()
	return Vector3(axis.dot(Vector2(-1165.27, 1171.17)), axis.dot(Vector2(-1242.76, 1249.73)), MARKET_SIXTH.length())


static func distance_to(xz: Vector2, boundary: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(xz, boundary):
		return 0.0
	var distance := INF
	for i in boundary.size():
		var edge := Geometry2D.get_closest_point_to_segment(xz, boundary[i - 1], boundary[i])
		distance = minf(distance, edge.distance_to(xz))
	return distance
