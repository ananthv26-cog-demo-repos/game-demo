extends Node3D
## One continuous local circuit. The path describes the rider's feet, not the rotors.

const Airframe := preload("cargo_airframe.gd")
const LEG := 1.8
const GRIP := Vector3(0, 1.99, 0.05)
var time := 0.0
var velocity := Vector3.ZERO
var stops: PackedVector3Array
var pickup: Vector3
var frame := Airframe.new()
var motor := AudioStreamPlayer3D.new()


func _init(start: Vector3, heading: float, roof: Vector3, next_roof: Vector3) -> void:
	name = "GullExpress"
	pickup = start
	var east := Vector3.RIGHT.rotated(Vector3.UP, heading)
	var south := Vector3.BACK.rotated(Vector3.UP, heading)
	var low := start + Vector3.UP * 2.05
	var crest := Vector3(start.x, roof.y, start.z)
	stops = PackedVector3Array([
		low - east * 7, low - east * 3, low, low + east * 2 + Vector3.UP * 0.55,
		crest + east * 4, roof - east * 1.5, roof + east * 1.5,
		roof.lerp(next_roof, 0.5) + Vector3.UP * 2,
		next_roof - east * 1.5, next_roof, next_roof + east * 2,
		next_roof + east * 6 - south * 9 + Vector3.UP * 3,
		crest - south * 15, crest - east * 15 - south * 6,
		low - east * 12 + Vector3.UP * 2,
	])
	position = stops[0]
	process_physics_priority = -1


func _ready() -> void:
	add_to_group(&"cargo_drone")
	frame.position = GRIP
	add_child(frame)
	motor.stream = preload("res://assets/audio/rotor.wav")
	motor.position = GRIP + Vector3.UP
	motor.unit_size = 5
	motor.max_distance = 55
	motor.volume_db = -11
	add_child(motor)
	if AudioServer.get_driver_name() != "Dummy":
		motor.play()


func _point(t: float) -> Vector3:
	var i := floori(t)
	var n := stops.size()
	return stops[i % n].cubic_interpolate(stops[(i + 1) % n], stops[(i - 1) % n],
		stops[(i + 2) % n], t - i)


func _physics_process(delta: float) -> void:
	time = fmod(time + delta, LEG * stops.size())
	var t := time / LEG
	var next := _point(t)
	velocity = (next - position) / delta
	position = next
	var tangent := _point(t + 0.08) - _point(t - 0.08)
	var angle := atan2(-tangent.x, -tangent.z)
	var turn := angle_difference(rotation.y, angle)
	rotation.y = rotate_toward(rotation.y, angle, delta * 2.5)
	frame.spin(time, clampf(turn * 0.25, -0.18, 0.18))
	motor.pitch_scale = 0.85 + minf(0.55, velocity.length() * 0.055)


func over_roof() -> bool:
	var t := time / LEG
	return (t >= 4.95 and t <= 6.05) or (t >= 7.95 and t <= 10.0)


func draw_attention() -> void:
	var nearby := get_tree().get_nodes_in_group(&"npc")
	nearby.sort_custom(func(a, b):
		return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position))
	for npc in nearby:
		if npc.has_method(&"cheer_rider") and npc.cheer_rider(global_position):
			break
