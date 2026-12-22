extends CharacterBody3D

const Visuals := preload("res://scenes/vehicles/car_visuals.gd")
const World := preload("res://scenes/world/sf_world.gd")
const MODELS := [
	preload("res://assets/models/vehicles/civilian_electric_hatchback.glb"),
	preload("res://assets/models/vehicles/apex_ev.glb"),
	preload("res://assets/models/vehicles/heritage_cable_car.glb"),
]
const PAINT := [Color("9ab8cb"), Color("b25d49"), Color("faf3df"), Color("617b79"),
	Color("f6ba5f"), Color("747282"), Color("fafaff"), Color("45485c")]
const DETAIL_RANGE := 50.0
const TREAD_DEPTH := 0.006
const SECTORS := 32
const STRIP_RANGE := World.CityData.ASPHALT_HALF_WIDTH + 2.5
const SHADOW_RANGE_SQ := 60.0 * 60.0
const DETAIL_RANGE_SQ := 72.0 * 72.0
<<<<<<< HEAD
static var tread_cache: Dictionary[int, Array] = {}
||||||| parent of df57fcf (Smooth distant traffic visual handoffs)
=======
const HANDOFF_SECONDS := 0.2
>>>>>>> df57fcf (Smooth distant traffic visual handoffs)

var junction: Vector2
var departure := Vector2.INF
var clear_at := 0.0
var fork_approach := false
var next_lane: PackedVector2Array
var path: Curve2D
var elevated_path: Curve3D
var stop_line: float
var yield_at: float
var turning: bool
var distance := 0.0
var speed := 0.0
var cruise := 0.0
var brake: OmniLight3D
var visuals: Visuals
var sound: AudioStreamPlayer3D
var direction := 1.0
var dwell := 0.0
var approach: Vector2
var waited := 0.0
var on_broadway: bool
var model: Node3D
var axles: Vector3
var tread: Array[PackedVector3Array]
var wheel_heights := Vector4.ZERO
var strips: Array[World.CityData.AsphaltStrip] = []
var detailed := false
var strip_count := 0
var model_scale := Vector3.ONE
var _model_local: Transform3D
var _meshes: Array[MeshInstance3D] = []
var _apex := false
var _shadows := true
var _detail := true
var _pending_step := 0.0
var _visual_from: Transform3D
var _visual_left := 0.0
var _visual_duration := 0.0
var _handoff: Tween


func setup(kind: int, paint: Color) -> void:
	var tram := kind == 2
	_apex = kind == 1
	model = MODELS[kind].instantiate()
	add_child(model)
	if _apex:
		model_scale = Vector3(0.9, 1.05, 1)
	model.scale = model_scale
	set_process(false)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mesh)
		mesh.visibility_range_end = 225
		mesh.visibility_range_end_margin = 35
		mesh.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mesh.lod_bias = 0.5
		for index in mesh.mesh.get_surface_count():
			var base := mesh.get_active_material(index) as StandardMaterial3D
			if base and base.resource_name == "Enamel" and mesh.name == "Coachwork":
				var panel := ShaderMaterial.new()
				panel.shader = preload("res://scripts/core/traffic/hatch_paint.gdshader")
				panel.set_shader_parameter("body", base.albedo_texture)
				panel.set_shader_parameter("normals", base.normal_texture)
				panel.set_shader_parameter("orm", base.roughness_texture)
				panel.set_shader_parameter("paint", paint)
				mesh.set_surface_override_material(index, panel)
			elif base and base.resource_name == "California Copper":
				var tinted := base.duplicate() as StandardMaterial3D
				tinted.albedo_color = paint
				mesh.set_surface_override_material(index, tinted)
	if not tram:
		visuals = Visuals.new(model, true)
		_setup_treads(kind)
		var length := (axles.z - axles.y) / (Visuals.Dynamics.REAR - Visuals.Dynamics.FRONT)
		var patch := Visuals.shadow(Vector3(axles.x / Visuals.Dynamics.TRACK, 1, length) / model_scale)
		patch.position.z = (axles.y - length * Visuals.Dynamics.FRONT) / model_scale.z
		patch.distance_fade_enabled = true
		patch.distance_fade_begin = DETAIL_RANGE
		patch.distance_fade_length = 12
		model.add_child(patch)
	_model_local = model.transform
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = [Vector3(1.89, 1.32, 4.2), Vector3(2.05, 1.14, 4.8), Vector3(2.6, 3.6, 8.4)][kind]
	shape.shape = box
	shape.position.y = 0.36 + box.size.y * 0.5
	add_child(shape)
	collision_layer = 8
	collision_mask = 15
	motion_mode = MOTION_MODE_FLOATING
	brake = OmniLight3D.new()
	brake.light_color = Color("ff2820")
	brake.omni_range = 3.2
	if not tram:
		brake.light_specular = 0.04
		brake.light_energy = 0.18
	brake.position = Vector3(0, 0.68, box.size.z * 0.5 + 0.08)
	var lamps := SpotLight3D.new()
	lamps.position = Vector3(0, 0.67, -brake.position.z)
	lamps.rotation.x = -0.11
	lamps.light_color = Color("ffdc9a" if tram else "d8efff")
	lamps.light_energy = 4.0
	lamps.spot_angle = 27
	lamps.spot_range = 19
	for light: Light3D in [lamps, brake]:
		light.distance_fade_enabled = true
		light.distance_fade_begin = 36
		light.distance_fade_length = 18
		add_child(light)
	sound = AudioStreamPlayer3D.new()
	sound.stream = preload("res://assets/audio/traction.wav")
	sound.max_distance = 45
	sound.unit_size = 4
	sound.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	add_child(sound)


