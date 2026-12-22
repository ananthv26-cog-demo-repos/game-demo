extends Node
## Builds the pipelines of each streamed finish on a worker thread behind the arrival card. The
## first use of a shader stalls the renderer for up to a second, which otherwise lands mid-drive.
## A mesh created off the render thread waits there for its base pipelines, so the window keeps
## drawing; draw() then builds what is left, a frame apart. Pipelines depend on shader features and
## vertex layouts, not textures.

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

const EFFECTS := [&"ssao_enabled", &"ssil_enabled", &"ssr_enabled", &"sdfgi_enabled",
		&"volumetric_fog_enabled", &"glow_enabled"]

# Releasing a built-in material's last user also discards its compiled shader.
var materials: Array[Material] = []
var meshes: Array[Mesh] = []
## Finishes that Fitout and the gardens also draw as tinted MultiMesh batches.
var tinted: Array[Material] = []
## Fraction of the swatches built so far.
var progress := 0.0
var done := false
static var _running := -1


func _ready() -> void:
	for entry in SHADERS:
		var mat := ShaderMaterial.new()
		mat.shader = entry[0]
		_add(mat, entry[1])
		await get_tree().process_frame
	_add(LEASH.material, [0])
	await _built_in()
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
				_add(shrubs, [0])
				tinted.append(shrubs)
		meshes.append(tree.mesh)
	nursery.free()
	await get_tree().process_frame
	await get_tree().process_frame
	await off_thread(get_tree(), _build)
	done = true
	finished.emit()


static func off_thread(tree: SceneTree, work: Callable) -> void:
	_running = WorkerThreadPool.add_task(work)
	while not WorkerThreadPool.is_task_completed(_running):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(_running)
	_running = -1


## Resolves once the worker pool has started every pipeline queued so far. Until then a frame that
## needs the pool, or a new pipeline of its own, would wait for them all.
static func settle(tree: SceneTree) -> void:
	for i in 2:
		await tree.process_frame
	var barrier := WorkerThreadPool.add_task(func() -> void: pass, true)
	while not WorkerThreadPool.is_task_completed(barrier):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(barrier)


## Quitting while pipelines are still queued deadlocks Godot 4.4's worker pool, so wait for the
## queue to empty first. The pool starts queued work in order. Work still using a node or scene must
## finish too, before they are freed.
static func drain(builder: Thread = null) -> void:
	var last := WorkerThreadPool.add_task(func() -> void: pass)
	while (not WorkerThreadPool.is_task_completed(last) or (builder and builder.is_alive())
			or (_running != -1 and not WorkerThreadPool.is_task_completed(_running))):
		RenderingServer.force_sync()
		OS.delay_msec(5)
	WorkerThreadPool.wait_for_task_completion(last)
	if _running != -1:
		WorkerThreadPool.wait_for_task_completion(_running)
		_running = -1


func _build() -> void:
	for i in meshes.size():
		rebuild(meshes[i])
		progress = (i + 1.0) / meshes.size()


## Creating a mesh off the main thread waits there for its shaders and base pipelines.
static func rebuild(mesh: Mesh) -> void:
	for surface in mesh.get_surface_count():
		var data := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
		data.erase("lods")
		data.erase("blend_shape_data")
		RenderingServer.free_rid(RenderingServer.mesh_create_from_surfaces([data]))


## Draws each finish once in the city's own view, a frame apart, for the variants that only a real
## draw builds. Call it once the city renders behind the card.
func draw(report := Callable()) -> void:
	var swatches := _swatches()
	for swatch in swatches:
		# Never culled, so the arrival camera draws it wherever it faces.
		swatch.extra_cull_margin = 16384
		add_child(swatch)
		if report:
			report.call(float(get_child_count()) / swatches.size())
		await _drawn()
	await _drawn()
	for swatch in get_children():
		swatch.free()
	meshes.clear()
	tinted.clear()


