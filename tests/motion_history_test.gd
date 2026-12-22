## Rendered regression: godot --resolution 1280x720 --fixed-fps 60 --script res://tests/motion_history_test.gd
extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not root.use_taa:
		push_error("Motion history regression requires TAA")
		quit(1)
		return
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
	var bleed: Array[float] = []
	for enabled in [false, true]:
		motion.enabled = enabled
		var trail := 0.0
		var inside := 0.0
		for frame in 48:
			# Move a black edge six pixels per frame over a white background.
			var offset := (frame - 47) * 6
			panel.position = Vector3(0.5 + offset * camera.size / root.size.y, 0, -2)
			await RenderingServer.frame_post_draw
			if frame >= 32:
				var image := root.get_texture().get_image()
				var center := image.get_size() / 2
				trail += 1.0 - image.get_pixel(center.x + offset - 1, center.y).r
				inside += image.get_pixel(center.x + offset, center.y).r
		residual.append(trail / 16)
		bleed.append(inside / 16)
	print("Mean darkness behind edge: stock %.3f, selective %.3f" % residual)
	print("Mean brightness inside edge: stock %.3f, selective %.3f" % bleed)
	if bleed[1] > bleed[0] + 0.05:
		push_error("Background bled into the moving panel")
		quit(1)
		return
	if residual[1] >= residual[0] * 0.85:
		push_error("Expected less trailing behind the moving panel with TAA still enabled")
		quit(1)
		return

	# A fingertip-sized strip accelerates by one pixel between frames. Its
	# trailing texel and the newly exposed background share a history sample.
	var unit := camera.size / root.size.y
	world.environment.background_color = Color.BLACK
	material.albedo_color = Color.WHITE
	panel.scale.x = 12 * unit
	var left := -180
	var finger := 0.0
	var echo := 0.0
	for frame in 48:
		left += 7 + frame % 2
		panel.position.x = (left + 6) * unit
		await RenderingServer.frame_post_draw
		if frame >= 32:
			var image := root.get_texture().get_image()
			var edge := image.get_size() / 2 + Vector2i(left, 0)
			finger += image.get_pixel(edge.x, edge.y).r
			echo += image.get_pixel(edge.x - 1, edge.y).r
	print("Accelerating strip: inside %.3f, outside %.3f" % [finger / 16, echo / 16])
	if finger / 16 < 0.9 or echo / 16 > 0.6:
		push_error("Fast edge darkened or left an afterimage")
		quit(1)
		return
	panel.scale.x = 1.0
	world.environment.background_color = Color.WHITE

	# Track a red foreground object while a high-variance gray surface moves behind it.
	var ground := MeshInstance3D.new()
	ground.mesh = QuadMesh.new()
	ground.scale = Vector3(20, 10, 1)
	ground.position.z = -3
	var gray := ShaderMaterial.new()
	gray.shader = Shader.new()
	gray.shader.code = """
		shader_type spatial;
		render_mode unshaded;
		void fragment() {
			ALBEDO = vec3(0.15 + 0.7 * fract(sin(dot(UV, vec2(47.0, 37.0))) * 2000.0));
		}
	"""
	ground.material_override = gray
	root.add_child(ground)
	material.albedo_color = Color.RED
	var stains: Array[float] = []
	for enabled in [false, true]:
		motion.enabled = enabled
		var stain := 0.0
		for frame in 48:
			camera.position.x = (frame - 47) * 6 * camera.size / root.size.y
			panel.position.x = camera.position.x + 0.5
			await RenderingServer.frame_post_draw
			if frame >= 32:
				var image := root.get_texture().get_image()
				var center := image.get_size() / 2
				for x in range(2, 30):
					var pixel := image.get_pixel(center.x - x, center.y)
					stain += absf(pixel.r - pixel.g)
		stains.append(stain / (16 * 28))
	print("Mean red trail on gray: stock %.3f, selective %.3f" % stains)
	if stains[1] >= stains[0] * 0.5:
		push_error("Expected less color bleed with the camera following the panel")
		quit(1)
		return

	# Ferry walkers cross stationary, textured pavement at roughly a pixel
	# per frame. Measure the wake past the shared antialiased edge.
	material.albedo_color = Color(0.02, 0.36, 0.6)
	panel.scale.y = 10.0
	for step in [0.6, 1.4]:
		var trail := 0.0
		var border := 0.0
		var inside := 0.0
		var count := 0
		for frame in 64:
			var offset: float = (frame - 63) * step
			panel.position.x = 0.5 + offset * camera.size / root.size.y
			await RenderingServer.frame_post_draw
			if frame < 48:
				continue
			var image := root.get_texture().get_image()
			var edge := image.get_size() / 2 + Vector2i(roundi(offset), 0)
			for x in range(2, 9):
				# The horizontal probe is valid even close to the top edge.
				var top := image.get_pixel(edge.x - x, 2)
				border += absf(top.b - top.r)
				for row in range(-32, 32):
					var pixel := image.get_pixel(edge.x - x, edge.y + row)
					trail += absf(pixel.b - pixel.r)
					inside += image.get_pixel(edge.x + x, edge.y + row).r
					count += 1
		border /= 16 * 7
		print("Walk %.1f px/frame: trail %.4f, border %.4f, inside red %.4f" % [
			step, trail / count, border, inside / count])
		if trail / count > 0.04 or border > 0.04 or inside / count > 0.05:
			push_error("Slow edge left a colored trail or picked up the pavement")
			quit(1)
			return
	quit()
