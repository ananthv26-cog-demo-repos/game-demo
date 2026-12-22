extends "kit.gd"

const Stand := preload("stand.gd")
const Tent := preload("tent.gd")
const Pack := preload("pack_up.gd")
const World := preload("res://scenes/world/sf_world.gd")
const NOON := 12 * 60
# Trucks unload out of sight an hour ahead, one stand a frame, so opening only reveals them.
const SETUP := 7 * 60
# Opening late, as when the district loads mid-market, spends this much of each frame catching up.
const CATCH_UP_USEC := 8000
const PRODUCE := [
	["Ana", "DELTA  PEARS", "add645", "Golden pears. Picked yesterday in the Delta."],
	["Omar", "BLOOD  ORANGE", "ff6925", "Take a slice. The juice stains, though."],
	["Toni", "HEIRLOOMS", "ee3327", "Tomatoes like this won't last till noon."],
	["Roy", "SANTA  ROSA", "ad517a", "Best plums this side of the bridge."],
	["Rae", "GRAVENSTEINS", "e0c850", "My dad planted those apple trees."],
	["Ken", "MEYER  LEMON", "ffc32a", "Try the lemons with a little sea salt."],
]

var stalls: Node3D
var packing: Node3D
var world: World
var hall: Node3D
var vendors: Array[Node3D] = []
var occupied := {}
var open := false
var _setup: Array[Callable] = []
var canopy := Tent.canopy()


func install(city: World, building: Node3D) -> void:
	world = city
	hall = building
	var clock := world.clock
	for x in [-1.32, 1.32]:
		part(METAL, Vector3(x, 0.91, 0), Vector3(0.09, 1.82, 0.09), PATINA_BLUE)
	solid(METAL, Vector3(0, 1.34, 0), Vector3(2.92, 0.96, 0.13), PATINA_BLUE)
	part(LIGHT, Vector3(0, 1.8, 0), Vector3(2.92, 0.035, 0.15), AMBER)
	for side in [-1, 1]:
		var angle := PI if side == -1 else 0.0
		lettering("FERRY PLAZA   /   FARMERS MARKET", Vector3(0, 1.53, side * 0.08), 2.65, IVORY, angle)
		lettering("SATURDAYS    8 AM – NOON", Vector3(0, 1.17, side * 0.08), 2.6, AMBER, angle)
	lamp(Vector3(0, 2.35, 0), 5)
	var directions := lettering("FRONT PLAZAS   /   THROUGH HALL TO BAY", Vector3(0, 0.61, 0.065), 2.55)
	part(METAL, Vector3(0, 0.61, 0), Vector3(2.92, 0.4, 0.1), PATINA_BLUE)
	directions.material_override.emission_energy_multiplier = 0.6
	finish()
	clock.market_changed.connect(_toggle)
	clock.minute_changed.connect(_check_schedule)
	_check_schedule(clock.weekday, clock.minute)
	if clock.market_open():
		_toggle(true)


const PATINA_BLUE := "126071"


func _check_schedule(day: int, minute: int) -> void:
	var due: bool = day == world.clock.Day.SATURDAY and minute >= SETUP and minute < NOON
	if due and not stalls:
		_plan()
	elif not due and stalls and not open:
		_discard()
	if packing and (day != world.clock.Day.SATURDAY or minute < NOON or minute > NOON + Pack.DURATION):
		_clear()


func _clear() -> void:
	parent.remove_child(packing)
	packing.queue_free()
	packing = null


func _discard() -> void:
	_setup.clear()
	occupied.clear()
	vendors.clear()
	parent.remove_child(stalls)
	stalls.queue_free()
	stalls = null


func _toggle(opening: bool) -> void:
	open = opening
	if not open:
		if stalls and not stalls.visible:
			_discard()
		elif stalls:
			occupied.clear()
			vendors.clear()
			packing = stalls
			stalls = null
			packing.name = "PackingUp"
			if world.clock.weekday != world.clock.Day.SATURDAY or world.clock.minute != NOON:
				_clear()
				return
			for booth in packing.get_children():
				Pack.new(booth).close(world.focus)
			var timer := packing.create_tween()
			timer.tween_interval(Pack.DURATION)
			timer.tween_callback(_clear)
		return
	stalls.name = "SaturdayStalls"
	if settled():
		_reveal()


func settled() -> bool:
	return not open or _setup.is_empty()


func _reveal() -> void:
	stalls.process_mode = Node.PROCESS_MODE_INHERIT
	stalls.show()


