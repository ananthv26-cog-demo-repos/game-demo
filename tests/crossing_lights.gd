extends SceneTree

const SF := preload("res://scenes/world/sf_world.tscn")
const CrossingLight := preload("res://scenes/props/crossing_light.gd")
const POLK := Vector2(-2379.98, -147.56)
const HYDE := Vector2(-2194.49, -819.92)
const NORTH := Vector2(-0.163578, -0.98653)
var world := SF.instantiate()
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)


func _run() -> void:
	world.focus = POLK
	root.add_child(world)
	world.clock.seconds_per_second = 0
	for center: Vector2 in [POLK, HYDE, POLK]:
		world.clock.set_time(4, 20 * 60 + 14)
		world.focus = center
		var junction := Vector3(center.x, world.ground_height(center), center.y)
		var lights: Array[CrossingLight] = []
		# Worker threads bake the street in real time, which headless frames outrun.
		var deadline := Time.get_ticks_msec() + 60000
		while Time.get_ticks_msec() < deadline:
			await process_frame
			lights.clear()
			for light in world.find_children("*", "SpotLight3D", true, false):
				if light is CrossingLight:
					lights.append(light)
			if lights.size() == 4 and lights.all(func(light): return light.global_position.distance_to(junction) < 22):
				break
		_check(lights.size() == 4, "bounded lamp count at %s" % center)
		var peaks := {}
		for light in lights:
			peaks[light] = light.light_energy
			_check(light.visible and light.light_energy > 0, "streams in lit after dark")
			_check(not light.shadow_enabled and light.distance_fade_enabled
					and light.distance_fade_begin + light.distance_fade_length <= 100, "local light budget")
		for axis in [NORTH, NORTH.orthogonal()]:
			for side in [-1, 1]:
				for across in [-5, 0, 5]:
					var p: Vector2 = center + axis * side * 8.5 + axis.orthogonal() * across
					for height in [0.0, 1.5]:
						var point := Vector3(p.x, world.ground_height(p) + height, p.y)
						_check(_covered(lights, point), "unlit paint or walker at %s" % point)
		if center == POLK:
			var curb := center + Vector2(8.22, 9.78)
			_check(_covered(lights, Vector3(curb.x, world.ground_height(curb) + 1.5, curb.y)),
					"pedestrians on the southeast landing")
		world.clock.set_time(4, 19 * 60)
		for light in lights:
			_check(light.visible and is_equal_approx(light.light_energy, peaks[light] * 0.5), "twilight glow")
		world.clock.set_time(4, 12 * 60)
		for light in lights:
			_check(not light.visible and is_zero_approx(light.light_energy), "off at noon")
	while not world._loading.is_empty():
		await process_frame
	for frame in 3:
		await process_frame
	world.free()
	await process_frame
	print("Crossing lights: ", "failed" if failed else "passed")
	quit(int(failed))


func _covered(lights: Array[CrossingLight], point: Vector3) -> bool:
	for light in lights:
		var ray := point - light.global_position
		if ray.length() < light.spot_range * 0.85 \
				and ray.angle_to(-light.global_basis.z) < deg_to_rad(light.spot_angle * 0.85):
			return true
	return false
