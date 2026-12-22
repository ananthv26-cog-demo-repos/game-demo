extends AudioStreamPlayer3D
## Rolling contact at the front axle, with a shorter, brighter wake behind it.

const Presets := preload("res://scripts/core/environment_presets.gd")
const ROLL := [
	preload("res://assets/audio/traffic/hatch.ogg"),
	preload("res://assets/audio/traffic/coupe.ogg"),
	preload("res://assets/audio/traffic/rail.ogg"),
]
var wake: AudioStreamPlayer3D
var _tuning: float
var _phase: float


func _init(kind: int) -> void:
	name = "Motor"
	stream = ROLL[kind]
	position = Vector3(0, 0.33, -1.15)
	doppler_tracking = DOPPLER_TRACKING_PHYSICS_STEP
	unit_size = 4.0
	max_distance = 38.0
	max_db = -11.0
	var rng := RandomNumberGenerator.new()
	_tuning = rng.randf_range(0.92, 1.08)
	_phase = rng.randf()
	if kind == 2:
		return
	wake = AudioStreamPlayer3D.new()
	wake.stream = preload("res://assets/audio/traffic/wake.ogg")
	wake.position.z = 2.6
	wake.doppler_tracking = doppler_tracking
	wake.unit_size = 3.5
	wake.max_distance = 19
	wake.max_db = -14.0
	add_child(wake)


func _physics_process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var speed: float = get_parent().speed
	if not camera or speed < 0.25 \
			or global_position.distance_squared_to(camera.global_position) >= max_distance * max_distance:
		if playing:
			stop()
		if wake and wake.playing:
			wake.stop()
		return
	var road_speed := clampf(speed / 12.0, 0.0, 1.0)
	var level := smoothstep(0.25, 3.0, speed) * lerpf(0.036, 0.19, road_speed)
	if not wake:
		# Keep rail joint spacing tied to cable car travel, not engine revs.
		_mix(self, level * 1.6, clampf(speed / 4.1, 0.35, 1.15))
		return
	_mix(self, level, _tuning * lerpf(0.73, 1.05, road_speed))
	var listener := camera.global_position - wake.global_position
	if listener.length_squared() > wake.max_distance * wake.max_distance or speed <= 2.0:
		if wake.playing:
			wake.stop()
		return
	var wet := Presets.road_wetness(get_world_3d().environment)
	var side := absf(global_basis.x.dot(listener.normalized()))
	var rush := smoothstep(2, 14, speed) * lerpf(0.058, 0.105, wet) * (0.55 + side)
	_mix(wake, rush, (0.82 + road_speed * 0.28) / _tuning)


func _mix(voice: AudioStreamPlayer3D, gain: float, pitch: float) -> void:
	voice.volume_linear = gain
	voice.pitch_scale = pitch
	if not voice.playing and (AudioServer.get_driver_name() != "Dummy" or AudioServer.get_bus_effect_count(0) > 0):
		voice.play(_phase * voice.stream.get_length())