func _plan() -> void:
	stalls = Node3D.new()
	stalls.name = "MarketSetup"
	stalls.hide()
	# Hidden stands must not block the plaza before opening.
	stalls.process_mode = Node.PROCESS_MODE_DISABLED
	parent.add_child(stalls)
	stalls.global_transform = hall.global_transform
	# Metres from the clock: +X south along the facade, -Z toward the bay.
	# Leave the central arcade, doors and the road at Z=32 open.
	for i in PRODUCE.size():
		_setup.append(_orchard.bind(i))
	_pair("South", Vector2(20.5, 20.9), 3)
	for side in [-1, 1]:
		for start in [35, 56, 77]:
			_pair("North" if side < 0 else "South", Vector2(start * side, 20.9), 2 if start == 77 else 3, side)
	# Wrap the front row around the pedestrian crossing, not the vehicle lanes.
	var plaza := stalls.to_local(parent.global_position)
	for x in [-30.5, -26.4, -22.3, -18.2, 10.6, 22.2, 26.3]:
		_tent("Crossing", plaza.x + x, plaza.z - 1.95, -0.32 if x < 0 else -0.12)
	# Use the tree gap rather than crossing the diagonal view to the arrow.
	_tent("Crossing", plaza.x - 5.6, plaza.z + 0.9, -0.23)
	# Face Steuart from both sides of the pedestrian plaza, clear of the rails.
	for side in [-1, 1]:
		for i in 3:
			_street_tent("Steuart", 11.8 + 0.7 * i, side * (6.2 + 4.2 * i), 0.15 - side * 0.18)
	# Satellite pair on the wide plaza-side sidewalk before the turn.
	for along in [-24.0, -18.5]:
		_street_tent("Corner", along, -16, 1.11)
	for z in [16, -5, -26]:
		_pair("Driveway", Vector2(111.2, z), 4, 1, true)
	# The rear concourse opens onto a narrower apron north of the pier.
	for x in [-22, 32]:
		for i in 4:
			_tent("Apron", x + i * 4.35, -45.5, PI)
	for x in [58, 82]:
		_pair("Bay", Vector2(x, -50.5), 5)
	_pair("Pier", Vector2(98, -62), 4, 1, true)


func _pair(zone: String, center: Vector2, count: int, direction := 1, along_pier := false) -> void:
	for j in count:
		for side in [-1, 1]:
			var offset := j * 4.35 * direction
			if along_pier:
				_tent(zone, center.x + side * 3.45, center.y - offset, -side * PI / 2)
			else:
				_tent(zone, center.x + offset, center.y + side * 3.45, PI if side > 0 else 0.0)


# Market Street runs northeast from the tracks to the clock, with Steuart at the origin.
func _street_tent(zone: String, along: float, across: float, yaw: float) -> void:
	var local := stalls.to_local(Vector3(along, 0, across).rotated(Vector3.UP, PI / 4))
	_tent(zone, local.x, local.z, yaw)


func _orchard(i: int) -> void:
	var stand := _place("Orchard", -20.5 - 4.6 * (i % 3), 23.6 if i < 3 else 17.6, PI if i < 3 else 0.0)
	var kit := Stand.new(stand.get_node("Frame"))
	kit.build(i, PRODUCE[i])
	_setup.push_front(func(): kit.staff(i, PRODUCE[i]))


func _tent(zone: String, x: float, z: float, yaw: float) -> void:
	_setup.append(_pitch.bind(zone, x, z, yaw))


func _pitch(zone: String, x: float, z: float, yaw: float) -> void:
	var stand := _place(zone, x, z, yaw)
	Tent.new(stand.get_node("Frame")).set_up(vendors.size() - 1, canopy, zone)


func _place(zone: String, x: float, z: float, yaw: float) -> Node3D:
	var stand := Node3D.new()
	stand.name = zone + str(stalls.get_child_count() + 1)
	stand.position = Vector3(x, 0, z)
	stand.rotation.y = yaw
	stalls.add_child(stand)
	for label in ["Frame", "Counter"]:
		var group := Node3D.new()
		group.name = label
		stand.add_child(group)
	var at := stand.global_position
	if absf(x) > 105 or z > 4 or z < -52:
		stand.global_position.y = world.ground_height(Vector2(at.x, at.z))
	if zone != "Orchard":
		vendors.append(stand)
	return stand


# Keep the full footprint visible. Only simulate people within walking range.
func stream(focus: Vector2) -> void:
	var started := Time.get_ticks_usec()
	while _setup:
		_setup.pop_front().call()
		if not open or Time.get_ticks_usec() - started >= CATCH_UP_USEC:
			break
	if not open or _setup:
		return
	if not stalls.visible:
		_reveal()
	for i in vendors.size():
		var vendor := vendors[i]
		var p := vendor.global_position
		var distance := focus.distance_squared_to(Vector2(p.x, p.z))
		var radius := 85 if vendor.name.begins_with("Steuart") else 42
		if occupied.has(i):
			if distance > (radius + 12) ** 2:
				occupied[i].queue_free()
				occupied.erase(i)
		elif distance < radius ** 2:
			var crowd := Node3D.new()
			vendor.add_child(crowd)
			occupied[i] = crowd
			Tent.new(crowd).populate(i)
			break
