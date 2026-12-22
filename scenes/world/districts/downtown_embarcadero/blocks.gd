extends RefCounted

const City := preload("res://scenes/world/city_data.gd")
const HEIGHTS := preload("heights.json")
const SPECIAL := ["201006.0000058", "201006.0000687", "201006.0000548", "201006.0003806"]
const FINISHES := ["8098aa", "a8c5c8", "e4d7bf", "79849e", "e8a383", "7897a9", "cfb9a4"]
# Survey endpoints and terrain half-widths where roof outlines cross the street.
const FRONTAGES := [
	[Vector2(-827.79, -141.38), Vector2(-862.45, -135.35), 4.0],
	[Vector2(-821.76, -170.51), Vector2(-827.79, -141.38), 4.0],
	[Vector2(-821.76, -170.51), Vector2(-867.12, -163.07), 4.0],
	[Vector2(-891.97, -36.42), Vector2(-899.48, -88.2), 6.05],
	[Vector2(-680.85, -253.8), Vector2(-776.47, -238.18), 4.0],
	[Vector2(-632.03, -261.78), Vector2(-680.85, -253.8), 4.0],
	[Vector2(-675.43, -225.87), Vector2(-680.85, -253.8), 4.0],
	[Vector2(-704.66, -119.49), Vector2(-720.77, -218.46), 4.0],
	[Vector2(-720.77, -218.46), Vector2(-771.67, -210.04), 5.85],
	[Vector2(-675.43, -225.87), Vector2(-720.77, -218.46), 5.85],
	[Vector2(-765.99, -361.73), Vector2(-774.99, -415.35), 4.0],
	[Vector2(-718.64, -319.01), Vector2(-735.9, -421.73), 4.0],
]
const SIDEWALK := 2.25
# This small freestanding footprint lies entirely inside the two-way street.
# Shift it 15 m along the street normal into the open plaza instead of clipping it away.
const PLAZA_OFFSETS := {"201006.0160392": Vector2(-2.415, -14.804)}

## Most collider triangles registered per frame. Jolt indexes each strip as it enters the tree.
const STRIP := 400


class Tile extends StaticBody3D:
	var arrays := []
	var strips: Array[PackedVector3Array] = []

	func _init() -> void:
		collision_mask = 0

	func publish(material: Material) -> void:
		if arrays:
			var view := MeshInstance3D.new()
			view.mesh = ArrayMesh.new()
			view.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			view.material_override = material
			arrays = []
			add_child(view)
			return
		var collision := CollisionShape3D.new()
		collision.shape = ConcavePolygonShape3D.new()
		collision.shape.backface_collision = true
		collision.shape.set_faces(strips.pop_back())
		add_child(collision)

	func complete() -> bool:
		return arrays.is_empty() and strips.is_empty()


var data: City
var facade := ShaderMaterial.new()
var tiles := {}
var pending: Array[Vector2i] = []
var center := Vector2i.MAX
var _job := -1
var _working: Vector2i
var _tile: Tile
var setbacks: Dictionary[Rect2, PackedVector2Array] = {}


func _init(city: City) -> void:
	data = city
	for frontage in FRONTAGES:
		for street in city.roads_in(Rect2(frontage[0], Vector2.ZERO)):
			if street[0] != frontage[0] or street[-1] != frontage[1]:
				continue
			for cut in Geometry2D.offset_polyline(street, frontage[2] + SIDEWALK,
					Geometry2D.JOIN_MITER, Geometry2D.END_SQUARE):
				setbacks[_bounds(cut)] = cut
	facade.shader = preload("facade.gdshader")
	facade.set_shader_parameter("shops", preload("res://assets/textures/interiors/shops.jpg"))
	facade.set_shader_parameter("stone", preload("res://assets/textures/concrete/diff.jpg"))
	facade.set_shader_parameter("normal_map", preload("res://assets/textures/concrete/nor_gl.png"))
	facade.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	facade.set_shader_parameter("alloy", preload("res://assets/textures/metal/metal.jpg"))


func time_changed(_day: int, minute: int) -> void:
	facade.set_shader_parameter("darkness", smoothstep(300, 420, abs(minute - 720)))


## Build each tile on a worker, then add its mesh and collider strips over several frames.
func stream(parent: Node3D, focus: Vector2) -> void:
	var cell := Vector2i((focus / City.CELL).floor())
	if cell != center:
		center = cell
		pending.clear()
		for key: Vector2i in tiles.keys():
			if key.distance_to(cell) > 7.5:
				if tiles[key]:
					tiles[key].queue_free()
				if _tile and key == _working:
					_tile = null
				tiles.erase(key)
		for x in range(-6, 7):
			for z in range(-6, 7):
				var key := cell + Vector2i(x, z)
				if not tiles.has(key) and key.distance_to(cell) < 6.5 and (_job == -1 or key != _working):
					pending.append(key)
		pending.sort_custom(func(a, b): return a.distance_to(cell) > b.distance_to(cell))
	_advance(parent)
	# After a teleport, finish one surrounding tile per frame so nearby blocks are solid.
	var current := _working
	while _tile and _working == current and (_near(current) or pending and _near(pending.back())):
		_advance(parent, true)


