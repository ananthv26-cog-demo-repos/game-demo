extends SceneTree

var failures := 0
var checks := 0


func _initialize() -> void:
	create_timer(30.0).timeout.connect(_timeout)
	_run.call_deferred()


func _timeout() -> void:
	push_error("Interior suite did not finish")
	quit(1)


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(what)


func _ticks(count := 4) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	var fixture := load("res://scenes/interiors/preview.tscn").instantiate() as Node3D
	root.add_child(fixture)
	fixture.set_physics_process(false)
	var player: CharacterBody3D = fixture.get_node("Walker")
	player.position = Vector3(0, 0.02, 10)
	await _ticks()
	var venues := get_nodes_in_group("enterable_interior")
	_check(venues.size() == 5, "all five templates instantiated")
	for venue in venues:
		var kind: String = venue.interior_type
		_check(not venue.room, kind + " initially unloaded")
		var door: Area3D = venue.get_node("Door")
		_check(door.collision_layer == 64 and door.collision_mask == 2, "automatic player portal")
		player.position = venue.position + Vector3(0, 0.02, 5)
		await _ticks()
		_check(player.test_move(player.transform, Vector3.FORWARD * 6), "closed door blocks")
		if not venue.room:
			_check(false, kind + " failed to stream")
			continue
		_check(not venue.room.visible, "shut door hides room from street")
		_check(venue.room.is_in_group("interior_room") and venue.room.get_meta("interior_type") == kind, "NPC room contract")
		var batches := venue.find_children("*", "MultiMeshInstance3D", true, false)
		_check(batches.size() > 10, kind + " is furnished")
		for batch in batches:
			var mat: StandardMaterial3D = batch.material_override
			_check(mat.albedo_texture != null and mat.normal_enabled and mat.normal_texture != null
				and mat.roughness_texture != null and mat.metallic_texture != null, kind + " PBR")
		if kind in ["bar", "shop"]:
			var counter: Marker3D = venue.room.get_node("Counter")
			_check(counter.is_in_group("shop_counter") and counter.get_meta("shop_type") == ("gear" if kind == "shop" else "bar"), "economy hook")
			for marker in ["Staff", "Patron1", "Patron2", "Patron3", "Counter"]:
				var spawn: Marker3D = venue.room.get_node(marker)
				var pose := Transform3D(Basis.IDENTITY, spawn.global_position + Vector3.UP * 0.01)
				_check(not player.test_move(pose, Vector3.ZERO, null, 0.001, true), marker + " clear of collision")
		player.global_position = venue.get_node("Return").global_position
		await _ticks(24)
		var inward: Vector3 = venue.get_node("Arrival").global_position - player.global_position
		_check(not player.move_and_collide(inward), kind + " walk in")
		await _ticks()
		_check(venue.room.visible and door.overlaps_body(player) and venue.get_node("Inside").overlaps_body(player), "room survives crossing")
		if kind in ["bar", "shop"]:
			_check(not player.move_and_collide(Vector3.FORWARD * 3.4), "counter accessible")
			_check(player.test_move(player.transform, Vector3.FORWARD * 2), "counter blocks")
			await _ticks(45)
			_check(venue.room.visible, "closing behind player keeps room visible")
			_check(player.test_move(player.transform, Vector3.BACK * 6), "door closes behind player")
			player.move_and_collide(Vector3.BACK * 3.4)
			await _ticks(24)
		_check(not player.move_and_collide(-inward), kind + " walk out")
		player.position.z = 10
		await _ticks(44)
		_check(not venue.room and not venue.is_physics_processing(), kind + " unload and sleep")
		_check(get_nodes_in_group("shop_counter").is_empty(), "no stale counter")
		if kind == "bar":
			player.global_position = venue.get_node("Arrival").global_position
			await _ticks(24)
			_check(get_nodes_in_group("shop_counter").size() == 1, "counter restored once on re-entry")
			var second := player.duplicate() as CharacterBody3D
			fixture.add_child(second)
			await _ticks()
			player.position.z = 10
			await _ticks()
			_check(venue.room != null and not second.test_move(second.transform, -inward), "second body holds door")
			second.queue_free()
			await _ticks(45)
			_check(not venue.room, "despawning last occupant unloads")
	await _test_loft(fixture, player)
	fixture.free()
	print("Interiors: %d checks, %d failures" % [checks, failures])
	quit(int(failures != 0))


func _test_loft(fixture: Node3D, player: CharacterBody3D) -> void:
	var shop := load("res://scenes/interiors/loft_shop.tscn").instantiate() as Node3D
	shop.position.x = 40
	shop.rotation.y = -PI / 2
	fixture.add_child(shop)
	await _ticks()
	var room := shop.get_node("Room") as Node3D
	_check(room.visible, "window displays visible without an approaching player")
	var through := shop.basis * Vector3.FORWARD * 3.2
	player.global_position = shop.to_global(Vector3(2.7, 0.03, 1.6))
	_check(player.test_move(player.transform, through), "glass stops player")
	player.global_position = shop.get_node("Return").global_position
	await _ticks(25)
	_check(not player.move_and_collide(through), "rotated door opens")
	await _ticks()
	_check(room.visible and not player.move_and_collide(-through), "return through same opening")
	player.position = Vector3(0, 0.03, 10)
	await _ticks(45)
	_check(shop.get_node("Room") == room and room.visible, "no display pop after leaving")
