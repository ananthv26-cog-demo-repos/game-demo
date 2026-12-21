extends Node3D

const CityData := preload("res://scenes/world/city_data.gd")
const STEP := CityData.STEP
const CELL := CityData.CELL
const SIDE := CELL / STEP + 1
const RADIUS := 2

@export var material: Material
var _tiles: Dictionary[Vector2i, StaticBody3D] = {}
var _pending: Array[Vector2i] = []
var _indices := PackedInt32Array()
var _tangents := PackedFloat32Array()
var _center := Vector2i.MAX


func _ready() -> void:
	for row in SIDE:
		for column in SIDE:
			_tangents.append_array(PackedFloat32Array([1, 0, 0, -1]))
			if row + 1 < SIDE and column + 1 < SIDE:
				var i := row * SIDE + column
				_indices.append_array(PackedInt32Array([i, i + 1, i + SIDE, i + 1, i + SIDE + 1, i + SIDE]))


func stream(data: CityData, focus: Vector2) -> void:
	var center := Vector2i((focus / CELL).floor())
	if center != _center:
		_center = center
		_pending.clear()
		for cell in _tiles.keys():
			if _distance(cell) > RADIUS + 1:
				_tiles[cell].queue_free()
				_tiles.erase(cell)
		for z in range(-RADIUS, RADIUS + 1):
			for x in range(-RADIUS, RADIUS + 1):
				var cell := center + Vector2i(x, z)
				if not _tiles.has(cell) and CityData.FRAME.has_point(Vector2(cell * CELL)):
					_pending.append(cell)
		_pending.sort_custom(func(a, b): return _distance(a) > _distance(b))
	# At spawn or after a teleport, guarantee footing even at a four-tile corner.
	while not _pending.is_empty():
		var cell: Vector2i = _pending.pop_back()
		_tiles[cell] = _build_tile(data, cell)
		if _pending.is_empty() or _distance(_pending.back()) > 1:
			break


func _distance(cell: Vector2i) -> int:
	var d := (cell - _center).abs()
	return maxi(d.x, d.y)


func _build_tile(data: CityData, cell: Vector2i) -> StaticBody3D:
	var start := Vector2i((Vector2(cell * CELL) - CityData.FRAME.position) / STEP)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	vertices.resize(SIDE * SIDE)
	normals.resize(SIDE * SIDE)
	for row in SIDE:
		var z := start.y + row
		for column in SIDE:
			var x := start.x + column
			var i := row * SIDE + column
			vertices[i] = Vector3(column * STEP, data.sample(x, z), row * STEP)
			normals[i] = Vector3(
				data.sample(x - 1, z) - data.sample(x + 1, z), 2 * STEP,
				data.sample(x, z - 1) - data.sample(x, z + 1)
			).normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = _tangents
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var body := StaticBody3D.new()
	body.position = Vector3(cell.x * CELL, 0, cell.y * CELL)
	body.collision_layer = 1
	body.collision_mask = 0
	var surface := MeshInstance3D.new()
	surface.mesh = mesh
	surface.material_override = material
	body.add_child(surface)
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	add_child(body)
	return body
