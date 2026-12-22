## Forward+: godot --resolution 1280x720 --fixed-fps 60 --script tests/mission_pavement.gd
extends SceneTree

const Presets := preload("res://scripts/core/environment_presets.gd")
const CORNER := Vector2(-2173.89, 3278.97)
const NEXT := Vector2(-2088.45, 3271.94)

var world := preload("res://scenes/world/sf_world.tscn").instantiate()
var camera := Camera3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Isolate the streamed tile so passing cars and pedestrians can't cover samples.
	var terrain := world.get_node("Terrain")
	terrain.owner = null
	world.remove_child(terrain)
	var sky := WorldEnvironment.new()
	sky.environment = preload("res://scenes/world/sf_cyberpunk_environment.tres")
	var sun := DirectionalLight3D.new()
	camera.fov = 64
	for node in [sky, sun, camera, terrain]:
		root.add_child(node)
	terrain.stream(world.data, CORNER)
	var failed := false
	for preset in [&"sf_golden_optimism", &"sf_dusk_rain", &"sf_midnight_neon", &"sf_coastal_fog"]:
		Presets.apply(sky, preset, sun)
		# Finish one distant mesh and leave the next partially built at the preset switch.
		for strip in ceili(float(terrain.SIDE - 1) / terrain.STRIP_ROWS):
			terrain.stream(world.data, CORNER)
		var wetness := 1.0 if preset == &"sf_dusk_rain" else 0.0
		for tile in terrain.get_children():
			if not tile.complete():
				continue
			if tile.surface.get_instance_shader_parameter(&"wetness") != wetness:
				push_error("Streamed tile missed preset: %s" % preset)
				failed = true
		for start in [22.0, -5.0]:
			var approaching: bool = start > 0.0
			camera.position = _at(start, -1.85 if approaching else 1.85, 1.65)
			camera.look_at(_at(5.0 if approaching else 12.0, 0.0, 0.3))
			for frame in 24:
				await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var contrast := _sample(image, 0.0) - _sample(image, 0.5)
			print("%s from %.1f m: stripe minus gap %.3f" % [preset, start, contrast])
			if contrast < 0.10:
				push_error("Crosswalk paint lost against reflected sky")
				failed = true
	world.free()
	quit(int(failed))


func _at(along: float, across: float, height := 0.0) -> Vector3:
	var east := CORNER.direction_to(NEXT)
	var p := CORNER + east * along - east.orthogonal() * across
	return Vector3(p.x, world.ground_height(p) + height, p.y)


func _sample(image: Image, offset: float) -> float:
	# Sample inside each bar or adjacent gap, away from antialiased edges.
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var total := 0.0
	for bar in range(-4, 5):
		for row in range(-3, 4):
			for col in range(-2, 3):
				var point := _at(8.5 + row * 0.25, bar + offset + col * 0.057)
				var pixel := Vector2i(camera.unproject_position(point) * scale)
				total += image.get_pixelv(pixel).get_luminance()
	return total / (9 * 7 * 5)
