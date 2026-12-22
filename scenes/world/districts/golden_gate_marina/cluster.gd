extends StaticBody3D

const KIT := preload("res://assets/models/props/marina_kit.glb")
const GROVE := preload("res://assets/models/props/presidio_grove.glb")
const TreeMaterials := preload("res://scenes/props/tree_materials.gd")
const CONIFERS := ["Pine", "Cypress"]
const BENCH := preload("res://assets/models/props/bay_transit_bench.glb")
const LAMP := preload("res://assets/models/props/coastal_wayfinder_lamp.glb")
const BINS := preload("res://assets/models/props/three_stream_recycling_station.glb")
const FINISH := preload("res://scripts/water/launch_model.gd")
var meshes := {}
var batches := {}
var rng := RandomNumberGenerator.new()
var lamps: Array[OmniLight3D] = []
@onready var world: Node = get_tree().get_first_node_in_group(&"sf_world")


func _ready() -> void:
	collision_mask = 0
	rng.seed = 1937
	for scene in [KIT, GROVE]:
		var kit: Node = scene.instantiate()
		for part in kit.get_children():
			meshes[String(part.name)] = part.mesh
		kit.free()
	var canopy := TreeMaterials.new(meshes["Pine"], true)
	for species in CONIFERS:
		meshes[species] = canopy.batched(meshes[species])
	build()
	if not lamps.is_empty():
		world.clock.minute_changed.connect(_light_lamps)
		_light_lamps(world.clock.weekday, world.clock.minute)
	flush_batches()


func flush_batches() -> void:
	for key in batches:
		var batch := MultiMesh.new()
		batch.mesh = meshes[key[0]]
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.instance_count = batches[key].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i, batches[key][i])
		var field := MultiMeshInstance3D.new()
		field.multimesh = batch
		if key[0] in CONIFERS:
			field.extra_cull_margin = 0.22
			field.lod_bias = 0.25
		field.visibility_range_end = key[1]
		field.visibility_range_end_margin = 5
		if key[1] < 60:
			field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(field)
	batches.clear()


func build() -> void:
	pass


func site(x: float, z: float) -> Vector3:
	return Vector3(x, world.ground_height(Vector2(x, z)), z)


func place(kind: String, at: Vector3, yaw := 0.0, size := 1.0, distance := 750) -> void:
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size)
	# Each MultiMesh shares one LOD and culling box across the whole cell.
	var cell := mini(48 if kind in CONIFERS else 96, distance / 2)
	var key := [kind, distance, floori(at.x / cell), floori(at.z / cell)]
	batches.get_or_add(key, []).append(Transform3D(basis, at))


func solid(at: Vector3, size: Vector3, yaw := 0.0, pitch := 0.0) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	shape.position = at
	shape.rotation = Vector3(pitch, yaw, 0)
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	add_child(shape)
	return shape


func slab(at: Vector3, size: Vector3, yaw := 0.0, pitch := 0.0, material: Material = null) -> void:
	var deck := MeshInstance3D.new()
	deck.mesh = BoxMesh.new()
	deck.mesh.size = size
	deck.material_override = material if material else FINISH.finish(Color("b7a996"))
	solid(at, size, yaw, pitch).add_child(deck)


func furnishing(scene: PackedScene, at: Vector3, yaw: float, size: Vector3) -> void:
	var prop := scene.instantiate() as Node3D
	prop.position = at
	prop.rotation.y = yaw
	for part in prop.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = 128
	add_child(prop)
	if scene == LAMP:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(-0.76, 4.88, 0)
		lamp.light_color = Color("#ffdbad")
		lamp.light_volumetric_fog_energy = 0.15
		lamp.omni_range = 11
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 48
		lamp.distance_fade_length = 24
		prop.add_child(lamp)
		lamps.append(lamp)
	solid(at + Vector3.UP * size.y / 2, size, yaw)


func _light_lamps(_day: int, _minute: int) -> void:
	for lamp in lamps:
		lamp.light_energy = 3.6 * world.clock.night_fraction()
