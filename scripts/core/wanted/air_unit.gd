extends Node3D

const MODEL := preload("res://assets/models/drones/police_searchlight_drone.glb")
const MOTOR := preload("res://scenes/audio/patrol_sound.tscn")
const FINISH := preload("res://shaders/police_running_lights.gdshader")
const TURN := 2.8
const FlightPath := preload("flight_path.gd")
const RESPONSE_SPEED := 9.0
# Centre of the under-nose hinge in the original mesh's coordinates.
const PIVOT := Vector3(-0.505, -0.29, 0)

var a: Vector2
var b: Vector2
var route := Curve2D.new()
var beam: SpotLight3D
var motor: AudioStreamPlayer3D
var siren: AudioStreamPlayer3D
var target := Vector3.INF
var returning := false
var cruise_height := 9.6
var depart := false
var _world: Node3D
var _path := FlightPath.new()
var _trail: Array[Vector3] = []
var _goal := Vector3.ZERO
var _replan := 0.0
var _slot := 0
var _rejoin := 0.0
var _paint := ShaderMaterial.new()
var _phase := 0.0
var _distance := 0.0
var _speed := 4.7
var _bank := 0.0


func setup(world: Node3D, start: Vector2, end: Vector2, focus: Vector2, arrival: bool) -> void:
	_world = world
	# Fly in from the far intersection. On arrival, start partway through a pass.
	a = start if start.distance_to(focus) > end.distance_to(focus) else end
	b = end if a == start else start
	_phase = fposmod(a.x + a.y, TAU)
	var forward := a.direction_to(b)
	var side := forward.orthogonal() * TURN
	var handle := forward * TURN * 4.0 / 3.0
	var first := a + forward * TURN
	var last := b - forward * TURN
	route.bake_interval = 0.25
	route.add_point(first + side)
	route.add_point(last + side, Vector2.ZERO, handle)
	route.add_point(last - side, handle)
	route.add_point(first - side, Vector2.ZERO, -handle)
	route.add_point(first + side, -handle)
	if arrival:
		_distance = maxf(0.0, (focus - first).dot(forward) - 24.0)


func enter_from(at: Vector3, camera: Camera3D, slot: int) -> bool:
	var closest := route.get_closest_offset(Vector2(at.x, at.z))
	var side := -1.0 if slot % 2 else 1.0
	for offset: float in [28.0, -28.0, 15.0, -15.0, 0.0, 36.0, -36.0]:
		_distance = closest + offset * side
		var p := _point(0)
		var start := _patrol_position(p)
		if camera and camera.is_position_in_frustum(start):
			continue
		if start.distance_to(at) < 46 and _path.clear(_world, start, start):
			return true
	return false


func _ready() -> void:
	var model := MODEL.instantiate() as Node3D
	model.scale *= 1.65
	add_child(model)
	var hull := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var maps := hull.get_active_material(0) as StandardMaterial3D
	_paint.shader = FINISH
	_paint.set_shader_parameter("paint", maps.albedo_texture)
	_paint.set_shader_parameter("bump", maps.normal_texture)
	_paint.set_shader_parameter("metal_rough", maps.metallic_texture)
	_paint.set_shader_parameter("phase", _phase)
	_paint.set_shader_parameter("pivot", PIVOT)
	hull.material_override = _paint
	hull.extra_cull_margin = 0.4
	hull.visibility_range_end = 190.0
	hull.visibility_range_end_margin = 30.0
	hull.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	beam = model.find_children("*", "SpotLight3D", true, false)[0]
	beam.light_color = Color("cce6ff")
	beam.light_energy = 42.0
	beam.light_volumetric_fog_energy = 14.0
	beam.spot_range = 23.0
	beam.spot_angle = 13.0
	beam.spot_angle_attenuation = 1.2
	beam.shadow_enabled = true
	beam.distance_fade_enabled = true
	beam.distance_fade_begin = 85.0
	beam.distance_fade_shadow = 32.0
	beam.distance_fade_length = 18.0
	motor = MOTOR.instantiate()
	add_child(motor)
	siren = AudioStreamPlayer3D.new()
	siren.stream = preload("res://assets/audio/dispatch.wav")
	siren.max_distance = 75
	siren.unit_size = 10
	add_child(siren)
	_physics_process(0.0)
	motor.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP


func _point(offset: float) -> Vector2:
	return route.sample_baked(fposmod(_distance + offset, route.get_baked_length()))


func _patrol_position(here: Vector2) -> Vector3:
	var altitude: float = _world.ground_height(here) + cruise_height + 0.17 * sin(1.9 * _phase)
	return Vector3(here.x, altitude, here.y)


func sees(at: Vector3) -> bool:
	var eye := beam.global_position
	var chest := at + Vector3.UP
	if eye.distance_to(chest) > 21.0:
		return false
	var ray := PhysicsRayQueryParameters3D.create(eye, chest, 1)
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func can_reach(at: Vector3) -> bool:
	return _path.clear(_world, global_position, at + Vector3.UP * 7.0)


