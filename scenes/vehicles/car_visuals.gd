extends RefCounted

const FOOTPRINT := Vector3(3.3, 0.24, 5.6)
const Dynamics := preload("res://scenes/vehicles/ev_dynamics.gd")
const AUTOPILOT := preload("res://assets/models/vehicles/autopilot.glb")
static var contact_mask: ImageTexture

# Both Blender exports use axle-local pivots, front pair first. Calipers
# follow steering and suspension, but do not turn with the discs.
var wheels: Array[Node3D] = []
var calipers: Array[Node3D] = []
var brake_light: StandardMaterial3D
var _radius: float
var _wheelbase: float
var _roll := 0.0
var _braking := false
var _running_energy: float


func _init(model: Node3D, autonomous := false) -> void:
	for i in 4:
		wheels.append(model.get_node("Wheel%d" % i))
		calipers.append(model.get_node_or_null("Caliper%d" % i))
	_radius = wheels[0].position.y * model.scale.y
	if autonomous:
		for wheel in wheels:
			wheel.set_meta(&"tire_radius", _radius)
			wheel.add_to_group(&"traffic_wheels")
	_wheelbase = (wheels[2].position.z - wheels[0].position.z) * model.scale.z
	var shell: MeshInstance3D = model.get_node("Coachwork")
	if autonomous:
		var sensor := AUTOPILOT.instantiate() as Node3D
		sensor.name = "Autopilot"
		sensor.position = Vector3(0, shell.get_aabb().end.y - 0.01, 0.26)
		model.add_child(sensor)
		for mesh: MeshInstance3D in sensor.find_children("*", "MeshInstance3D"):
			mesh.visibility_range_end = 75
	for index in shell.mesh.get_surface_count():
		var base := shell.mesh.surface_get_material(index) as StandardMaterial3D
		match base.resource_name:
			"Brakelight":
				brake_light = base.duplicate()
				_running_energy = brake_light.emission_energy_multiplier
				shell.set_surface_override_material(index, brake_light)
			"Registration":
				# Four rows of four registrations in each model's atlas.
				var plate := model.get_instance_id() % 16
				var tag := base.duplicate() as StandardMaterial3D
				tag.uv1_offset = Vector3(plate % 4, plate >> 2, 0) * 0.25
				shell.set_surface_override_material(index, tag)


func brake(active: bool) -> void:
	if active != _braking:
		_braking = active
		brake_light.emission_energy_multiplier = 4.5 if active else _running_energy


func pose(i: int, steer: float, spin: float, height: float) -> void:
	var pivot := Basis(Vector3.UP, steer if i < 2 else 0.0)
	set_wheel_height(i, height)
	wheels[i].basis = pivot * Basis(Vector3.RIGHT, spin)
	if calipers[i]:
		calipers[i].basis = pivot


func set_wheel_height(i: int, height: float) -> void:
	wheels[i].position.y = height
	if calipers[i]:
		calipers[i].position.y = height


func travel(previous: Transform3D, current: Transform3D) -> void:
	var meters := previous.origin.distance_to(current.origin)
	if meters < 0.001:
		return
	# Ignore pitch changes at hill crests when estimating the steering angle.
	var heading := previous.basis.inverse() * current.basis.z
	var turn := atan2(heading.x, heading.z)
	var steer := clampf(atan(turn * _wheelbase / meters), -0.55, 0.55)
	_roll = wrapf(_roll - meters / _radius, -PI, PI)
	for i in 4:
		pose(i, steer, _roll, wheels[i].position.y)


# Project onto the asphalt so TAA uses the road's velocity, not a moving quad's.
static func shadow(scale: Vector3 = Vector3.ONE) -> Decal:
	if not contact_mask:
		contact_mask = _contact_mask()
	var patch := Decal.new()
	patch.size = FOOTPRINT * scale
	patch.texture_albedo = contact_mask
	patch.normal_fade = 0.6
	return patch


static func _contact_mask() -> ImageTexture:
	var image := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	for row in image.get_height():
		var z := ((row + 0.5) / image.get_height() - 0.5) * FOOTPRINT.z
		var axle: float = Dynamics.FRONT if z < 0 else Dynamics.REAR
		for col in image.get_width():
			var x := absf((col + 0.5) / image.get_width() - 0.5) * FOOTPRINT.x
			var tread := Vector2(x - Dynamics.TRACK, z - axle) / Vector2(0.31, 0.43)
			var chassis := (1.0 - smoothstep(0.64, 1.52, x)) * (1.0 - smoothstep(1.39, 2.68, absf(z)))
			var alpha := lerpf(0.97, 0.74 * chassis, smoothstep(0.36, 1.0, tread.length()))
			image.set_pixel(col, row, Color(0, 0, 0, alpha))
	return ImageTexture.create_from_image(image)
