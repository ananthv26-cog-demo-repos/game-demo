extends Node3D
## The world owns focus, including while driving. Stream a ring ahead of visibility.

const Fitout := preload("res://scenes/interiors/fitout.gd")
const CrossingLight := preload("crossing_light.gd")
const POLK := Vector2(-2379.98, -147.56)
# Set back from the pedestrian landings and Broadway signal masts.
# The southeast corner is too tight against the shop for a second pole.
const POLK_POLES := [Vector2(-8.5, -8.5), Vector2(-6.25, 10.5), Vector2(5.25, -10.75)]
const CELL := 80
const RECORD := 13
const FIXTURE_BATCH_CELL := 24.0
const SHADOW_RANGE := 60.0
enum { TREE, LAMP, HYDRANT, RACK, BENCH, DOCK, BINS, PLANTER, SHADE }
const MODELS := [
	preload("res://assets/models/props/street_tree.glb"),
	preload("res://assets/models/props/coastal_wayfinder_lamp.glb"),
	preload("res://assets/models/props/smart_fire_hydrant.glb"),
	preload("res://assets/models/props/neighborhood_newsrack.glb"),
	preload("res://assets/models/props/bay_transit_bench.glb"),
	preload("res://assets/models/props/curbside_bike_dock.glb"),
	preload("res://assets/models/props/three_stream_recycling_station.glb"),
	preload("res://assets/models/props/coastal_pocket_planter.glb"),
]
# Collision follows the solid cores, not leaves, lamp heads or foliage.
const SIZES := [
	Vector3(0.31, 2.25, 0.37), Vector3(0.38, 4.4, 0.38),
	Vector3(0.4, 0.82, 0.35), Vector3(0.53, 1.13, 0.35),
	Vector3(1.87, 0.78, 0.63), Vector3(0.74, 0.91, 0.16),
	Vector3(1.35, 1.15, 0.45), Vector3(1.3, 0.76, 0.59),
]
const CANVAS := ["ae3a29", "17626a", "e6a442", "2c5079"]
var _archive := FileAccess.open("res://assets/city/sidewalks.sfdata", FileAccess.READ)
var _offsets: Dictionary[Vector2i, int] = {}
var _tiles: Dictionary[Vector2i, StaticBody3D] = {}
var _shadows: Dictionary[Vector2i, Array] = {}
var _pending: Array[Vector2i] = []
var _center := Vector2i.MAX
var _shadow_focus := Vector2.INF
var _meshes: Array[Mesh] = []
var _local: Array[Transform3D] = []
var _boxes: Array[BoxShape3D] = []
var _grate := CylinderMesh.new()
@onready var world := get_parent()


func _ready() -> void:
	var iron := ShaderMaterial.new()
	iron.shader = preload("tree_grate.gdshader")
	iron.set_shader_parameter("paint", preload("res://assets/textures/metal/diff.jpg"))
	iron.set_shader_parameter("grain", preload("res://assets/textures/metal/nor_gl.png"))
	iron.set_shader_parameter("rough", preload("res://assets/textures/metal/rough.jpg"))
	iron.set_shader_parameter("metal", preload("res://assets/textures/metal/metal.jpg"))
	_grate.height = 0.09
	_grate.rings = 1
	_grate.material = iron
	while _archive.get_position() < _archive.get_length():
		var header := _archive.get_buffer(6)
		var key := Vector2i(header.decode_s16(0), header.decode_s16(2))
		_offsets[key] = _archive.get_position() - 2
		_archive.seek(_archive.get_position() + RECORD * header.decode_u16(4))
	for i in MODELS.size():
		var prop := (MODELS[i] as PackedScene).instantiate() as Node3D
		var part := prop.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		_meshes.append(part.mesh)
		_local.append(prop.transform * part.transform)
		prop.free()
		var box := BoxShape3D.new()
		box.size = SIZES[i]
		_boxes.append(box)


func _process(_delta: float) -> void:
	var center := Vector2i((world.focus / CELL).floor())
	if center != _center:
		_center = center
		_pending.clear()
		for cell in _tiles.keys():
			if (cell - center).length_squared() > 13:
				_tiles[cell].queue_free()
				_tiles.erase(cell)
				_shadows.erase(cell)
		for x in range(-2, 3):
			for z in range(-2, 3):
				var cell := center + Vector2i(x, z)
				if _offsets.has(cell) and not _tiles.has(cell):
					_pending.append(cell)
		_pending.sort_custom(func(a, b): return a.distance_squared_to(center) > b.distance_squared_to(center))
	if not _pending.is_empty():
		_install(_pending.pop_back())
	var focus: Vector2 = world.focus
	if _shadow_focus.distance_squared_to(focus) >= 4.0:
		_shadow_focus = focus
		for meshes in _shadows.values():
			for mesh: GeometryInstance3D in meshes:
				_update_shadow(mesh, focus)


