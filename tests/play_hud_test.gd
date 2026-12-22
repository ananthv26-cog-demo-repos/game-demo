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
	var nearby := Map.marker_offset(Vector2(3, 4))
	_check(nearby.length() >= 30 and nearby.is_equal_approx(Vector2(3, 4).normalized() * 31), "nearby objective clears arrow and retains bearing")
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
	var edge := Rect2(Vector2(90, 125), hud.size - Vector2(180, 275))
	var lower_left: Vector2 = hud._locator_position(Vector2(-100, hud.size.y + 1), edge)
	_check(lower_left.y + 66 < hud.map.position.y, "offscreen car arrow clears the minimap")
	hud.map.activity = "Chispa"
	var panel: Rect2 = hud._guidance_panel()
	var locator: Vector2 = hud._locator_position(panel.get_center(), edge)
	_check(locator.y + 66 < panel.position.y, "car locator clears the walking guidance")
	hud.map.activity = ""
	var above: Vector2 = hud._locator_position(Vector2(hud.size.x / 2, -200), edge)
	_check(above == Vector2(hud.size.x / 2, edge.position.y), "vertical car arrow stays centered")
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
	var boat := CharacterBody3D.new()
	fixture.add_child(boat)
	boat.position.z = 100
	observer.set_meta(&"active_vehicle", boat)
	hud._process(0.5)
	_check(hud.map.origin.y == 100 and hud.mph == -1, "follow boat without car readout")
	observer.remove_meta(&"active_vehicle")
	boat.free()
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
		_check(curb.has_node(model), "fixture " + model)
		if curb.has_node(model):
			var body := curb.get_node(model) as StaticBody3D
			_check(body.collision_layer == 1 and body.get_child(1) is CollisionShape3D, "solid fixture")
			for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
				for index in mesh.mesh.get_surface_count():
					var mat := mesh.get_active_material(index) as BaseMaterial3D
					_check(mat != null and mat.albedo_texture != null and mat.normal_enabled
						and mat.normal_texture != null and mat.roughness_texture != null
						and mat.metallic_texture != null, "complete PBR on " + model)
					if model != "coastal_pocket_planter":
						_check(mat.roughness_texture == preload("res://assets/textures/metal/finishes.png")
							and mat.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_RED,
							"powder coat on " + model)
	fixture.free()
	# Allow the street's playing streams to leave the audio mixer.
	await create_timer(0.12).timeout
	print("Gameplay HUD and curb: %d failures." % failures)
	quit(int(failures != 0))
