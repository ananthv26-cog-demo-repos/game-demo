extends Node3D

const Parking := preload("res://scenes/world/curb_parking.gd")
const Car := preload("res://scenes/vehicles/hover_car.gd")
const VEHICLE := preload("res://scenes/vehicles/hover_car.tscn")
const TYPES := ["hatchback", "sedan", "SUV", "van"]
const MASS := [1480.0, 1750.0, 2060.0, 2380.0]

@onready var parking: Parking = $"../CurbParking"
var _nearby: Parking.Space
var _preview: Car
var _drivable: Dictionary[Parking.Space, Car] = {}
var _away: Array[Parking.Space] = []


class WheelSet extends Node3D:
	var wheels: Array[Node3D] = []
	var radius: float

	func _init(model: Node3D) -> void:
		name = "Wheels"
		transform = model.transform
		for i in 4:
			var wheel: Node3D = model.get_node("Wheel%d" % i)
			wheel.owner = null
			model.remove_child(wheel)
			add_child(wheel)
			wheels.append(wheel)
		radius = wheels[0].position.y
		model.free()

	func _physics_process(_delta: float) -> void:
		var car := get_parent() as Car
		for i in 4:
			var steer := car.steering_angle if i < 2 else 0.0
			wheels[i].basis = Basis(Vector3.UP, steer) * Basis(Vector3.RIGHT, car.spin[i])
			wheels[i].position.y = radius + car.travel[i]


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	if not player or not player.has_method("set_controls_enabled") or not get_tree().has_group(&"wanted"):
		return
	_stream(player.global_position)
	var next: Parking.Space
	if not player.has_meta(&"active_vehicle") and player.is_visible_in_tree():
		next = parking.closest(player.global_position)
	if next == _nearby:
		return
	if _preview:
		_preview.free()
		_preview = null
	_nearby = next
	if next:
		# Only the nearest door needs an input handler. Keep its curb mesh and
		# world collider in the batch until a valid entry actually occurs.
		_preview = _make_car(next, false)
		_preview.stolen.connect(_take, CONNECT_ONE_SHOT)


func _take() -> void:
	parking.take(_nearby)
	_activate(_nearby, _preview)
	_preview = null
	_nearby = null


func _activate(space: Parking.Space, car: Car) -> void:
	_drivable[space] = car
	car.get_node("Body").disabled = false
	car.get_node("Rig").show()
	car.add_child(parking.body_mesh(space))
	if parking.has_split_wheels(space):
		var wheels := WheelSet.new(Parking.MODELS[space.model].instantiate())
		car.wheel_radius = wheels.radius
		car.add_child(wheels)


func _stream(feet: Vector3) -> void:
	# Keep the vacated bay empty. Stream abandoned cars at their new position,
	# before the road under their tires can unload.
	for space in _drivable.keys():
		var car := _drivable[space]
		if not car.driver and feet.distance_squared_to(car.global_position) > 220 * 220:
			space.pose = car.global_transform
			_away.append(space)
			_drivable.erase(space)
			car.free()
	for i in range(_away.size() - 1, -1, -1):
		var space := _away[i]
		if feet.distance_squared_to(space.pose.origin) < 190 * 190:
			_away.remove_at(i)
			var car := _make_car(space, true)
			_activate(space, car)
			car.brake = true
			car.freeze = false
			car.sleeping = true


func _make_car(space: Parking.Space, owned: bool) -> Car:
	var car := VEHICLE.instantiate() as Car
	car.owned = owned
	car.vehicle_label = TYPES[space.model]
	var axle: Vector3 = Parking.AXLES[space.model]
	car.wheel_contacts = [
		Vector3(-axle.x, 0, -axle.y), Vector3(axle.x, 0, -axle.y),
		Vector3(-axle.x, 0, axle.z), Vector3(axle.x, 0, axle.z),
	]
	var body := car.get_node("Body") as CollisionShape3D
	var shape := parking.body_shape(space)
	body.shape = shape
	body.position = Vector3.UP * (0.13 + shape.size.y / 2)
	body.disabled = true
	car.mass = MASS[space.model]
	car.inertia = Vector3.ZERO
	car.center_of_mass = Vector3(0, shape.size.y * 0.42, (axle.z - axle.y) / 2)
	car.get_node("Chase").roof_height = shape.size.y + 0.26
	var lights := car.get_node("Rig") as Node3D
	lights.set_script(null)
	lights.hide()
	for lamp: Light3D in lights.get_children():
		lamp.position.z = signf(lamp.position.z) * (shape.size.z / 2 + 0.09)
	car.transform = space.pose
	add_child(car)
	return car
