extends CharacterBody3D

const Model := preload("res://scripts/water/launch_model.gd")
const CHANNEL := Rect2(374, -300, 540, 530)
const BOOST := 24.0

@export var livery := Color("#ff6727")
var speed := 0.0
var helm := 0.0
var hull := Model.new()
var motor := AudioStreamPlayer3D.new()
var wake := CPUParticles3D.new()
var clock := 0.0


func _ready() -> void:
	add_to_group("boat")
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 8
	motion_mode = MOTION_MODE_FLOATING
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 1.16
	shape.shape.height = 6.6
	shape.rotation.x = PI / 2
	add_child(shape)
	add_child(hull)
	hull.build(livery)
	add_child(motor)
	motor.stream = _sound()
	motor.max_distance = 42
	motor.unit_size = 6
	motor.volume_db = -12
	if DisplayServer.get_name() != "headless":
		motor.play()
	add_child(wake)
	wake.position = Vector3(0, 0.055, 3.0)
	wake.emitting = false
	wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wake.amount = 130
	wake.lifetime = 1.35
	wake.local_coords = false
	wake.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	wake.emission_box_extents = Vector3(0.81, 0.02, 0.25)
	wake.direction = Vector3.RIGHT
	wake.spread = 0
	wake.initial_velocity_min = -2.2
	wake.initial_velocity_max = 2.2
	wake.gravity = Vector3.ZERO
	wake.color_ramp = Gradient.new()
	wake.color_ramp.colors = PackedColorArray([Color.WHITE, Color.TRANSPARENT])
	var foam := PlaneMesh.new()
	foam.size = Vector2(1.3, 2.5)
	var spray := ShaderMaterial.new()
	spray.shader = preload("res://shaders/launch_foam.gdshader")
	spray.set_shader_parameter("foam", preload("res://assets/textures/concrete/diff.jpg"))
	spray.set_shader_parameter("bump", preload("res://assets/textures/asphalt/nor_gl.png"))
	spray.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	foam.material = spray
	wake.mesh = foam


func _process(delta: float) -> void:
	clock += delta
	hull.position.y = 0.053 * sin(clock * 2.7 + position.z * 0.13)
	hull.rotation.x = 0.017 * cos(clock * 2.7) + speed * 0.003
	hull.rotation.z = 0.024 * sin(clock * 1.6) - helm * speed * 0.009
	motor.pitch_scale = 0.64 + absf(speed) * 0.065
	wake.emitting = speed > 2.0


func release_for_travel(feet: Vector3) -> void:
	get_parent()._leave(feet)


func pilot(delta: float) -> void:
	var thrust := Input.get_axis("vehicle_brake", "vehicle_accelerate")
	var top := BOOST if Input.is_action_pressed("vehicle_boost") else 16.0
	var target := thrust * (top if thrust > 0 else 5.0)
	var braking := Input.is_action_pressed("vehicle_handbrake")
	var rate := 6.0 if thrust else 2.6
	speed = move_toward(speed, 0.0 if braking else target, delta * (14.0 if braking else rate))
	var steer := Input.get_axis("vehicle_steer_left", "vehicle_steer_right")
	helm = move_toward(helm, steer, delta * 4.0)
	var yaw := -helm * delta * (1.35 - absf(speed) * 0.022)
	var next := global_transform.rotated_local(Vector3.UP, yaw)
	if not test_move(next, Vector3.ZERO, null, 0.001, true):
		global_transform = next
	var motion := -basis.z * speed * delta
	var end := position + motion
	end.x = clampf(end.x, CHANNEL.position.x, CHANNEL.end.x)
	end.z = clampf(end.z, CHANNEL.position.y, CHANNEL.end.y)
	var travel := end - position
	if move_and_collide(travel) or travel.length() < motion.length() * 0.1:
		speed = 0.0


# A seamless loop of motor harmonics and a slow locator bell.
func _sound() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 11025
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = stream.mix_rate * 3
	var samples := PackedByteArray()
	samples.resize(stream.loop_end * 2)
	for i in stream.loop_end:
		var t := float(i) / stream.mix_rate
		var whine := sin(TAU * 94 * t) + 0.4 * sin(TAU * 279 * t)
		var bell := sin(TAU * 883 * t) * exp(-5.0 * t) * minf(1.0, t * 70)
		samples.encode_s16(i * 2, int(4400 * whine + 6000 * bell))
	stream.data = samples
	return stream