func finish() -> void:
	if _job != -1:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		_tile.free()
		_tile = null


func _near(cell: Vector2i) -> bool:
	return maxi(absi(cell.x - center.x), absi(cell.y - center.y)) <= 1


func _advance(parent: Node3D, wait := false) -> void:
	if _job != -1:
		if not wait and not WorkerThreadPool.is_task_completed(_job):
			return
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		if _working.distance_to(center) > 7.5:
			_tile.free()
			_tile = null
		else:
			tiles[_working] = _tile
			parent.add_child(_tile)
	if _tile and not _tile.complete():
		_tile.publish(facade)
	if _tile and _tile.complete():
		_tile = null
	while not _tile and pending:
		_working = pending.pop_back()
		var record := data.footprint_record(_working)
		if record:
			_tile = Tile.new()
			_job = WorkerThreadPool.add_task(_build.bind(_tile, record))
		else:
			tiles[_working] = null


static func _bounds(ring: PackedVector2Array) -> Rect2:
	var bounds := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		bounds = bounds.expand(p)
	return bounds


func _at_grade(ring: PackedVector2Array, bounds: Rect2) -> Array[PackedVector2Array]:
	var parts: Array[PackedVector2Array] = [ring]
	for area in setbacks:
		if not bounds.intersects(area):
			continue
		# A single surveyed roof can span the road. Keep the wings on both sides.
		var remaining: Array[PackedVector2Array] = []
		for part in parts:
			for wing in Geometry2D.clip_polygons(part, setbacks[area]):
				if _bounds(wing).get_area() >= 26:
					remaining.append(wing)
		parts = remaining
	return parts


func _build(tile: Tile, record: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for lot in City.parse_footprints(record):
		if lot.id in SPECIAL:
			continue
		var ring: PackedVector2Array = lot.rings[0]
		ring.resize(ring.size() - 1)
		if PLAZA_OFFSETS.has(lot.id):
			ring = Transform2D(0.0, PLAZA_OFFSETS[lot.id]) * ring
		var bounds := _bounds(ring)
		var at := bounds.get_center()
		if bounds.get_area() < 26 or data.district_at(at).get("id") != "downtown_embarcadero":
			continue
		var seed_id: int = lot.id.hash()
		var h := float(HEIGHTS.data.get(lot.id, 8 + seed_id % 16))
		if h < 3 or data.height_at(at) < -1:
			continue
		var tint := Color(FINISHES[seed_id % FINISHES.size()])
		for part in _at_grade(ring, bounds):
			shell(st, part, data.height_at(at), h, tint, seed_id % 37)
			count += 1
	if not count:
		return
	tile.arrays = st.commit_to_arrays()
	var faces: PackedVector3Array = tile.arrays[Mesh.ARRAY_VERTEX]
	for start in range(0, faces.size(), STRIP * 3):
		tile.strips.append(faces.slice(start, start + STRIP * 3))


## Unwrap per street elevation, preserving metre-scale mullions around diagonal lots.
static func shell(st: SurfaceTool, ring: PackedVector2Array, y: float, height: float, tint: Color, phase: int, base := -18.0) -> void:
	st.set_color(tint)
	st.set_uv2(Vector2(height, phase))
	if Geometry2D.is_polygon_clockwise(ring):
		ring.reverse()
	for i in ring.size():
		var a := ring[i - 1]
		var b := ring[i]
		var edge := b - a
		if edge.length_squared() < 0.01:
			continue
		var t := edge.normalized()
		st.set_normal(Vector3(t.y, 0, -t.x))
		st.set_tangent(Plane(t.x, 0, t.y, -1))
		for index in [0, 1, 2, 2, 1, 3]:
			var p := a if index % 2 == 0 else b
			var dy := base if index < 2 else height
			st.set_uv(Vector2(0 if p == a else edge.length(), dy))
			st.add_vertex(Vector3(p.x, y + dy, p.y))
	st.set_normal(Vector3.UP)
	st.set_tangent(Plane(1, 0, 0, -1))
	for index in Geometry2D.triangulate_polygon(ring):
		var p := ring[index]
		st.set_uv(p)
		st.add_vertex(Vector3(p.x, y + height, p.y))
