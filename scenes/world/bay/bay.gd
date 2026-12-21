extends Node3D

const BOULDER := preload("res://assets/models/props/boulder_01.glb")
# X, Z and yaw at the toe of the DataSF shoreline. Local -Z faces open water.
const SHOALS := {
	"CrissyField": Vector3(-5200, -1279, 0),
	"EastBeach": Vector3(-4800, -1343, 0),
	"FortPoint": Vector3(-6598, -1603, -0.50),
	"AquaticPark": Vector3(-2198, -1827, -0.55),
	"Embarcadero": Vector3(446, 298, -0.78),
}

@export var boulder_material: ShaderMaterial
@export var bank_material: ShaderMaterial
var _fallback: MeshInstance3D
var _wave_time := 0.0
@onready var _surface: MeshInstance3D = $Surface


func _ready() -> void:
	var world := get_tree().get_first_node_in_group(&"sf_world")
	if world:
		var plane := world.get_node_or_null("Bay") as MeshInstance3D
		if plane and plane.visible:
			_fallback = plane
			_fallback.hide()

	var model := BOULDER.instantiate()
	var rock := (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	model.free()
	var hull := rock.create_convex_shape(true, true)
	var bed := _build_bank()
	var bank_shape := bed.create_trimesh_shape()
	for site in SHOALS:
		var anchor: Vector3 = SHOALS[site]
		var shoal := StaticBody3D.new()
		shoal.name = site
		shoal.position = Vector3(anchor.x, _surface.position.y, anchor.y)
		shoal.rotation.y = anchor.z
		shoal.collision_mask = 0
		add_child(shoal)
		_place(shoal, bed, bank_material, Transform3D.IDENTITY, bank_shape)
		_scatter_rocks(shoal, rock, hull)


func _process(delta: float) -> void:
	# Using TIME for vertex displacement makes TAA drag the seabed along with the swell.
	_wave_time += delta
	_surface.set_instance_shader_parameter("wave_time", _wave_time)


func _exit_tree() -> void:
	if is_instance_valid(_fallback):
		_fallback.show()


func _bed(x: float, z: float) -> float:
	var edge := Vector2(x / 13.0, z / 7.0).length()
	return -0.77 + 0.19 * z + 0.09 * sin(2.4 * x + z) + 0.05 * sin(3.7 * z) \
			- 5.5 * smoothstep(0.56, 0.99, edge)


func _build_bank() -> ArrayMesh:
	var bank := PlaneMesh.new()
	bank.size = Vector2(26, 14)
	bank.subdivide_width = 103
	bank.subdivide_depth = 55
	var arrays := bank.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in points.size():
		var p := points[i]
		points[i].y = _bed(p.x, p.z)
		normals[i] = Vector3(
			_bed(p.x - 0.1, p.z) - _bed(p.x + 0.1, p.z), 0.2,
			_bed(p.x, p.z - 0.1) - _bed(p.x, p.z + 0.1)
		).normalized()
		uvs[i] = Vector2(p.x, p.z) / 2.4
	var bed := ArrayMesh.new()
	bed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return bed


func _scatter_rocks(shoal: StaticBody3D, rock: Mesh, hull: Shape3D) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = shoal.name.hash()
	# A broken row of exposed riprap with smaller, submerged fragments offshore.
	for i in 48:
		var x := random.randf_range(-7.0, 7.0)
		var z := random.randf_range(-2.8, 2.2)
		var size := random.randf_range(0.18, 0.56)
		if i < 9:
			x = (i - 4) * 1.55
			z = random.randf_range(-0.6, 1.5)
			size = random.randf_range(0.76, 1.42)
		var base := Vector3(x, _bed(x, z) - size * 0.12, z)
		var yaw := random.randf_range(0, TAU) + (i % 2) * 1.8
		var basis := Basis(Vector3.UP, yaw)
		basis = basis.scaled(Vector3(1.0, random.randf_range(0.8, 1.25), 1.0) * size)
		_place(shoal, rock, boulder_material, Transform3D(basis, base), hull if size > 0.44 else null)


func _place(parent: StaticBody3D, mesh: Mesh, material: Material, pose: Transform3D, shape: Shape3D) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.transform = pose
	instance.visibility_range_end = 160.0
	parent.add_child(instance)
	if shape:
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.transform = pose
		parent.add_child(collision)
