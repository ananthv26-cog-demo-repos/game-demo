extends Control

const CENTER := Vector2(140, 140)
const RADIUS := 119.0
const INK := Color("#061222")
const ICE := Color("#9ef5ff")
const MISSION := Color("#ffae63")
const PIN := Color("#bda7ff")
const StreetRoute := preload("res://scenes/ui/street_route.gd")
const CAR := Color("#7affcc")

var origin := Vector2.ZERO
var meters := 160.0
var heading := 0.0
var view_angle := 0.0
var goal := Vector2.INF
var waypoint := Vector2.INF
var activity := ""
var route: StreetRoute
var car := Vector2.INF

var _world: Node
var _area := Rect2()
var _roads: Array[PackedVector2Array] = []
var _places: Array = []
var _poi_timer := 0.0


func track(world: Node, actor: Node3D, driving: bool, delta: float) -> void:
	var pos := actor.global_position
	origin = Vector2(pos.x, pos.z)
	heading = -actor.global_rotation.y
	var camera := get_viewport().get_camera_3d()
	view_angle = -camera.global_rotation.y if camera else heading
	var pin: Vector2 = world.waypoint if world else Vector2.INF
	if world != _world:
		route = null
	if world != _world or waypoint != pin:
		waypoint = pin
		activity = world.pinned_activity() if world and world.has_method("pinned_activity") else ""
		if not activity.is_empty() and not route and world.has_node("StreetTraffic"):
			route = StreetRoute.new(world.get_node("StreetTraffic").exits, world.data)
	var radius := 300.0 if driving else 160.0
	if route:
		var on_land: bool = actor is RigidBody3D if driving else not (actor.has_method("is_swimming") and actor.is_swimming())
		var target := waypoint if on_land and not activity.is_empty() else Vector2.INF
		var speed := (actor as RigidBody3D).linear_velocity.length() if driving and on_land else 0.0
		var occupied := _bay_occupied.bind(actor) if driving and on_land else Callable()
		route.update(origin, target, driving, Vector2.UP.rotated(heading), delta, speed, occupied)
		if target.is_finite():
			radius = clampf(route.remaining * 1.5, 70 if driving else 42, 205 if driving else 105)
	meters = lerpf(meters, radius, 1.0 - exp(-3.0 * delta))
	# Fetch an oversized area only when approaching the edge of the last query.
	var window := Rect2(origin, Vector2.ZERO).grow(meters)
	if world != _world or not _area.encloses(window) or (not world and not _roads.is_empty()):
		_world = world
		_area = window.grow(160.0)
		if world:
			_roads = world.roads_in(_area)
			_poi_timer = 0.0
		else:
			_roads = []
			_places = []
	# Time-limited locations (the Ferry Plaza market) change even at rest.
	_poi_timer -= delta
	if world and _poi_timer <= 0.0:
		_places = world.points_of_interest()
		_poi_timer = 1.0
	queue_redraw()


func _bay_occupied(center: Vector2, axis: Vector2, vehicle: RigidBody3D) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	# Baked curb cars are world bodies. Probe above the sloping road.
	box.size = Vector3(2.3, 0.9, 6.0)
	query.shape = box
	query.collision_mask = 1 | 4 | 8
	query.exclude = [vehicle.get_rid()]
	query.transform = Transform3D(Basis(Vector3.UP, -Vector2.UP.angle_to(axis)),
			Vector3(center.x, _world.ground_height(center) + 0.95, center.y))
	return not vehicle.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func project(point: Vector2) -> Vector2:
	return (point - origin) * (RADIUS / meters)


# Clip individual segments, including through roads with both ends off-screen.
static func clip_road(a: Vector2, b: Vector2) -> PackedVector2Array:
	var axis := a.direction_to(b)
	var along := a.dot(axis)
	var nearest := a - axis * along
	var extent_sq := RADIUS * RADIUS - nearest.length_squared()
	if extent_sq <= 0.0:
		return []
	var extent := sqrt(extent_sq)
	var start := maxf(-extent, along)
	var end := minf(extent, b.dot(axis))
	if start >= end:
		return []
	return [nearest + axis * start, nearest + axis * end]


