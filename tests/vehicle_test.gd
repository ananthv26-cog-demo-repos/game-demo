extends SceneTree

const CAR := preload("res://scenes/vehicles/hover_car.tscn")
const HILL := Basis(Vector3.RIGHT, -atan(0.115))
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)


func _road(pose: Transform3D) -> void:
	var road := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(140, 0.4, 160)
	road.add_child(shape)
	road.transform = pose
	root.add_child(road)


func _run() -> void:
	_road(Transform3D(Basis.IDENTITY, Vector3(0, -0.2, 80)))
	_road(Transform3D(HILL, HILL * Vector3(0, -0.2, -80)))
	var dry: Dictionary = await _measure(false)
	var wet: Dictionary = await _measure(true)
	_check(dry.stop > 8 and wet.stop > dry.stop * 1.25 and wet.stop < 32, "Wet braking distance")
	_check(dry.turn > wet.turn * 1.08 and wet.turn > 1, "Wet cornering grip")
	print("Jolt hill suite: dry ", dry, " wet ", wet)
	quit(int(failed))


func _launch(wet: bool, crest: bool):
	var car = CAR.instantiate()
	car.freeze = false
	var slope := Basis.IDENTITY if crest else HILL
	car.transform = Transform3D(slope, slope * Vector3(0, 0, 6 if crest else -10))
	car.linear_velocity = -slope.z * 15.0
	root.add_child(car)
	car.wetness = float(wet)
	return car


func _measure(wet: bool) -> Dictionary:
	var car = _launch(wet, true)
	var minimum := INF
	for i in 75:
		await physics_frame
		if i > 12:
			minimum = minf(minimum, car.loads[0] + car.loads[1])
	_check(minimum < 5500 and car.loads[0] > 2000, "Unload over crest, regain contact")
	car.free()
	car = _launch(wet, false)
	car.brake = true
	var start: Vector3 = car.position
	for i in 220:
		await physics_frame
		if car.linear_velocity.length() < 0.15:
			break
	var stop := start.distance_to(car.position)
	_check(car.linear_velocity.length() < 0.15, "Stopped downhill")
	car.free()
	car = _launch(wet, false)
	car.steer = 1.0
	for i in 72:
		await physics_frame
	var turn: float = -car.position.x
	car.free()
	return {"min_front_N": minimum, "stop": stop, "turn": turn}