func _install(cell: Vector2i) -> void:
	_archive.seek(_offsets[cell])
	var count := _archive.get_16()
	var records := _archive.get_buffer(count * RECORD)
	var tile := StaticBody3D.new()
	tile.collision_layer = 1
	tile.collision_mask = 0
	_tiles[cell] = tile
	var shadows: Array[GeometryInstance3D] = []
	var batches := {}
	_shadows[cell] = shadows
	for i in range(0, records.size(), RECORD):
		var p := Vector2(records.decode_float(i), records.decode_float(i + 4))
		var yaw := records.decode_float(i + 8)
		var kind := records[i + 12]
		var height: float = world.ground_height(p)
		if height < -1.0:
			continue
		var at := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, height, p.y))
		if kind == SHADE:
			_awning(tile, at, shadows)
			kind = BENCH
		if kind >= RACK:
			at.basis = _grade(p) * at.basis
		at.origin.y -= 0.025
		if kind != TREE:
			_solid(tile, at, _boxes[kind])
		if kind > LAMP:
			_batch(batches, kind, p, at * _local[kind])
			continue
		var mesh := _mesh(tile, kind)
		if kind == TREE:
			_batch(batches, -1, p, Transform3D(_grade(p), at.origin))
			var variation := sin(p.x + p.y)
			at.basis = at.basis.rotated(Vector3.UP, variation * 0.48)
			# The trunk center at 1.5 m in the unscaled model leans 20 cm in both axes.
			var trunk := at
			trunk.basis *= Basis(Quaternion(Vector3.UP, Vector3(0.2, 1.5, 0.21).normalized()))
			_solid(tile, trunk, _boxes[TREE])
			at.basis = at.basis.scaled(Vector3.ONE * (1.15 + variation * 0.18))
			mesh.lod_bias = 0.13
		elif kind == LAMP:
			# The pole sits off centre under the cantilever.
			at.basis = at.basis.rotated(Vector3.UP, PI / 2)
			at = at.translated_local(Vector3.LEFT * 0.31)
			var light := OmniLight3D.new()
			light.position = at * CrossingLight.HEAD
			light.light_color = Color("ffe2b3")
			light.light_energy = 1.9
			light.omni_range = 9
			light.distance_fade_enabled = true
			light.distance_fade_begin = 26
			light.distance_fade_length = 12
			tile.add_child(light)
		mesh.transform = at * _local[kind]
		shadows.append(mesh)
	_install_batches(tile, batches)
	if cell == Vector2i((POLK / CELL).floor()):
		_polk_lamps(tile, shadows)
	add_child(tile)
	for mesh in shadows:
		_update_shadow(mesh, world.focus)


func _batch(batches: Dictionary, kind: int, p: Vector2, at: Transform3D) -> void:
	var cell := Vector2i((p / FIXTURE_BATCH_CELL).floor())
	var key := Vector3i(cell.x, cell.y, kind)
	if not batches.has(key):
		batches[key] = []
	batches[key].append(at)


func _install_batches(tile: StaticBody3D, batches: Dictionary) -> void:
	for key: Vector3i in batches:
		var transforms: Array = batches[key]
		var mesh: Mesh = _grate if key.z == -1 else _meshes[key.z]
		var view := 38.0 if key.z == -1 else 62.0
		var geometry: GeometryInstance3D
		if transforms.size() == 1:
			var single := MeshInstance3D.new()
			single.mesh = mesh
			single.transform = transforms[0]
			geometry = single
		else:
			var bounds := AABB(transforms[0].origin, Vector3.ZERO)
			for at: Transform3D in transforms:
				bounds = bounds.expand(at.origin)
			var center := bounds.get_center()
			var group := MultiMeshInstance3D.new()
			var instances := MultiMesh.new()
			instances.transform_format = MultiMesh.TRANSFORM_3D
			instances.mesh = mesh
			instances.instance_count = transforms.size()
			for i in transforms.size():
				var at: Transform3D = transforms[i]
				at.origin -= center
				instances.set_instance_transform(i, at)
			group.multimesh = instances
			group.position = center
			geometry = group
			# Cull at the far edge of the batch so no nearby item vanishes early.
			view += bounds.size.length() * 0.5
		geometry.lod_bias = 1.0 if key.z == -1 else 0.18
		geometry.visibility_range_end = view
		geometry.visibility_range_end_margin = 0 if key.z == -1 else 7
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.add_child(geometry)


