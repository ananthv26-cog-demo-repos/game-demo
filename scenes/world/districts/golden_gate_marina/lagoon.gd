extends MeshInstance3D

# Only the landmark and its trees share this render layer. In particular the
# below-grade camera must not see the underside of the city or its own water.
const REFLECTED := 1 << 18
const LEVEL := -0.19
var mirror := Camera3D.new()
var buffer := SubViewport.new()
var source_env: Environment


func _ready() -> void:
	process_priority = 200
	buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	buffer.use_hdr_2d = true
	buffer.size = Vector2i(512, 288)
	add_child(buffer)
	mirror.cull_mask = REFLECTED
	# Follows the camera every rendered frame, not on the physics tick.
	mirror.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	mirror.far = 360
	buffer.add_child(mirror)
	var water := ShaderMaterial.new()
	water.shader = preload("lagoon.gdshader")
	water.set_shader_parameter("reflection", buffer.get_texture())
	water.set_shader_parameter("ripple", preload("res://assets/textures/bay/ripples.png"))
	water.set_shader_parameter("albedo", preload("res://assets/textures/bay/albedo.png"))
	water.set_shader_parameter("arm", preload("res://assets/textures/bay/arm.png"))
	material_override = water
	set_process(DisplayServer.get_name() != "headless")


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var distance := get_aabb().get_center().distance_to(to_local(camera.global_position)) if camera else INF
	material_override.set_shader_parameter("strength", 1.0 - smoothstep(190, 225, distance))
	if distance >= 225:
		buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	buffer.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	var env := camera.environment if camera.environment else get_world_3d().environment
	if env != source_env:
		source_env = env
		mirror.environment = null
		if env:
			var linear := env.duplicate() as Environment
			linear.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			linear.tonemap_exposure = 1.0
			linear.glow_enabled = false
			linear.ssil_enabled = false
			linear.ssr_enabled = false
			linear.sdfgi_enabled = false
			linear.ssao_enabled = false
			linear.volumetric_fog_enabled = false
			mirror.environment = linear
	var view := camera.get_camera_transform()
	var size := get_viewport().get_visible_rect().size
	buffer.size = Vector2i(512, maxi(1, roundi(512 * size.y / size.x)))
	view.origin.y = 2.0 * (global_position.y + LEVEL) - view.origin.y
	view.basis = Basis(-view.basis.x.bounce(Vector3.UP), view.basis.y.bounce(Vector3.UP),
		view.basis.z.bounce(Vector3.UP))
	mirror.global_transform = view
	mirror.fov = camera.fov
