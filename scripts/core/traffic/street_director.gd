extends Node3D

const Fleet := preload("res://scripts/core/traffic/fleet.gd")
const Car := preload("res://scripts/core/traffic/traffic_car.gd")
const Drone := preload("res://scripts/core/wanted/patrol_drone.gd")
const Wanted := preload("res://scripts/core/wanted/wanted.gd")
const Courier := preload("res://scripts/core/missions/fog_line.gd")
const PAINT := [Color("413858"), Color("986055"), Color("245065"), Color("99a4ac")]

# Washington to Mission and back, following the split Embarcadero carriageways.
const WATERFRONT := [
	Vector2(48, -43), Vector2(77, -15), Vector2(131, 27), Vector2(181, 72),
	Vector2(199, 78), Vector2(195, 61), Vector2(130, -15), Vector2(15, -167),
	Vector2(-38, -239), Vector2(-59, -244), Vector2(-64, -227), Vector2(-14, -150),
	Vector2(11, -98), Vector2(30, -68),
]

@export var courier_enabled := true
var fleet := Fleet.new()
var wanted: Wanted
var mission: Courier
var backup: Drone


func _ready() -> void:
	add_child(fleet)
	var world := get_tree().get_first_node_in_group(&"sf_world")
	if world:
		wanted = world.get_node_or_null("Wanted")
	if not wanted:
		wanted = Wanted.new()
		add_child(wanted)
	_setup_waterfront.call_deferred()


func _setup_waterfront() -> void:
	var world := get_tree().get_first_node_in_group(&"sf_world")
	if world == null or mission:
		return
	var points := PackedVector3Array()
	for point in WATERFRONT:
		points.append(_ground(world, point))
	add_route(points, 10, 2)
	if courier_enabled:
		start_mission(_ground(world, Vector2(11, -10)), _ground(world, Vector2(91, -92)))


# When no local patrol could arrive before the search expires, descend from above.
func _dispatch(at: Vector3) -> void:
	if not is_instance_valid(backup):
		backup = Drone.new()
		add_child(backup)
		fleet.fit(backup, true)
		var route := wanted.patrols[0].route
		backup.start(route, route.get_baked_length() * 0.25)
	else:
		wanted.patrols.erase(backup)
	backup.global_position = at + Vector3.UP * 30
	backup.reset_physics_interpolation()
	wanted.patrols.push_front(backup)


func _ground(world: Node, xz: Vector2) -> Vector3:
	return Vector3(xz.x, world.ground_height(xz) + 0.05, xz.y)


func start_mission(pickup: Vector3, drop: Vector3) -> void:
	mission = Courier.new()
	add_child(mission)
	mission.package = fleet.crate(mission, pickup, fleet.amber_light)
	fleet.crate(mission, drop, fleet.cyan_light)
	mission.setup(wanted, pickup, drop)


# Ordered world-space lane points, without a repeated closing vertex.
func add_route(points: PackedVector3Array, cars: int, patrols: int) -> void:
	var curve := Curve3D.new()
	for i in range(points.size() + 1):
		var at := points[i % points.size()]
		var before := points[i - 1]
		var after := points[(i + 1) % points.size()]
		var length := minf(at.distance_to(before), at.distance_to(after))
		var tangent := before.direction_to(after) * length * 0.32
		curve.add_point(at, -tangent, tangent)
	for i in cars:
		var car := Car.new()
		add_child(car)
		fleet.fit(car, false, PAINT[i % PAINT.size()])
		car.start(curve, curve.get_baked_length() * i / cars)
	# Connected streets already have a streamed fleet. Fixed routes and
	# their dispatch service are for standalone scenes like Fog Line.
	if wanted.air:
		return
	for i in patrols:
		var drone := Drone.new()
		add_child(drone)
		fleet.fit(drone, true)
		drone.start(curve, curve.get_baked_length() * i / patrols)
		wanted.patrols.append(drone)
	if patrols > 0 and not wanted.dispatch_requested.is_connected(_dispatch):
		wanted.dispatch_requested.connect(_dispatch)
