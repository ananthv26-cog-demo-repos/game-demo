extends RefCounted
## Upper floors of the 9 m painted-bay and 10 m Marina kits, facing local +Z.
## Keep the shops, garages, party walls, roof decks and their material slots.

enum Style { ORIGINAL, ITALIANATE, ORIEL, EDWARDIAN, MISSION, DECO, SOLAR }
const ORIEL_X := -1.76
const ORIEL_WIDTH := 4.54
const ORIEL_DEPTH := 1.24
const ORIEL_CHAMFER := 1.04
const HILL := [Style.ORIEL, Style.ITALIANATE, Style.ORIGINAL, Style.EDWARDIAN,
	Style.MISSION, Style.ORIGINAL, Style.SOLAR, Style.ORIEL, Style.DECO, Style.EDWARDIAN, Style.ITALIANATE]
const MARINA := [Style.DECO, Style.MISSION, Style.ORIGINAL, Style.ORIEL, Style.SOLAR,
	Style.ORIGINAL, Style.EDWARDIAN, Style.ORIGINAL, Style.DECO]

# Reading a constant array from two threads at once is unsafe, so each builder has a copy.
var _hill := HILL.duplicate()
var _cache := {}
var _kits := {}
var _parts: Dictionary[String, Array] = {}
var _materials: Dictionary[String, Material] = {}
var _pieces: Dictionary[String, Array] = {}
var _unit := BoxMesh.new().get_mesh_arrays()
var _pane := QuadMesh.new().get_mesh_arrays()
var _body: String
var _trim: String
var _iron: String
var _glass: String
var _width: float
var _pitch: float
var _spring: float
var _roof: float


## Surfaces of a mesh as [material, arrays]. The first read of an imported mesh waits for
## the GPU, so do it on the main thread before a worker builds from the same kit.
func surfaces(mesh: Mesh) -> Array:
	if not _kits.has(mesh):
		var kit := []
		for i in mesh.get_surface_count():
			kit.append([mesh.surface_get_material(i), mesh.surface_get_arrays(i)])
		_kits[mesh] = kit
	return _kits[mesh]


## Share finished meshes and kit surfaces with a builder on another thread.
func adopt(other: RefCounted) -> void:
	_cache.merge(other._cache)
	_kits.merge(other._kits)


func hill(source: Mesh, parcel: int) -> Mesh:
	return _build(source, _hill[posmod(parcel, _hill.size())], false)


func marina(source: Mesh, parcel: int) -> Mesh:
	return _build(source, MARINA[parcel], true)


func above_shop(facade: MeshInstance3D, finishes: Dictionary, index: int) -> void:
	var style: Style = [Style.ORIEL, Style.ITALIANATE, Style.DECO][index]
	_width = 9.98
	_pitch = 3.4
	_spring = 4.1
	_roof = 11.2
	_body = "Body"
	_trim = "Trim"
	_iron = "Steel"
	_glass = "Room"
	for slot in [_body, _trim, _iron, _glass]:
		_parts[slot] = _blank()
		_materials[slot] = finishes[slot]
	facade.mesh = _assemble(style, 2)
	_kits.erase(facade.mesh) # Rebuilt on every visit, so never read again.
	if style == Style.ORIEL:
		var points := PackedVector3Array()
		for y in [_spring, _roof]:
			for side: int in [-1, 1]:
				var edge := ORIEL_X + side * ORIEL_WIDTH / 2
				points.append(Vector3(edge, y, 0))
				points.append(Vector3(edge - side * ORIEL_CHAMFER, y, ORIEL_DEPTH))
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var collider := CollisionShape3D.new()
		collider.shape = hull
		var body := StaticBody3D.new()
		body.add_child(collider)
		facade.add_child(body)


func _build(source: Mesh, style: Style, coastal: bool) -> Mesh:
	if style == Style.ORIGINAL:
		return source
	var key := [source, style, coastal]
	if _cache.has(key):
		return _cache[key]
	_width = 9.96 if coastal else 8.98
	_pitch = 3.18 if coastal else 3.4
	_spring = 3.3 if coastal else 4.1
	_roof = 9.8 if coastal else 14.4
	_body = source.surface_get_material(0).resource_name if coastal else "Body"
	_trim = "Lime" if coastal else "Trim"
	_iron = "Bronze" if coastal else "Steel"
	_glass = "Glass" if coastal else "Room"
	for surface: Array in surfaces(source):
		var material: Material = surface[0]
		var arrays: Array = surface[1].duplicate()
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var retained := PackedInt32Array()
		for j in range(0, indices.size(), 3):
			var a := vertices[indices[j]]
			var b := vertices[indices[j + 1]]
			var c := vertices[indices[j + 2]]
			var street_level := maxf(a.y, maxf(b.y, c.y)) <= _spring + 0.025
			var behind := maxf(a.z, maxf(b.z, c.z)) <= 0.001
			var spans_deck := minf(a.z, minf(b.z, c.z)) < -1.5
			if street_level or behind or spans_deck:
				retained.append_array(indices.slice(j, j + 3))
		arrays[Mesh.ARRAY_INDEX] = retained
		_parts[material.resource_name] = _blank() if retained.is_empty() else arrays
		_materials[material.resource_name] = material
	_cache[key] = _assemble(style, 2 if coastal else 3)
	return _cache[key]


