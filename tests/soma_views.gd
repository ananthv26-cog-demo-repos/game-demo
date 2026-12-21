extends SceneTree
## Render-only probe: godot --fixed-fps 60 --script res://tests/soma_views.gd -- /tmp
const SITES := preload("res://scenes/world/districts/soma_mission/soma_mission.gd").SITES
const PRESETS := preload("res://scripts/core/environment_presets.gd")
const VIEWS := [
	["spool","Spool",Vector3(-25,1.7,19),Vector3(1,11,-2)],
	["stack","Spool",Vector3(-25,1.7,19),Vector3(1,11,-2)],
	["door","Spool",Vector3(5,1.65,8),Vector3(0,2.45,0)],
	["hall","Spool",Vector3(0,1.65,-0.6),Vector3(-1,3,-11)],
	["bridge","Spool",Vector3(-5.2,5.05,-10.9),Vector3(4,4.4,-14)],
	["cook","Spool",Vector3(-4.6,5.05,-12.5),Vector3(-7.7,4.8,-15.8)],
	["nest","Spool",Vector3(-1.1,1.6,-19.9),Vector3(-2.3,1.51,-23)],
	["gate","Spool",Vector3(0,5.05,-11.4),Vector3(0,2.2,0)],
	["doors","Spool",Vector3(-4.2,1.6,-1.2),Vector3(-7.6,1.1,-4)],
	["dinner","Spool",Vector3(-5.7,5,-13.5),Vector3(-4.9,4.49,-15.87)],
	["prep","Spool",Vector3(-5.68,4.98,-14.15),Vector3(-7.76,4.66,-15.8)],
	["mission","Sixteenth",Vector3(19,1.75,16),Vector3(-2,4,0)],
	["chispa","Sixteenth",Vector3(14.25,1.58,3.55),Vector3(14.55,1.76,-0.55)],
	["bench","Sixteenth",Vector3(14.12,1.55,1.06),Vector3(14.48,1.54,-0.98)],
	["iris","Sixteenth",Vector3(-27.9,1.6,2.45),Vector3(-27.5,1.54,0)],
	["corner","Sixteenth",Vector3(22,1.68,5),Vector3(11,2.35,0)],
	["mural","Sixteenth",Vector3(32,2,0),Vector3(17,4,-12)],
	["roof","Sixteenth",Vector3(10.2,9.64,-1.15),Vector3(6.55,9.25,-5.6)],
	["lounge","Sixteenth",Vector3(9.7,9.64,-5.2),Vector3(13,9,-2.35)],
	["reverse","Sixteenth",Vector3(4.8,9.64,-7.19),Vector3(8,9.25,-3.8)],
	["dolores","Dolores",Vector3(14,2,37),Vector3(-6,2,0)],
	["tidal","Tidal",Vector3(-29,1.75,12),Vector3(0,5,-1)],
]

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var camera := Camera3D.new()
	var world := preload("res://scenes/world/sf_world.tscn").instantiate()
	var env := WorldEnvironment.new()
	env.environment = preload("res://scenes/world/sf_cyberpunk_environment.tres")
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 190
	for node in [env,sun,camera]:
		root.add_child(node)
	world.focus = SITES[VIEWS[0][1]][0]
	root.add_child(world)
	world.clock.seconds_per_second = 0
	for view in VIEWS:
		var day: bool = view[0] in ["dolores","mural","corner","stack"]
		PRESETS.apply(env,&"sf_golden_optimism" if day else &"sf_midnight_neon",sun)
		env.environment.volumetric_fog_density = 0.001 if day else 0.005
		world.clock.set_time(4,980 if day else 1330)
		world.focus = SITES[view[1]][0]
		while not world.has_node("Districts/soma_mission/"+view[1]):
			await process_frame
		var district := world.get_node("Districts/soma_mission")
		while not district._pending.is_empty() or district._job != -1 or not district._steps.is_empty():
			await process_frame
		var site := district.get_node(view[1]) as Node3D
		camera.global_position = site.to_global(view[2])
		camera.look_at(site.to_global(view[3]))
		for i in 18:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := OS.get_cmdline_user_args()[0].path_join(view[0]+".png")
		root.get_texture().get_image().save_png(path)
		print(path)
	quit()
