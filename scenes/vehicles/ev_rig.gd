extends Node3D

const CityClock := preload("res://scenes/world/city_clock.gd")
const COUPE := preload("res://assets/models/vehicles/apex_ev.glb")
const SCALE := Vector3(0.91, 1.08, 1.08)
const COLUMN := Vector3(0, 0.39, 1)
const Visuals := preload("res://scenes/vehicles/car_visuals.gd")

@onready var car := get_parent() as RigidBody3D
@onready var clock := get_tree().get_first_node_in_group(&"city_clock") as CityClock
@onready var _day_pitch: float = $Left.rotation.x
@onready var _day_range: float = $Left.spot_range
@onready var _day_fog: float = $Left.light_volumetric_fog_energy
@onready var _day_falloff: float = $Left.spot_attenuation
var _night := -1.0
var _environment: Environment
var visuals: Visuals
var spray: Array[CPUParticles3D] = []
var patch: Decal
var steering_wheel: MeshInstance3D


func _ready() -> void:
	if clock:
		clock.minute_changed.connect(_update_headlights.unbind(2))
		_update_headlights()
	var model := COUPE.instantiate() as Node3D
	model.scale = SCALE
	# Rotate in car space so the nonuniform body scale doesn't distort the rim.
	steering_wheel = model.get_node("SteeringWheel")
	steering_wheel.owner = null
	model.remove_child(steering_wheel)
	steering_wheel.position *= SCALE
	add_child(steering_wheel)
	add_child(model)
	visuals = Visuals.new(model)
	for i in 4:
		spray.append(_sprayer())
	patch = Visuals.shadow()
	add_child(patch)
	_physics_process(0)


func _update_headlights() -> void:
	_environment = get_world_3d().environment
	var night := clock.night_fraction() if clock else 0.0
	if _environment:
		night = _environment.get_meta(EnvironmentPresets.NIGHT_FRACTION, night)
	if is_equal_approx(night, _night):
		return
	_night = night
	# Carry light farther along the asphalt without raising peak energy. Dip the
	# cones and reduce fog scatter as the distance exponent falls.
	for lamp: SpotLight3D in [$Left, $Right]:
		lamp.spot_attenuation = lerpf(_day_falloff, 0.2, night)
		lamp.spot_range = lerpf(_day_range, 40.0, night)
		lamp.rotation.x = lerpf(_day_pitch, -0.235, night)
		lamp.light_volumetric_fog_energy = _day_fog * pow(0.08, night)


# The raised asphalt is visual only. Fit the unloaded tread plane before
# applying tire squash, without writing back to the suspension.
func _visual_travel(travel: PackedFloat32Array) -> PackedFloat32Array:
	const CityData := preload("res://scenes/world/city_data.gd")
	var world := get_tree().get_first_node_in_group(&"sf_world")
	var data: CityData = world.data if world else null
	if not data or car.global_basis.y.y < 0.7:
		return travel
	if data.asphalt_strips.is_empty() and data.brick_entries.is_empty():
		return travel
	var t := travel.duplicate()
	for i in 4:
		# Sample at the ray hit, not the bottom of a rebounding tire: the
		# visible tread must keep the same air gap as the physical wheel.
		var gap: float = car.clearance[i]
		if not is_finite(gap):
			continue
		var foot := car.to_global(car.REST[i] + Vector3.UP * (t[i] - gap))
		var steer: float = car.steering_angle if i < 2 else 0.0
		var axle := car.global_basis * Vector3.RIGHT.rotated(Vector3.UP, steer)
		var rise := 0.0
		for offset: float in [-0.10, 0.0, 0.10]:
			var p := foot + axle * offset
			for strip in data.asphalt_strips:
				rise = maxf(rise, strip.height_at(Vector2(p.x, p.z)) - p.y)
			for entry in data.brick_entries:
				rise = maxf(rise, entry.height_at(p) - p.y)
		# Keep the tread inside the wheel arch even during body impacts.
		t[i] += minf(rise * car.global_basis.y.y, 0.1)
	return t


func _sprayer() -> CPUParticles3D:
	var mist := CPUParticles3D.new()
	mist.emitting = false
	mist.amount = 720
	mist.lifetime = 0.21
	mist.randomness = 0.34
	mist.spread = 32
	mist.gravity = Vector3.DOWN * 9.81
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(0.15, 0.02, 0.13)
	mist.scale_amount_min = 0.12
	mist.angle_min = -35
	mist.angle_max = 35
	mist.color_ramp = Gradient.new()
	mist.color_ramp.colors = PackedColorArray([Color(0.72, 0.75, 0.76, 0.064), Color(0.72, 0.75, 0.76, 0)])
	var drop := QuadMesh.new()
	drop.size = Vector2(0.085, 0.035)
	var mat := StandardMaterial3D.new()
	# Avoid saturating the spray with the overlapping brake and shop lights.
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0)
	soft.gradient = Gradient.new()
	soft.gradient.add_point(0.45, Color(1, 1, 1, 0.28))
	soft.gradient.set_color(0, Color.WHITE)
	soft.gradient.set_color(2, Color(1, 1, 1, 0))
	mat.albedo_texture = soft
	drop.material = mat
	mist.mesh = drop
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mist)
	return mist


func _physics_process(_delta: float) -> void:
	# A preview or tuning preset can replace the sky while the clock is stopped.
	if get_world_3d().environment != _environment:
		_update_headlights()
	steering_wheel.basis = Basis(COLUMN.normalized(), car.steering_angle) * Basis.from_scale(SCALE)
	var t: PackedFloat32Array = car.travel
	t = _visual_travel(t)
	var speed := car.linear_velocity.length()
	var trail := signf(car.global_basis.z.dot(-car.linear_velocity))
	for i in 4:
		var sink := clampf(car.loads[i] * 0.000003, 0, 0.021)
		visuals.pose(i, car.steering_angle, car.spin[i], (car.RADIUS + t[i] - sink) / SCALE.y)
		var mist := spray[i]
		mist.position = car.REST[i] + Vector3(0, t[i] + 0.035, trail * 0.14)
		mist.emitting = car.water[i] > 0 and car.loads[i] > 100 and speed > 2.5
		if mist.emitting:
			mist.direction = Vector3(signf(car.REST[i].x) * 0.88, 0.46, trail * 0.32)
			mist.initial_velocity_max = minf(speed * 0.3 + car.slip * 0.2, 4.4) * (0.5 + 0.5 * car.water[i])
			mist.initial_velocity_min = mist.initial_velocity_max * 0.2
			mist.scale_amount_max = 0.38 + car.water[i]
	patch.visible = car.freeze or car.loads.count(0.0) == 0
	patch.position.y = (t[0] + t[1] + t[2] + t[3]) * 0.25 + 0.005
	patch.rotation.x = atan((t[0] + t[1] - t[2] - t[3]) / 6.048)
	patch.rotation.z = atan((t[1] + t[3] - t[0] - t[2]) / 3.56)
	var braking: bool = car.brake or car.handbrake
	visuals.brake(braking)
	$Tail.light_energy = 1.65 if braking else 0.32