func _assemble(style: Style, floors: int) -> Mesh:
	for floor_index in floors:
		_floor(style, _spring + (floor_index + 0.5) * _pitch)
	_crown(style)
	for slot in _pieces:
		_merge(_parts[slot], _pane if slot == _glass else _unit, _pieces[slot])
	_pieces.clear()
	var result := ArrayMesh.new()
	var kit := []
	for slot in _parts:
		if _parts[slot][Mesh.ARRAY_INDEX].is_empty():
			continue
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _parts[slot])
		result.surface_set_material(kit.size(), _materials[slot])
		kit.append([_materials[slot], _parts[slot]])
	_kits[result] = kit
	_parts.clear()
	_materials.clear()
	return result


func _blank() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array()
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
	return arrays


func _merge(target: Array, shape: Array, placements: Array) -> void:
	var points: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = shape[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = shape[Mesh.ARRAY_TANGENT]
	var directions := PackedVector3Array()
	for i in points.size():
		directions.append(Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2]))
	var out_points: PackedVector3Array = target[Mesh.ARRAY_VERTEX]
	var out_normals: PackedVector3Array = target[Mesh.ARRAY_NORMAL]
	var out_tangents: PackedFloat32Array = target[Mesh.ARRAY_TANGENT]
	var out_uvs: PackedVector2Array = target[Mesh.ARRAY_TEX_UV]
	var out_indices: PackedInt32Array = target[Mesh.ARRAY_INDEX]
	for placement: Transform3D in placements:
		for index in shape[Mesh.ARRAY_INDEX]:
			out_indices.append(out_points.size() + index)
		out_points.append_array(placement * points)
		var turn := Transform3D(placement.basis, Vector3.ZERO)
		out_normals.append_array(turn * normals)
		var turned := turn * directions
		for i in turned.size():
			var tangent := turned[i]
			out_tangents.append_array([tangent.x, tangent.y, tangent.z, tangents[i * 4 + 3]])
		out_uvs.append_array(shape[Mesh.ARRAY_TEX_UV])
	target[Mesh.ARRAY_VERTEX] = out_points
	target[Mesh.ARRAY_NORMAL] = out_normals
	target[Mesh.ARRAY_TANGENT] = out_tangents
	target[Mesh.ARRAY_TEX_UV] = out_uvs
	target[Mesh.ARRAY_INDEX] = out_indices


func _add(slot: String, placement: Transform3D) -> void:
	if not _pieces.has(slot):
		_pieces[slot] = []
	_pieces[slot].append(placement)


func _box(slot: String, at: Vector3, size: Vector3, yaw := 0.0, roll := 0.0) -> void:
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll)
	_add(slot, Transform3D(basis * Basis.from_scale(size), at))


func _window(at: Vector3, width: float, height: float, panes: int, yaw := 0.0) -> void:
	var face := Basis(Vector3.UP, yaw)
	var size := Vector3(width, height, 1)
	_add(_glass, Transform3D(face * Basis.from_scale(size), at))
	for side: int in [-1, 1]:
		_box(_trim, at + face.x * (side * width * 0.5), Vector3(0.11, height, 0.18), yaw)
		_box(_trim, at + Vector3.UP * (side * height * 0.5), Vector3(width + 0.16, 0.12, 0.29), yaw)
	for i in range(1, panes):
		var offset := face.x * width * (float(i) / panes - 0.5)
		_box(_iron, at + offset, Vector3(0.052, height, 0.105), yaw)
	_box(_iron, at + Vector3.UP * (height * 0.24), Vector3(width, 0.052, 0.11), yaw)


