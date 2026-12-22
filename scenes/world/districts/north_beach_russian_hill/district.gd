extends Node3D

const World := preload("res://scenes/world/sf_world.gd")
const Streets := preload("streets.gd")
const Blocks := preload("blocks.gd")
const Frontages := preload("frontages.gd")
const Fitout := preload("res://scenes/interiors/fitout.gd")
const CableCar := preload("cable_car.gd")
const StreetTrees := preload("res://scenes/props/street_tree.gd")
const CrossingLight := preload("res://scenes/props/crossing_light.gd")
const TOP := Streets.TOP
const EAST := Streets.EAST
const NORTH := Streets.HYDE
const SQUARE := Blocks.SQUARE
const TREE_PROFILES: Array[StringName] = [&"Spreading", &"Vase", &"Windswept", &"Compact"]
const LAMP := preload("res://assets/models/props/coastal_wayfinder_lamp.glb")
const PLANTER := preload("res://assets/models/props/coastal_pocket_planter.glb")
const CAST := "res://scripts/npc/crowd.gd"
const SQUARE_SCENES := [
	"res://scenes/interiors/shop.tscn",
	"res://scenes/interiors/bar.tscn",
	"res://scenes/interiors/office.tscn",
	"res://assets/models/props/neighborhood_newsrack.glb",
	"res://assets/models/props/curbside_bike_dock.glb",
]
const LEAF_TINTS := [Color("b1ebbb"), Color("cddd81"), Color("fcfcba"), Color("6baf76")]
const FLOWER_TINTS := [Color("ac9aff"), Color("ff94c2"), Color("7db1ff"), Color("faf2ed")]
const CELL := 256
const YAW := 0.164
const VENUE_COLORS := ["7fffea", "ff6184", "618eff"]
const STEP_BUDGET_USEC := 3000
var world: World
var streets: Streets
var blocks: Blocks
var frontages := Frontages.new()
var _homes: Frontages
var trees: StreetTrees
var _shrub_leaves_mat: StandardMaterial3D
var _shrub_petals_mat: StandardMaterial3D
var tiles: Dictionary[Vector2i, Node3D] = {}
var zones := {}
var _zone_jobs := {}
var _zone_steps: Array[Dictionary] = []
var _crooked: Curve2D
var _initial_load := false
var pending := -1
var cast_requested := false
var cast: Script
var _square_requested := false
var _square_assets := {}
var loading_cell: Vector2i
var baked: Array
var _collision_parts: Array[PackedVector3Array] = []
var _collision_body: StaticBody3D


func _ready() -> void:
	world = get_tree().get_first_node_in_group(&"sf_world") as World
	if not world:
		set_process(false)
		return
	streets = Streets.new(world.data)
	blocks = Blocks.new(streets)
	var traffic := world.get_node_or_null("StreetTraffic")
	if traffic:
		blocks.lanes = traffic.exits.values()
	if not trees:
		trees = StreetTrees.new()
	_crooked = streets.crooked()
	_init_shrub_materials()
	streets.ridgeline(self, world.get_node("Terrain").material)
	frontages.tower(self, streets.at(Blocks.COIT))
	_initial_load = true
	_process(0.0)
	_initial_load = false


func _init_shrub_materials() -> void:
	var sample: Mesh = trees._trees[&"Spreading"]
	var mat := sample.surface_get_material(StreetTrees.LEAF_SURFACE) as StandardMaterial3D
	if mat:
		var leaves := mat.duplicate() as StandardMaterial3D
		leaves.vertex_color_use_as_albedo = true
		leaves.emission_enabled = false
		_shrub_leaves_mat = leaves
	var kit := Fitout.new(self)
	_shrub_petals_mat = kit._finish_material("concrete")
	kit.finish()


func is_streaming_idle() -> bool:
	return pending == -1 and _collision_parts.is_empty() and _zone_jobs.is_empty() and _zone_steps.is_empty()


