extends CharacterBody3D

const ALTITUDE := Vector3.UP * 7.0
var route: Curve3D
var distance := 0.0
var phase := 0.0
var beam: SpotLight3D
var siren := AudioStreamPlayer3D.new()


func start(path: Curve3D, offset: float) -> void:
	route = path
	distance = offset
	phase = offset
	global_position = path.sample_baked(offset) + ALTITUDE
	reset_physics_interpolation()
	beam = find_children("*", "SpotLight3D", true, false)[0]
	beam.spot_range = 27.0
	beam.light_volumetric_fog_energy = 2.5
	siren.stream = preload("res://assets/audio/dispatch.wav")
	siren.max_distance = 75
	siren.unit_size = 10
	add_child(siren)


func sees(at: Vector3) -> bool:
	var eye := beam.global_position
	var target := at + Vector3.UP
	if eye.distance_to(target) > 21.0:
		return false
	var ray := PhysicsRayQueryParameters3D.create(eye, target, 1)
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func fly(delta: float, alert: int, last_seen: Vector3, flank: Vector3) -> void:
	phase += delta
	var destination := last_seen + ALTITUDE + flank
	var aim := last_seen
	var speed := 4.0 + 1.1 * alert
	if alert == 0:
		distance = fposmod(distance + 4.2 * delta, route.get_baked_length())
		destination = route.sample_baked(distance) + ALTITUDE
		aim = global_position - ALTITUDE + Vector3(sin(phase) * 4, 0, cos(phase * 0.7) * 3)
		speed = 7.0
		siren.stop()
	elif not siren.playing and DisplayServer.get_name() != "headless":
		siren.play()
	destination.y += 0.22 * sin(phase * 2.0)
	velocity = (destination - global_position).limit_length(speed * delta) / delta
	move_and_slide()
	if Vector2(velocity.x, velocity.z).length() > 0.2:
		rotation.y = lerp_angle(rotation.y, atan2(velocity.x, velocity.z), 4 * delta)
	beam.look_at(aim, Vector3.FORWARD if absf(aim.y - beam.global_position.y) > 0.1 else Vector3.UP)
	beam.light_energy = 8.0 if alert else 4.5
	beam.light_color = Color("ff3253") if alert and sin(phase * 11) > 0 else Color("91ceff")
