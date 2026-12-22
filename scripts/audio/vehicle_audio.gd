extends Node3D

# Child of the Jolt EV. Contacts, loads and water share FL, FR, RL, RR order.
const Cue := preload("res://scripts/audio/spatial_cue.gd")
const SPRAY := preload("res://assets/audio/vehicle/spray.wav")
const POOL_GAP_M := 2.5

@onready var car := get_parent() as RigidBody3D
@onready var rotor := _voice("Rotor", preload("res://assets/audio/vehicle/rotor.wav"), Vector3(0, 0.42, 1.1))
@onready var inverter := _voice("Inverter", preload("res://assets/audio/vehicle/inverter.wav"), Vector3(0, 0.42, -1.1))
@onready var rolling := _voice("Rolling", preload("res://assets/audio/vehicle/rolling.wav"))
@onready var scrub := _voice("Scrub", preload("res://assets/audio/vehicle/scrub.wav"))
@onready var slide := _voice("Slide", preload("res://assets/audio/vehicle/slide.wav"))
@onready var splash := _voice("Splash", preload("res://assets/audio/vehicle/splash.wav"))
var spray: Array[AudioStreamPlayer3D] = []
var _last_velocity := Vector3.ZERO
var _impact_delay := 0.0
var _clear_distance := POOL_GAP_M


func _ready() -> void:
	name = "VehicleAudio"
	car.max_contacts_reported = maxi(car.max_contacts_reported, 4)
	if car.has_signal("door_used"):
		car.connect("door_used", _door)
	for point in car.wheel_contacts:
		spray.append(_voice("Spray%d" % spray.size(), SPRAY, point))


func _voice(label: String, stream: AudioStream, at := Vector3.ZERO) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = label
	player.stream = stream
	player.position = at
	player.unit_size = 6.5
	player.max_distance = 72.0
	player.attenuation_filter_cutoff_hz = 6200
	player.attenuation_filter_db = -4.0
	player.volume_linear = 0.0
	add_child(player)
	return player


func _door(side: float, entering: bool) -> void:
	var latch := get_node_or_null("Latch") as AudioStreamPlayer3D
	if not latch:
		latch = _voice("Latch", preload("res://assets/audio/foley/latch.wav"))
	latch.position = Vector3(side, 0.8, 0.0)
	Cue.play(latch, -4, 0.91 if entering else 1.1)


func _impact(delta: float) -> void:
	_impact_delay -= delta
	var change := _last_velocity - car.linear_velocity
	_last_velocity = car.linear_velocity
	if car.freeze or _impact_delay > 0 or change.length_squared() < 4 or car.get_contact_count() == 0:
		return
	var crush := get_node_or_null("Impact") as AudioStreamPlayer3D
	if not crush:
		crush = _voice("Impact", preload("res://assets/audio/foley/crush.wav"))
	crush.position = Vector3.UP * 0.65 + car.global_basis.inverse() * change.normalized()
	var severity := smoothstep(2, 14, change.length())
	Cue.play(crush, lerpf(-8, 2, severity), lerpf(1.24, 0.82, severity))
	_impact_delay = 0.38


func _physics_process(delta: float) -> void:
	_impact(delta)
	var velocity := car.global_basis.inverse() * car.linear_velocity
	var speed := Vector2(velocity.x, velocity.z).length() if not car.freeze else 0.0
	var moving := smoothstep(0.25, 2.4, speed)
	var pace := clampf(speed / 32.0, 0.0, 1.0)
	var shaft := minf(absf(velocity.z), 55.0)
	var power := 0.0 if car.brake else absf(car.throttle)
	var regen := float(car.brake)
	var boost := power * float(car.boost)
	_mix(rotor, moving * (0.10 + 0.21 * power + 0.08 * boost), 0.62 + shaft * 0.044, delta)
	_mix(inverter, moving * (0.03 + 0.085 * power + 0.10 * regen + 0.065 * boost),
		0.48 + shaft * 0.076, delta)
	_tires(velocity, speed, moving, pace, delta)


func _tires(velocity: Vector3, speed: float, moving: float, pace: float, delta: float) -> void:
	var contact := 0.0
	var slip := 0.0
	var center := Vector3.ZERO
	var total := 0.0
	var deepest := 0.0
	var leading_wheel := 0
	for i in spray.size():
		var load_ratio: float = car.loads[i] / (car.mass * 9.81 * 0.25)
		var weight := sqrt(clampf(load_ratio, 0.0, 1.5))
		contact += weight * 0.25
		# A locked rear tire also slides longitudinally, even tracking straight.
		var patch := absf(car.lateral_slip[i])
		if i >= 2 and car.handbrake:
			patch = maxf(patch, absf(velocity.z))
		var strength := minf(patch, 5.0) * weight
		slip = maxf(slip, strength)
		center += car.wheel_contacts[i] * strength
		total += strength

		var water: float = car.water[i]
		if weight > 0.0 and (i >= 2) == (velocity.z > 0.0) and water > deepest:
			deepest = water
			leading_wheel = i
		var sheet := water * 0.08 + smoothstep(0.43, 1.0, water) * 0.16
		var gain := moving * weight * sheet * (0.24 + 0.76 * sqrt(pace))
		_mix(spray[i], gain, 0.78 + pace * 0.5, delta, i * 1.13)
	_pool_entry(deepest, leading_wheel, speed, delta)

	var tire := contact * moving
	_mix(rolling, tire * (0.09 + 0.35 * sqrt(pace)), 0.66 + pace * 0.75, delta)
	# Move the sound toward the axle losing grip without snapping between tires.
	if total > 0.1:
		scrub.position = scrub.position.lerp(center / total, 1.0 - exp(-delta * 20.0))
		slide.position = scrub.position
	var friction := smoothstep(0.34, 1.35, slip)
	var squeal := smoothstep(1.05, 2.65, slip)
	_mix(scrub, tire * friction * 0.28, 0.74 + pace * 0.32 + friction * 0.17, delta)
	_mix(slide, tire * squeal * (0.43 - 0.09 * car.wetness), 0.90 + squeal * 0.17, delta)


func _pool_entry(depth: float, wheel: int, speed: float, delta: float) -> void:
	# Treat small gaps between patches as one pool, hit once by the leading axle.
	if depth < 0.4:
		_clear_distance += speed * delta
	if depth < 0.87:
		return
	if _clear_distance >= POOL_GAP_M and speed > 3.0 and not splash.playing:
		splash.position = car.wheel_contacts[wheel]
		splash.volume_linear = 0.21 * smoothstep(2.0, 18.0, speed)
		splash.max_db = splash.volume_db
		splash.pitch_scale = 0.82 + minf(speed, 34.0) * 0.012
		splash.play()
	_clear_distance = 0.0


func _mix(player: AudioStreamPlayer3D, target: float, pitch: float, delta: float, offset := 0.0) -> void:
	# Quick attack, short release so corrections read within a fraction of a second.
	var level := player.volume_linear
	var tau := 0.021 if target > level else 0.068
	level = lerpf(level, target, 1.0 - exp(-delta / tau))
	if level < 0.001:
		if player.playing:
			player.stop()
		player.volume_linear = 0.0
		return
	player.volume_linear = level
	# Cap near-field gain at the mix level even in the driver camera.
	player.max_db = player.volume_db
	player.pitch_scale = pitch
	if not player.playing:
		player.play(offset)