func _update_shadow(mesh: GeometryInstance3D, focus: Vector2) -> void:
	var p := mesh.global_position
	var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if focus.distance_squared_to(Vector2(p.x, p.z)) <= SHADOW_RANGE * SHADOW_RANGE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mesh.cast_shadow != shadow:
		mesh.cast_shadow = shadow


func _mesh(tile: StaticBody3D, kind: int) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = _meshes[kind]
	mesh.lod_bias = 0.18
	mesh.visibility_range_end = 110 if kind <= LAMP else 62
	mesh.visibility_range_end_margin = 7
	tile.add_child(mesh)
	return mesh


func _polk_lamps(tile: StaticBody3D, shadows: Array[GeometryInstance3D]) -> void:
	var center := Vector3(POLK.x, world.ground_height(POLK), POLK.y)
	for offset: Vector2 in POLK_POLES:
		var p := POLK + offset
		var foot := Vector3(p.x, world.ground_height(p) - 0.025, p.y)
		var pole := Transform3D(Basis(Vector3.UP, -offset.angle()), foot)
		_solid(tile, pole, _boxes[LAMP])
		var fixture := pole.translated_local(Vector3.LEFT * 0.31)
		var mesh := _mesh(tile, LAMP)
		mesh.transform = fixture * _local[LAMP]
		shadows.append(mesh)
		tile.add_child(CrossingLight.new(world.clock, fixture * CrossingLight.HEAD, center))
	# Spill from the lit shop window across the narrow southeast landing.
	var window := POLK + Vector2(10.2, 15.5)
	var source := Vector3(window.x, world.ground_height(window) + 3.1, window.y)
	var spill := CrossingLight.new(world.clock, source, center + Vector3(4, 0, 8), 5.0)
	spill.spot_range = 14
	spill.spot_angle = 78
	tile.add_child(spill)


func _grade(p: Vector2) -> Basis:
	var dx := Vector2(0.5, 0)
	var dz := Vector2(0, 0.5)
	var normal := Vector3(world.ground_height(p - dx) - world.ground_height(p + dx),
			1.0, world.ground_height(p - dz) - world.ground_height(p + dz)).normalized()
	return Basis(Quaternion(Vector3.UP, normal))


func _solid(tile: StaticBody3D, at: Transform3D, box: BoxShape3D) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = box
	collider.transform = at.translated_local(Vector3.UP * box.size.y * 0.5)
	tile.add_child(collider)


# A self-supporting shop awning: no dependency on the building mesh's stream order.
func _awning(tile: StaticBody3D, at: Transform3D, shadows: Array[GeometryInstance3D]) -> void:
	var frame := Node3D.new()
	var kit := Fitout.new(frame)
	var tint: String = CANVAS[absi(hash(at.origin)) % CANVAS.size()]
	for side in [-1, 1]:
		var x: float = side * 1.35
		var foot := at * Vector3(x, 0, -0.26)
		var bottom: float = world.ground_height(Vector2(foot.x, foot.z)) - foot.y - 0.04
		var size := Vector3(0.075, 3.04 - bottom, 0.075)
		kit.part("metal", Vector3(x, (3.04 + bottom) / 2, -0.26), size, "334042")
		var box := BoxShape3D.new()
		box.size = size
		var owner := tile.create_shape_owner(tile)
		tile.shape_owner_add_shape(owner, box)
		tile.shape_owner_set_transform(owner, at.translated_local(Vector3(x, (3.04 + bottom) / 2, -0.26)))
		kit.part("metal", Vector3(x, 2.57, 0.36), Vector3(0.045, 0.045, 1.38), "445152", "box", Vector3(-0.3, 0, 0))
	kit.part("metal", Vector3(0, 2.71, 1.01), Vector3(3.1, 0.06, 0.06), "334042")
	kit.part("fabric_leather_02", Vector3(0, 2.93, 0.35), Vector3(3.2, 0.05, 1.48), tint, "box", Vector3(0.23, 0, 0))
	kit.part("fabric_leather_02", Vector3(0, 2.64, 1.07), Vector3(3.2, 0.24, 0.035), tint)
	kit.part("fabric_leather_02", Vector3(0, 2.56, 1.09), Vector3(3.2, 0.018, 0.01), "ffedd1")
	kit.finish()
	for part: MultiMeshInstance3D in frame.get_children():
		frame.remove_child(part)
		part.transform = at * part.transform
		part.visibility_range_end = 100
		part.visibility_range_end_margin = 7
		tile.add_child(part)
		shadows.append(part)
	frame.free()
