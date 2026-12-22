extends SceneTree

const SF := preload("res://scenes/world/sf_world.tscn")
const World := preload("res://scenes/world/sf_world.gd")
const Streets := preload("res://scenes/world/districts/north_beach_russian_hill/streets.gd")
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
		await _test_court(district)
		await _test_square(district)
		world.focus = Vector2(0, 1400)
		for i in 5:
			await process_frame
		_check(not is_instance_valid(district), "release in SoMa")
		# Don't shut down the resource loader during the threaded district load.
		var deadline := Time.get_ticks_msec() + 90000
		while not world.has_node("Districts/soma_mission") and Time.get_ticks_msec() < deadline:
			await process_frame
		_check(world.has_node("Districts/soma_mission"), "SoMa finished streaming")
	world.free()
	print("North Beach: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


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
	_test_terraces(district.get_node("_lombard"), path)
	var length := path.get_baked_length()
	_check(length > 166 and length < 230, "surveyed switchbacks, not the straight 147 m chord")
	var tram := district.get_node("_hyde").find_children("*", "AnimatableBody3D", true, false)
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
	# Eastbound tires cross both the mouth and the inside edge of the first bend.
	for track in range(-9, 7):
		var north := track * 0.1
		var last := 0.0
		var step := 0.0
		for i in range(250, 526):
			var p := Streets.TOP + Streets.EAST * (i * 0.02) + Streets.HYDE * north
			var ground := Vector3(p.x, world.ground_height(p), p.y)
			var ray := PhysicsRayQueryParameters3D.create(ground + Vector3.UP, ground - Vector3.UP, 1)
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				step = INF
				break
			if i > 250:
				step = maxf(step, absf(hit.position.y - last))
			last = hit.position.y
		_check(step < 0.01, "Lombard eastbound at %.2f m north, max step %.3f m" % [north, step])


func _test_court(district: Node3D) -> void:
	var court := district.get_node("_fog_court") as Node3D
	_check(court.has_node("Headlands/Room/Counter"), "Fog Court has a working shop")
	var space := world.get_world_3d().direct_space_state
	for x in range(99, 118):
		var at := court.to_global(Vector3(x, 0, 56))
		at.y = world.ground_height(Vector2(at.x, at.z))
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.UP * 5, 1)
		_check(space.intersect_ray(ray).is_empty(), "clear road under the garden at %d" % x)
	for x in [106.1, 108, 109.9]:
		var heights := []
		for z in [98.95, 99.05]:
			var at := court.to_global(Vector3(x, 71, z))
			var ray := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 5, 1)
			heights.append(space.intersect_ray(ray).position.y)
		_check(absf(heights[0] - heights[1]) < 0.05, "flush Chestnut approach at %s" % x)
	var player := preload("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	player.position = court.to_global(Vector3(143, 51.52, 34.5))
	root.add_child(player)
	for i in 15:
		await physics_frame
	var corner := Vector2(108, 34.5)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for goal: Vector2 in [corner, Vector2(108, 102), corner, Vector2(143, 34.5)]:
		var reached := false
		for i in 650:
			await physics_frame
			var pos := court.to_local(player.global_position)
			var delta := goal - Vector2(pos.x, pos.z)
			if delta.length() < 0.85:
				reached = true
				break
			player.get_node("Camera").yaw = court.rotation.y + atan2(-delta.x, -delta.y)
		_check(reached, "walk both ways without jumping: %s from %s" % [goal, court.to_local(player.global_position)])
		if not reached:
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var shop := court.get_node("Headlands") as Node3D
	var crowd = world.get_children().filter(func(child):
		return child.get_script() == preload("res://scripts/npc/crowd.gd"))[0]
	player.global_position = shop.to_global(Vector3(-0.66, 0.05, -3.1))
	_check(crowd._nearest(player) == shop.get_node("Nell"), "ask for directions across counter")
	player.global_position = shop.to_global(Vector3(-0.66, 0.05, -6.42))
	_check(crowd._nearest(player) == null and player.global_position.distance_to(
		shop.get_node("Room/Counter").global_position) < 2.0, "buy gear by the register")
	player.queue_free()
	await process_frame


func _test_columbus() -> void:
	# Keep these survey points independent of the plaza's placement.
	var junction := Vector2(-1365.14, -638.78)
	var along := junction.direction_to(Vector2(-1259.61, -547.83))
	var space := world.get_world_3d().direct_space_state
	var car := BoxShape3D.new()
	car.size = Vector3(2.14, 0.94, 4.84)
	var walker := CapsuleShape3D.new()
	walker.radius = 0.34
	walker.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1
	for offset: float in [-7.5, -1.85, 0.0, 1.85, 7.5]:
		var sidewalk := absf(offset) > 6
		query.shape = walker if sidewalk else car
		var blocked := ""
		for step in range(-40, 121):
			var p := junction + along * (step * 0.5) + along.orthogonal() * offset
			var ground := Vector3(p.x, world.ground_height(p), p.y)
			var ray := PhysicsRayQueryParameters3D.create(ground + Vector3.UP, ground - Vector3.UP, 1)
			var hit := space.intersect_ray(ray)
			if not hit or absf(hit.position.y - ground.y) > 0.05:
				blocked = "grade at %s" % p
				break
			query.transform = Transform3D(Basis.looking_at(Vector3(along.x, 0, along.y)),
				ground + Vector3.UP * (0.95 if sidewalk else 0.635))
			var bodies := space.intersect_shape(query, 1)
			if not bodies.is_empty():
				blocked = "%s at %s" % [bodies[0].collider.get_path(), p]
				break
		_check(blocked.is_empty(), "Columbus at %.2f m offset: %s" % [offset, blocked])


func _test_square(district: Node3D) -> void:
	world.focus = Blocks.SQUARE
	var cell := Vector2i((Blocks.SQUARE / 256).floor())
	for i in 240:
		await process_frame
		if district.tiles.has(cell) and district.find_child(ID + "_shop", true, false):
			break
	_check(district.tiles.has(cell), "surveyed Union lots installed alongside the plaza")
	await physics_frame
	_test_columbus()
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
	var kits: int = district.frontages.elevations._kits.size()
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
	_check(district.frontages.elevations._kits.size() == kits,
		"plaza reloads keep no facade meshes behind")
	walker.free()


func _walk(walker: CharacterBody3D, direction: Vector3) -> void:
	for i in 160:
		await physics_frame
		walker.velocity = direction * 3.0 + Vector3.UP * (walker.velocity.y - 9.81 / 60)
		walker.move_and_slide()


func _test_terraces(zone: Node3D, path: Curve2D) -> void:
	var rooms := zone.find_children("Rooms", "MeshInstance3D", true, false)
	_check(rooms.size() == 2, "both Leavenworth corner homes have rooms")
	for room: MeshInstance3D in rooms:
		var downhill := Vector3(Streets.EAST.x, 0, Streets.EAST.y)
		_check(room.global_basis.z.dot(downhill) > 0.99 and room.material_override is ShaderMaterial,
			"corner windows face downhill")
	var crowns := zone.find_children("Hydrangea*", "MultiMeshInstance3D", false, false)
	var border := zone.find_children("Sage*", "MultiMeshInstance3D", false, false)
	_check(not crowns.is_empty() and not border.is_empty(), "hydrangeas and low edging streamed")
	var triangles := 0
	var clear := true
	for patch: MultiMeshInstance3D in crowns + border:
		var batch := patch.multimesh
		triangles += batch.mesh.get_faces().size() / 3 * batch.instance_count
		for i in batch.instance_count:
			var origin := batch.get_instance_transform(i).origin
			var p := Vector2(origin.x, origin.z)
			if path.get_closest_point(p).distance_to(p) < 3.71:
				clear = false
	_check(clear, "plant roots stay outside the switchbacks")
	_check(triangles > 0 and triangles < 400000, "garden geometry budget: %d triangles" % triangles)


func _test_elevations(district: Node3D) -> void:
	var shapes := {}
	var baked: Array = district._homes.shells.values()
	for house in district.get_node("_lombard").get_children():
		if house.scene_file_path.get_file() in ["painted_bays.glb", "terrace_cafe.glb"]:
			_check(house.get_child(0).mesh in baked, "Lombard homes are built off the main thread")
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
	var expected := 0
	var houses := AABB()
	var merged := 0
	var facades := AABB()
	var baked_facades: Array = district.frontages._facade_meshes.values()
	for child in district.get_node("_lombard").get_children():
		if child is MeshInstance3D and child.mesh in baked_facades:
			merged += child.mesh.surface_get_array_len(0)
			var box: AABB = child.global_transform * child.mesh.get_aabb()
			facades = box if facades.size == Vector3.ZERO else facades.merge(box)
		elif child.scene_file_path.get_file() in ["painted_bays.glb", "terrace_cafe.glb"]:
			var facade := child.get_child(0) as MeshInstance3D
			_check(not facade.visible, "batched Lombard facades are hidden on the house")
			for s in facade.mesh.get_surface_count():
				if not facade.get_active_material(s) is ShaderMaterial:
					expected += facade.mesh.surface_get_array_len(s)
			var box: AABB = facade.global_transform * facade.mesh.get_aabb()
			houses = box if houses.size == Vector3.ZERO else houses.merge(box)
	_check(expected > 0 and merged == expected, "Lombard's merged facades keep every painted vertex")
	_check(facades.get_center().distance_to(houses.get_center()) < 1.0, "Lombard's merged facades sit on the houses")
	var blocks := Blocks.new(Streets.new(world.data))
	var records := world.data.footprints_in_cell(Vector2i((Streets.TOP / 256).floor()))
	var tile := blocks.build(records)
	var styles := {}
	for uv in tile[Mesh.ARRAY_TEX_UV2]:
		styles[int(uv.x)] = true
	_check(styles.has(Blocks.Style.BAY) and styles.size() >= 4, "Hyde projects bays among flat fronts")
	_check(tile[Mesh.ARRAY_VERTEX] == blocks.build(records)[Mesh.ARRAY_VERTEX], "tile reload preserves projections")
