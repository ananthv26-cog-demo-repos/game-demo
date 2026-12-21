## Rendered regression: godot --resolution 1280x720 --fixed-fps 60 --script res://tests/motion_history_test.gd
extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 7.2
	root.add_child(camera)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color.WHITE
	world.compositor = Compositor.new()
	var motion := preload("res://scenes/world/motion_history.gd").new()
	world.compositor.compositor_effects = [motion]
	root.add_child(world)
	var panel := MeshInstance3D.new()
	panel.mesh = QuadMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color.BLACK
	panel.material_override = material
	root.add_child(panel)
	var residual: Array[float] = []
	for enabled in [false, true]:
		motion.enabled = enabled
		var trail := 0.0
		for frame in 48:
			# Move a black edge six pixels per frame over a white background.
			var offset := (frame - 47) * 6
			panel.position = Vector3(0.5 + offset * camera.size / root.size.y, 0, -2)
			await RenderingServer.frame_post_draw
			if frame >= 32:
				var image := root.get_texture().get_image()
				var center := image.get_size() / 2
				trail += 1.0 - image.get_pixel(center.x + offset - 1, center.y).r
		residual.append(trail / 16)
	print("Mean darkness behind edge: stock %.3f, selective %.3f" % residual)
	if residual[1] >= residual[0] * 0.85:
		push_error("Expected less trailing behind the moving panel with TAA still enabled")
		quit(1)
		return
	quit()