func _process(_delta: float) -> void:
	var installed_zone := false
	if not _homes and world.focus.distance_to(TOP + EAST * 74) < 310.0:
		_homes = frontages.fork()
	installed_zone = _stream_async(TOP + EAST * 74, "_lombard", _bake_lombard, _install_lombard, 310.0, installed_zone)
	# Prefetch the nine resident models and square assets on approach, not for every hill crossing.
	if world.focus.distance_to(SQUARE) < 620:
		if not cast and not cast_requested:
			cast_requested = ResourceLoader.load_threaded_request(CAST, "GDScript") == OK
		if not _square_requested and _square_assets.is_empty():
			_square_requested = true
			for path in SQUARE_SCENES:
				ResourceLoader.load_threaded_request(path, "PackedScene")
	_stream(TOP + EAST * 108 - NORTH * 56, _fog_court)
	_stream(SQUARE, _square)
	_stream(Blocks.COIT, _pioneer)
	installed_zone = _stream_async(TOP, "_hyde", _bake_hyde, _install_hyde, 555.0, installed_zone)
	installed_zone = _stream_async(Vector2(-1559.4, -576.45), "_mason", _bake_mason, _install_mason, 440.0, installed_zone)
	installed_zone = _stream_async(Vector2(-1730, -897), "_valley", _bake_valley, _install_valley, 565.0, installed_zone)
	if not _zone_steps.is_empty():
		_run_zone_steps()
		installed_zone = true
	var center := Vector2i((world.focus / CELL).floor())
	if pending != -1 and not installed_zone:
		if not WorkerThreadPool.is_task_completed(pending):
			return
		WorkerThreadPool.wait_for_task_completion(pending)
		pending = -1
		var tile := blocks.install(baked, loading_cell)
		tiles[loading_cell] = tile
		add_child(tile)
		_collision_body = StaticBody3D.new()
		tile.add_child(_collision_body)
		baked = []
		if (loading_cell - center).length_squared() > 2:
			return
	elif pending != -1:
		return
	if not _collision_parts.is_empty():
		# Streets within reach become solid at once; distant tiles spread the cost.
		var near := (loading_cell - center).length_squared() <= 2
		if installed_zone and not near:
			return
		while not _collision_parts.is_empty():
			blocks.add_collision(_collision_body, _collision_parts.pop_back())
			if not near:
				return
	for cell in tiles.keys():
		if (cell - center).length_squared() > 13:
			tiles[cell].queue_free()
			tiles.erase(cell)
	var next := Vector2i.MAX
	var nearest := 10
	for x in range(-3, 4):
		for z in range(-3, 4):
			var offset := Vector2i(x, z)
			var d := offset.length_squared()
			if d < nearest and not tiles.has(center + offset):
				nearest = d
				next = center + offset
	if next != Vector2i.MAX:
		loading_cell = next
		pending = WorkerThreadPool.add_task(_bake.bind(world.data, next), true)


func _bake(data: Streets.CityData, cell: Vector2i) -> void:
	baked = blocks.build(data.footprints_in_cell(cell))
	_collision_parts = blocks.split_collision(baked)


## Splits a zone across frames; anything the player already stands in finishes now.
func _later(zone: Node3D, p: Vector2, step: Callable) -> void:
	_zone_steps.append({"zone": zone, "at": p, "step": step})


func _run_zone_steps() -> void:
	var start := Time.get_ticks_usec()
	while not _zone_steps.is_empty():
		var next: Dictionary = _zone_steps.pop_front()
		if is_instance_valid(next.zone) and not next.zone.is_queued_for_deletion():
			next.step.call()
		if _initial_load or world.focus.distance_to(next.at) < 120:
			continue
		if Time.get_ticks_usec() - start > STEP_BUDGET_USEC:
			return


func _exit_tree() -> void:
	if cast_requested:
		ResourceLoader.load_threaded_get(CAST)
	if _square_requested:
		for path in SQUARE_SCENES:
			if not _square_assets.has(path):
				ResourceLoader.load_threaded_get(path)
	if pending != -1:
		WorkerThreadPool.wait_for_task_completion(pending)
	for job in _zone_jobs.values():
		WorkerThreadPool.wait_for_task_completion(job.task_id)
	_zone_jobs.clear()


func _stream(p: Vector2, create: Callable, radius := 310.0) -> void:
	var distance := world.focus.distance_to(p)
	if zones.has(p):
		if distance > radius + 100:
			zones[p].queue_free()
			zones.erase(p)
	elif distance < radius:
		var zone := Node3D.new()
		zone.name = create.get_method()
		zones[p] = zone
		add_child(zone)
		create.call(zone)


