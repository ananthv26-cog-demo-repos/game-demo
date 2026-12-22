extends RefCounted

const City := preload("res://scenes/world/city_data.gd")
const HEIGHTS := preload("heights.json")
const SPECIAL := ["201006.0000058", "201006.0000687", "201006.0000548", "201006.0003806"]
const Survey := preload("../survey_block.gd")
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

var data: City
var facade := ShaderMaterial.new()
var streets := Survey.material()
var tiles := {}
var pending: Array[Vector2i] = []
var center := Vector2i.MAX
var setbacks: Dictionary[Rect2, PackedVector2Array] = {}
var _job := -1
var _working: Vector2i
var _block: Survey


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
	var night := smoothstep(300, 420, abs(minute - 720))
	facade.set_shader_parameter("darkness", night)
	streets.set_shader_parameter("darkness", night)


func stream(parent: Node3D, focus: Vector2) -> void:
	var cell := Vector2i((focus / City.CELL).floor())
	if cell != center:
		center = cell
		pending.clear()
		for key: Vector2i in tiles.keys():
			if key.distance_to(cell) > 7.5:
				tiles[key].queue_free()
				tiles.erase(key)
		for x in range(-6, 7):
			for z in range(-6, 7):
				var key := cell + Vector2i(x, z)
				if not tiles.has(key) and key.distance_to(cell) < 6.5 and (_job == -1 or key != _working):
					pending.append(key)
		pending.sort_custom(func(a, b): return a.distance_to(cell) > b.distance_to(cell))
	if _job != -1:
		if not WorkerThreadPool.is_task_completed(_job):
			return
		finish_job()
		if _working.distance_to(center) <= 7.5:
			var body := _block.shell(streets, true)
			parent.add_child(body)
			tiles[_working] = body
		_block = null
	if not pending.is_empty():
		_working = pending.pop_back()
		# Only read the shared survey file cursor on the main thread.
		var lots := data.footprints_in_cell(_working)
		_block = Survey.new()
		_job = WorkerThreadPool.add_task(_build.bind(_block, lots))


func finish_job() -> void:
	if _job != -1:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


static func character(at: Vector2, height: float, key: int) -> int:
	var transbay := at.distance_to(Vector2(-186, 522)) < 420
	if height >= 42:
		if transbay and key % 3 != 0:
			return Survey.SOLAR
		return Survey.DECO if key % 3 == 0 else Survey.CURTAIN
	if height >= 24:
		return Survey.DECO if key % 3 == 0 else Survey.CLASSICAL
	if at.y < 0 or key % 4 == 0:
		return Survey.MILL
	return Survey.CLASSICAL if key % 3 else Survey.STUCCO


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


func _build(block: Survey, lots: Array) -> void:
	block.terrain = data
	for lot in lots:
		if lot.id in SPECIAL:
			continue
		var ring: PackedVector2Array = lot.rings[0].slice(0, -1)
		if PLAZA_OFFSETS.has(lot.id):
			ring = Transform2D(0.0, PLAZA_OFFSETS[lot.id]) * ring
		var bounds := _bounds(ring)
		var at := bounds.get_center()
		if bounds.get_area() < 26 or data.district_at(at).get("id") != "downtown_embarcadero":
			continue
		var seed_id: int = lot.id.hash()
		var h := float(HEIGHTS.data.get(lot.id, 8 + seed_id % 16))
		var grade := data.height_at(at)
		if h < 3 or grade < -1:
			continue
		for part in _at_grade(ring, bounds):
			block.building(part, grade - 18.0, grade, h, character(at, h, seed_id), seed_id)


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
