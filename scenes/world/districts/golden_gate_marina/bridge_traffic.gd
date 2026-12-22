extends Node3D

const Driver := preload("res://scripts/core/traffic/street_driver.gd")
const RANGE := 225.0
const GAP := 65.0
# Cross-section centers of the curved US 101 approach, in Span coordinates.
const APPROACH := [
	Vector3(3.369, 54, 1118.114), Vector3(4.91, 54, 1136.229),
	Vector3(6.016, 54, 1154.344), Vector3(7.681, 54, 1172.458),
	Vector3(10.748, 54, 1190.573), Vector3(14.878, 54, 1208.687),
	Vector3(19.844, 53.997, 1226.802), Vector3(26.031, 53.986, 1244.916),
	Vector3(33.442, 53.97, 1263.031), Vector3(43.225, 53.918, 1281.146),
	Vector3(54.896, 53.817, 1299.26), Vector3(67.286, 53.648, 1317.374),
	Vector3(79.563, 53.247, 1335.489), Vector3(91.768, 52.672, 1353.604),
	Vector3(105.292, 52.303, 1371.718), Vector3(119.059, 52.118, 1389.833),
	Vector3(132.199, 52.1, 1407.947), Vector3(146.31, 52.115, 1426.062),
	Vector3(160.704, 52.049, 1444.176), Vector3(175.294, 52.02, 1462.291),
	Vector3(190.68, 51.979, 1480.406), Vector3(204.29, 51.54, 1498.52),
]

var lanes: Array[Curve3D] = []
var cars: Array[Driver] = []
var lamps: Array[OmniLight3D] = []
var last_focus := Vector2.INF
var refresh := 0.0
var serial := 0
@onready var world := get_tree().get_first_node_in_group(&"sf_world")
@onready var span: Node3D = get_parent()


func _ready() -> void:
	name = "BridgeTraffic"
	add_to_group(&"road_traffic")
	# StreetDriver and its obstacle probes use world coordinates.
	top_level = true
	global_transform = Transform3D.IDENTITY
	var centers := PackedVector3Array()
	for z in range(-1500, 1101, 20):
		var height := 54.0 + maxf(-1300 - z, 0) * 0.014
		if abs(z) <= 1100:
			height = 72.0 - 18.0 * pow(absf(z) / 1100.0, 1.75)
		centers.append(Vector3(0, height, z))
	centers.append_array(APPROACH)
	for side: int in [-1, 1]:
		var lane := Curve3D.new()
		lane.bake_interval = 2
		for i in centers.size():
			var tangent := centers[mini(i + 1, centers.size() - 1)] - centers[maxi(i - 1, 0)]
			var outward := Vector3.UP.cross(tangent).normalized() * side
			var center := centers[i]
			var point := span.to_global(center + outward * 4.85)
			if i == centers.size() - 1:
				# The south apron sinks below the terrain where the two roads meet.
				point.y = maxf(point.y, world.ground_height(Vector2(point.x, point.z)))
			lane.add_point(point)
			if i % 2 == 0 and center.z >= -1300 and center.z < 1430:
				_lamp(span.to_global(center + outward * 9.4 + Vector3.UP * 9.65))
		lanes.append(lane)
	world.clock.minute_changed.connect(_light)
	_light(0, 0)


func _lamp(at: Vector3) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = Color("ffdeae")
	lamp.light_specular = 0.32
	lamp.omni_range = 31
	lamp.omni_attenuation = 1.15
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 90
	lamp.distance_fade_length = 35
	add_child(lamp)
	lamps.append(lamp)


func _light(_day: int, _minute: int) -> void:
	var amount: float = world.clock.night_fraction()
	for lamp in lamps:
		lamp.visible = amount > 0
		lamp.light_energy = 18.0 * amount


func _physics_process(delta: float) -> void:
	refresh -= delta
	var focus: Vector2 = world.focus
	if refresh <= 0 or focus.distance_to(last_focus) > 40:
		_stream(focus)
		refresh = 0.4
	for i in range(cars.size() - 1, -1, -1):
		var car := cars[i]
		car.advance(world, delta, car.cruise)
		if car.distance <= 0 or car.distance >= car.elevated_path.get_baked_length():
			cars.remove_at(i)
			car.queue_free()


func surrender(car: Driver) -> void:
	cars.erase(car)
	remove_child(car)
	car.queue_free()


func _stream(focus: Vector2) -> void:
	var arrival := focus.distance_to(last_focus) > RANGE
	last_focus = focus
	for i in range(cars.size() - 1, -1, -1):
		if cars[i].xz().distance_to(focus) > RANGE + 20:
			cars[i].queue_free()
			cars.remove_at(i)
	var local := span.to_local(Vector3(focus.x, 0, focus.y))
	if absf(local.x) > RANGE + 215 or local.z < -1500 - RANGE or local.z > 1500 + RANGE:
		return
	for index in lanes.size():
		var lane := lanes[index]
		var direction := 1 if index == 0 else -1
		var length := lane.get_baked_length()
		var nearest := lane.get_closest_offset(Vector3(focus.x, 60, focus.y))
		var entry := clampf(nearest - direction * RANGE, 3, length - 3)
		if arrival:
			for j in range(-3, 4):
				var offset := nearest + j * GAP + (21 if index == 0 else -32)
				if offset > 3 and offset < length - 3:
					_spawn(lane, offset, direction)
		_spawn(lane, entry, direction)


func _spawn(lane: Curve3D, offset: float, direction: int) -> void:
	var point := lane.sample_baked(offset)
	var radius := Vector2(point.x, point.z).distance_to(world.focus)
	if radius < 14 or radius > RANGE + 5:
		return
	for other in cars:
		if other.elevated_path == lane and absf(other.distance - offset) < GAP - 5:
			return
	var car := Driver.new()
	car.elevated_path = lane
	car.distance = offset
	car.direction = direction
	car.cruise = 14.0 if direction > 0 else 15.0
	car.speed = car.cruise
	car.setup(serial % 2, Driver.PAINT[serial % Driver.PAINT.size()])
	serial += 1
	add_child(car)
	car.place(world)
	if car.test_move(car.global_transform, Vector3.ZERO, null, 0.01, true):
		car.free()
		return
	car.reset_physics_interpolation()
	cars.append(car)
