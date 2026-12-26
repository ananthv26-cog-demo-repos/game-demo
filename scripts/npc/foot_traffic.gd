extends Node3D
## SFWorld owns one street population across district and terrain seams.

const Walker := preload("pedestrian.gd")
const Lights := preload("res://scripts/core/traffic/broadway_signal.gd")
const Cast := preload("crowd.gd")
const Dialogue := preload("city_dialogue.gd")
enum CastPool { ALL, STREET, NIGHT }
const LIMIT := 36
const RANGE := 125.0
const RAIL_GROUP_SPACING := 91.0
const NAMES := ["Alex", "Ari", "Robin", "Sam", "Casey", "Quinn", "Kim", "Max",
	"Sky", "Jay", "Ray", "Val", "Jules", "Lou", "Kai", "Rio", "Sydney", "Sid",
	"Dev", "Cam", "Andi", "Noel", "Sammy", "Fin", "Bo", "Em", "Kitty", "Charlie",
	"Brook", "Shelby", "Lin", "Jess", "Nicky", "Shay", "Drew", "Pat", "Kris", "Mel",
	"Jody", "Morgan", "Ellis", "Toni", "Terry", "Eden", "Dana", "Jackie", "Maxie",
	"Frankie", "Joey", "Jin", "Ash", "Jessie", "Remy", "Chris", "Dani", "Jan"]

var _cells: Dictionary
var _active: Dictionary[int, Walker] = {}
var _queue: Array[Dictionary] = []
var _memory := {}
var _last := Vector2.INF
var _refresh := 0.0
var _portal_count := 0
var _models := Cast.STREET + Cast.BAR.values()
@onready var world := get_parent()


func _ready() -> void:
	var file := FileAccess.open("res://assets/city/walks.sfdata", FileAccess.READ)
	var size := file.get_32()
	var bytes := file.get_buffer(file.get_32()).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	_cells = JSON.parse_string(bytes.get_string_from_utf8())


func add_sidewalk(a: Vector2, b: Vector2, spacing: int) -> void:
	var cell := Vector2i(((a + b) / 512).floor())
	_cells.get_or_add("%d,%d" % [cell.x, cell.y], []).append([a.x, a.y, b.x, b.y, spacing, false])


func _physics_process(delta: float) -> void:
	var focus: Vector2 = world.focus
	_refresh -= delta
	# Storefronts bring raised pavement with them. Recheck before walkers move.
	var portals := get_tree().get_node_count_in_group(&"enterable_interior")
	if portals != _portal_count or _refresh <= 0 or _last.distance_squared_to(focus) > 100:
		_portal_count = portals
		_refresh = 1.0
		_last = focus
		_plan(focus)
	# Spread rig instantiation and physics probes across ticks, even after teleporting.
	if not _queue.is_empty() and _active.size() < LIMIT:
		_spawn(_queue.pop_back())


func _plan(focus: Vector2) -> void:
	_queue.clear()
	var center := Vector2i((focus / 256).floor())
	for x in range(center.x - 1, center.x + 2):
		for z in range(center.y - 1, center.y + 2):
			for row in _cells.get("%d,%d" % [x, z], []):
				var a := Vector2(row[0], row[1])
				var b := Vector2(row[2], row[3])
				if Geometry2D.get_closest_point_to_segment(focus, a, b).distance_to(focus) <= RANGE:
					_block(focus, a, b, int(row[4]), row[5])
	var night: bool = world.clock.night_fraction() >= 0.5
	for walk: Path3D in get_tree().get_nodes_in_group(&"elevated_walk"):
		_elevated_walk(focus, walk, night)
	for portal in get_tree().get_nodes_in_group(&"enterable_interior"):
		if not portal is Node3D or not portal.is_visible_in_tree():
			continue
		for sign_x in [-1, 1]:
			# Leave room for the storefront planters and each friend's clearance capsule.
			var pos: Vector3 = portal.to_global(Vector3(2.85 + 0.58 * sign_x, 0, 1.85))
			var front: Vector3 = portal.global_basis.x * -sign_x + portal.global_basis.z * 0.18
			var start := Vector2(pos.x, pos.z)
			_offer(focus, hash(start), PackedVector2Array([start, start + Vector2(front.x, front.z)]),
					start, pos.y, weakref(portal))
	_queue.sort_custom(func(a, b): return a.distance > b.distance)
	var farthest := 0.0
	var release := 0
	for id in _active.keys():
		var person := _active[id]
		var p := person.global_position
		var distance := focus.distance_to(Vector2(p.x, p.z))
		if distance > RANGE + 28 or p.y < -8 or (person.portal and not person.portal.get_ref()):
			_remove(id)
			continue
		if not night and person.role == "night_visitor":
			# Leave the railing at dawn, then retire the group before the daytime shift.
			if world.clock.daylight_fraction() > 0 and person.state == Walker.State.ROUTINE:
				_remove(id)
				continue
			if person.portal:
				person.portal = null
				person.path.reverse()
		person.check_pavement()
		person.pose_interval = 0.0 if distance < 22 else 0.06 if distance < 50 else 0.11
		if distance > farthest:
			farthest = distance
			release = id
	if _active.size() == LIMIT and not _queue.is_empty() and farthest > _queue.back().distance + 28:
		_remove(release)


