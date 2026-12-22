extends Node3D

const CityData := preload("res://scenes/world/city_data.gd")
const Presets := preload("res://scripts/core/environment_presets.gd")
const STEP := CityData.STEP
const CELL := CityData.CELL
const SIDE := CELL / STEP + 1
const RADIUS := 2
# Six full strips leave just four rows to process on the mesh upload frame.
const STRIP_ROWS := 10
const INDICES_PER_ROW := (SIDE - 1) * 6


class Tile extends StaticBody3D:
	var rows := 0
	var surface: MeshInstance3D
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()

	func _init(cell: Vector2i) -> void:
		position = Vector3(cell.x * CELL, 0, cell.y * CELL)
		collision_layer = 1
		collision_mask = 0
		vertices.resize(SIDE * SIDE)
		normals.resize(SIDE * SIDE)

	func complete() -> bool:
		return rows == SIDE - 1


@export var material: Material
var _tiles: Dictionary[Vector2i, Tile] = {}
var _pending: Array[Vector2i] = []
var _indices := PackedInt32Array()
var _tangents := PackedFloat32Array()
var _center := Vector2i.MAX
var _wetness := 1.0
var _markings := FileAccess.open("res://assets/city/markings.sfdata", FileAccess.READ)
var _offsets: Dictionary[Vector2i, int] = {}


func _ready() -> void:
	if material is ShaderMaterial:
		material.set_shader_parameter("market_axis", CityData.MARKET_SIXTH.normalized())
		material.set_shader_parameter("market_junctions", CityData.market_junctions())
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
			if tile.surface:
				tile.surface.set_instance_shader_parameter(&"wetness", wetness)
	var center := Vector2i((focus / CELL).floor())
	if center != _center:
		_center = center
		_pending.clear()
		for cell in _tiles.keys():
			var keep_radius := RADIUS + 1 if _tiles[cell].complete() else RADIUS
			if _distance(cell) > keep_radius:
				_tiles[cell].queue_free()
				_tiles.erase(cell)
		for z in range(-RADIUS, RADIUS + 1):
			for x in range(-RADIUS, RADIUS + 1):
				var cell := center + Vector2i(x, z)
				if _tiles.has(cell) and _tiles[cell].complete():
					continue
				if CityData.FRAME.has_point(Vector2(cell * CELL)):
					_pending.append(cell)
		_pending.sort_custom(func(a, b): return _distance(a) > _distance(b))
	# Finish the inner 3x3 immediately, even after a teleport to a half-built tile.
	# Outside that safety ring, amortize both sampling and Jolt BVH creation.
	while not _pending.is_empty():
		var cell: Vector2i = _pending.back()
		if not _tiles.has(cell):
			_tiles[cell] = Tile.new(cell)
			add_child(_tiles[cell])
		var tile := _tiles[cell]
		_build_strip(data, cell, tile)
		if tile.complete():
			_finish_mesh(tile, material if data.osm or not material else _street_material(cell))
			_pending.pop_back()
		if _distance(cell) > 1:
			return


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


func _build_strip(data: CityData, cell: Vector2i, tile: Tile) -> void:
	var start := Vector2i((Vector2(cell * CELL) - CityData.FRAME.position) / STEP)
	var end := mini(tile.rows + STRIP_ROWS, SIDE - 1)
	# Adjacent strips share the boundary row of the same render mesh.
	for row in range(0 if tile.rows == 0 else tile.rows + 1, end + 1):
		var z := start.y + row
		for column in SIDE:
			var x := start.x + column
			var i := row * SIDE + column
			tile.vertices[i] = Vector3(column * STEP, data.sample(x, z), row * STEP)
			tile.normals[i] = Vector3(
				data.sample(x - 1, z) - data.sample(x + 1, z), 2 * STEP,
				data.sample(x, z - 1) - data.sample(x, z + 1)
			).normalized()
	var faces := PackedVector3Array()
	faces.resize((end - tile.rows) * INDICES_PER_ROW)
	var offset := tile.rows * INDICES_PER_ROW
	for i in faces.size():
		faces[i] = tile.vertices[_indices[offset + i]]
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	tile.add_child(collision)
	tile.rows = end


func _finish_mesh(tile: Tile, ground: Material) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tile.vertices
	arrays[Mesh.ARRAY_NORMAL] = tile.normals
	arrays[Mesh.ARRAY_TANGENT] = _tangents
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	tile.vertices = PackedVector3Array()
	tile.normals = PackedVector3Array()
	tile.surface = MeshInstance3D.new()
	tile.surface.mesh = mesh
	tile.surface.material_override = ground
	tile.surface.set_instance_shader_parameter(&"wetness", _wetness)
	tile.add_child(tile.surface)
