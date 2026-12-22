extends Node3D

const Demo := preload("res://scripts/core/missions/patrol_demo.tscn")
const Director := preload("res://scripts/core/traffic/street_director.gd")
const Car := preload("res://scripts/core/traffic/traffic_car.gd")
const Clock := preload("res://scenes/world/city_clock.gd")
const AirUnit := preload("res://scripts/core/wanted/air_unit.gd")
const Finish := preload("res://shaders/police_running_lights.gdshader")
var cash := 0
var witness := false


func credit(amount: int) -> void:
	cash += amount


func debit(amount: int) -> void:
	cash -= amount


func can_witness(_at: Vector3) -> bool:
	return witness


func ground_height(_at: Vector2) -> float:
	return 0.5


func _check_lights(check: Callable, clock: Clock, drone: CharacterBody3D) -> void:
	var patrol := AirUnit.new()
	patrol.setup(self, Vector2.ZERO, Vector2(100, 0), Vector2.ZERO, true)
	add_child(patrol)
	check.call(patrol.motor.volume_db <= -9.0, "routine patrol below street activity")
	for beam: SpotLight3D in [patrol.beam, drone.beam]:
		var paint := beam.get_parent().material_override as ShaderMaterial
		check.call(paint and paint.shader == Finish, "fleet running lights and articulated lens")
		check.call(beam.shadow_enabled and beam.distance_fade_enabled
			and beam.distance_fade_shadow >= beam.distance_fade_begin + beam.distance_fade_length,
			"lamp fades before its shadow")
		var energy := beam.light_energy
		clock.set_time(4, 12 * 60)
		check.call(not beam.visible and paint.get_shader_parameter("power") == 0.0, "no daylight glare")
		clock.set_time(4, 19 * 60)
		check.call(beam.visible and beam.light_energy > 0 and beam.light_energy < energy, "dusk fade")
		clock.set_time(4, 23 * 60)
		check.call(beam.visible and beam.light_energy == energy, "night beam returns")
	check.call(patrol.beam.light_color == drone.beam.light_color
		and patrol.beam.light_energy == drone.beam.light_energy, "matching fleet beams")
	patrol.free()


func run(check: Callable) -> bool:
	print("Test: street traffic, witnessed crime, pursuit, capture and courier delivery")
	add_to_group(&"economy")
	add_to_group(&"npc")
	var clock := Clock.new()
	add_child(clock)
	clock.add_to_group(&"city_clock")
	clock.set_time(4, 23 * 60)
	var demo := Demo.instantiate()
	add_child(demo)
	var director: Director = demo.director
	var mission := director.mission
	var heat := director.wanted
	var drone := heat.patrols[0]
	check.call(drone.has_node("Motor") and not drone.has_node("SFPDPatrolDrone/PatrolSound"),
		"fleet drone uses only the gameplay motor")
	var car: Car
	for child in director.get_children():
		if child is Car:
			car = child
			break
	var start := car.position
	var origin := drone.position
	for i in 30:
		await get_tree().physics_frame
	check.call(car.position.distance_to(start) > 0.2 and car.collision_layer == 8, "EV advances")
	check.call(drone.position != origin and drone.collision_layer == 16, "patrol moves")
	check.call(drone.beam.visible and drone.beam.light_volumetric_fog_energy > 0, "searchlight")
	_check_lights(check, clock, drone)
	var first_paint := false
	for mesh: MeshInstance3D in director.find_children("*", "MeshInstance3D", true, false):
		var mask := mesh.material_override as ShaderMaterial
		if mask and mask.shader == preload("res://shaders/lookdev_ev_contact.gdshader"):
			check.call(mesh.mesh is PlaneMesh and mesh.layers == 2, "EV contact decal on road layer")
			continue
		if mask and mask.shader == Finish:
			for map in [&"paint", &"bump", &"metal_rough"]:
				check.call(mask.get_shader_parameter(map) is Texture2D, "fleet PBR map: " + map)
			continue
		for surface in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(surface) as StandardMaterial3D
			if not (mat and mat.albedo_texture and mat.normal_texture and mat.metallic_texture and mat.roughness_texture):
				check.call(false, "Missing PBR maps on %s surface %d" % [mesh.get_path(), surface])
			if car.is_ancestor_of(mesh) and mat and mat.albedo_color.is_equal_approx(Director.PAINT[0]):
				first_paint = true
	check.call(first_paint, "first traffic EV uses its fleet paint")
	var remote := Vector3(500, 0, 500)
	heat.report_crime(&"theft", remote)
	check.call(heat.level == 0, "unseen theft ignored")
	witness = true
	heat.report_crime(&"assault", remote)
	check.call(heat.level == 1, "civilian reports assault")
	check.call(heat.patrols.front() == director.backup, "standalone patrol dispatches distant backup")
	witness = false
	heat.report_crime(&"vehicle_theft", mission.pickup)
	check.call(heat.level == 3, "patrol sees stolen vehicle")
	heat.report_crime(&"killing", remote, true)
	check.call(heat.level == 3, "level capped")
	demo.runner.set_meta(&"active_vehicle", car)
	check.call(heat.suspect() == car, "follow occupied vehicle")
	demo.runner.remove_meta(&"active_vehicle")
	demo.runner.position = remote
	demo.set_physics_process(false)
	heat.search = 0.01
	await get_tree().physics_frame
	check.call(heat.level == 0, "escape when out of sight")
	demo.runner.position = mission.pickup
	check.call(mission.interact() and heat.level == 1, "alarm reports theft")
	drone = heat.patrols[0]
	drone.position = mission.pickup + Vector3.UP * 7
	heat.lock = 3.99
	await get_tree().physics_frame
	check.call(heat.level == 0 and cash == -75 and mission.stage == mission.Stage.FAILED, "fine and confiscation")
	check.call(heat.status_text() == "Busted", "leave amount paid to the wallet")
	check.call(mission.interact(), "retry after arrest")
	mission.remaining = 0.01
	await get_tree().physics_frame
	check.call(mission.stage == mission.Stage.FAILED, "timed out")
	demo.runner.position = mission.drop
	heat.search = 0.01
	await get_tree().physics_frame
	check.call(not mission.interact(), "must collect first")
	demo.runner.position = mission.pickup
	check.call(mission.interact(), "new run")
	demo.runner.position = mission.drop
	check.call(not mission.interact(), "no delivery during pursuit")
	heat.search = 0.01
	await get_tree().physics_frame
	check.call(mission.interact() and not mission.interact(), "deliver once")
	check.call(cash == 275 and not mission.target_position().is_finite(), "paid once and marker hidden")
	check.call(mission.objective_text() == "Fog Line complete", "no simulated wallet in demo")
	demo.free()
	clock.free()
	add_to_group(&"sf_world")
	var world := Director.new()
	add_child(world)
	await get_tree().process_frame
	check.call(world.wanted.patrols.size() == 2 and is_equal_approx(world.mission.drop.y, 0.55), "world uses terrain")
	var broadway := Vector3(-4321.45, 0.5, 168.29)
	world.wanted.report_crime(&"killing", broadway, true)
	check.call(world.wanted.level == 3 and world.wanted.patrols.front() == world.backup, "remote killing dispatches backup")
	check.call(world.backup.global_position.is_equal_approx(broadway + Vector3.UP * 30),
		"active dispatch still reaches Broadway inside the quiet zone")
	world.free()
	return true