func _setup_treads(kind: int) -> void:
	axles = Vector3(absf(visuals.wheels[0].position.x), visuals.wheels[0].position.z,
		visuals.wheels[2].position.z) * model_scale
	for i in 4:
		wheel_heights[i] = visuals.wheels[i].position.y
	if not tread_cache.has(kind):
		var samples: Array[PackedVector3Array] = []
		for i in 4:
			var wheel := visuals.wheels[i] as MeshInstance3D
			var arcs: Array[PackedVector3Array] = []
			arcs.resize(SECTORS)
			var seen := {}
			for surface in wheel.mesh.get_surface_count():
				for p: Vector3 in wheel.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
					if seen.has(p) or Vector2(p.y, p.z).length() < wheel_heights[i] - TREAD_DEPTH:
						continue
					seen[p] = true
					# Overlap adjacent arcs so a contact patch can straddle a sector boundary.
					var sector := roundi(atan2(p.z, p.y) * SECTORS / TAU)
					for j in range(sector - 1, sector + 2):
						arcs[posmod(j, SECTORS)].append(p)
			samples.append_array(arcs)
		tread_cache[kind] = samples
	tread = tread_cache[kind]


func xz() -> Vector2:
	return Vector2(position.x, position.z)


func update_detail(distance_sq: float) -> void:
	var shadows := distance_sq <= SHADOW_RANGE_SQ
	var detail := distance_sq <= DETAIL_RANGE_SQ
	if detail == _detail and shadows == _shadows:
		return
	_detail = detail
	_shadows = shadows
	for mesh in _meshes:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.lod_bias = 0.5 if detail else (0.18 if _apex else 0.28)


func step(world: World, delta: float, target: float, coarse: bool, phase: int) -> void:
	_pending_step += delta
	if coarse and phase != get_instance_id() % 3:
		return
	var settle := not coarse and (is_processing() or _pending_step > delta)
	var previous := transform if settle else Transform3D.IDENTITY
	var old_model := model.transform
	if coarse:
		if _handoff:
			_handoff.kill()
			_handoff = null
		_visual_from = transform * model.transform * _model_local.affine_inverse()
	advance(world, _pending_step, target)
	_model_local = model.transform
	if coarse:
		_visual_duration = _pending_step
		_visual_left = _visual_duration
		model.transform = transform.affine_inverse() * _visual_from * _model_local
		set_process(true)
	elif settle:
		# Keep any catch-up from skipped ticks in the visual offset, not the first frame.
		var next := previous.interpolate_with(transform, delta / _pending_step)
		model.transform = transform.affine_inverse() * next * old_model
		set_process(false)
		_handoff = create_tween()
		_handoff.tween_property(model, "transform", _model_local, HANDOFF_SECONDS)
	_pending_step = 0.0


func _process(delta: float) -> void:
	# Smooth only the model. The body stays at the last collision-tested pose.
	_visual_left = maxf(0.0, _visual_left - delta)
	if _visual_left == 0.0:
		model.transform = _model_local
		set_process(false)
		return
	var visual := transform.interpolate_with(_visual_from, _visual_left / _visual_duration)
	model.transform = transform.affine_inverse() * visual * _model_local


func place(world: World) -> void:
	_place_body(world)
	_fit_model(world)


func _place_body(world: World) -> void:
	if elevated_path:
		var p := elevated_path.sample_baked(distance)
		var before := elevated_path.sample_baked(maxf(0, distance - 1.45))
		var after := elevated_path.sample_baked(minf(elevated_path.get_baked_length(), distance + 1.45))
		basis = Basis.looking_at((after - before) * direction)
		position = p + Vector3.UP * 0.035
		return
	var p := path.sample_baked(distance)
	var before := path.sample_baked(maxf(0, distance - 1.45))
	var after := path.sample_baked(minf(path.get_baked_length(), distance + 1.45))
	var tangent := after - before
	var rise := world.ground_height(after) - world.ground_height(before)
	var side := tangent.orthogonal().normalized()
	var bank := (world.ground_height(p + side) - world.ground_height(p - side)) * 0.5
	var up := Vector3(-side.x * bank, 1, -side.y * bank)
	basis = Basis.looking_at(Vector3(tangent.x, rise, tangent.y) * direction, up)
	position = Vector3(p.x, world.ground_height(p) + 0.035, p.y)


func _offset(world: World, x: float, z: float) -> float:
	var point := transform * Vector3(x, 0, z)
	return (world.data.pavement_height(Vector2(point.x, point.z), strips) - point.y) * basis.y.y


