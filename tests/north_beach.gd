extends SceneTree

const SF := preload("res://scenes/world/sf_world.tscn")
const World := preload("res://scenes/world/sf_world.gd")
const Streets := preload("res://scenes/world/districts/north_beach_russian_hill/streets.gd")
const Horizon := preload("res://scenes/world/districts/north_beach_russian_hill/horizon.gd")
const Blocks := preload("res://scenes/world/districts/north_beach_russian_hill/blocks.gd")
const ID := "north_beach_russian_hill"

var world: World
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)


func _run() -> void:
	world = SF.instantiate()
	world.focus = Streets.TOP
	root.add_child(world)
	var district: Node3D
	var resources: Script = load("res://scenes/world/districts/north_beach_russian_hill/district.gd")
	_check(resources.can_instantiate(), "district content available")
	for i in 240:
		await process_frame
		district = world.get_node_or_null("Districts/" + ID + "/Neighborhood")
		if district:
			break
	_check(district != null, "district loads over Hyde")
	if district:
		_check(district.has_node("CoitTower"), "landmark retained across cells")
		_test_foundation()
		_test_elevations(district)
		await _test_street(district)
		await _test_square(district)
		world.focus = Vector2(0, 1400)
		for i in 5:
			await process_frame
		_check(not is_instance_valid(district), "release in SoMa")
		await _test_horizon()
	world.free()
	print("North Beach: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


## QA drove east through here and saw the hill, then its buildings, appear at once.
func _test_horizon() -> void:
	const NEAR := Vector2i(-10, -4)
	var horizon := world.horizon
	while not horizon.is_built():
		await process_frame
	_check(horizon.has_node("Ridge"), "hill on the horizon with the district unloaded")
	_check(horizon.is_shown(NEAR), "released blocks hand back to the skyline")
	var blocks := Blocks.new(Streets.new(world.data))
	var records := world.data.footprints_in_cell(NEAR)
	var near := _bounds(blocks.build(records))
	var far := _bounds(blocks.build(records, true))
	_check(is_equal_approx(near.end.y, far.end.y), "roofline keeps its height when blocks stream in")
	_test_parallel_builds(records, blocks.build(records))
	var surface: PackedVector3Array = horizon.get_node("Ridge").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var exposed := 0
	for vertex in surface:
		exposed += int(vertex.y > world.ground_height(Vector2(vertex.x, vertex.z)))
	_check(exposed == 0, "ridge stays under the streamed terrain")
	var floating := 0
	for cell: Vector2i in [Vector2i(-4, -5), Vector2i(-4, -4), Vector2i(-4, -3), Vector2i(-4, -2)]:
		for record in world.data.footprints_in_cell(cell):
			var shell := blocks.build([record] as Array[Dictionary], true)
			if not shell.is_empty():
				floating += int(_floats(shell[Mesh.ARRAY_VERTEX], surface))
	_check(floating == 0, "Telegraph Hill's distant shells stand on the ridge")
	world.focus = Streets.TOP
	for i in 600:
		await process_frame
		if not horizon.is_shown(NEAR):
			break
	_check(not horizon.is_shown(NEAR), "streamed blocks replace their skyline")


## The skyline and the streamed blocks build on separate workers at the same time.
func _test_parallel_builds(records: Array[Dictionary], expected: Array) -> void:
	var mismatches: Array[int] = [0, 0, 0, 0]
	var tasks: Array[int] = []
	for i in mismatches.size():
		var blocks := Blocks.new(Streets.new(world.data))
		tasks.append(WorkerThreadPool.add_task(func() -> void:
			for repeat in 25:
				mismatches[i] += int(blocks.build(records) != expected)))
	for task in tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_check(mismatches.max() == 0, "blocks build the same on parallel workers")


func _floats(shell: PackedVector3Array, ridge: PackedVector3Array) -> bool:
	var bottom := INF
	for vertex in shell:
		bottom = minf(bottom, vertex.y)
	for vertex in shell:
		var grid := (Vector2(vertex.x, vertex.z) - Horizon.ORIGIN) / Horizon.STEP
		var corner := Vector2i(grid)
		if corner.x >= Horizon.COLUMNS - 1 or corner.y >= Horizon.ROWS - 1:
			return true
		var k := corner.y * Horizon.COLUMNS + corner.x
		var east := ridge[k + 1].y
		var south := ridge[k + Horizon.COLUMNS].y
		var f := grid - Vector2(corner)
		var opposite := ridge[k].y
		if f.x + f.y > 1:
			opposite = ridge[k + Horizon.COLUMNS + 1].y
			f = Vector2(1 - f.y, 1 - f.x)
		var ground := opposite + (east - opposite) * f.x + (south - opposite) * f.y
		if bottom > ground:
			return true
	return false


func _bounds(arrays: Array) -> AABB:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bounds := AABB(vertices[0], Vector3.ZERO)
	for vertex in vertices:
		bounds = bounds.expand(vertex)
	return bounds


func _test_foundation() -> void:
	var blocks := Blocks.new(Streets.new(world.data))
	for record in world.data.footprints_in_cell(Vector2i(-10, -3)):
		if record.id != "201006.0121033":
			continue
		var mesh := blocks.build([record])
		_check(not mesh.is_empty(), "surveyed hillside building")
		if not mesh.is_empty():
			var vertices: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
			var dip := world.ground_height(Vector2(-2441.42, -743.885))
			_check(vertices[0].y < dip, "foundation covers a dip between corners")
		return
	_check(false, "surveyed hillside footprint missing")


func _test_street(district: Node3D) -> void:
	var path := Streets.new(world.data).crooked()
	var length := path.get_baked_length()
	_check(length > 166 and length < 230, "surveyed switchbacks, not the straight 147 m chord")
	var tram := district.find_children("*", "AnimatableBody3D", true, false)
	_check(not tram.is_empty(), "Hyde car loaded")
	var before: Vector3 = tram[0].position if not tram.is_empty() else Vector3.ZERO
	for i in 12:
		await physics_frame
	if not tram.is_empty():
		_check(before.distance_to(tram[0].position) > 0.5, "trolley advances on the grade")
	var space := world.get_world_3d().direct_space_state
	_test_hyde_junction(space)
	var last := world.ground_height(Streets.TOP)
	for i in ceili(length):
		var p := path.sample_baked(i)
		var at := Vector3(p.x, world.ground_height(p), p.y)
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 5, at - Vector3.UP, 1)
		var hit := space.intersect_ray(query)
		_check(not hit.is_empty() and hit.normal.y > 0.80, "driveable road at metre %d" % i)
		if not hit.is_empty():
			_check(absf(hit.position.y - last) < 0.52, "continuous grade at metre %d" % i)
			last = hit.position.y
	_check(world.ground_height(Streets.TOP) - last > 30, "drop into Leavenworth")


