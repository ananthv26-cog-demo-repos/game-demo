extends RefCounted

const NURSERY := preload("res://assets/models/props/street_tree.glb")
const LEAVES := preload("res://shaders/street_leaves.gdshader")
const LEAF_SURFACE := 1

var _trees: Dictionary[StringName, Mesh] = {}
var _foliage := ShaderMaterial.new()


func _init() -> void:
	var nursery := NURSERY.instantiate()
	for tree: MeshInstance3D in nursery.get_children():
		_trees[tree.name] = tree.mesh
	nursery.free()
	var leaves := _trees.values()[0].surface_get_material(LEAF_SURFACE) as StandardMaterial3D
	_foliage.shader = LEAVES
	_foliage.set_shader_parameter("leaf_map", leaves.albedo_texture)
	_foliage.set_shader_parameter("normal_map", leaves.normal_texture)
	_foliage.set_shader_parameter("arm_map", leaves.roughness_texture)
	_foliage.set_shader_parameter("metallic_factor", leaves.metallic)


func create(profile: StringName) -> MeshInstance3D:
	var tree := MeshInstance3D.new()
	tree.mesh = _trees[profile]
	tree.set_surface_override_material(LEAF_SURFACE, _foliage)
	tree.extra_cull_margin = 0.1
	return tree
