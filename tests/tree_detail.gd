extends SceneTree

const Sidewalks := preload("res://scenes/props/sidewalks.gd")
const Cluster := preload("res://scenes/world/districts/golden_gate_marina/cluster.gd")
const Materials := preload("res://scenes/props/tree_materials.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func _check_tree(wood: Material, leaves: Material, conifer: bool) -> void:
	if not (wood is ShaderMaterial and leaves is ShaderMaterial):
		_check(false, "Tree bypassed wind materials")
		return
	_check(wood.shader == Materials.BARK and leaves.shader == Materials.LEAVES, "Matched branch sway")
	_check(leaves.get_shader_parameter("conifer") == conifer, "Anchor flutter to the stem")
	for key in ["bark_map", "normal_map", "arm_map"]:
		var map: Texture2D = wood.get_shader_parameter(key)
		_check(map != null and map.get_width() >= 2048, "Near bark: " + key)
	var atlas: Texture2D = leaves.get_shader_parameter("leaf_map")
	_check(atlas != null and atlas.get_height() >= 1024, "Detailed leaf atlas")


func _run() -> void:
	var sidewalks := Sidewalks.new()
	var tile := StaticBody3D.new()
	var crowns := {}
	for profile in Sidewalks.CROWNS:
		var tree := sidewalks._mesh(tile, Sidewalks.TREE, profile)
		crowns[tree.mesh] = true
		_check_tree(tree.get_active_material(0), tree.get_active_material(1), false)
		_check(tree.mesh.surface_get_array_index_len(0) >= 60000, "Detailed trunk and limbs")
	_check(crowns.size() == 4, "Four distinct sidewalk crowns")
	var fall := preload("res://scenes/world/districts/golden_gate_marina/leaf_fall.gd").new()
	var source: Material = tile.get_child(0).mesh.surface_get_material(Materials.LEAF_SURFACE)
	fall.set_material_from(source)
	_check(fall.multimesh.mesh.surface_get_material(0).uv1_scale.y == 0.25,
		"Each falling leaf samples one atlas row")
	_check(source.uv1_scale.y == 1.0, "Keep full tree atlas")
	fall.free()
	tile.free()
	sidewalks.free()
	var cluster := Cluster.new()
	root.add_child(cluster)
	var original := Cluster.GROVE.instantiate()
	for species in ["Pine", "Cypress"]:
		var tree: Mesh = cluster.meshes[species]
		_check_tree(tree.surface_get_material(0), tree.surface_get_material(1), true)
		_check(tree.surface_get_array_index_len(0) >= 18000, "Sculpted grove roots and forks")
		_check(original.get_node(species).mesh.surface_get_material(1) is StandardMaterial3D,
			"Keep imported surfaces unchanged")
	for plant in ["Grass", "Bracken", "Oats"]:
		_check(cluster.meshes[plant] == original.get_node(plant).mesh, "Keep " + plant)
	original.free()
	cluster.free()
	print("Tree detail: ", failures, " failures.")
	quit(int(failures > 0))