func _test_hyde_junction(space: PhysicsDirectSpaceState3D) -> void:
	# Sweep the downhill wheel tracks, stripe and shoulder through Lombard.
	for offset: float in [0.96, 2.74, 3.25, 5.5]:
		var peak := 0.0
		for i in range(-32, 17):
			var p := Streets.TOP + Streets.EAST * offset + Streets.HYDE * (i * 0.25)
			var ground := Vector3(p.x, world.ground_height(p), p.y)
			var ray := PhysicsRayQueryParameters3D.create(ground + Vector3.UP, ground - Vector3.UP, 1)
			var hit := space.intersect_ray(ray)
			peak = maxf(peak, absf(hit.position.y - ground.y) if hit else INF)
		_check(peak < 0.01, "Hyde follows terrain at %.2f m, max deviation %.3f m" % [offset, peak])


func _test_square(district: Node3D) -> void:
	world.focus = Blocks.SQUARE
	for i in 12:
		await process_frame
	var walker := CharacterBody3D.new()
	walker.collision_layer = 2
	walker.collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.34
	shape.shape.height = 1.8
	shape.position.y = 0.9
	walker.add_child(shape)
	root.add_child(walker)
	for id in ["bar", "shop", "office"]:
		var door := district.find_child(ID + "_" + id, true, false) as Node3D
		_check(door != null, "walk-in " + id)
		if not door:
			continue
		walker.global_position = door.to_global(Vector3(0, 0.1, 6.17))
		await _walk(walker, -door.global_basis.z)
		_check(door.get_node_or_null("Room") != null, "furnished " + id)
		if id == "shop":
			var probe := PhysicsRayQueryParameters3D.create(door.to_global(Vector3(-1.76, 6, 2)),
				door.to_global(Vector3(-1.76, 6, -0.5)), 1)
			var hit := world.get_world_3d().direct_space_state.intersect_ray(probe)
			_check(not hit.is_empty() and absf(door.to_local(hit.position).z - 1.24) < 0.02,
				"Union Street shop collision follows the bay, not the rear wall")
		if id == "bar":
			var staff := door.get_node("Room/Sal")
			staff.memory[walker.get_instance_id()] = "met"
		_check(door.to_local(walker.global_position).z < -1.2, "clear approach " + id)
		_check(door.get_node("Inside").overlaps_body(walker), "inside " + id)
		await _walk(walker, door.global_basis.z)
		_check(door.to_local(walker.global_position).z > 5.5, "back to street " + id)
	world.focus = Streets.TOP
	for i in 4:
		await process_frame
	_check(not district.find_child(ID + "_bar", true, false), "square unloads on return to Lombard")
	world.focus = Blocks.SQUARE
	for i in 6:
		await process_frame
	var bar := district.find_child(ID + "_bar", true, false)
	walker.global_position = bar.get_node("Return").global_position
	for i in 10:
		await physics_frame
	var bartender := bar.get_node_or_null("Room/Sal")
	_check(bartender != null and bartender.memory.get(walker.get_instance_id()) == "met",
		"returning visitors remembered after a trip to Lombard")
	walker.free()


func _walk(walker: CharacterBody3D, direction: Vector3) -> void:
	for i in 160:
		await physics_frame
		walker.velocity = direction * 3.0 + Vector3.UP * (walker.velocity.y - 9.81 / 60)
		walker.move_and_slide()


func _test_elevations(district: Node3D) -> void:
	var shapes := {}
	for house in district.get_node("_lombard").get_children():
		if not house.scene_file_path.ends_with("painted_bays.glb"):
			continue
		var facade := house.get_child(0) as MeshInstance3D
		var slots := {}
		for surface in facade.mesh.get_surface_count():
			var slot := facade.mesh.surface_get_material(surface).resource_name
			slots[slot] = facade.get_active_material(surface)
		_check(slots.get("Room") is ShaderMaterial and not slots.has("Shop"), "residential glass above a stoop")
		shapes[facade.mesh.get_faces().size()] = true
	_check(shapes.size() >= 6, "Lombard varies upper-floor geometry, not just paint")
	var blocks := Blocks.new(Streets.new(world.data))
	var records := world.data.footprints_in_cell(Vector2i((Streets.TOP / 256).floor()))
	var tile := blocks.build(records)
	var styles := {}
	for uv in tile[Mesh.ARRAY_TEX_UV2]:
		styles[int(uv.x)] = true
	_check(styles.has(Blocks.Style.BAY) and styles.size() >= 4, "Hyde projects bays among flat fronts")
	_check(tile[Mesh.ARRAY_VERTEX] == blocks.build(records)[Mesh.ARRAY_VERTEX], "tile reload preserves projections")