func pursue(at: Vector3, slot: int) -> void:
	if _trail.is_empty():
		_trail.append(global_position)
	target = at
	_slot = slot
	_replan = 0
	returning = false
	if not siren.playing and DisplayServer.get_name() != "headless":
		siren.play()


func recall() -> void:
	target = Vector3.INF
	returning = true
	siren.stop()


func _approach() -> Vector3:
	var above := target + Vector3.UP * (7.0 + _slot * 1.6)
	var flank: Vector3 = Vector3.RIGHT * [0.0, 4.5, -4.5][_slot]
	# A sidewalk target can be right against a wall. Hold on the street side.
	var street := Vector3(global_position.x - target.x, 0, global_position.z - target.z).normalized()
	for offset: Vector3 in [flank, street * 4.0, street * 6.0]:
		if _path.clear(_world, global_position, above + offset):
			return above + offset
	# A corner can block the entire approach line but leave a clear side street.
	# Keep bearings fixed around the suspect so replanning doesn't orbit them.
	for i in 8:
		var side := above + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 8) * 6.0
		if _path.clear(_world, global_position, side):
			return side
	var halfway := global_position.lerp(above + flank, 0.5)
	return halfway if _path.clear(_world, global_position, halfway) else global_position


func _respond(delta: float) -> void:
	if returning:
		_goal = _trail.back()
	else:
		_replan -= delta
		if _replan <= 0:
			_replan = 0.2
			# Keep a reversible chain of clear legs, never a straight shortcut
			# through a building when the suspect has rounded a corner.
			if not global_position.is_equal_approx(_trail.back()):
				_trail.append(global_position)
			_goal = _approach()
	var motion := _goal - global_position
	global_position = global_position.move_toward(_goal, RESPONSE_SPEED * delta)
	var heading := Vector2(motion.x, motion.z)
	if heading.length() < 0.2 and not returning:
		heading = Vector2(target.x - global_position.x, target.z - global_position.z)
	var yaw := rotation.y
	if heading.length() > 0.1:
		yaw = lerp_angle(yaw, atan2(-heading.x, -heading.y), 1.0 - exp(-6.0 * delta))
	_speed = minf(RESPONSE_SPEED, motion.length() * 3.0)
	_bank = move_toward(_bank, 0, delta)
	basis = Basis.from_euler(Vector3(-0.018 * _speed, yaw, _bank))
	var forward := -global_basis.z
	var scan := global_position + forward * 5.0 + Vector3.DOWN * 9.0
	_aim(scan if returning else target, forward)
	if returning and global_position == _goal:
		_trail.pop_back()
		if _trail.is_empty():
			returning = false
			_rejoin = 0.8
			_speed = 3.0


func _physics_process(delta: float) -> void:
	if returning or target.is_finite():
		_respond(delta)
		return
	_phase += delta
	if depart:
		global_position.y += RESPONSE_SPEED * delta
		if global_position.y > _world.ground_height(_point(0)) + 230.0:
			queue_free()
		return
	var here := _point(0)
	var heading := _point(-1.5).direction_to(_point(1.5))
	var bend := heading.angle_to(here.direction_to(_point(5)))
	var cruise := 6.2 + 0.6 * sin(_phase * 0.43)
	_speed = move_toward(_speed, lerpf(cruise, 2.7, smoothstep(0.03, 0.5, absf(bend))), 4.0 * delta)
	_bank = lerpf(_bank, clampf(-bend, -0.28, 0.28), 1.0 - exp(-5.0 * delta))
	global_position = _patrol_position(here)
	var forward := Vector3(heading.x, 0, heading.y)
	var previous := global_basis
	global_basis = Basis.looking_at(forward).rotated(forward, -_bank)
	rotate_object_local(Vector3.RIGHT, -0.018 * _speed)
	if _rejoin > 0:
		global_basis = previous.slerp(global_basis, minf(1.0, delta / _rejoin))
		_rejoin -= delta
	var sweep := heading.orthogonal() * sin(_phase * 1.24) * 4.5
	var scan := _point(5.0) + sweep
	_aim(Vector3(scan.x, _world.ground_height(scan), scan.y), forward)
	_distance = fposmod(_distance + _speed * delta, route.get_baked_length())


func _aim(point: Vector3, forward: Vector3) -> void:
	var aim := PIVOT.direction_to(beam.get_parent_node_3d().to_local(point))
	_paint.set_shader_parameter("gimbal", Basis(Quaternion(Vector3.LEFT, aim)))
	beam.position = PIVOT + aim * 0.34
	beam.look_at(point, forward)
	motor.pitch_scale = 0.88 + _speed * 0.023 + absf(_bank) * 0.16
