extends RefCounted

const Tile := preload("res://scenes/world/street_face_tile.gd")
const Faces := preload("res://scenes/world/street_faces.gd")
const Streets := preload("streets.gd")
const COIT := Vector2(-981, -875)
const SQUARE := Vector2(-1337, -643.4)
const PAINTS := ["ffe0ad", "ef8374", "74c5c1", "a3c6dd", "f1b565", "9db389", "be9cb7", "f0e4d4"]
# About 1.5 ms each for Jolt to index on the main thread.
const COLLISION_VERTICES := 1500 * 3
var finish := Faces.material()
var frontages: Array[Faces.Lot] = []
var material := ShaderMaterial.new()
var street: Streets


func _init(roads: Streets) -> void:
	street = roads
	material.shader = preload("blocks.gdshader")
	material.set_shader_parameter("paint", preload("res://assets/textures/concrete/diff.jpg"))
	material.set_shader_parameter("bump", preload("res://assets/textures/concrete/nor_gl.png"))
	material.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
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
	return (absf(local.dot(Streets.EAST)) < 48 and absf(local.dot(Streets.HYDE) + 16) < 10
		or p.distance_to(COIT) < 23)


func build(records: Array[Dictionary]) -> Array:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	frontages = []
	for record in records:
		var ring: PackedVector2Array = record.rings[0]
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
		var base := street.data.height_at(p)
		if base < -1.0:
			continue
		var grades := _wall_grades(ring, base)
		var seed_value := absi(hash(record.id))
		var floors := 2 + seed_value % 4
		if p.y > -360 and bounds.get_area() > 550:
			floors += 3 + seed_value % 7
		if ring[0].is_equal_approx(ring[-1]):
			ring.resize(ring.size() - 1)
		if Geometry2D.is_polygon_clockwise(ring):
			ring.reverse()
		var paint := Color(PAINTS[(seed_value / 7) % PAINTS.size()]).srgb_to_linear()
		mesh.set_color(paint)
		_extrude(mesh, ring, grades.y + 0.12, grades.x - 1.0, floors * 3.4)
		frontages.append(Faces.Lot.new(ring, bounds, grades.y + 0.12 + floors * 3.4, paint, seed_value))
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


func _extrude(mesh: SurfaceTool, ring: PackedVector2Array, base: float, bottom: float, height: float) -> void:
	var top := base + height
	for i in ring.size():
		var a := ring[i - 1]
		var b := ring[i]
		if a.distance_squared_to(b) < 0.0001:
			continue
		var dir := a.direction_to(b)
		mesh.set_normal(Vector3(dir.y, 0, -dir.x))
		mesh.set_tangent(Plane(dir.x, 0, dir.y, 1))
		var width := maxf(1, roundf(a.distance_to(b) / 2.4)) * 2.4
		for corner in [0, 1, 2, 2, 3, 0]:
			var left: bool = corner == 0 or corner == 3
			var p := a if left else b
			var y := top if corner >= 2 else bottom
			mesh.set_uv(Vector2(0 if left else width, y - base))
			mesh.add_vertex(Vector3(p.x, y, p.y))
	mesh.set_normal(Vector3.UP)
	mesh.set_tangent(Plane(1, 0, 0, -1))
	for i in Geometry2D.triangulate_polygon(ring):
		mesh.set_uv(ring[i])
		mesh.add_vertex(Vector3(ring[i].x, top, ring[i].y))
