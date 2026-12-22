extends Node3D

const CityClock := preload("res://scenes/world/city_clock.gd")
const COUPE := preload("res://assets/models/vehicles/apex_ev.glb")
const SCALE := Vector3(0.91, 1.08, 1.08)
const FOOTPRINT := Vector3(3.3, 0.24, 5.6)
const WHEEL_PARTS := ["Rim1", "Rim2", "Disc", "Brake", "Tireside", "Tiretread"]
static var body_mesh: ArrayMesh
static var wheels: Array[ArrayMesh] = []
static var brake_index: int
static var contact_mask: ImageTexture

@onready var car := get_parent() as RigidBody3D
@onready var clock := get_tree().get_first_node_in_group(&"city_clock") as CityClock
@onready var _day_pitch: float = $Left.rotation.x
@onready var _day_range: float = $Left.spot_range
@onready var _day_fog: float = $Left.light_volumetric_fog_energy
@onready var _day_falloff: float = $Left.spot_attenuation
var _night := -1.0
var _environment: Environment
var hubs: Array[MeshInstance3D] = []
var spray: Array[CPUParticles3D] = []
var brake_light: StandardMaterial3D
var patch := Decal.new()


# The source batches the wheels by material, not by axle. Split once, keeping
# the original normals, tangents, UVs and materials for every car.
static func _split_model() -> void:
	var model := COUPE.instantiate()
	var mesh: Mesh = model.find_children("*", "MeshInstance3D", true, false)[0].mesh
	body_mesh = ArrayMesh.new()
	for i in 4:
		wheels.append(ArrayMesh.new())
	for surface in mesh.get_surface_count():
		var mat := mesh.surface_get_material(surface)
		var arrays := mesh.surface_get_arrays(surface)
		if mat.resource_name not in WHEEL_PARTS:
			if mat.resource_name == "Brakelight":
				brake_index = body_mesh.get_surface_count()
			_append(body_mesh, arrays, mat)
			continue
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
		for index in arrays[Mesh.ARRAY_INDEX]:
			var v := vertices[index]
			indices[int(v.x > 0) + 2 * int(v.z > 0)].append(index)
		for i in 4:
			arrays[Mesh.ARRAY_INDEX] = indices[i]
			_append(wheels[i], arrays, mat)
	model.free()


static func _append(mesh: ArrayMesh, arrays: Array, mat: Material) -> void:
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


func _ready() -> void:
	if clock:
		clock.minute_changed.connect(_update_headlights.unbind(2))
		_update_headlights()
	if not body_mesh:
		_split_model()
	var shell := MeshInstance3D.new()
	shell.mesh = body_mesh
	shell.scale = SCALE
	brake_light = body_mesh.surface_get_material(brake_index).duplicate()
	shell.set_surface_override_material(brake_index, brake_light)
	add_child(shell)
	for i in 4:
		var wheel := MeshInstance3D.new()
		wheel.mesh = wheels[i]
		add_child(wheel)
		hubs.append(wheel)
		spray.append(_sprayer())
	# Project onto the asphalt so TAA uses the road's velocity, not a moving quad's.
	if not contact_mask:
		contact_mask = _contact_mask()
	patch.size = FOOTPRINT
	patch.texture_albedo = contact_mask
	patch.normal_fade = 0.6
	add_child(patch)
	_process(0)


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


func _contact_mask() -> ImageTexture:
	var image := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	for row in image.get_height():
		var z := ((row + 0.5) / image.get_height() - 0.5) * FOOTPRINT.z
		var axle: float = car.FRONT if z < 0 else car.REAR
		for col in image.get_width():
			var x := absf((col + 0.5) / image.get_width() - 0.5) * FOOTPRINT.x
			var tread := Vector2(x - car.TRACK, z - axle) / Vector2(0.31, 0.43)
			var chassis := (1.0 - smoothstep(0.64, 1.52, x)) * (1.0 - smoothstep(1.39, 2.68, absf(z)))
			var alpha := lerpf(0.97, 0.74 * chassis, smoothstep(0.36, 1.0, tread.length()))
			image.set_pixel(col, row, Color(0, 0, 0, alpha))
	return ImageTexture.create_from_image(image)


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


func _process(_delta: float) -> void:
	# A preview or tuning preset can replace the sky while the clock is stopped.
	if get_world_3d().environment != _environment:
		_update_headlights()
	var t: PackedFloat32Array = car.travel
	var speed := car.linear_velocity.length()
	var trail := signf(car.global_basis.z.dot(-car.linear_velocity))
	for i in 4:
		var center: Vector3 = car.REST[i] + Vector3.UP * car.RADIUS
		# Undo the 30-degree steering pose baked into the front pair.
		var align := Basis(Vector3.UP, PI / 6 if i < 2 else 0.0)
		var roll := Basis(Vector3.RIGHT, car.spin[i])
		var yaw := Basis(Vector3.UP, car.steering_angle if i < 2 else 0.0)
		var basis_wheel := yaw * roll * align.scaled(SCALE)
		var sink := clampf(car.loads[i] * 0.000003, 0, 0.021)
		hubs[i].transform = Transform3D(basis_wheel, center + Vector3.UP * (t[i] - sink)
			- basis_wheel * (center / SCALE))
		var mist := spray[i]
		mist.position = car.REST[i] + Vector3(0, t[i] + 0.035, trail * 0.14)
		mist.emitting = car.water[i] > 0 and car.loads[i] > 100 and speed > 2.5
		if mist.emitting:
			mist.direction = Vector3(signf(center.x) * 0.88, 0.46, trail * 0.32)
			mist.initial_velocity_max = minf(speed * 0.3 + car.slip * 0.2, 4.4) * (0.5 + 0.5 * car.water[i])
			mist.initial_velocity_min = mist.initial_velocity_max * 0.2
			mist.scale_amount_max = 0.38 + car.water[i]
	patch.visible = car.freeze or car.loads.count(0.0) == 0
	patch.position.y = (t[0] + t[1] + t[2] + t[3]) * 0.25 + 0.005
	patch.rotation.x = atan((t[0] + t[1] - t[2] - t[3]) / 6.048)
	patch.rotation.z = atan((t[1] + t[3] - t[0] - t[2]) / 3.56)
	var braking: bool = car.brake or car.handbrake
	brake_light.emission_energy_multiplier = 10.0 if braking else 3.4
	$Tail.light_energy = 4.3 if braking else 1.6
