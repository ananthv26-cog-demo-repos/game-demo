extends Node3D
## Draws one swatch of each streamed finish behind the arrival card. The first use of
## a shader stalls the renderer for up to a second, which otherwise lands mid-drive.
## Shaders compile per feature set and pipelines per vertex layout; textures don't matter.

signal finished

const Fitout := preload("res://scenes/interiors/fitout.gd")
const TREES := preload("res://assets/models/props/street_tree.glb")
const LEASH: CylinderMesh = preload("res://scripts/npc/leash.tres")
const COLOR := Mesh.ARRAY_FORMAT_COLOR
const UV2 := Mesh.ARRAY_FORMAT_TEX_UV2
const PACKED := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
# Each shader with the vertex layouts its district draws.
const SHADERS := [
	[preload("res://scenes/world/street_faces.gdshader"), [COLOR | UV2]],
	[preload("res://scenes/world/districts/soma_mission/frontage.gdshader"), [COLOR]],
	[preload("res://scenes/world/districts/soma_mission/lawn.gdshader"), [COLOR]],
	[preload("res://scenes/world/districts/north_beach_russian_hill/blocks.gdshader"), [COLOR | UV2]],
	[preload("res://scenes/world/districts/north_beach_russian_hill/avenue.gdshader"), [0]],
	[preload("res://shaders/lookdev_storefront.gdshader"), [0, PACKED]],
	[preload("res://scenes/props/tree_grate.gdshader"), [0]],
]

# Releasing a built-in material's last user also discards its compiled shader.
var materials: Array[Material] = []
var _swatches: Array[GeometryInstance3D] = []


func _ready() -> void:
	for entry in SHADERS:
		var mat := ShaderMaterial.new()
		mat.shader = entry[0]
		_add(mat, entry[1])
	_add(LEASH.material, [0])
	_built_in()
	var nursery := TREES.instantiate()
	for tree: MeshInstance3D in nursery.get_children():
		for i in tree.mesh.get_surface_count():
			var leaves := tree.mesh.surface_get_material(i) as StandardMaterial3D
			materials.append(leaves)
			if leaves and leaves.resource_name.to_lower().ends_with("leaves"):
				# North Beach gardens reuse the canopy finish on vertex-tinted shrub batches.
				var shrubs := leaves.duplicate() as StandardMaterial3D
				shrubs.vertex_color_use_as_albedo = true
				shrubs.emission_enabled = false
				_add(shrubs, [], true)
		_queue(tree.mesh)
	nursery.free()
	_draw()


func _built_in() -> void:
	var kit := Fitout.new(self)
	for key in ["concrete", "metal", "diffuser/ffffff"]:
		var world_mapped := kit._finish_material(key)
		_add(world_mapped, [0, PACKED], true)
		# Luz carries the same finishes on a moving airframe.
		var local := world_mapped.duplicate() as StandardMaterial3D
		local.uv1_world_triplanar = false
		_add(local, [0], true)
	kit.finish()
	var picture := kit._finish_material("diffuser/ffffff")
	picture.uv1_triplanar = false
	picture.uv1_world_triplanar = false
	_add(picture, [0])
	var poster := StandardMaterial3D.new()
	poster.normal_enabled = true
	poster.emission_enabled = true
	_add(poster, [0])
	var soil := StandardMaterial3D.new()
	soil.normal_enabled = true
	soil.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	soil.vertex_color_use_as_albedo = true
	_add(soil, [COLOR])
	var palm := StandardMaterial3D.new()
	palm.normal_enabled = true
	palm.vertex_color_use_as_albedo = true
	palm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add(palm, [COLOR])


func _add(mat: Material, layouts: Array, instanced := false) -> void:
	materials.append(mat)
	for layout: int in layouts:
		var mesh := _triangle(layout)
		mesh.surface_set_material(0, mat)
		_queue(mesh)
	if instanced:
		# Fitout batches draw tinted MultiMesh instances, which need their own pipelines.
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = _triangle(0)
		batch.instance_count = 1
		batch.set_instance_color(0, Color.WHITE)
		var swatch := MultiMeshInstance3D.new()
		swatch.multimesh = batch
		swatch.material_override = mat
		_queue_instance(swatch)


func _queue(mesh: Mesh) -> void:
	var swatch := MeshInstance3D.new()
	swatch.mesh = mesh
	_queue_instance(swatch)


func _queue_instance(swatch: GeometryInstance3D) -> void:
	# Never culled, so the arrival camera draws it wherever it faces.
	swatch.extra_cull_margin = 16384
	_swatches.append(swatch)


func _triangle(layout: int) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0.01, 0, 0), Vector3(0, 0.01, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	if layout & COLOR:
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	if layout & UV2:
		arrays[Mesh.ARRAY_TEX_UV2] = arrays[Mesh.ARRAY_TEX_UV]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, layout & PACKED)
	return mesh


func _draw() -> void:
	# One per frame keeps the window responsive on a first launch.
	for swatch in _swatches:
		add_child(swatch)
		await get_tree().process_frame
	await get_tree().process_frame
	for swatch in _swatches:
		swatch.queue_free()
	_swatches.clear()
	finished.emit()