func _stream_async(p: Vector2, zone_name: String, baker: Callable, installer: Callable, radius: float, already_installed: bool) -> bool:
	var distance := world.focus.distance_to(p)
	if zones.has(p):
		if distance > radius + 100:
			zones[p].queue_free()
			zones.erase(p)
		return already_installed
	if _zone_jobs.has(p):
		var job: Dictionary = _zone_jobs[p]
		if not WorkerThreadPool.is_task_completed(job.task_id):
			return already_installed
		if already_installed:
			return true
		WorkerThreadPool.wait_for_task_completion(job.task_id)
		_zone_jobs.erase(p)
		if distance <= radius + 100:
			var zone := Node3D.new()
			zone.name = zone_name
			zones[p] = zone
			add_child(zone)
			installer.call(zone, job.result)
			return true
		return already_installed
	if distance < radius:
		var result := {}
		if _initial_load:
			baker.call(result)
			var zone := Node3D.new()
			zone.name = zone_name
			zones[p] = zone
			add_child(zone)
			installer.call(zone, result)
			return true
		var task_id := WorkerThreadPool.add_task(baker.bind(result), false)
		_zone_jobs[p] = {"task_id": task_id, "result": result}
	return already_installed


func _tree(parent: Node3D, point: Vector2, yaw := 0.0, size := 1.0, index := 0) -> MeshInstance3D:
	var prop := trees.create(TREE_PROFILES[posmod(index, TREE_PROFILES.size())], true)
	prop.position = streets.at(point)
	prop.rotation.y = yaw
	prop.scale = Vector3.ONE * size
	prop.visibility_range_end = 175.0
	parent.add_child(prop)
	return prop


func _model(parent: Node3D, scene: PackedScene, point: Vector2, yaw := 0.0, size := 1.0) -> Node3D:
	var prop := scene.instantiate() as Node3D
	prop.position = streets.at(point)
	prop.rotation.y = yaw
	prop.scale *= size
	for part in prop.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = 120
	parent.add_child(prop)
	return prop


func _light(parent: Node3D, pos: Vector3, color: String, radius := 8.0) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = pos
	lamp.omni_range = radius
	lamp.light_energy = 3.5
	lamp.light_color = Color(color)
	lamp.light_volumetric_fog_energy = 0.14
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 83
	parent.add_child(lamp)


func _fog_court(parent: Node3D) -> void:
	parent.position = Vector3(TOP.x, 0, TOP.y)
	parent.rotation.y = EAST.angle() * -1
	preload("fog_court.gd").new().build(parent, frontages)


func _write_mm(buf: PackedFloat32Array, idx: int, t: Transform3D, c: Color) -> void:
	var b := t.basis
	var o := t.origin
	buf[idx] = b.x.x
	buf[idx + 1] = b.y.x
	buf[idx + 2] = b.z.x
	buf[idx + 3] = o.x
	buf[idx + 4] = b.x.y
	buf[idx + 5] = b.y.y
	buf[idx + 6] = b.z.y
	buf[idx + 7] = o.y
	buf[idx + 8] = b.x.z
	buf[idx + 9] = b.y.z
	buf[idx + 10] = b.z.z
	buf[idx + 11] = o.z
	buf[idx + 12] = c.r
	buf[idx + 13] = c.g
	buf[idx + 14] = c.b
	buf[idx + 15] = c.a


