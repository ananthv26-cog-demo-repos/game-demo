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
var model_id: int
var finish: Color
var coach: Node3D
var held_at_door := false
var _crossing_wait := 0.0
var _obstacle := KinematicCollision3D.new()


static func build_model(kind: int, paint: Color) -> Node3D:
	var model: Node3D = MODELS[kind].instantiate()
	if kind == 1:
		model.scale = Vector3(0.9, 1.05, 1)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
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
	return model


func setup(kind: int, paint: Color) -> void:
	model_id = kind
	finish = paint
	var tram := kind == 2
	coach = build_model(kind, paint)
	add_child(coach)
	if not tram:
		coach.position.y = -0.04 # Seat the tires below the path's 35 mm clearance.
		visuals = Visuals.new(coach, true)
		var patch := Visuals.shadow(Vector3(0.84, 1, 0.86) if kind == 0 else Vector3(1, 1, 0.93))
		patch.position.y = -0.03
		patch.distance_fade_enabled = true
		patch.distance_fade_begin = 32
		patch.distance_fade_length = 12
		add_child(patch)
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


func xz() -> Vector2:
	return Vector2(position.x, position.z)


func place(world: World) -> void:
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


func advance(world: World, delta: float, target: float) -> void:
	var forward := -basis.z
	var probe := forward * (1.15 + speed * speed / 13.0)
	if elevated_path:
		var ahead := clampf(distance + direction * probe.length(), 0.0, elevated_path.get_baked_length())
		probe = elevated_path.sample_baked(ahead) + Vector3.UP * 0.035 - position
	else:
		var road := xz() + Vector2(probe.x, probe.z)
		probe.y = world.ground_height(road) + 0.035 - position.y
	var blocked := test_move(global_transform, probe, _obstacle)
	_crossing_wait = maxf(0, _crossing_wait - delta)
	if blocked and speed <= 0.1 and visuals:
		var pedestrian := _obstacle.get_collider() as CharacterBody3D
		if pedestrian and pedestrian.is_in_group(&"player"):
			# Give the person who stopped us time to walk around to a door.
			_crossing_wait = 5.0
	if blocked or held_at_door or _crossing_wait > 0:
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
		return
	var previous := transform
	var step := speed * delta * direction
	distance += step
	place(world)
	if test_move(previous, position - previous.origin):
		transform = previous
		distance -= step
		speed = 0
	elif visuals:
		visuals.travel(previous, transform)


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
