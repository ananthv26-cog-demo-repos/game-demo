extends AnimatableBody3D

const Streets := preload("streets.gd")
var streets: Streets
var start: Vector2
var direction: Vector2
var distance := 0.0
var length: float
var speed := 3.9
var dwell := 0.0
var bell := AudioStreamPlayer3D.new()


func _init(roads: Streets, a: Vector2, b: Vector2, offset: float, chime: AudioStreamWAV) -> void:
	streets = roads
	start = a
	direction = a.direction_to(b)
	length = a.distance_to(b)
	distance = offset
	collision_layer = 8
	collision_mask = 7
	var body := CollisionShape3D.new()
	body.shape = BoxShape3D.new()
	body.shape.size = Vector3(2.58, 3.64, 8.35)
	body.position.y = 1.86
	add_child(body)
	add_child(preload("res://assets/models/vehicles/heritage_cable_car.glb").instantiate())
	bell.position.y = 2.8
	bell.max_distance = 78
	bell.unit_size = 13
	bell.stream = chime
	add_child(bell)
	_place()


func _place() -> void:
	var p := start + direction * distance
	var grade := streets.at(p + direction * 3) - streets.at(p - direction * 3)
	transform = Transform3D(Basis.looking_at(grade), streets.at(p, 0.06))


func _physics_process(delta: float) -> void:
	if dwell > 0:
		dwell -= delta
		if dwell <= 0 and DisplayServer.get_name() != "headless":
			bell.play()
		return
	var slowing := clampf(minf(distance, length - distance) / 7, 0.04, 1.0)
	distance = clampf(distance + speed * sqrt(slowing) * delta, 0, length)
	if distance == length or distance == 0:
		speed = -speed
		dwell = 4.0
	_place()


## Synthesizes a second of audio; call from a worker thread.
static func bake_chime() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 22050
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := PackedByteArray()
	samples.resize(2 * stream.mix_rate)
	for i in stream.mix_rate:
		var t := float(i) / stream.mix_rate
		var phase := TAU * t
		var sound := sin(phase * 740) + 0.52 * sin(phase * 1214) + 0.38 * sin(phase * 1932)
		samples.encode_s16(i * 2, int(15500 * sound * exp(-5.8 * t)))
	stream.data = samples
	return stream