func _install_mm(parent: Node3D, mesh: Mesh, buf: PackedFloat32Array, count: int, mat: Material, cast_shadow := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	if count > 0:
		mm.buffer = buf
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.visibility_range_end = 150.0
	if not cast_shadow:
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _bake_lombard(out: Dictionary) -> void:
	var path := _crooked
	out["brick_road"] = streets.road_arrays(path, true)
	out["approach_road"] = streets.road_arrays(streets.line(Vector2(-2339.02, -792.79), TOP))
	out["flower_beds"] = streets.flower_beds_arrays(path)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2084
	var leaf_positions: Array[Vector2] = []
	var leaf_palettes: Array[int] = []
	var has_flower: Array[bool] = []
	for side: int in [-1, 1]:
		for i in 840:
			var p := TOP + EAST * rng.randf_range(10, 136) + NORTH * side * rng.randf_range(0, 11.8)
			if path.get_closest_point(p).distance_to(p) < 3.72:
				continue
			leaf_positions.append(p)
			has_flower.append(i % 4 == 0)
			leaf_palettes.append((i / 4) % 4)
	var leaf_count := leaf_positions.size() * 42
	var flower_shrubs := 0
	for hf in has_flower:
		if hf:
			flower_shrubs += 1
	var flower_count := flower_shrubs * 7 * 5
	var leaves_buf := PackedFloat32Array()
	leaves_buf.resize(leaf_count * 16)
	var flowers_buf := PackedFloat32Array()
	flowers_buf.resize(flower_count * 16)
	var li := 0
	var fi := 0
	var leaf_scale := Basis.from_scale(Vector3(0.5, 0.27, 1.0))
	var petal_scale := Basis.from_scale(Vector3(0.17, 0.11, 0.16))
	for idx in leaf_positions.size():
		var bush := streets.at(leaf_positions[idx], rng.randf_range(0.13, 0.38))
		var with_flower := has_flower[idx]
		var fcol: Color = FLOWER_TINTS[leaf_palettes[idx]]
		for leaf in 42:
			var angle := rng.randf() * TAU
			var tilt := Vector3(rng.randf_range(-1.2, 1.2), angle, rng.randf_range(-1.3, 1.3))
			var offset := Vector3(0, rng.randf_range(-0.05, 0.5), rng.randf_range(0.09, 0.65)).rotated(Vector3.UP, angle)
			var rot := Basis.from_euler(tilt)
			var pos := bush + offset
			_write_mm(leaves_buf, li, Transform3D(rot * leaf_scale, pos), LEAF_TINTS[leaf % 4])
			li += 16
			if with_flower and leaf % 6 == 0:
				var pbasis := rot * petal_scale
				for petal in 5:
					var petal_pos := Vector3(0.115, 0.42, 0).rotated(Vector3.UP, petal * 2.4)
					_write_mm(flowers_buf, fi, Transform3D(pbasis, pos + petal_pos), fcol)
					fi += 16
	out["leaves_buf"] = leaves_buf
	out["leaves_count"] = leaf_count
	out["flowers_buf"] = flowers_buf
	out["flowers_count"] = flower_count
	var homes := []
	for side: int in [-1, 1]:
		for i in 14:
			var p := TOP + EAST * (15 + i * 9) + NORTH * side * 15.4
			homes.append([streets.at(p, 0.48), YAW + (PI if side < 0 else 0), i * 3 + side])
	_homes.bake_facades(homes)


func _install_lombard(parent: Node3D, data: Dictionary) -> void:
	frontages.adopt(_homes)
	streets.road_install(parent, data["brick_road"], true)
	streets.road_install(parent, data["approach_road"])
	streets.planting_install(parent, data["flower_beds"])
	_later(parent, TOP, frontages.signpost.bind(parent, streets.at(TOP - EAST * 6.4 + NORTH * 6.4), YAW))
	for side: int in [-1, 1]:
		for i in 7:
			var p := TOP - EAST * (14 + i * 14) + NORTH * side * 7.4
			_later(parent, p, _tree.bind(parent, p, i * 1.4, 2.55 - i * 0.13, i * 2 + (0 if side < 0 else 1)))
			_later(parent, p, _lombard_lamp.bind(parent, p - EAST * 6, 3.6, "ffca84"))
		var corner := TOP + EAST * 9 + NORTH * side * 10
		_later(parent, corner, _tree.bind(parent, corner, side, 2.42, 0 if side < 0 else 1))
	_later(parent, TOP, frontages.begin_house_batch.bind(parent))
	for side: int in [-1, 1]:
		for i in 14:
			var p := TOP + EAST * (15 + i * 9) + NORTH * side * 15.4
			_later(parent, p, frontages.house.bind(
				parent, streets.at(p, 0.48), YAW + (PI if side < 0 else 0), i * 3 + side, true))
			var tree := p - NORTH * side * 3.2
			if i % 3 == 1:
				_later(parent, tree, _tree.bind(parent, tree, i, 1.65, i + (0 if side < 0 else 2)))
			elif i % 4 == 0:
				_later(parent, tree, _lombard_lamp.bind(parent, tree, 3.7, "ffce8f"))
	# Queued with the district so a batch that was begun always ends.
	_later(self, TOP, frontages.end_house_batch)
	var middle := TOP + EAST * 74
	_later(parent, middle, _install_mm.bind(parent, QuadMesh.new(), data["leaves_buf"], data["leaves_count"], _shrub_leaves_mat))
	var sphere := SphereMesh.new()
	sphere.radial_segments = 7
	sphere.rings = 3
	_later(parent, middle, _install_mm.bind(parent, sphere, data["flowers_buf"], data["flowers_count"], _shrub_petals_mat, false))


func _lombard_lamp(parent: Node3D, p: Vector2, height: float, color: String) -> void:
	_model(parent, LAMP, p, YAW)
	_light(parent, streets.at(p, height), color)


func _bake_hyde(out: Dictionary) -> void:
	out["chime"] = CableCar.bake_chime()
	out["park"] = streets.hyde_park_arrays()
	out["road"] = streets.road_arrays(streets.line(TOP - NORTH * 432, TOP + NORTH * 505), false, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1899
	var shrub_points: Array[Vector2] = []
	var tree_specs: Array[Dictionary] = []
	for i in 44:
		var p := TOP - EAST * 8.8 - NORTH * (97 - i * 2)
		for j in 9:
			shrub_points.append(p - EAST * rng.randf_range(0.5, 5.5) + NORTH * rng.randf_range(-1, 1))
	for i in 28:
		var p := TOP - EAST * rng.randf_range(12, 29) - NORTH * rng.randf_range(14, 95)
		tree_specs.append({"p": p, "yaw": rng.randf() * TAU, "size": rng.randf_range(1.6, 3.1), "idx": i})
	for i in 160:
		shrub_points.append(TOP - EAST * rng.randf_range(14, 25) - NORTH * rng.randf_range(13, 96))
	var leaf_count := shrub_points.size() * 42
	var leaves_buf := PackedFloat32Array()
	leaves_buf.resize(leaf_count * 16)
	var li := 0
	var leaf_scale := Basis.from_scale(Vector3(0.5, 0.27, 1.0))
	for sp in shrub_points:
		var bush := streets.at(sp, rng.randf_range(0.13, 0.38))
		for leaf in 42:
			var angle := rng.randf() * TAU
			var tilt := Vector3(rng.randf_range(-1.2, 1.2), angle, rng.randf_range(-1.3, 1.3))
			var offset := Vector3(0, rng.randf_range(-0.05, 0.5), rng.randf_range(0.09, 0.65)).rotated(Vector3.UP, angle)
			_write_mm(leaves_buf, li, Transform3D(Basis.from_euler(tilt) * leaf_scale, bush + offset), LEAF_TINTS[leaf % 4])
			li += 16
	out["leaves_buf"] = leaves_buf
	out["leaves_count"] = leaf_count
	out["trees"] = tree_specs


func _install_hyde(parent: Node3D, data: Dictionary) -> void:
	streets.planting_install(parent, data["park"])
	streets.road_install(parent, data["road"], false, true)
	_later(parent, TOP, _hyde_wall.bind(parent))
	for spec: Dictionary in data["trees"]:
		_later(parent, TOP, _tree.bind(parent, spec.p, spec.yaw, spec.size, spec.idx))
	_later(parent, TOP, _install_mm.bind(parent, QuadMesh.new(), data["leaves_buf"], data["leaves_count"], _shrub_leaves_mat))
	_later(parent, TOP, _hyde_cable_car.bind(parent, data["chime"]))
	for side: int in [-1, 1]:
		for i in range(-7, 8):
			_later(parent, TOP, _hyde_fixture.bind(parent, side, i))


func _hyde_wall(parent: Node3D) -> void:
	var wall := Node3D.new()
	wall.name = "HydeParkWall"
	wall.position = streets.at(TOP - EAST * 8.8)
	wall.rotation.y = YAW
	parent.add_child(wall)
	var masonry := Fitout.new(wall)
	for i in 44:
		var p := TOP - EAST * 8.8 - NORTH * (97 - i * 2)
		var base := wall.to_local(streets.at(p))
		masonry.solid("concrete", base + Vector3.DOWN * 0.1, Vector3(0.46, 1.56, 2), "988474")
		masonry.solid("concrete", base + Vector3.UP * 0.75, Vector3(0.56, 0.14, 2), "e4cda4")
		if i % 4 == 0:
			masonry.part("diffuser", base + Vector3(0.25, 0.49, 0), Vector3(0.06, 0.07, 0.64), "ffdc96")
	masonry.finish()


func _hyde_cable_car(parent: Node3D, chime: AudioStreamWAV) -> void:
	var a := TOP - NORTH * 432
	var b := TOP + NORTH * 505
	var right := (b - a).normalized().orthogonal() * -1.85
	parent.add_child(CableCar.new(streets, a + right, b + right, 451, chime))


func _hyde_fixture(parent: Node3D, side: int, i: int) -> void:
	var p := TOP + EAST * side * 6.6 + NORTH * (i * 27 + 13)
	var fixture := _model(parent, LAMP, p, YAW + side * PI / 2)
	if i == -1 or i == 0:
		var head := fixture.transform * CrossingLight.HEAD
		parent.add_child(CrossingLight.new(world.clock, head, streets.at(TOP)))
	_light(parent, streets.at(p, 3.5), "ffc775" if side > 0 else "72dfff")
	_tree(parent, p + NORTH * 6, i, 1.41, i + (0 if side < 0 else 2))


func _bake_mason(out: Dictionary) -> void:
	out["chime"] = CableCar.bake_chime()
	var start := Vector2(-1510.96, -284.66)
	var end := Vector2(-1604.27, -844.57)
	out["road"] = streets.road_arrays(streets.line(start, end), false, true)


func _install_mason(parent: Node3D, data: Dictionary) -> void:
	var start := Vector2(-1510.96, -284.66)
	var end := Vector2(-1604.27, -844.57)
	streets.road_install(parent, data["road"], false, true)
	var right := (end - start).normalized().orthogonal() * -1.85
	parent.add_child(CableCar.new(streets, start + right, end + right, 106, data["chime"]))


func _bake_valley(out: Dictionary) -> void:
	out["road_a"] = streets.road_arrays(streets.line(Streets.BASE, Vector2(-1048.39, -1008.76)))
	out["road_b"] = streets.road_arrays(streets.line(Vector2(-1550.56, -714.56), Vector2(-1124.38, -784.09)))


func _install_valley(parent: Node3D, data: Dictionary) -> void:
	streets.road_install(parent, data["road_a"])
	streets.road_install(parent, data["road_b"])
	for i in 23:
		var p := Streets.BASE + EAST * (19 + 27 * i)
		if absf(fmod((p - Streets.BASE).length(), 146) - 73) > 56:
			continue
		for side: int in [-1, 1]:
			var curb := p + NORTH * side * 6.4
			_tree(parent, curb, i, 1.42, i + (0 if side < 0 else 2))
			_model(parent, LAMP, curb + EAST * 6, YAW)
			_light(parent, streets.at(curb + EAST * 6, 3.5), "ffbb78")


func _pioneer(parent: Node3D) -> void:
	for i in 42:
		var p := Blocks.COIT + Vector2.from_angle(i * 2.4) * (20 + i % 7 * 2.7)
		_tree(parent, p, i, 1.86 + sin(i) * 0.44, i)
	for i in 6:
		var p := Blocks.COIT + Vector2.from_angle(i * PI / 3) * 10
		_light(parent, streets.at(p, 8), "89faff" if i % 2 else "ffbd74", 18)


func _square_scene(path: String) -> PackedScene:
	if _square_assets.has(path):
		return _square_assets[path]
	var scene: PackedScene = ResourceLoader.load_threaded_get(path) if _square_requested else load(path)
	if not scene:
		scene = load(path)
	_square_assets[path] = scene
	return scene


func _square(parent: Node3D) -> void:
	var plaza := Node3D.new()
	plaza.name = "UnionStreet"
	plaza.rotation.y = YAW + PI
	plaza.position = Vector3(SQUARE.x, 22.7, SQUARE.y) - Vector3(NORTH.x, 0, NORTH.y) * 13.5
	parent.add_child(plaza)
	_later(parent, SQUARE, _square_frontage.bind(plaza))
	for i in 3:
		_later(parent, SQUARE, _square_venue.bind(plaza, i))
		_later(parent, SQUARE, frontages.upper.bind(plaza, _venue_at(i), i))
	for i in 2:
		_later(parent, SQUARE, frontages.house.bind(plaza, Vector3(-19.5 - i * 9, 0, 0), 0.0, i - 1))
	for i in range(-2, 3):
		_later(parent, SQUARE, _square_planting.bind(parent, plaza.position.y, i))
	_later(parent, SQUARE, _square_prop.bind(parent, "neighborhood_newsrack", 17.0))
	_later(parent, SQUARE, _square_prop.bind(parent, "curbside_bike_dock", -13.0))
	_later(parent, SQUARE, _square_crowd.bind(plaza))


func _venue_at(i: int) -> Vector3:
	return Vector3((i - 1) * 10, 0, 0)


func _square_frontage(plaza: Node3D) -> void:
	# Local +X faces west. The two houses continue east of the three venues.
	var center := -Blocks.FRONTAGE.get_center().x
	var width := Blocks.FRONTAGE.size.x
	var kit := Fitout.new(plaza)
	kit.solid("concrete", Vector3(0, -0.7, -4.5), Vector3(30, 1, 9), "97847a")
	kit.solid("concrete", Vector3(center, -0.5, 0.85), Vector3(width, 1, 1.7), "ebdcc7")
	var ramp := StaticBody3D.new()
	# Bury the toe behind Union's through sidewalk, clear of curb parking.
	var run := 3.5
	var rise := 1.1
	ramp.position = Vector3(center, -rise / 2, 1.7 + run / 2)
	ramp.rotation.x = atan2(rise, run)
	plaza.add_child(ramp)
	var slab := Fitout.new(ramp)
	slab.solid("concrete", Vector3(0, -0.1, 0), Vector3(width, 0.2, Vector2(run, rise).length()), "fff4dd")
	slab.finish()
	for i in 3:
		var at := _venue_at(i)
		var color: String = VENUE_COLORS[i]
		kit.part("diffuser", at + Vector3(0, 3.94, 0.08), Vector3(9.83, 0.065, 0.1), color)
		kit.solid("concrete", at + Vector3(0, 7.6, -4.5), Vector3(9.99, 7.2, 9), Blocks.PAINTS[i])
	kit.finish()


func _square_venue(plaza: Node3D, i: int) -> void:
	var id: String = ["shop", "bar", "office"][i]
	var venue := _square_scene("res://scenes/interiors/%s.tscn" % id).instantiate() as Node3D
	venue.name = "north_beach_russian_hill_" + id
	venue.position = _venue_at(i)
	plaza.add_child(venue)
	_light(plaza, venue.position + Vector3(0, 3.1, 1.2), VENUE_COLORS[i])


func _square_planting(parent: Node3D, landing: float, i: int) -> void:
	var p := SQUARE + EAST * (i * 10 + 5)
	_tree(parent, p + NORTH * 9.2, i, 1.82, i)
	_model(parent, LAMP, p - NORTH * 6.2, YAW)
	if i in [-1, 0, 1]:
		_model(parent, PLANTER, p - NORTH * 12.2, YAW).position.y = landing
	_light(parent, streets.at(p - NORTH * 6.2, 3.6), "ffba88")


func _square_prop(parent: Node3D, id: String, along: float) -> void:
	_model(parent, _square_scene("res://assets/models/props/%s.glb" % id), SQUARE + EAST * along - NORTH * 6.2, YAW)


func _square_crowd(plaza: Node3D) -> void:
	if not cast:
		cast = ResourceLoader.load_threaded_get(CAST) if cast_requested else load(CAST)
		cast_requested = false
	var crowd: Node3D = cast.new()
	# Keep the shared crowd's conversation history alive across district unloads.
	const REGULARS := &"north_beach_regulars"
	if world.has_meta(REGULARS):
		crowd._regulars = world.get_meta(REGULARS)
	else:
		world.set_meta(REGULARS, crowd._regulars)
	crowd.position = Vector3(-22, 0, 0.94)
	plaza.add_child(crowd)
