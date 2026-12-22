extends Node3D

const CityData := preload("res://scenes/world/city_data.gd")
const MODELS := [
	preload("res://assets/models/vehicles/civilian_electric_hatchback.glb"),
	preload("res://assets/models/vehicles/curb_sedan.glb"),
	preload("res://assets/models/vehicles/curb_suv.glb"),
	preload("res://assets/models/vehicles/curb_van.glb"),
]
const FINISHES := [
	"f2f1ed", "dcdedc", "c8c7c2", "bcbec1", "9a9ca0", "72757c", "383839", "252531",
	"17222d", "235078", "303c52", "245c57", "983037", "c73824", "cc8432", "8d755a"
]
const CELL := 64
const RADIUS := 3
const STRIDE := 8
# Half track, front and rear contact distances from each GLB origin, in metres.
const AXLES := [
	Vector3(0.74, 1.30, 1.34), Vector3(0.76, 1.50, 1.36),
	Vector3(0.78, 1.48, 1.28), Vector3(0.76, 1.63, 1.44),
]

var draw_distance := 175.0
var _bytes := FileAccess.get_file_as_bytes("res://assets/city/parking.sfdata")
var _index: Dictionary[Vector2i, int] = {}
var _active: Dictionary[Vector2i, StaticBody3D] = {}
var _next_extra_id := -1
var _extra: Dictionary[Vector2i, Array] = {}
var _pending: Array[Vector2i] = []
var _center := Vector2i.MAX
var _meshes: Array[Mesh] = []
var _shells: Array[Mesh] = []
var _offsets: Array[Transform3D] = []
var _shapes: Array[BoxShape3D] = []
var _vacancies: Dictionary[int, bool] = {}
@onready var _data: CityData = get_parent().data


class Space:
	var row: Row
	var id: int
	var model: int
	var pose: Transform3D
	var color: Color
	var owner_id: int


class Row extends MultiMeshInstance3D:
	var spaces: Array[Space] = []
	var offset: Transform3D

	func take(space: Space) -> void:
		var index := spaces.find(space)
		var last := spaces.pop_back() as Space
		if last != space:
			spaces[index] = last
			multimesh.set_instance_transform(index, last.pose * offset)
			multimesh.set_instance_custom_data(index, last.color)
		multimesh.visible_instance_count = spaces.size()
		get_parent().remove_shape_owner(space.owner_id)


func _ready() -> void:
	# Bridge traffic uses the same hatchback body even without curb placements.
	_load_models()
	if _data.osm:
		set_process(false)
		return
	var cursor := 0
	while cursor < _bytes.size():
		var cell := Vector2i(_bytes.decode_s16(cursor), _bytes.decode_s16(cursor + 2))
		_index[cell] = cursor + 4
		cursor += 6 + _bytes.decode_u16(cursor + 4) * STRIDE


func _load_models() -> void:
	for scene: PackedScene in MODELS:
		var car := scene.instantiate() as Node3D
		var part := car.get_node_or_null("Coachwork") as MeshInstance3D
		if not part:
			part = car.find_children("*", "MeshInstance3D", true, false)[0]
		var offset := part.get_parent().transform * part.transform as Transform3D
		var mesh := part.mesh.duplicate() as ArrayMesh
		for i in mesh.get_surface_count():
			var finish := part.get_active_material(i) as StandardMaterial3D
			if mesh.get_surface_count() == 1 or finish.resource_name == "Enamel":
				mesh.surface_set_material(i, _paint(finish, scene == MODELS[0]))
		_shells.append(mesh)
		if car.has_node("Wheel0"):
			# Only the parked copy bakes the wheels into the mesh.
			mesh = mesh.duplicate() as ArrayMesh
			_add_wheels(mesh, car, part.transform)
		var box := BoxShape3D.new()
		box.size = (offset * mesh.get_aabb()).size - Vector3(0.19, 0.26, 0.12)
		_shapes.append(box)
		_meshes.append(mesh)
		_offsets.append(offset)
		car.free()


func closest(feet: Vector3) -> Space:
	var spaces := nearby(feet, 3.0)
	return spaces.front() if not spaces.is_empty() else null


func nearby(feet: Vector3, radius: float) -> Array[Space]:
	var p := Vector2(feet.x, feet.z)
	var low := Vector2i(((p - Vector2.ONE * radius) / CELL).floor())
	var high := Vector2i(((p + Vector2.ONE * radius) / CELL).floor())
	var result: Array[Space] = []
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			var tile := _active.get(Vector2i(x, z)) as StaticBody3D
			if not tile:
				continue
			for row: Row in tile.get_children():
				for space in row.spaces:
					if feet.distance_squared_to(space.pose.origin) < radius * radius:
						result.append(space)
	result.sort_custom(func(a: Space, b: Space):
		return feet.distance_squared_to(a.pose.origin) < feet.distance_squared_to(b.pose.origin))
	return result


func take(space: Space) -> void:
	space.row.take(space)
	space.row = null
	_vacancies[space.id] = true


func body_shape(space: Space) -> BoxShape3D:
	return _shapes[space.model]


func has_split_wheels(space: Space) -> bool:
	return _shells[space.model] != _meshes[space.model]


func body_mesh(space: Space) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = _shells[space.model]
	batch.instance_count = 1
	batch.set_instance_transform(0, _offsets[space.model])
	batch.set_instance_custom_data(0, space.color)
	var shell := MultiMeshInstance3D.new()
	shell.multimesh = batch
	return shell


func _paint(finish: StandardMaterial3D, vermilion: bool) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = preload("curb_paint.gdshader")
	paint.set_shader_parameter("finish", finish.albedo_texture)
	paint.set_shader_parameter("bump", finish.normal_texture)
	paint.set_shader_parameter("metal_rough", finish.roughness_texture)
	paint.set_shader_parameter("vermilion", vermilion)
	return paint


