extends SceneTree

const Map := preload("res://scenes/ui/minimap.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	var through := Map.clip_road(Vector2(-200, 0), Vector2(200, 0))
	_check(through.size() == 2 and through[0].x == -Map.RADIUS and through[1].x == Map.RADIUS, "clip crossing street")
	_check(Map.clip_road(Vector2(0, 200), Vector2(100, 300)).is_empty(), "skip outside street")
	_check(Map.clip_road(Vector2.ZERO, Vector2.ZERO).is_empty(), "skip duplicate point")
	var scene := load("res://scenes/test/curb_walk.tscn") as PackedScene
	if scene == null or not scene.can_instantiate():
		quit(1)
		return
	var fixture := scene.instantiate()
	root.add_child(fixture)
	var hud := fixture.get_node("PlayHUD/Readouts")
	var curb := fixture.get_node("Curb")
	var observer := fixture.get_node("Street/LookdevCamera")
	await process_frame
	await process_frame
	if not hud.get("map") or not fixture.get("queries"):
		push_error("HUD did not query world")
		quit(1)
		return
	_check(hud.map.project(hud.map.origin) == Vector2.ZERO, "centered on player")
	_check(hud.map.project(hud.map.origin + Vector2.UP * 160) == Vector2.UP * Map.RADIUS, "north is -Z")
	_check(hud.district == "Pacific & Hyde" and hud.health == 85 and hud.mph == -1, "on foot")
	_check(hud.map.goal.is_finite() and not hud.objective.is_empty(), "mission")
	fixture.goal = Vector3.INF
	fixture.waypoint = Vector2(850, 1200)
	fixture.level = 2
	fixture.player_health = 18
	await process_frame
	_check(not hud.map.goal.is_finite() and hud.map.waypoint == fixture.waypoint, "swap markers")
	_check(hud.level == 2 and hud.status == "Pursuit" and hud.health == 18, "combat and wanted")
	_check(fixture.queries == 1, "cache nearby roads")
	var car := RigidBody3D.new()
	fixture.add_child(car)
	car.position.x = 800
	car.linear_velocity = Vector3(10, 0, 0)
	observer.set_meta(&"active_vehicle", car)
	hud._process(0.5)
	_check(hud.map.origin.x == 800 and hud.mph == 22 and hud.map.meters > 160, "drive")
	_check(fixture.queries == 2, "refresh distant roads")
	observer.remove_meta(&"active_vehicle")
	car.free()
	fixture.map_open = true
	await process_frame
	_check(not hud.visible, "hide for full map")
	fixture.map_open = false
	await process_frame
	_check(hud.visible and hud.mph == -1, "back on foot")
	for expected in [false, true]:
		var toggle := InputEventAction.new()
		toggle.action = &"toggle_hud"
		toggle.pressed = true
		root.push_input(toggle)
		await process_frame
		_check(hud.visible == expected, "toggle HUD")
	for decal: Decal in curb.get_node("Markings").get_children():
		_check(decal.texture_albedo != null and decal.texture_normal != null and decal.texture_orm != null, "PBR decals")
		_check(is_equal_approx(decal.get_parent().position.y, -curb.curb_height), "street height")
	for model in ["bay_transit_bench", "neighborhood_newsrack", "coastal_pocket_planter"]:
		var present := ResourceLoader.exists("res://assets/models/props/%s.glb" % model)
		_check(curb.has_node(model) == present, "no invisible collisions for " + model)
		if present and curb.has_node(model):
			var body := curb.get_node(model) as StaticBody3D
			_check(body.collision_layer == 1 and body.get_child(1) is CollisionShape3D, "solid fixture")
	fixture.free()
	print("Gameplay HUD and curb: %d failures." % failures)
	quit(int(failures != 0))
