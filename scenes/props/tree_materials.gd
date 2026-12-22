extends RefCounted

const BARK := preload("res://shaders/tree_bark.gdshader")
const LEAVES := preload("res://shaders/street_leaves.gdshader")
const LEAF_SURFACE := 1

var bark := ShaderMaterial.new()
var foliage := ShaderMaterial.new()


func _init(sample: Mesh, conifer := false) -> void:
	var wood := sample.surface_get_material(0) as StandardMaterial3D
	bark.shader = BARK
	bark.set_shader_parameter("bark_map", wood.albedo_texture)
	bark.set_shader_parameter("normal_map", wood.normal_texture)
	bark.set_shader_parameter("arm_map", wood.roughness_texture)
	var leaves := sample.surface_get_material(LEAF_SURFACE) as StandardMaterial3D
	foliage.shader = LEAVES
	foliage.set_shader_parameter("leaf_map", leaves.albedo_texture)
	foliage.set_shader_parameter("normal_map", leaves.normal_texture)
	foliage.set_shader_parameter("arm_map", leaves.roughness_texture)
	foliage.set_shader_parameter("metallic_factor", leaves.metallic)
	foliage.set_shader_parameter("conifer", conifer)


func apply(tree: MeshInstance3D) -> void:
	tree.set_surface_override_material(0, bark)
	tree.set_surface_override_material(LEAF_SURFACE, foliage)
	tree.extra_cull_margin = 0.2


func batched(source: Mesh) -> Mesh:
	# MultiMesh batches cannot override individual surfaces on the instance.
	var mesh := source.duplicate() as Mesh
	mesh.surface_set_material(0, bark)
	mesh.surface_set_material(LEAF_SURFACE, foliage)
	return mesh
