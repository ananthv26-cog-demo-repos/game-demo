extends Node3D

const CityData := preload("res://scenes/world/city_data.gd")
const Presets := preload("res://scripts/core/environment_presets.gd")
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
var _wetness := 1.0
var _markings := FileAccess.open("res://assets/city/markings.sfdata", FileAccess.READ)
var _offsets: Dictionary[Vector2i, int] = {}


func _ready() -> void:
	while _markings.get_position() < _markings.get_length():
		var key := Vector2i(_markings.get_32(), _markings.get_32())
		_offsets[key] = _markings.get_position()
		_markings.get_32()
		var size := _markings.get_32()
		_markings.seek(_markings.get_position() + size)
	for row in SIDE:
		for column in SIDE:
			_tangents.append_array(PackedFloat32Array([1, 0, 0, -1]))
			if row + 1 < SIDE and column + 1 < SIDE:
				var i := row * SIDE + column
				_indices.append_array(PackedInt32Array([i, i + 1, i + SIDE, i + 1, i + SIDE + 1, i + SIDE]))


func stream(data: CityData, focus: Vector2) -> void:
	var environment := get_world_3d().environment
	var wetness: float = environment.get_meta(Presets.ROAD_WETNESS, 1.0) if environment else 1.0
	if wetness != _wetness:
		_wetness = wetness
		for tile in _tiles.values():
			tile.get_child(0).set_instance_shader_parameter(&"wetness", wetness)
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


func street_lookup(cell: Vector2i) -> Image:
	if not _offsets.has(cell):
		return null
	_markings.seek(_offsets[cell])
	var size := _markings.get_32()
	var bytes := _markings.get_buffer(_markings.get_32()).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	var width := CELL / STEP
	return Image.create_from_data(width, size / (width * 16), false, Image.FORMAT_RGBAF, bytes)


func _street_material(cell: Vector2i) -> Material:
	var image := street_lookup(cell)
	if not image:
		return material
	var ground := material.duplicate() as ShaderMaterial
	ground.set_shader_parameter("streets", ImageTexture.create_from_image(image))
	return ground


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
	surface.material_override = material if data.osm else _street_material(cell)
	surface.set_instance_shader_parameter(&"wetness", _wetness)
	body.add_child(surface)
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	add_child(body)
	return body
