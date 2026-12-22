extends RefCounted

const NURSERY := preload("res://assets/models/props/street_tree.glb")
const TreeMaterials := preload("tree_materials.gd")
const LEAF_SURFACE := TreeMaterials.LEAF_SURFACE

var _trees: Dictionary[StringName, Mesh] = {}
var _shadow_proxies: Dictionary[StringName, ArrayMesh] = {}
var _materials: TreeMaterials


func _init() -> void:
	var nursery := NURSERY.instantiate()
	for tree: MeshInstance3D in nursery.get_children():
		_trees[tree.name] = tree.mesh
	nursery.free()
	_materials = TreeMaterials.new(_trees[&"Spreading"])


func _build_shadow_proxy(source: Mesh) -> ArrayMesh:
	var leaf_arr: Array = source.surface_get_arrays(LEAF_SURFACE)
	var verts: PackedVector3Array = leaf_arr[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = leaf_arr[Mesh.ARRAY_INDEX]
	var aabb := AABB(verts[0], Vector3.ZERO)
	for v: Vector3 in verts:
		aabb = aabb.expand(v)
	var center := aabb.get_center()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.22
	cyl.height = maxf(center.y, 1.0)
	cyl.radial_segments = 6
	cyl.rings = 1
	st.append_from(cyl, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, cyl.height * 0.5, 0.0)))
	st.deindex()
	# Subsample real leaf triangles (~1 in 10) so distant shadows stay dappled without a solid sphere.
	var tri_count := indices.size() / 3 if indices.size() > 0 else verts.size() / 3
	var step := 10
	for t in range(0, tri_count, step):
		var i0 := indices[t * 3] if indices.size() > 0 else t * 3
		var i1 := indices[t * 3 + 1] if indices.size() > 0 else t * 3 + 1
		var i2 := indices[t * 3 + 2] if indices.size() > 0 else t * 3 + 2
		st.add_vertex(verts[i0])
		st.add_vertex(verts[i1])
		st.add_vertex(verts[i2])
	return st.commit()


func create(profile: StringName, distant_shadow_proxy := false) -> MeshInstance3D:
	var tree := MeshInstance3D.new()
	tree.mesh = _trees[profile]
	_materials.apply(tree)
	if distant_shadow_proxy:
		tree.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var near_shadow := MeshInstance3D.new()
		near_shadow.mesh = _trees[profile]
		_materials.apply(near_shadow)
		near_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		near_shadow.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		near_shadow.visibility_range_end = 55.0
		tree.add_child(near_shadow)
		var far_shadow := MeshInstance3D.new()
		if not _shadow_proxies.has(profile):
			_shadow_proxies[profile] = _build_shadow_proxy(tree.mesh)
		far_shadow.mesh = _shadow_proxies[profile]
		far_shadow.custom_aabb = _trees[profile].get_aabb()
		far_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		far_shadow.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		far_shadow.visibility_range_begin = 54.5
		far_shadow.visibility_range_end = 175.0
		tree.add_child(far_shadow)
	return tree
