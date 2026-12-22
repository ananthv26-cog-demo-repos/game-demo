extends Node3D
## The world owns focus, including while driving. Stream a ring ahead of visibility.

const Fitout := preload("res://scenes/interiors/fitout.gd")
const CrossingLight := preload("crossing_light.gd")
const StreetTrees := preload("street_tree.gd")
# Trunk center at shoulder height in each local mesh, before scale and yaw.
const CROWNS := [&"Spreading", &"Vase", &"Windswept", &"Compact"]
const TRUNKS := {
	&"Spreading": Vector3(-0.15, 1.5, 0.16), &"Vase": Vector3(-0.13, 1.5, -0.07),
	&"Windswept": Vector3(-0.04, 1.5, -0.11), &"Compact": Vector3(-0.08, 1.5, -0.05),
}
const POLK := Vector2(-2379.98, -147.56)
# Set back from the pedestrian landings and Broadway signal masts.
# The southeast corner is too tight against the shop for a second pole.
const POLK_POLES := [Vector2(-8.5, -8.5), Vector2(-6.25, 10.5), Vector2(5.25, -10.75)]
const CELL := 80
const RECORD := 13
enum { TREE, LAMP, HYDRANT, RACK, BENCH, DOCK, BINS, PLANTER, SHADE }
const MODELS := [
	null, # StreetTrees supplies the four curb profiles.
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
var _pending: Array[Vector2i] = []
var _center := Vector2i.MAX
var _meshes: Array[Mesh] = []
var _local: Array[Transform3D] = []
var _boxes: Array[BoxShape3D] = []
var _grate := CylinderMesh.new()
var _trees := StreetTrees.new()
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
	_meshes.resize(MODELS.size())
	_local.resize(MODELS.size())
	for i in MODELS.size():
		var box := BoxShape3D.new()
		box.size = SIZES[i]
		_boxes.append(box)
		if i == TREE:
			_local[i] = Transform3D.IDENTITY
			continue
		var prop := (MODELS[i] as PackedScene).instantiate() as Node3D
		var part := prop.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		_meshes[i] = part.mesh
		_local[i] = prop.transform * part.transform
		prop.free()


func _process(_delta: float) -> void:
	var center := Vector2i((world.focus / CELL).floor())
	if center != _center:
		_center = center
		_pending.clear()
		for cell in _tiles.keys():
			if (cell - center).length_squared() > 13:
				_tiles[cell].queue_free()
				_tiles.erase(cell)
		for x in range(-2, 3):
			for z in range(-2, 3):
				var cell := center + Vector2i(x, z)
				if _offsets.has(cell) and not _tiles.has(cell):
					_pending.append(cell)
		_pending.sort_custom(func(a, b): return a.distance_squared_to(center) > b.distance_squared_to(center))
	if not _pending.is_empty():
		_install(_pending.pop_back())


func _install(cell: Vector2i) -> void:
	_archive.seek(_offsets[cell])
	var count := _archive.get_16()
	var records := _archive.get_buffer(count * RECORD)
	var tile := StaticBody3D.new()
	tile.collision_layer = 1
	tile.collision_mask = 0
	_tiles[cell] = tile
	for i in range(0, records.size(), RECORD):
		var p := Vector2(records.decode_float(i), records.decode_float(i + 4))
		var yaw := records.decode_float(i + 8)
		var kind := records[i + 12]
		var height: float = world.ground_height(p)
		if height < -1.0:
			continue
		var at := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, height, p.y))
		if kind == SHADE:
			_awning(tile, at)
			kind = BENCH
		if kind >= RACK:
			at.basis = _grade(p) * at.basis
		at.origin.y -= 0.025
		if kind != TREE:
			_solid(tile, at, _boxes[kind])
		var profile: StringName = CROWNS[posmod(hash(p), CROWNS.size())] if kind == TREE else &""
		var mesh := _mesh(tile, kind, profile)
		if kind == TREE:
			var grate := MeshInstance3D.new()
			grate.mesh = _grate
			grate.transform = Transform3D(_grade(p), at.origin)
			grate.visibility_range_end = 38
			grate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tile.add_child(grate)
			var variation := sin(p.x + p.y)
			at.basis = at.basis.rotated(Vector3.UP, variation * 0.48)
			var trunk := at
			trunk.basis *= Basis(Quaternion(Vector3.UP, TRUNKS[profile].normalized()))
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
	if cell == Vector2i((POLK / CELL).floor()):
		_polk_lamps(tile)
	add_child(tile)


func _mesh(tile: StaticBody3D, kind: int, profile: StringName = &"") -> MeshInstance3D:
	var mesh := _trees.create(profile) if kind == TREE else MeshInstance3D.new()
	if kind != TREE:
		mesh.mesh = _meshes[kind]
	mesh.lod_bias = 0.18
	mesh.visibility_range_end = 110 if kind <= LAMP else 62
	mesh.visibility_range_end_margin = 7
	tile.add_child(mesh)
	return mesh


func _polk_lamps(tile: StaticBody3D) -> void:
	var center := Vector3(POLK.x, world.ground_height(POLK), POLK.y)
	for offset: Vector2 in POLK_POLES:
		var p := POLK + offset
		var foot := Vector3(p.x, world.ground_height(p) - 0.025, p.y)
		var pole := Transform3D(Basis(Vector3.UP, -offset.angle()), foot)
		_solid(tile, pole, _boxes[LAMP])
		var fixture := pole.translated_local(Vector3.LEFT * 0.31)
		_mesh(tile, LAMP).transform = fixture * _local[LAMP]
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
func _awning(tile: StaticBody3D, at: Transform3D) -> void:
	var frame := Node3D.new()
	frame.transform = at
	tile.add_child(frame)
	var kit := Fitout.new(frame)
	kit.solids.collision_layer = 1
	kit.solids.collision_mask = 0
	var tint: String = CANVAS[absi(hash(at.origin)) % CANVAS.size()]
	for side in [-1, 1]:
		var x: float = side * 1.35
		var foot := at * Vector3(x, 0, -0.26)
		var bottom: float = world.ground_height(Vector2(foot.x, foot.z)) - foot.y - 0.04
		kit.solid("metal", Vector3(x, (3.04 + bottom) / 2, -0.26), Vector3(0.075, 3.04 - bottom, 0.075), "334042")
		kit.part("metal", Vector3(x, 2.57, 0.36), Vector3(0.045, 0.045, 1.38), "445152", "box", Vector3(-0.3, 0, 0))
	kit.part("metal", Vector3(0, 2.71, 1.01), Vector3(3.1, 0.06, 0.06), "334042")
	kit.part("fabric_leather_02", Vector3(0, 2.93, 0.35), Vector3(3.2, 0.05, 1.48), tint, "box", Vector3(0.23, 0, 0))
	kit.part("fabric_leather_02", Vector3(0, 2.64, 1.07), Vector3(3.2, 0.24, 0.035), tint)
	kit.part("fabric_leather_02", Vector3(0, 2.56, 1.09), Vector3(3.2, 0.018, 0.01), "ffedd1")
	kit.finish()
	for part in frame.find_children("*", "MultiMeshInstance3D", true, false):
		part.visibility_range_end = 100
		part.visibility_range_end_margin = 7
