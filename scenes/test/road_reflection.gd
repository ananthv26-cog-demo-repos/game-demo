extends SubViewport

var source: Camera3D
var mirror: Camera3D


func bind(asphalt: ShaderMaterial, camera: Camera3D, rain: GPUParticles3D) -> void:
	rain.visibility_changed.connect(_set_weather.bind(asphalt, rain))
	_set_weather(asphalt, rain)
	if DisplayServer.get_name() == "headless":
		return
	source = camera
	process_priority = 10
	use_hdr_2d = true
	mirror = Camera3D.new()
	mirror.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	mirror.set_cull_mask_value(2, false)
	add_child(mirror)
	source.get_world_3d().changed.connect(_sync_environment, CONNECT_DEFERRED)
	_sync_environment()
	asphalt.set_shader_parameter("reflection_map", get_texture())


func _sync_environment() -> void:
	var environment := source.get_world_3d().environment
	if environment == null:
		mirror.environment = null
		return
	# Keep radiance linear until the main camera applies exposure and bloom.
	mirror.environment = environment.duplicate() as Environment
	mirror.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	mirror.environment.tonemap_exposure = 1.0
	mirror.environment.glow_enabled = false
	mirror.environment.ssil_enabled = false


func _set_weather(asphalt: ShaderMaterial, rain: GPUParticles3D) -> void:
	asphalt.set_shader_parameter("wetness", 1.0 if rain.visible else 0.0)
	var enabled := rain.visible and DisplayServer.get_name() != "headless"
	render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED
	set_process(enabled)


func _process(_delta: float) -> void:
	var target := Vector2i(source.get_viewport().get_visible_rect().size * 0.5)
	if size != target:
		size = target
	var road := get_parent() as Node3D
	var normal := road.global_basis.y
	var plane := Plane(normal, road.global_position)
	var view := source.get_global_transform_interpolated()
	# Flip one reflected axis to keep a right-handed camera, undo in the shader.
	mirror.global_transform = Transform3D(Basis(
		-view.basis.x.bounce(normal), view.basis.y.bounce(normal), view.basis.z.bounce(normal)
	), view.origin - 2.0 * plane.distance_to(view.origin) * normal)
	mirror.fov = source.fov
	mirror.far = source.far