## A minimized window processes frames without drawing them, so wait for a drawn one.
func _drawn() -> void:
	var before := Engine.get_frames_drawn()
	await get_tree().process_frame
	while Engine.get_frames_drawn() == before and DisplayServer.get_name() != "headless":
		await get_tree().process_frame


func _swatches() -> Array[GeometryInstance3D]:
	var swatches: Array[GeometryInstance3D] = []
	for mesh in meshes:
		var swatch := MeshInstance3D.new()
		swatch.mesh = mesh
		swatches.append(swatch)
	for mat in tinted:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = _triangle(0)
		batch.instance_count = 1
		batch.set_instance_color(0, Color.WHITE)
		var swatch := MultiMeshInstance3D.new()
		swatch.multimesh = batch
		swatch.material_override = mat
		swatches.append(swatch)
	return swatches


## Built-in materials generate their shaders on the main thread as the frame ends, so make one a frame.
func _built_in() -> void:
	var kit := Fitout.new(Node3D.new())
	for key in ["concrete", "metal", "diffuser/ffffff"]:
		var world_mapped := kit._finish_material(key)
		_add(world_mapped, [0, PACKED])
		tinted.append(world_mapped)
		await get_tree().process_frame
		# Luz carries the same finishes on a moving airframe.
		var local := world_mapped.duplicate() as StandardMaterial3D
		local.uv1_world_triplanar = false
		_add(local, [0])
		tinted.append(local)
		await get_tree().process_frame
	kit.finish()
	kit.parent.free()
	var picture := kit._finish_material("diffuser/ffffff")
	picture.uv1_triplanar = false
	picture.uv1_world_triplanar = false
	_add(picture, [0])
	await get_tree().process_frame
	var poster := StandardMaterial3D.new()
	poster.normal_enabled = true
	poster.emission_enabled = true
	_add(poster, [0])
	await get_tree().process_frame
	var soil := StandardMaterial3D.new()
	soil.normal_enabled = true
	soil.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	soil.vertex_color_use_as_albedo = true
	_add(soil, [COLOR])
	await get_tree().process_frame
	var palm := StandardMaterial3D.new()
	palm.normal_enabled = true
	palm.vertex_color_use_as_albedo = true
	palm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add(palm, [COLOR])
	await get_tree().process_frame


func _add(mat: Material, layouts: Array) -> void:
	materials.append(mat)
	for layout: int in layouts:
		var mesh := _triangle(layout)
		mesh.surface_set_material(0, mat)
		meshes.append(mesh)


static func _triangle(layout: int) -> ArrayMesh:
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


## A tiny private view with the city's lighting features. The renderer queues a mesh's pipelines for
## the features in use when it loads, so draw this before loading the city.
static func lighting_view(taa: bool) -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(64, 64)
	view.own_world_3d = true
	view.use_taa = taa
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var surroundings := WorldEnvironment.new()
	surroundings.environment = preload("res://scenes/world/sf_cyberpunk_environment.tres")
	view.add_child(surroundings)
	var sun := DirectionalLight3D.new()
	view.add_child(sun)
	preload("res://scripts/core/environment_presets.gd").apply(surroundings, &"sf_golden_optimism", sun)
	view.add_child(Camera3D.new())
	for effect in EFFECTS:
		view.set_meta(effect, surroundings.environment.get(effect))
		surroundings.environment.set(effect, false)
	return view


## Turns the view's effects on one a frame, since each builds its shaders when first drawn.
static func light(view: SubViewport, loaded: Array[Mesh]) -> void:
	var environment := (view.get_child(0) as WorldEnvironment).environment
	# The first frame starts building the extra variants of every shader loaded so far.
	for i in 2:
		await view.get_tree().process_frame
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await off_thread(view.get_tree(), func() -> void: loaded.map(rebuild))
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for effect in EFFECTS:
		await view.get_tree().process_frame
		environment.set(effect, view.get_meta(effect))
	await view.get_tree().process_frame
	(view.get_child(1) as DirectionalLight3D).shadow_enabled = true
	# Bounced light builds its last shaders several frames in.
	for i in 8:
		await view.get_tree().process_frame
