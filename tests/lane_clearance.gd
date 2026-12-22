extends SceneTree
## godot --headless --fixed-fps 60 -s tests/lane_clearance.gd
## Pass -- X Z to scan another North Beach neighborhood instead.

const SF := preload("res://scenes/world/sf_world.tscn")
const Traffic := preload("res://scripts/core/traffic/street_stream.gd")
const UNION := Vector2(-1339, -661)
const NORTH := Vector2(-930, -261)
const SITES := {
	Vector2(-1481, -792): "201006.0052744",
	Vector2(-1393, -804): "201006.0142306",
	Vector2(-1484, -594): "201006.0045127",
	Vector2(-1477.45, -553.825): "201006.0153877",
	Vector2(-1213, -734): "201006.0019017",
	Vector2(-1259, -494): "201006.0006263",
	Vector2(-1471, -742): "201006.0005514",
	Vector2(-1050, -327): "201006.0013898",
}

var world: Traffic.World
var traffic: Traffic
var district: Node3D
var failures := 0
var samples := 0
var other_hits := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var centers := [UNION, NORTH]
	if not args.is_empty():
		if args.size() != 2 or not args[0].is_valid_float() or not args[1].is_valid_float():
			push_error("Expected -- X Z")
			quit(1)
			return
		centers = [Vector2(float(args[0]), float(args[1]))]
	world = SF.instantiate()
	world.focus = centers[0]
	root.add_child(world)
	traffic = world.get_node("StreetTraffic")
	for center: Vector2 in centers:
		world.focus = center
		if not await _loaded():
			_check(false, "Missing streamed blocks at %s" % center)
			continue
		_scan(center)
	world.queue_free()
	await process_frame
	await process_frame
	print("Lane clearance: %d probes, %d failures" % [samples, failures])
	quit(int(failures != 0 or samples == 0))


func _loaded() -> bool:
	var cell := Vector2i((world.focus / 256).floor())
	for frame in 2400:
		await physics_frame
		district = world.get_node_or_null("Districts/north_beach_russian_hill/Neighborhood")
		if not district:
			continue
		var ready := true
		for x in range(-1, 2):
			for z in range(-1, 2):
				if not district.tiles.has(cell + Vector2i(x, z)):
					ready = false
		if ready:
			await physics_frame
			return true
	return false


func _scan(center: Vector2) -> void:
	var start := samples
	for kind in 2:
		traffic.rng.seed = 2084
		var car := Traffic.Driver.new()
		car.setup(kind, Color.WHITE)
		root.add_child(car)
		car.collision_mask = 1
		var visited := {}
		for lanes in traffic.exits.values():
			for lane: PackedVector2Array in lanes:
				if not _near(lane, center):
					continue
				traffic._route(car, lane, 0)
				_sweep(car, kind, center)
				for point: Vector2 in SITES:
					if point.distance_to(center) <= 240 and car.path.get_closest_point(point).distance_to(point) < 1.5:
						_drive(car, kind, point)
						visited[point] = true
		for point: Vector2 in SITES:
			if point.distance_to(center) <= 240:
				_check(visited.has(point), "Missing route at %s" % point)
				if kind == 0:
					_check(_frontage(point), "Missing wall or blocked footway at %s" % point)
		car.free()
	print(center, " probes ", samples - start)
	_check(samples > start, "No lanes near %s" % center)


func _near(lane: PackedVector2Array, center: Vector2) -> bool:
	for i in range(1, lane.size()):
		if Geometry2D.get_closest_point_to_segment(center, lane[i - 1], lane[i]).distance_to(center) < 250:
			return true
	return false


func _sweep(car: Traffic.Driver, kind: int, center: Vector2) -> void:
	var hit := KinematicCollision3D.new()
	for meter in ceili(car.path.get_baked_length()):
		car.distance = meter
		car.place(world)
		if car.xz().distance_to(center) > 240:
			continue
		var probe := -car.basis.z * 1.15
		probe.y = world.ground_height(car.xz() + Vector2(probe.x, probe.z)) + 0.035 - car.position.y
		samples += 1
		if car.test_move(car.global_transform, probe, hit, 0.001, true):
			var body := hit.get_collider() as Node
			if district.tiles.values().has(body.get_parent()):
				_check(false, "kind %d at %s hit wall %s on route to %s" % [kind, car.xz(), hit.get_position(), car.junction])
				break
			if not other_hits.has(body):
				print("Outside surveyed tiles: ", car.xz(), " ", body.get_path())
				other_hits[body] = true


func _frontage(point: Vector2) -> bool:
	for tile in district.tiles.values():
		var faces: Node = tile.get_node_or_null("StreetFaces")
		if not faces:
			continue
		for lot in faces._lots:
			if lot.key != absi(hash(SITES[point])):
				continue
			var detail := preload("res://scenes/world/street_faces.gd").new()
			detail.add_lot(world.data, lot, true)
			if detail.bake().is_empty():
				return false
			return _walk(point, lot.ring, tile)
	return false


func _walk(point: Vector2, ring: PackedVector2Array, tile: Node3D) -> bool:
	var space := world.get_world_3d().direct_space_state
	var walker := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.8
	walker.shape = capsule
	walker.collision_mask = 1
	var closest := INF
	var edge := -1
	for i in ring.size():
		var a := ring[i - 1]
		var b := ring[i]
		var normal := a.direction_to(b).orthogonal()
		var mid := (a + b) * 0.5
		if a.distance_to(b) < 3 or normal.dot(point - mid) < 0:
			continue
		var gap := Geometry2D.get_closest_point_to_segment(point, a, b).distance_to(point)
		if gap < closest:
			closest = gap
			edge = i
	if edge < 0 or closest > 12:
		return false
	var along := ring[edge - 1].direction_to(ring[edge])
	var face := (ring[edge - 1] + ring[edge]) * 0.5
	var eye := Vector3(face.x, world.ground_height(face) + 1, face.y)
	var out := Vector3(along.y, 0, -along.x)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye + out, eye - out, 1))
	if hit.is_empty() or hit.collider.get_parent() != tile or hit.position.distance_to(eye) > 0.05:
		return false
	for step in range(-5, 6):
		var p := face + along.orthogonal() + along * step * 0.25
		walker.transform.origin = Vector3(p.x, world.ground_height(p) + 1, p.y)
		if not space.intersect_shape(walker, 1).is_empty():
			return false
	print("Frontage ", SITES[point], " solid at ", face, " with 2.5 m walk")
	return true


func _drive(car: Traffic.Driver, kind: int, point: Vector2) -> void:
	var contact := car.path.get_closest_offset(point)
	car.distance = maxf(0, contact - 6)
	car.speed = 0
	car.place(world)
	for tick in 360:
		car.advance(world, 1.0 / 60, 4.0)
		if car.distance >= contact + 4:
			print("PASS ", point, " kind ", kind, " through ", car.xz(), " speed ", car.speed)
			return
	_check(false, "kind %d stopped at %s approaching %s" % [kind, car.xz(), point])
