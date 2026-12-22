extends Node3D

const CityData := preload("res://scenes/world/city_data.gd")
const Presets := preload("res://scripts/core/environment_presets.gd")
const STEP := CityData.STEP
const CELL := CityData.CELL
const SIDE := CELL / STEP + 1
const RADIUS := 2
const STRIP_ROWS := 10
const INDICES_PER_ROW := (SIDE - 1) * 6


class TileGeometry extends RefCounted:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var strips: Array[PackedVector3Array] = []

	func prepare(data: CityData, cell: Vector2i, indices: PackedInt32Array) -> void:
		var start := Vector2i((Vector2(cell * CELL) - CityData.FRAME.position) / STEP)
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
		for row in range(0, SIDE - 1, STRIP_ROWS):
			var faces := PackedVector3Array()
			faces.resize(mini(STRIP_ROWS, SIDE - 1 - row) * INDICES_PER_ROW)
			var offset := row * INDICES_PER_ROW
			for i in faces.size():
				faces[i] = vertices[indices[offset + i]]
			strips.append(faces)


class Tile extends StaticBody3D:
	static var _turf := PackedByteArray()
	var rows := 0
	var geometry: TileGeometry
	var surface: MeshInstance3D

	func _init(cell: Vector2i) -> void:
		position = Vector3(cell.x * CELL, 0, cell.y * CELL)
		collision_layer = 1
		collision_mask = 0

	func is_turf(point: Vector3) -> bool:
		var pos := Vector2(point.x, point.z)
		if not CityData.FRAME.has_point(pos) or pos.length_squared() < 350 * 350:
			return false
		for overlay in get_tree().get_nodes_in_group(&"terrain_cover"):
			var cover: StringName = overlay.ground_cover_at(point)
			if cover != &"":
				return cover == &"grass"
		if _turf.is_empty():
			var file := FileAccess.open("res://assets/city/turf.sfdata", FileAccess.READ)
			var size := file.get_32()
			_turf = file.get_buffer(file.get_32()).decompress(size, FileAccess.COMPRESSION_DEFLATE)
		var patch := Vector2i((pos - CityData.FRAME.position) / STEP)
		var index := patch.x + patch.y * (CityData.SIDE - 1)
		return (_turf[index >> 3] & (128 >> (index % 8))) != 0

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
var _job := -1
var _job_cell: Vector2i
var _job_geometry: TileGeometry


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
	var wetness := Presets.road_wetness(get_world_3d().environment)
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
	var mesh_published := _collect_geometry()
	# Never wait for the worker inside the safety ring, including after a teleport.
	while not _pending.is_empty():
		var cell: Vector2i = _pending.back()
		if _distance(cell) > 1:
			break
		if not _tiles.has(cell):
			var geometry := TileGeometry.new()
			geometry.prepare(data, cell, _indices)
			_add_tile(cell, geometry)
		var tile := _tiles[cell]
		while not tile.complete():
			_install_strip(tile)
		_finish_tile(data, cell, tile)

	if not mesh_published and not _pending.is_empty():
		var cell: Vector2i = _pending.back()
		var tile: Tile = _tiles.get(cell)
		if tile != null:
			_install_strip(tile)
			if tile.complete():
				_finish_tile(data, cell, tile)
	_prepare_next(data)


func _exit_tree() -> void:
	if _job != -1:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		_job_geometry = null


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


func _finish_tile(data: CityData, cell: Vector2i, tile: Tile) -> void:
	if not data.osm and material:
		tile.surface.material_override = _street_material(cell)
	_pending.pop_back()


func _prepare_next(data: CityData) -> void:
	if _job != -1:
		return
	for i in range(_pending.size() - 1, -1, -1):
		var cell := _pending[i]
		if not _tiles.has(cell):
			_job_cell = cell
			_job_geometry = TileGeometry.new()
			_job = WorkerThreadPool.add_task(_job_geometry.prepare.bind(data, cell, _indices), false, "Terrain geometry")
			return


func _collect_geometry() -> bool:
	if _job == -1 or not WorkerThreadPool.is_task_completed(_job):
		return false
	WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	var ready := _pending.has(_job_cell) and not _tiles.has(_job_cell)
	if ready:
		_add_tile(_job_cell, _job_geometry)
	_job_geometry = null
	return ready


func _add_tile(cell: Vector2i, geometry: TileGeometry) -> void:
	var tile := Tile.new(cell)
	tile.geometry = geometry
	_tiles[cell] = tile
	add_child(tile)
	_finish_mesh(tile)


func _install_strip(tile: Tile) -> void:
	var i := tile.rows / STRIP_ROWS
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(tile.geometry.strips[i])
	tile.geometry.strips[i] = PackedVector3Array()
	var collision := CollisionShape3D.new()
	collision.shape = shape
	tile.add_child(collision)
	tile.rows = mini(tile.rows + STRIP_ROWS, SIDE - 1)
	if tile.complete():
		tile.geometry = null


func _finish_mesh(tile: Tile) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tile.geometry.vertices
	arrays[Mesh.ARRAY_NORMAL] = tile.geometry.normals
	arrays[Mesh.ARRAY_TANGENT] = _tangents
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	tile.geometry.vertices = PackedVector3Array()
	tile.geometry.normals = PackedVector3Array()
	tile.surface = MeshInstance3D.new()
	tile.surface.mesh = mesh
	tile.surface.material_override = material
	tile.surface.set_instance_shader_parameter(&"wetness", _wetness)
	tile.add_child(tile.surface)