# The parked wheels share an atlas and never steer. Batch them as one extra
# surface in shell space, leaving the imported traffic model untouched.
func _add_wheels(mesh: ArrayMesh, car: Node3D, shell: Transform3D) -> void:
	var wheels := SurfaceTool.new()
	wheels.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first: MeshInstance3D = car.get_node("Wheel0")
	wheels.set_material(first.get_active_material(0))
	for wheel: MeshInstance3D in car.find_children("Wheel*", "MeshInstance3D", false, false):
		wheels.append_from(wheel.mesh, 0, shell.affine_inverse() * wheel.transform)
	mesh.shadow_mesh = null
	wheels.commit(mesh)


func add_space(p: Vector2, yaw: float, model: int, finish: int) -> void:
	var key := Vector2i((p / CELL).floor())
	_extra.get_or_add(key, []).append([p, yaw, model, Color(FINISHES[finish]).srgb_to_linear(), _next_extra_id])
	_next_extra_id -= 1


func _process(_delta: float) -> void:
	var focus: Vector2 = get_parent().focus
	var center := Vector2i((focus / CELL).floor())
	if center != _center:
		_center = center
		_pending.clear()
		for key in _active.keys():
			if _distance(key) > RADIUS:
				_active[key].queue_free()
				_active.erase(key)
		for x in range(-RADIUS, RADIUS + 1):
			for z in range(-RADIUS, RADIUS + 1):
				var key := center + Vector2i(x, z)
				if (_index.has(key) or _extra.has(key)) and not _active.has(key):
					_pending.append(key)
		_pending.sort_custom(func(a, b): return _distance(a) > _distance(b))
	# Immediate collision on arrival, amortize the distant rows while driving.
	while not _pending.is_empty():
		_install(_pending.pop_back())
		if _pending.is_empty() or _distance(_pending.back()) > 1:
			break


func _distance(key: Vector2i) -> int:
	var d := (key - _center).abs()
	return maxi(d.x, d.y)


func _install(key: Vector2i) -> void:
	var tile := StaticBody3D.new()
	tile.collision_mask = 0
	_active[key] = tile
	var slots: Array = _extra.get(key, []).duplicate()
	var cursor: int = _index.get(key, 0)
	var count := _bytes.decode_u16(cursor) if _index.has(key) else 0
	cursor += 2
	var groups := [[], [], [], []]
	for i in count:
		var p := Vector2(key * CELL) + Vector2(_bytes.decode_u16(cursor), _bytes.decode_u16(cursor + 2)) * 0.001
		var yaw := _bytes.decode_s16(cursor + 4) * 0.0001
		var model := _bytes[cursor + 6]
		var color := Color(FINISHES[_bytes[cursor + 7]]).srgb_to_linear()
		slots.append([p, yaw, model, color, cursor])
		cursor += STRIDE
	for slot in slots:
		if _vacancies.has(slot[4]):
			continue
		var model: int = slot[2]
		var pose := _on_grade(slot[0], slot[1], AXLES[model])
		if pose == Transform3D.IDENTITY or pose.origin.y < -1.0 or pose.basis.y.y < 0.94:
			continue
		var space := Space.new()
		space.id = slot[4]
		space.model = model
		space.pose = pose
		space.color = slot[3]
		groups[model].append(space)
		var owner_id := tile.create_shape_owner(tile)
		space.owner_id = owner_id
		var shape := _shapes[model]
		tile.shape_owner_add_shape(owner_id, shape)
		tile.shape_owner_set_transform(owner_id, pose.translated_local(Vector3.UP * (0.13 + shape.size.y / 2)))
	for model in groups.size():
		var cars: Array = groups[model]
		if cars.is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = _meshes[model]
		batch.instance_count = cars.size()
		var row := Row.new()
		row.offset = _offsets[model]
		row.spaces.assign(cars)
		for i in cars.size():
			row.spaces[i].row = row
			batch.set_instance_transform(i, row.spaces[i].pose * _offsets[model])
			batch.set_instance_custom_data(i, row.spaces[i].color)
		row.multimesh = batch
		row.lod_bias = 0.25
		row.visibility_range_end = draw_distance
		row.visibility_range_end_margin = 8
		tile.add_child(row)
	add_child(tile)


# Fit both axles to the same diagonal interpolation as the Jolt road.
func _on_grade(p: Vector2, yaw: float, axle: Vector3) -> Transform3D:
	var right := Vector2(cos(yaw), -sin(yaw))
	var back := Vector2(-right.y, right.x)
	var front_l := _data.height_at(p - axle.y * back - axle.x * right)
	var front_r := _data.height_at(p - axle.y * back + axle.x * right)
	var rear_l := _data.height_at(p + axle.z * back - axle.x * right)
	var rear_r := _data.height_at(p + axle.z * back + axle.x * right)
	var roll := (rear_r + front_r - rear_l - front_l) / (4 * axle.x)
	# Skip banks and twisted surfaces where a rigid chassis would lift a wheel.
	if absf(roll) > 0.08 or absf(front_l + rear_r - front_r - rear_l) > 0.08:
		return Transform3D.IDENTITY
	var pitch := (rear_l + rear_r - front_l - front_r) / (2 * (axle.y + axle.z))
	var x := Vector3(right.x, roll, right.y)
	var z := Vector3(back.x, pitch, back.y)
	var height := (front_l + front_r) / 2 + pitch * axle.y
	return Transform3D(Basis(x, z.cross(x), z).orthonormalized(), Vector3(p.x, height, p.y))
