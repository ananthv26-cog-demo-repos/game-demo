extends CharacterBody3D

const Visuals := preload("res://scenes/vehicles/car_visuals.gd")

var route: Curve3D
var distance := 0.0
var speed := 0.0
var brake: OmniLight3D
var visuals: Visuals


func start(path: Curve3D, offset: float) -> void:
	visuals = Visuals.new(find_child("Coachwork", true, false).get_parent(), true)
	route = path
	distance = offset
	global_position = path.sample_baked(offset)
	look_at(_ahead(1))
	reset_physics_interpolation()
	brake = find_children("*", "OmniLight3D", true, false)[0]


func _ahead(meters: float) -> Vector3:
	return route.sample_baked(fposmod(distance + meters, route.get_baked_length()), true)


func _physics_process(delta: float) -> void:
	var bend := global_position.direction_to(_ahead(6)).dot(-global_basis.z)
	var cruise := 5.0 if bend < 0.96 else 10.0
	var blocked := test_move(global_transform, -global_basis.z * (1.2 + speed * speed / 14.0))
	var braking := blocked or speed > cruise
	visuals.brake(braking)
	brake.light_energy = 1.2 if braking else 0.18
	speed = move_toward(speed, 0.0 if blocked else cruise, (8.0 if blocked else 3.2) * delta)
	$Motor.pitch_scale = 0.65 + speed * 0.055
	if speed == 0.0:
		return
	var step := speed * delta
	var motion := _ahead(step) - global_position
	if test_move(global_transform, motion):
		speed = 0.0
		return
	var previous := transform
	global_position += motion
	distance = fposmod(distance + step, route.get_baked_length())
	look_at(_ahead(0.7))
	visuals.travel(previous, transform)