func _draw() -> void:
	draw_set_transform(CENTER)
	draw_circle(Vector2.ZERO, 131, Color(INK, 0.91), true, -1, true)
	for i in range(-2, 3):
		var d := i * 44.0
		var edge := sqrt(RADIUS * RADIUS - d * d)
		draw_line(Vector2(d, -edge), Vector2(d, edge), Color(ICE, 0.08))
		draw_line(Vector2(-edge, d), Vector2(edge, d), Color(ICE, 0.08))
	var streets := PackedVector2Array()
	for road in _roads:
		for i in range(1, road.size()):
			streets.append_array(clip_road(project(road[i - 1]), project(road[i])))
	if not streets.is_empty():
		draw_multiline(streets, Color("#32546d"), 8.0, true)
		draw_multiline(streets, Color("#6992a4"), 3.0, true)
	for poi: Dictionary in _places:
		var p := project(poi.position)
		if p.length() < RADIUS - 6:
			draw_circle(p, 6, INK)
			draw_circle(p, 4, ICE, false, 2, true)
	for dock: Node3D in get_tree().get_nodes_in_group(&"boat_dock"):
		var p := project(Vector2(dock.global_position.x, dock.global_position.z))
		if p.length() < RADIUS - 10:
			draw_circle(p, 10, INK)
			draw_line(p + Vector2.UP * 6, p + Vector2.DOWN * 6, ICE, 2)
			draw_circle(p + Vector2.UP * 4, 2, ICE, false, 2, true)
			draw_arc(p, 6, 0, PI, 10, ICE, 2, true)
	if not activity.is_empty() and route:
		_draw_route()
	_draw_bezel()
	draw_set_transform(CENTER, view_angle)
	draw_colored_polygon([Vector2.ZERO, Vector2(-48, -70), Vector2(48, -70)], Color(ICE, 0.14))
	_marker(goal, MISSION)
	if activity.is_empty() or (route and not route.driving and route.final_leg and not route.arrived):
		_marker(waypoint, PIN)
	if car.is_finite():
		var offset := marker_offset(project(car))
		draw_set_transform(CENTER + offset)
		draw_circle(Vector2.ZERO, 14, INK, true, -1, true)
		draw_car(self, Vector2.ZERO)
	draw_set_transform(CENTER, heading)
	var arrow := PackedVector2Array([Vector2(0, -14), Vector2(10, 10), Vector2(0, 6), Vector2(-10, 10), Vector2(0, -14)])
	draw_polyline(arrow, INK, 5, true)
	draw_colored_polygon(arrow.slice(0, 4), Color.WHITE)


func _draw_route() -> void:
	var lines := PackedVector2Array()
	for i in range(1, route.path.size()):
		var a := project(route.path[i - 1])
		var b := project(route.path[i])
		lines.append_array(clip_road(a, b))
		if b.length() > RADIUS:
			break
	if lines.is_empty():
		return
	draw_multiline(lines, INK, 12, true)
	draw_multiline(lines, PIN, 7, true)
	var tip := lines[-1]
	if tip.length() > 25:
		var dir := lines[-2].direction_to(tip)
		var base := tip - dir * 10
		draw_polyline([base + dir.orthogonal() * 7, tip, base - dir.orthogonal() * 7], Color.WHITE, 4, true)


static func draw_car(canvas: Control, at: Vector2) -> void:
	for side in [-1, 1]:
		canvas.draw_rect(Rect2(at + Vector2(side * 7 - 2, 4), Vector2(4, 4)), CAR)
	canvas.draw_rect(Rect2(at + Vector2(-10, -1), Vector2(20, 6)), CAR)
	var roof := PackedVector2Array()
	for p in [Vector2(-8, 0), Vector2(-5, -6), Vector2(5, -6), Vector2(8, 0)]:
		roof.append(at + p)
	canvas.draw_polyline(roof, CAR, 2, true)
	for side in [-1, 1]:
		canvas.draw_circle(at + Vector2(side * 6, 2), 1.5, INK)


func _draw_bezel() -> void:
	draw_arc(Vector2.ZERO, 131, 0, TAU, 128, Color(ICE, 0.56), 1.5, true)
	for i in 60:
		var ray := Vector2.UP.rotated(i * TAU / 60)
		var major := i % 5 == 0
		draw_line(ray * (119 if major else 124), ray * 128, Color(ICE, 0.88 if major else 0.36), 2, true)
	draw_circle(Vector2(0, -124), 14, INK)
	draw_string(get_theme_font("font", "LocationTitle"), Vector2(-14, -118), "N", HORIZONTAL_ALIGNMENT_CENTER, 28, 18, ICE)


static func marker_offset(p: Vector2) -> Vector2:
	return p.normalized() * clampf(p.length(), 31.0, RADIUS - 8)


func _marker(point: Vector2, tint: Color) -> void:
	if not point.is_finite():
		return
	var p := project(point)
	draw_set_transform(CENTER)
	if p.length() < 1:
		draw_arc(Vector2.ZERO, 21, 0, TAU, 40, tint, 4, true)
		return
	var offset := marker_offset(p)
	if p.length() < offset.length():
		draw_line(Vector2.ZERO, offset, tint, 3, true)
	draw_set_transform(CENTER + offset, p.angle() + PI / 2)
	draw_circle(Vector2.ZERO, 12, INK, true, -1, true)
	if p.length() > RADIUS - 8:
		draw_colored_polygon([Vector2(-7, 4), Vector2(0, -7), Vector2(7, 4)], tint)
	else:
		draw_set_transform(CENTER + offset, PI / 4)
		draw_rect(Rect2(-6, -6, 12, 12), tint)