func _bay(x: float, y: float, width: float, depth: float, chamfer: float) -> void:
	var front := width - 2.0 * chamfer
	var h := _pitch * 0.62
	_window(Vector3(x, y, depth), front, h, 2 if front < 3 else 3)
	for side: int in [-1, 1]:
		var wing := Vector3(x + side * (width - chamfer) / 2, y, depth / 2)
		var angle := side * atan2(depth, chamfer)
		var span := Vector2(depth, chamfer).length()
		_window(wing, span, h, 1, angle)
		# Solid cheeks and recessed apron panels between the glazed storeys.
		var apron := (_pitch - h) / 2
		var band := Vector3.UP * ((_pitch + h) / 4)
		_box(_body, wing + band, Vector3(span, apron, 0.13), angle)
		_box(_body, wing - band, Vector3(span, apron, 0.13), angle)
		var center := Vector3(x, y, depth / 2) + side * band
		_box(_body, center, Vector3(front, apron, depth))
		_box(_trim, center + Vector3.BACK * (depth / 2), Vector3(front - 0.19, apron * 0.59, 0.065))
	_box(_trim, Vector3(x, y - _pitch / 2, depth / 2), Vector3(front + 0.26, 0.15, depth + 0.36))


func _floor(style: Style, y: float) -> void:
	match style:
		Style.ITALIANATE:
			for column in range(-2, 3):
				var center := Vector3(column * 1.72, y, 0.07)
				_window(center, 1.03, 2.24, 1)
				_box(_trim, center + Vector3.UP * 1.28, Vector3(1.42, 0.16, 0.43))
				for side: int in [-1, 1]:
					_box(_trim, center + Vector3(side * 0.31, 1.47, 0.1), Vector3(0.72, 0.1, 0.29), 0, -side * 0.31)
			_box(_trim, Vector3(0, y - 1.56, 0.06), Vector3(_width, 0.11, 0.23))
		Style.ORIEL:
			_bay(ORIEL_X, y, ORIEL_WIDTH, ORIEL_DEPTH, ORIEL_CHAMFER)
			_window(Vector3(2.35, y, 0.08), 2.33, 2.02, 2)
			for i in 14:
				_box(_body, Vector3(2.33, y + (i - 6.5) * 0.24, -0.034), Vector3(4.18, 0.227, 0.112))
		Style.EDWARDIAN:
			_bay(0, y, _width * 0.49, 1.02, 0.12)
			for side: int in [-1, 1]:
				_window(Vector3(side * _width * 0.37, y, 0.07), 1.37, 2.08, 1)
		Style.MISSION:
			for column in range(-1, 2):
				var at := Vector3(column * _width * 0.305, y, 0.09)
				_window(at, 2.06, 1.92, 3)
				_box(_iron, at + Vector3(0, -0.28, 0.48), Vector3(2.36, 0.06, 0.07))
				_box(_trim, at + Vector3(0, -1.09, 0.19), Vector3(2.48, 0.18, 0.78))
				for i in range(-6, 7):
					_box(_iron, at + Vector3(i * 0.19, -0.67, 0.48), Vector3(0.035, 0.78, 0.035))
		Style.DECO, Style.SOLAR:
			var span := _width * 0.88
			_window(Vector3(0, y, 0.09), span, 1.99 if style == Style.DECO else 2.44, 8)
			if style == Style.DECO:
				for rib in range(-1, 2):
					_box(_trim, Vector3(0, y + 1.28 + rib * 0.14, 0.16), Vector3(span + 0.47, 0.07, 0.5))
			else:
				for i in 5:
					_box(_iron, Vector3(0, y + 0.66 + i * 0.17, 0.42), Vector3(span + 0.34, 0.055, 0.99))
				_box("Amber" if _parts.has("Amber") else "Light", Vector3(0, y + 0.64, 0.92), Vector3(span, 0.044, 0.04))


func _crown(style: Style) -> void:
	var top := Vector3.UP * _roof
	_box(_trim, top, Vector3(_width, 0.24, 0.72))
	match style:
		Style.ITALIANATE, Style.ORIEL, Style.EDWARDIAN:
			_box(_body, top + Vector3.UP * 0.3, Vector3(_width, 0.52, 0.49))
			_box(_trim, top + Vector3.UP * 0.58, Vector3(_width, 0.17, 1.11))
			for i in 16:
				_box(_trim, top + Vector3((i - 7.5) * _width / 16, 0.33, 0.32), Vector3(0.15, 0.39, 0.45))
		Style.MISSION:
			for i in 36:
				var x := (i - 17.5) / 36.0
				var h := 0.32 + 1.34 * (1.0 - smoothstep(0, 0.36, absf(x)))
				_box(_body, top + Vector3(x * _width, h / 2, 0), Vector3(_width / 36, h, 0.48))
				_box(_trim, top + Vector3(x * _width, h, 0), Vector3(_width / 36, 0.18, 0.7))
		Style.DECO:
			for i in range(-2, 3):
				var h := _roof - _spring + 1.57 - 0.39 * absi(i)
				_box(_trim, Vector3(i * 0.17, _spring + h / 2, 0.21), Vector3(0.14, h, 0.61))
		Style.SOLAR:
			_box(_iron, top + Vector3.UP * 0.24, Vector3(_width, 0.3, 2.7))
