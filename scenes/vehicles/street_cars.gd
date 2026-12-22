extends Node3D

const Parking := preload("res://scenes/world/curb_parking.gd")
const Car := preload("res://scenes/vehicles/hover_car.gd")
const VEHICLE := preload("res://scenes/vehicles/hover_car.tscn")
const TYPES := ["hatchback", "sedan", "SUV", "van"]
const MASS := [1480.0, 1750.0, 2060.0, 2380.0]
const Traffic := preload("res://scripts/core/traffic/street_stream.gd")
const Driver := preload("res://scripts/core/traffic/street_driver.gd")
const Visuals := preload("res://scenes/vehicles/car_visuals.gd")
const Motorist := preload("res://scenes/vehicles/motorist.gd")

@onready var parking: Parking = $"../CurbParking"
var _nearby: Parking.Space
var _preview: Car
var _drivable: Dictionary[Parking.Space, Car] = {}
var _away: Array[Parking.Space] = []
var marker := Vector3.INF
var _scan := 0.0
var _origin := Vector3.INF
var _traffic: Array[Driver] = []


class TrafficSpace extends Parking.Space:
	var source: Driver

	func _init(driver: Driver) -> void:
		source = driver
		model = driver.model_id
		color = driver.finish
		pose = driver.global_transform


class TrafficRig extends Node3D:
	var visuals: Visuals
	var model: Node3D

	func _physics_process(_delta: float) -> void:
		var car := get_parent() as Car
		visuals.brake(car.brake or car.handbrake)
		for i in 4:
			visuals.pose(i, car.steering_angle, car.spin[i], (car.wheel_radius + car.travel[i]) / model.scale.y)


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


func _physics_process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	if not player or not player.has_method("set_controls_enabled") or not get_tree().has_group(&"wanted"):
		return
	_stream(player.global_position)
	var next: Parking.Space
	if not player.has_meta(&"active_vehicle") and player.is_visible_in_tree() \
			and player.controls_enabled and not (player.has_method("is_swimming") and player.is_swimming()):
		_traffic.clear()
		for stream in get_tree().get_nodes_in_group(&"road_traffic"):
			_traffic.append_array(stream.cars)
		next = _near_door(player)
		_scan -= delta
		if _scan <= 0 or _origin.distance_squared_to(player.global_position) > 1.0 or next != _nearby:
			_origin = player.global_position
			_scan = 0.2
			_find_car(player)
	else:
		marker = Vector3.INF
		_scan = 0.0
	if next == _nearby:
		if next is TrafficSpace:
			next.source.held_at_door = _preview.can_enter(player)
		return
	if _preview:
		if is_instance_valid(_preview.traffic_source):
			_preview.traffic_source.held_at_door = false
		_preview.free()
		_preview = null
	_nearby = next
	if next:
		# Only the nearest door needs an input handler. Keep its curb mesh and
		# world collider in the batch until a valid entry actually occurs.
		_preview = _make_car(next, false)
		if next is TrafficSpace:
			_preview.traffic_source = next.source
			next.source.held_at_door = _preview.can_enter(player)
		elif hash(next.id) % 5 == 0:
			_preview.add_child(Motorist.new(true, next.id))
		_preview.stolen.connect(_take, CONNECT_ONE_SHOT)


func _near_door(player: CharacterBody3D) -> Parking.Space:
	var feet := player.global_position
	var next := parking.closest(feet)
	var best := feet.distance_squared_to(next.pose.origin) if next else 9.0
	for driver in _traffic:
		var distance := feet.distance_squared_to(driver.global_position)
		if distance >= best or driver.speed > 0.1:
			continue
		best = distance
		if _nearby is TrafficSpace and _nearby.source == driver:
			next = _nearby
		else:
			next = TrafficSpace.new(driver)
		if not driver.has_node("Motorist"):
			driver.add_child(Motorist.new(false, driver.get_instance_id()))
	return next


func _find_car(player: CharacterBody3D) -> void:
	marker = Vector3.INF
	for node in get_tree().get_nodes_in_group(&"vehicle"):
		var car := node as Car
		if not car or car == _preview or car.driver or car.linear_velocity.length() > 0.75:
			continue
		if car.owned and car.can_enter(player):
			marker = car.global_position
			return
		_consider(car.global_transform, player, car.get_rid())
	for driver in _traffic:
		var distance := _origin.distance_squared_to(driver.global_position)
		var person := driver.get_node_or_null("Motorist")
		if not person and distance < 22 * 22:
			driver.add_child(Motorist.new(false, driver.get_instance_id()))
		elif person and distance > 30 * 30:
			person.free()
		if driver.speed <= 0.1:
			_consider(driver.global_transform, player, driver.get_rid())
	for space in parking.nearby(_origin, 120.0):
		if _origin.distance_squared_to(space.pose.origin) >= _origin.distance_squared_to(marker):
			break
		if _consider(space.pose, player):
			break


func _consider(pose: Transform3D, player: CharacterBody3D, body := RID()) -> bool:
	var distance := _origin.distance_squared_to(pose.origin)
	if pose.basis.y.y < 0.7 or distance >= minf(120.0 * 120.0, _origin.distance_squared_to(marker)):
		return false
	for side in [-1.0, 1.0]:
		if Car.door_landing(pose, side, player, body).is_finite():
			marker = pose.origin
			return true
	return false


func _take() -> void:
	if not _nearby is TrafficSpace:
		parking.take(_nearby)
	_activate(_nearby, _preview)
	_preview = null
	_nearby = null


func _activate(space: Parking.Space, car: Car) -> void:
	_drivable[space] = car
	car.get_node("Body").disabled = false
	car.get_node("Rig").show()
	if space is TrafficSpace:
		_take_traffic(space, car)
		return
	car.add_child(parking.body_mesh(space))
	if parking.has_split_wheels(space):
		var wheels := WheelSet.new(Parking.MODELS[space.model].instantiate())
		car.wheel_radius = wheels.radius
		car.add_child(wheels)


func _take_traffic(space: TrafficSpace, car: Car) -> void:
	var rig := TrafficRig.new()
	car.add_child(rig)
	if space.source:
		rig.model = space.source.model
		rig.visuals = space.source.visuals
		# Driving takes over suspension from the traffic road fit.
		rig.model.basis = Basis.from_scale(space.source.model_scale)
		for i in 4:
			rig.visuals.set_wheel_height(i, space.source.wheel_heights[i])
		rig.model.reparent(rig, false)
		space.source.get_parent().surrender(space.source)
		space.source = null
		car.traffic_source = null
	else:
		rig.model = Driver.build_model(space.model, space.color)
		rig.visuals = Visuals.new(rig.model, true)
		rig.add_child(rig.model)
	rig.model.position.y = 0
	car.wheel_radius = rig.visuals.wheels[0].position.y * rig.model.scale.y
	rig.reset_physics_interpolation()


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
	if space is TrafficSpace and space.model == 1:
		car.vehicle_label = "coupe"
		axle = Vector3(Car.TRACK, -Car.FRONT, Car.REAR)
	car.wheel_contacts = [
		Vector3(-axle.x, 0, -axle.y), Vector3(axle.x, 0, -axle.y),
		Vector3(-axle.x, 0, axle.z), Vector3(axle.x, 0, axle.z),
	]
	var body := car.get_node("Body") as CollisionShape3D
	var shape := parking.body_shape(space)
	if space is TrafficSpace and space.model == 1:
		shape = body.shape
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
	car.reset_physics_interpolation()
	return car