# Fit the visible car to all four tires without moving its collider or obstacle probe.
func _fit_model(world: World) -> void:
	if not visuals:
		return
	if elevated_path:
		# The bridge lane already follows the deck, not the terrain below.
		model.position.y = -0.035
		return
	# Cull overlays once per car, not once per tread vertex.
	strips.clear()
	strip_count = world.data.asphalt_strips.size()
	var center := xz()
	for strip in world.data.asphalt_strips:
		var nearest := Geometry2D.get_closest_point_to_segment(center, strip.origin, strip.origin + strip.axis)
		if center.distance_squared_to(nearest) <= STRIP_RANGE * STRIP_RANGE:
			strips.append(strip)
	var fl := _offset(world, -axles.x, axles.y)
	var fr := _offset(world, axles.x, axles.y)
	var rl := _offset(world, -axles.x, axles.z)
	var rr := _offset(world, axles.x, axles.z)
	var pitch := (fl + fr - rl - rr) / (2 * (axles.z - axles.y))
	var roll := (fr + rr - fl - rl) / (4 * axles.x)
	var up := Vector3(-roll, 1, pitch)
	model.basis = Basis.looking_at(Vector3(0, pitch, -1), up) * Basis.from_scale(model_scale)
	model.position.y = (fl + fr) * 0.5 + pitch * axles.y
	var twist := (fl + rr - fr - rl) * 0.25 / model_scale.y
	var lifts := Vector4(twist, -twist, -twist, twist)
	# The rigid plane misses opposing diagonals. Resolve the whole patch
	# nearby, and just its centre once the tires are too small to distinguish.
	detailed = center.distance_squared_to(world.focus) < DETAIL_RANGE * DETAIL_RANGE
	var pose := transform * model.transform
	for i in 4:
		if detailed:
			lifts[i] = _tread_lift(world, pose, i, lifts[i])
		visuals.set_wheel_height(i, wheel_heights[i] + clampf(lifts[i], -0.07, 0.07))


func _tread_lift(world: World, pose: Transform3D, i: int, lift: float) -> float:
	var wheel := visuals.wheels[i]
	var center := wheel.position
	center.y = wheel_heights[i] + lift
	var origin := pose * center
	var basis_at_wheel := pose.basis * wheel.basis
	# Reject sidewalls and the upper arc before sampling the pavement.
	var down := wheel.basis.transposed() * Vector3.DOWN
	var sector := roundi(atan2(down.z, down.y) * SECTORS / TAU)
	var patch := tread[i * SECTORS + posmod(sector, SECTORS)]
	var depth := 0.0
	for p in patch:
		depth = maxf(depth, p.dot(down))
	var gap := -INF
	for p in patch:
		if p.dot(down) < depth - 0.003:
			continue
		var q := origin + basis_at_wheel * p
		gap = maxf(gap, world.data.pavement_height(Vector2(q.x, q.z), strips) - q.y)
	return lift if gap == -INF else lift + gap * pose.basis.y.normalized().y / model_scale.y


func advance(world: World, delta: float, target: float) -> void:
	var forward := -basis.z
	var probe := forward * (1.15 + speed * speed / 13.0)
	if elevated_path:
		var ahead := clampf(distance + direction * probe.length(), 0.0, elevated_path.get_baked_length())
		probe = elevated_path.sample_baked(ahead) + Vector3.UP * 0.035 - position
	else:
		var road := xz() + Vector2(probe.x, probe.z)
		probe.y = world.ground_height(road) + 0.035 - position.y
	var blocked := test_move(global_transform, probe)
	if blocked:
		target = 0
	var slowing := target < speed or speed < 0.1
	if visuals:
		visuals.brake(slowing)
		brake.light_energy = 1.2 if slowing else 0.18
	else:
		brake.light_energy = 5.0 if slowing else 0.65
	speed = move_toward(speed, target, delta * (7.5 if target < speed else 2.6))
	sound.pitch_scale = 0.6 + speed * 0.06
	sound.volume_db = -15.0 + speed
	if DisplayServer.get_name() != "headless":
		var audible := xz().distance_to(world.focus) < 46
		if audible != sound.playing:
			sound.playing = audible
	if speed <= 0.0:
		if strip_count != world.data.asphalt_strips.size() or (
				not detailed and xz().distance_squared_to(world.focus) < DETAIL_RANGE * DETAIL_RANGE):
			_fit_model(world)
		return
	var previous := transform
	var step := speed * delta * direction
	distance += step
	_place_body(world)
	if test_move(previous, position - previous.origin):
		transform = previous
		distance -= step
		speed = 0
	else:
		if visuals:
			visuals.travel(previous, transform)
		_fit_model(world)


func shuttle(world: World, delta: float) -> void:
	if dwell > 0:
		dwell -= delta
		return
	var left := distance if direction < 0 else path.get_baked_length() - distance
	if left <= 13.1:
		dwell = 5
		speed = 0
		direction *= -1
		get_child(0).rotate_y(PI)
		place(world)
		return
	advance(world, delta, minf(4.1, sqrt(2.0 * (left - 13))))