func _remove(id: int) -> void:
	var person := _active[id]
	if not person.memory.is_empty():
		_memory[id] = [person.memory, person.model_index, NAMES.find(str(person.name))]
	person.queue_free()
	_active.erase(id)


func _elevated_walk(focus: Vector2, walk: Path3D, night: bool) -> void:
	var distance := 0.0
	for i in range(walk.curve.point_count - 1, 0, -1):
		var start := walk.to_global(walk.curve.get_point_position(i - 1))
		var end := walk.to_global(walk.curve.get_point_position(i))
		var a := Vector2(start.x, start.z)
		var b := Vector2(end.x, end.z)
		var length := a.distance_to(b)
		var meters := fposmod(7.0 - distance, RAIL_GROUP_SPACING)
		distance += length
		if Geometry2D.get_closest_point_to_segment(focus, a, b).distance_to(focus) > RANGE:
			continue
		var along := a.direction_to(b)
		var rail := along.orthogonal()
		var grade := Vector2(start.y, end.y)
		# Allow 0.60 m player-to-walker and 0.56 m walker-to-visitor clearance.
		_block(focus, a, b, 22, false, grade, 0.63)
		# After dark, friends stop at the outer railing, clear of both walking lanes.
		if not night:
			continue
		while meters < length:
			var middle := b - along * meters + rail * 1.21
			var height := lerpf(end.y, start.y, meters / length)
			for sign_z: int in [-1, 1]:
				var pos := middle + along * (sign_z * 0.65)
				var path := PackedVector2Array([a, b])
				if sign_z > 0:
					path.reverse()
				_offer(focus, hash(pos), path, pos, height, weakref(walk), false, CastPool.NIGHT)
			meters += RAIL_GROUP_SPACING


func _block(focus: Vector2, a: Vector2, b: Vector2, spacing: int, wide: bool,
		grade := Vector2.INF, lane_offset := 0.36) -> void:
	if spacing == 0:
		var leg := (b - a).orthogonal().normalized() * -9
		var path := PackedVector2Array([a + leg, a, b, b + leg])
		var lights: Lights
		var street := world.get_node_or_null("StreetTraffic")
		if street:
			for junction: Vector2 in street.signals:
				if absf(junction.distance_to((a + b) * 0.5) - 8.5) < 0.05:
					lights = street.signals[junction]
					path = lights.crossing(a, b)
					break
		if hash(a) % 2:
			path.reverse()
		_offer(focus, hash(a), path, path[0].lerp(path[1], (hash(b) % 90) / 100.0),
				INF, null, false, CastPool.ALL, lights)
		return
	var count := maxi(1, roundi(a.distance_to(b) / spacing))
	var side := a.direction_to(b).orthogonal() * lane_offset
	for i in count:
		var id := hash([a, i])
		var forwards := (i + hash(a)) % 2 == 0
		var offset := side if forwards else -side
		var path := PackedVector2Array([a + offset, b + offset])
		if not forwards:
			path.reverse()
		var fraction := (i + 0.25 + (id % 51) / 100.0) / count
		var height := INF if grade == Vector2.INF else lerpf(grade.x, grade.y, fraction)
		var pool := CastPool.ALL if grade == Vector2.INF else CastPool.STREET
		_offer(focus, id, path, a.lerp(b, fraction) + offset, height, null, wide, pool)


