extends SceneTree

const SF := preload("res://scenes/world/sf_world.tscn")
const Flight := preload("res://scripts/core/traffic/helicopter.gd")
const HYDE := Vector2(-2194.49, -819.92)
const AIRCRAFT_RADIUS := 11.0
const TOWERS := ["Nautilus", "Narrows", "Tideglass"]
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	var world := SF.instantiate()
	# Keep asynchronous district loading out of this single-frame route test.
	world.focus = Vector2(2500, -5200)
	var camera := Camera3D.new()
	camera.rotation.y = 0.164 - PI / 2.0
	root.add_child(camera)
	root.add_child(world)
	world.focus = HYDE
	var heli := world.get_node("Helicopter") as Flight
	if not heli:
		push_error("SF helicopter missing")
		quit(1)
		return
	heli.set_process(false)
	heli._rng.seed = 2084
	heli._process(2.0)
	_check(not heli.visible and not heli._sound.playing, "quiet at spawn")
	for i in 6:
		heli._process(1.0)
	_check(heli.visible and heli._sound.playing and heli._sound.stream.loop, "first flyover")
	_check(heli._sound.doppler_tracking != AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED, "Doppler")
	var first := heli._course
	heli._process(heli.HALF_RUN / heli._speed - heli._elapsed)
	var previous := heli.position
	var blade := heli._main.basis
	var tail := heli._tail.basis
	_check(heli._main.transparency == 0.0, "opaque at crossing")
	camera.position = Vector3(HYDE.x, world.ground_height(HYDE) + 2.0, HYDE.y)
	_check(camera.is_position_in_frustum(previous), "crosses the view from Hyde")
	camera.rotate_y(PI)
	world.focus = Vector2(-6548, -1294)
	heli._process(0.1)
	var step := heli.position - previous
	_check(step.length() > 3.8 and step.length() < 5.2, "no teleport when focus changes")
	_check(step.normalized().dot(-heli.basis.z) > 0.99, "nose follows flight path")
	_check(blade != heli._main.basis and tail != heli._tail.basis, "both rotors turn")
	heli._process(20.0)
	_check(not heli.visible and not heli._sound.playing, "aircraft and sound leave")
	heli._process(79.0)
	_check(not heli.visible, "no immediate relaunch")
	for i in 82:
		if not heli.visible:
			heli._process(1.0)
	_check(heli.visible and heli._course != first, "new heading after cooldown")
	_check(heli._center.distance_to(world.focus) < 220.0, "next flight uses new district")
	for focus in [HYDE, Flight.FERRY, Flight.COIT, Vector2(-7372, -2776), Vector2(-186, 522)]:
		world.focus = focus
		for i in 8:
			heli._start(Vector2.UP.rotated(i * PI / 4))
			for d in range(-640, 641, 8):
				heli._fly(d)
				var p := Vector2(heli.position.x, heli.position.z)
				var y := heli.position.y
				_check(y > world.ground_height(p) + 32, "hill clearance")
				if Flight.BRIDGE.has_point(p):
					_check(y > 240.0, "bridge clearance")
				if p.distance_to(Flight.COIT) < 30.0:
					_check(y > world.ground_height(Flight.COIT) + 68, "Coit clearance")
				if p.distance_to(Vector2(-186, 522)) < 90.0:
					_check(y > 350.0, "Salesforce clearance")
	_check(_check_skyline(world, heli), "completed skyline sweep")
	world.free()
	print("Helicopter: scheduling, motion, spatial sound, skyline and district routes; %d failures" % failures)
	quit(int(failures > 0))


func _check_skyline(world: Node3D, heli: Flight) -> bool:
	# Bound even the spinning blades, independently of pitch, roll and heading.
	for part: MeshInstance3D in heli._parts:
		var pivot := heli.global_position.distance_to(part.global_position)
		var radius := 0.0
		for vertex in part.mesh.get_faces():
			radius = maxf(radius, pivot + (part.global_basis * vertex).length())
		_check(radius <= AIRCRAFT_RADIUS, "%s swept radius %.2f m" % [part.name, radius])

	var towers := world.get_node("Supertalls")
	var samples := PackedVector3Array()
	for label in TOWERS:
		var tower := towers.get_node(label) as Node3D
		var site := Vector2(tower.position.x, tower.position.z)
		var clear_pass := site + Vector2.DOWN * 110
		heli._center = clear_pass
		heli._course = Vector2.RIGHT
		heli._bend = 0.0
		heli._altitude = heli._clearance()
		heli._avoid_towers()
		_check(heli._center == clear_pass and heli._altitude < 420, "%s nearby route unchanged" % label)
		for i in 8:
			var forward := Vector2.UP.rotated(i * TAU / 8)
			# First passes over the shaft, then returning flights with the tower
			# near either curved approach, well away from the midpoint.
			for along in [0, -520, 520]:
				world.focus = site - forward * 170 - forward.orthogonal() * along
				heli._rng.seed = 2084 + i
				heli._elapsed = 0.0 if along == 0 else 1.0
				heli._start(forward)
				if along == 0:
					_check(heli._altitude < 420, "%s pass stays beside the tower" % label)
				for d in range(-int(Flight.HALF_RUN), int(Flight.HALF_RUN) + 1, 2):
					heli._fly(d)
					samples.append(heli.global_position)
	for label in TOWERS:
		var tower := towers.get_node(label) as Node3D
		var mesh := tower.get_child(0) as MeshInstance3D
		var distance := _mesh_distance(mesh, samples)
		# At 2 m spacing every point on the arc is within 1.06 m of a
		# sample, including maximum bend and vertical rise at the ends.
		var gap := distance - AIRCRAFT_RADIUS - 1.06
		print("%s: nearest center %.2f m, swept clearance >= %.2f m" % [tower.name, distance, gap])
		_check(gap > 0, "%s intersects the flight envelope" % tower.name)
		_check(distance < 80, "%s still gets a close scenic pass" % tower.name)
	return true


func _mesh_distance(mesh: MeshInstance3D, samples: PackedVector3Array) -> float:
	# Check rendered triangles (including decks, ribs and antennae), not
	# the planner's obstacle approximation or the smaller collision shell.
	var best := 80.0
	var nearby := PackedVector3Array()
	var bounds := mesh.get_aabb().grow(best)
	for p in samples:
		var local := mesh.to_local(p)
		if bounds.has_point(local):
			nearby.append(local)
	var faces := mesh.mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var box := AABB(a, Vector3.ZERO).expand(b).expand(c).grow(best)
		var normal := Plane(a, b, c).normal
		for p in nearby:
			if not box.has_point(p):
				continue
			var hit = Geometry3D.segment_intersects_triangle(p - normal * best, p + normal * best, a, b, c)
			if hit != null:
				best = minf(best, p.distance_to(hit))
			else:
				best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)))
				best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, b, c)))
				best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, c, a)))
	return best
