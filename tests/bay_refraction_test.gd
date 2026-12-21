## Run with a real renderer: godot --path . --resolution 1280x720 --fixed-fps 30 --script res://tests/bay_refraction_test.gd
extends SceneTree

const SHORE := preload("res://scenes/test/bay_shallows.tscn")
# Normalized patches on the exposed central crest and the submerged right-hand ridge.
const CREST := Rect2(0.32, 0.40, 0.13, 0.11)
const RIDGE := Rect2(0.71, 0.50, 0.18, 0.20)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := SHORE.instantiate()
	root.add_child(scene)
	var water: MeshInstance3D = scene.get_node("BayShallows/Surface")
	# Disable history so an A/B change cannot persist in the next frame.
	root.use_taa = false
	scene.get_node("WorldEnvironment").environment.volumetric_fog_temporal_reprojection_enabled = false
	for frame in 20:
		await RenderingServer.frame_post_draw
	Engine.time_scale = 0.0
	water.set_instance_shader_parameter("refraction", 0.0)
	await RenderingServer.frame_post_draw
	var flat := root.get_texture().get_image()
	water.set_instance_shader_parameter("refraction", 1.0)
	await RenderingServer.frame_post_draw
	var bent := root.get_texture().get_image()
	Engine.time_scale = 1.0
	for frame in 18:
		await RenderingServer.frame_post_draw
	var later := root.get_texture().get_image()
	var dry := _difference(flat, bent, CREST)
	var wet := _difference(flat, bent, RIDGE)
	var motion := _difference(bent, later, RIDGE)
	print("Shallows mean luminance change: dry %.5f, refracted %.5f, moving %.5f" % [dry, wet, motion])
	if dry > 0.005 or wet < 0.01 or motion < 0.01:
		push_error("Expected a stable exposed crest and a moving refracted ridge")
		quit(1)
	else:
		quit()


func _difference(a: Image, b: Image, patch: Rect2) -> float:
	var total := 0.0
	for y in 48:
		for x in 48:
			var uv := patch.position + patch.size * Vector2(x, y) / 48.0
			var point := Vector2i(uv * Vector2(a.get_size()))
			total += absf(a.get_pixelv(point).get_luminance() - b.get_pixelv(point).get_luminance())
	return total / (48 * 48)