func _offer(focus: Vector2, id: int, path: PackedVector2Array, start: Vector2,
		height := INF, portal: WeakRef = null, wide := false, pool := CastPool.ALL,
		lights: Lights = null) -> void:
	var distance := focus.distance_to(start)
	if _active.has(id) or distance > RANGE or distance < 1.4:
		return
	if is_inf(height):
		height = world.ground_height(start)
		if height < -1.0:
			return
	_queue.append({"distance": distance, "id": id, "path": path, "start": start,
			"height": height, "portal": portal, "wide": wide, "pool": pool, "lights": lights})


func _spawn(slot: Dictionary) -> void:
	var id: int = slot.id
	if _active.has(id) or (slot.portal and not slot.portal.get_ref()):
		return
	var street := world.get_node_or_null("StreetTraffic")
	if street and not slot.portal:
		var path: PackedVector2Array = slot.path
		if path.size() == 4:
			if not street.curb_clear(path[1]) or not street.curb_clear(path[2]):
				return
		else:
			# At diagonal intersections a sidewalk can end in a live lane.
			# Turn around sooner, without moving anyone already on the street.
			for i in 2:
				while not street.curb_clear(path[i]):
					if path[i].distance_to(path[1 - i]) < 4.0:
						return
					path[i] = path[i].move_toward(path[1 - i], 1.0)
			if not street.curb_clear(slot.start):
				return
	var pos := Vector3(slot.start.x, slot.height, slot.start.y)
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP, pos + Vector3.DOWN, 1)
	var floor_hit := space.intersect_ray(ray)
	if floor_hit.is_empty() or floor_hit.normal.y < 0.85:
		return
	pos = floor_hit.position + Vector3.UP * 0.05
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.7
	query.shape = capsule
	query.transform.origin = pos + Vector3.UP
	query.collision_mask = 15
	if not space.intersect_shape(query, 1).is_empty():
		return
	var person := Walker.new()
	person.path = slot.path
	person.lights = slot.lights
	person.street = world
	person.portal = slot.portal
	if not person.portal and person.path.size() == 2:
		var center := (person.path[0] + person.path[1]) * 0.5
		person._passing.set_sidewalk(person.path, world.data.roads_in(Rect2(center, Vector2.ZERO).grow(10)))
	var look := person.path[1] - Vector2(pos.x, pos.z)
	person.rotation.y = atan2(-look.x, -look.y)
	person.position = pos
	person.pace = 1.12 + (id % 47) * 0.012
	var index := id % NAMES.size()
	if _memory.has(id):
		person.memory = _memory[id][0]
		person.model_index = _memory[id][1]
		index = _memory[id][2]
	else:
		person.model_index = _choose_model(pos, id, slot.pool)
	while has_node(NAMES[index]):
		index = (index + 1) % NAMES.size()
	var temperament: String = ["steady", "restless", "bold", "wary"][id % 4]
	var model: Array = _models[person.model_index]
	var role := "local"
	var topic := "walk" if (id >> 4) % 2 == 0 else "errand"
	if slot.pool == CastPool.NIGHT:
		role = "night_visitor"
		topic = "ships" if id % 2 == 0 else "band"
	elif person.portal:
		topic = "door"
	elif slot.wide and (id >> 8) % 8 == 0:
		topic = "dog"
		person.add_to_group(&"dog_walker")
	person.configure([NAMES[index], role, temperament, model[3], Dialogue.walker(model[0], topic)])
	add_child(person)
	person._pause = (id % 31) * 0.01
	_active[id] = person


func _choose_model(pos: Vector3, id: int, pool: CastPool) -> int:
	# Keep the same face out of adjacent doorways and opposite crossing lanes.
	var gaps: Array[float] = []
	gaps.resize(_models.size())
	gaps.fill(45.0)
	for person: Walker in _active.values():
		var i := person.model_index
		gaps[i] = minf(gaps[i], pos.distance_to(person.global_position))
	var first := Cast.STREET.size() if pool == CastPool.NIGHT else 0
	var end := Cast.STREET.size() if pool == CastPool.STREET else gaps.size()
	var choice := first + id % (end - first)
	for i in range(first, end):
		if gaps[i] > gaps[choice]:
			choice = i
	return choice
