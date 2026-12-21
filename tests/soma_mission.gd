extends SceneTree
## godot --fixed-fps 60 --script res://tests/soma_mission.gd [-- walk [shops|spool|tidal]]
const SITES := preload("res://scenes/world/districts/soma_mission/soma_mission.gd").SITES
var failures := 0
var walker := Walker.new()
var world := preload("res://scenes/world/sf_world.tscn").instantiate()


class Walker extends CharacterBody3D:
	var controls_enabled := true
	var eye := Camera3D.new()

	func _ready() -> void:
		collision_layer = 2
		collision_mask = 1 | 8
		var shape := CollisionShape3D.new()
		shape.shape = CapsuleShape3D.new()
		shape.shape.radius = 0.32
		shape.shape.height = 1.8
		shape.position.y = 0.9
		add_child(shape)
		eye.position.y = 1.64
		add_child(eye)
		add_to_group("player")

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			rotate_y(-event.relative.x*0.002)
			eye.rotation.x = clampf(eye.rotation.x-event.relative.y*0.002,-1.4,1.4)
		if event.is_action_pressed("pause"):
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if event is InputEventMouseButton:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	func _physics_process(delta: float) -> void:
		var input := Input.get_vector("move_left","move_right","move_forward","move_back")
		var motion := basis*Vector3(input.x,0,input.y)*(7.5 if Input.is_action_pressed("sprint") else 3.8)
		var planar := Vector3(velocity.x,0,velocity.z).move_toward(motion,delta*11)
		velocity = planar + Vector3.UP*(velocity.y-delta*18)
		move_and_slide()


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func interact() -> void:
	var press := InputEventAction.new()
	press.action = &"interact"
	press.pressed = true
	Input.parse_input_event(press)
	await frames(2)
	press.pressed = false
	Input.parse_input_event(press)
	await frames(2)


func check_aurora(site: Node3D) -> void:
	var row := site.get_node_or_null("../Aurora") as Node3D
	check(row != null,"North-side shops stream with Sixteenth")
	if not row:
		return
	var space := walker.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1
	var box := BoxShape3D.new()
	query.shape = box
	# Sweep the walking strip and the parking envelope at the street grade.
	for z in [3.8,7.5]:
		box.size = Vector3(2,1.94,1.55 if z < 5 else 2.18)
		for x in range(10,46,2):
			var at: Vector3 = row.ground(x+1,z)+Vector3.UP*1.1
			query.transform = row.global_transform.translated_local(at)
			check(space.intersect_shape(query,1).is_empty(),"Clear through lane at "+str(at))
	var case_top: Vector3 = row.to_global(row.ground(14,0.74)+Vector3.UP*1.5)
	var ray := PhysicsRayQueryParameters3D.create(case_top+row.global_basis.z,case_top,1)
	check(not space.intersect_ray(ray).is_empty(),"Pastry case blocks the player")
	var baker := row.get_node_or_null("Nela")
	var neighbor := row.get_node_or_null("Rafa")
	var start := walker.position
	walker.position = row.to_global(row.ground(10.45,2.6)+Vector3.UP*0.06)
	check(baker and baker.can_talk(walker) and not baker.interact(walker).is_empty(),
		"Reach the baker from the walk")
	check(neighbor and neighbor.home.distance_to(neighbor.destination)>3,"Neighbor browses the window")
	walker.position = start


func test_repair_counter(site: Node3D) -> void:
	var luz := site.get_node("Luz") as Node3D
	var tech := site.get_node("Teo")
	var activity := preload("res://scenes/world/activities/chispa.tres")
	var atlas := world.get_node("DistrictMap/Atlas")
	var row: int = atlas.activities.find(activity)
	check(row >= 0,"Chispa appears in atlas activities")
	if row >= 0:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = atlas._activity_row(row).get_center()
		click.pressed = true
		atlas._click(click)
	var hatch := site.to_global(Vector3(14.06,0,0.95))
	check(world.waypoint.distance_to(Vector2(hatch.x,hatch.z)) < 0.1,"Atlas pin is on the sidewalk in front of Teo")
	walker.position = site.to_global(Vector3(20,0.1,1.58))
	walker.velocity = Vector3.ZERO
	await frames(22)
	Input.action_press("move_left")
	await frames(93)
	Input.action_release("move_left")
	await frames(22)
	check(absf(site.to_local(walker.position).x-14.1)<0.15,"Walk up Mission corner ramp")
	check(not tech.can_talk(walker),"No service from the curb")
	Input.action_press("move_forward")
	await frames(52)
	Input.action_release("move_forward")
	check(site.to_local(walker.position).z > 0.4 and tech.can_talk(walker),"Stop at the open service hatch")
	var passerby: Node3D = site.person(["Pat","neighbor","steady",1,"Hello","Hi"],Vector3(14.1,0,1.5))
	await frames(10)
	var here := site.to_local(walker.position)
	check(passerby.can_talk(walker) and passerby.position.distance_to(here) < tech.position.distance_to(here),
		"Another conversation is closer")
	check(tech.panel.visible and "Talk to Teo" in tech.subtitle.text,"Hatch retains focus when a pedestrian walks past")
	await interact()
	passerby.free()
	check(not luz.is_physics_processing() and tech.memory.get(walker.get_instance_id()) == "met","Meet Teo before test flight")
	check(tech.panel.visible and not tech._caption.visible and "E to test Luz" in tech.subtitle.text,"Readable screen dialogue, no duplicate overhead line")
	check(absf(tech.panel.get_rect().get_center().x - root.get_visible_rect().size.x/2) < 2,"Subtitle stays centered")
	walker.set_meta("active_vehicle",walker)
	check(not tech.can_talk(walker),"Service is on foot only")
	walker.remove_meta("active_vehicle")
	await interact()
	await frames(120)
	check(luz.position.z > 3.0 and luz.is_physics_processing(),"Luz clears hatch and heads for mural")
	await interact()
	walker.position = site.to_global(Vector3(14.1,0.16,2.3))
	await frames(610)
	check(not tech.panel.visible,"Dialogue clears after leaving the hatch")
	check(absf(luz.position.x-site.ASCENT.x)<0.1 and luz.position.z<2,"Guide waits at climb despite repeated input")
	await frames(800)
	check(not luz.is_physics_processing() and luz.position.is_equal_approx(luz.DOCK),"Luz returns to charger")


func walk_to(site: Node3D, target: Vector3) -> void:
	var goal := site.to_global(target)
	walker.look_at(Vector3(goal.x,walker.position.y,goal.z))
	Input.action_press("move_forward")
	for i in 300:
		if Vector2(walker.position.x-goal.x,walker.position.z-goal.z).length() < 0.66:
			break
		await physics_frame
	Input.action_release("move_forward")
	await frames(25)
	check(walker.is_on_floor() and walker.position.distance_to(goal)<0.34,
		"Walk to %s, reached %s" % [target,site.to_local(walker.position)])


func test_spool(site: Node3D) -> void:
	var hall := site.get_node("MillHall")
	check(hall.has_node("Nico") and hall.has_node("Tess"),"Tenants in mill hall")
	walker.position = site.to_global(Vector3(0,0.2,3))
	walker.velocity = Vector3.ZERO
	await frames(24)
	var space := walker.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(site.to_global(Vector3(7,0.5,-4.42)),
		site.to_global(Vector3(7.5,0.5,-4.42)),1)
	check(not space.intersect_ray(ray).is_empty(),"Unit 104 board is solid")
	ray.from = site.to_global(Vector3(7,0.5,-4.05))
	ray.to = site.to_global(Vector3(7.5,0.5,-4.05))
	check(space.intersect_ray(ray).is_empty(),"Clear beside the board")
	for top in [Vector3(-7.45,0.85,-19.49),Vector3(-7.45,4.6,-11.39)]:
		ray.from = site.to_global(top+Vector3.UP*0.15)
		ray.to = site.to_global(top-Vector3.UP*0.05)
		check(not space.intersect_ray(ray).is_empty(),"Solid three-tier stack at %s" % top)
	for point in [Vector3(0,3.4,-11.5),Vector3(-5,3.4,-11.5),Vector3(-5,3.4,-19.5),
			Vector3(5,3.4,-19.5),Vector3(5,3.4,-11.5),Vector3(0,3.4,-11.5),Vector3(0,0,1)]:
		await walk_to(site,point)


func test_neighbors(campus: Node3D) -> void:
	var neighbors := campus.get_node("Shortwave")
	var space := campus.get_world_3d().direct_space_state
	for z in [-23.5,-113.0]:
		var query := PhysicsRayQueryParameters3D.create(campus.to_global(Vector3(-22,1,z)),
			campus.to_global(Vector3(-16,1,z)),1)
		var hit := space.intersect_ray(query)
		check(not hit.is_empty(),"Solid display at "+str(z))
		if hit:
			var front := -18.1 if z > -30 else -18.73
			check(absf(campus.to_local(hit.position).x-front)<0.1,"Glass stops the player, not the canopy")
	for local: Node3D in [neighbors.paloma,neighbors.cal]:
		var gear := local.find_children("*","BoneAttachment3D",true,false)
		check(gear.size()==1 and gear[0].bone_idx>=0,"Radio gear follows "+str(local.name))
	var visitor := Node3D.new()
	root.add_child(visitor)
	for resident in [neighbors.paloma,neighbors.bee,neighbors.cal]:
		check(resident.role == "unhoused" and resident.is_on_floor(),"Grounded: "+str(resident.name))
		visitor.position = resident.global_position - campus.global_basis.x * 1.2
		check(not resident.interact(visitor).is_empty(),"Meet "+str(resident.name))
	check(not neighbors.is_processing(),"No music until Paloma gets the frequency")
	await frames(25)
	for speaker: Node3D in [neighbors.paloma,neighbors.cal]:
		var rig := speaker.find_child("Skeleton3D",true,false) as Skeleton3D
		var mesh := rig.get_node("Mesh_0") as MeshInstance3D
		var side := "Left" if speaker == neighbors.paloma else "Right"
		var wrist := rig.get_bone_global_pose(rig.find_bone("mixamorig_"+side+"Hand"))
		var elbow := rig.get_bone_global_pose(rig.find_bone("mixamorig_"+side+"ForeArm"))
		check(wrist.origin.z > elbow.origin.z + 0.15,"Gesture forward: "+str(speaker.name))
		var curl := mesh.find_blend_shape_by_name(side+"Curl")
		check(curl >= 0 and mesh.get_blend_shape_value(curl) > 0.4,"Curved fingers: "+str(speaker.name))
	visitor.position = neighbors.paloma.global_position - campus.global_basis.x * 1.2
	check("88.3" in neighbors.paloma.interact(visitor) and neighbors.is_processing(),"Pass Cal's frequency to Paloma")
	world.clock.set_time(4,720)
	await frames(900)
	check(neighbors.paloma.position.z > -18 and neighbors.bee.position.z < -15,"Meet at the shelter")
	check(neighbors.paloma.global_basis.z.dot(neighbors.bee.global_basis.z) < -0.9,"Turn to face each other")
	world.clock.set_time(4,1080)
	await frames(960)
	check(neighbors.cal.position.z > -102 and neighbors.paloma.position.z < -24,"Evening bench and radio stops")
	world.focus = SITES.Sixteenth[0]
	await frames(15)
	check(not is_instance_valid(neighbors),"Release SoMa neighbors")
	world.focus = SITES.Tidal[0]
	await frames(30)
	neighbors = world.get_node("Districts/soma_mission/Tidal/Shortwave")
	check(neighbors.is_processing(),"Radio remembers the station")
	visitor.position = neighbors.cal.global_position - neighbors.site.global_basis.x * 1.2
	check("side B" in neighbors.cal.interact(visitor),"Cal remembers the favor")
	visitor.free()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var start := "Sixteenth"
	if "walk" in args:
		if "tidal" in args:
			start = "Tidal"
		elif "spool" in args:
			start = "Spool"
	world.focus = SITES[start][0]
	root.add_child(world)
	world.clock.seconds_per_second = 0
	world.clock.set_time(4,1330)
	var path := "Districts/soma_mission/" + start
	for i in 900:
		if world.has_node(path):
			break
		await process_frame
	if not world.has_node(path):
		push_error(start+" failed to stream")
		quit(1)
		return
	var site := world.get_node(path) as Node3D
	walker.position = site.to_global(Vector3(0,0.3,3))
	walker.rotation.y = site.rotation.y
	root.add_child(walker)
	if "walk" in args:
		if start == "Tidal":
			walker.position = site.to_global(Vector3(-22.3,0.3,-23.7))
			walker.rotation.y -= PI/4
		elif start == "Spool":
			walker.position = site.to_global(Vector3(0,0.3,9))
			walker.rotation.y = site.rotation.y
		elif "shops" in args:
			walker.position = site.to_global(Vector3(14.1,0.3,3.7))
		var env := WorldEnvironment.new()
		env.environment = preload("res://scenes/world/sf_cyberpunk_environment.tres")
		var sun := DirectionalLight3D.new()
		root.add_child(env)
		root.add_child(sun)
		preload("res://scripts/core/environment_presets.gd").apply(env,&"sf_midnight_neon",sun)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	await frames(30)
	check_aurora(site)
	var space := walker.get_world_3d().direct_space_state
	var dock: Vector3 = site.ground(-25,4.6)
	var side := site.to_global(dock+Vector3(0.58,0.63,0))
	var query := PhysicsRayQueryParameters3D.create(side,side+Vector3.UP,1)
	check(space.intersect_ray(query).is_empty(),"Bike dock collision ends at the scaled mesh")
	query.from = site.to_global(dock+Vector3.UP*3)
	query.to = site.to_global(dock+Vector3.UP*0.2)
	var dock_hit := space.intersect_ray(query)
	check(not dock_hit.is_empty() and absf(site.to_local(dock_hit.position).y-dock.y-1.05)<0.06,"Bike dock collides at seat height")
	var bag := preload("res://scripts/economy/inventory.gd").new()
	bag.use_item("casual",walker)
	await interact()
	check(site.to_local(walker.position).y < 1,"Host requires introduction")
	await interact()
	check(site.to_local(walker.position).y >= 7.95,"Host admits on foot")
	await interact()
	check(site.to_local(walker.position).y < 1,"Lift returns to street")
	var curb := walker.position
	var vehicle := RigidBody3D.new()
	vehicle.freeze = true
	vehicle.collision_layer = 4
	vehicle.position = curb
	root.add_child(vehicle)
	walker.set_meta("active_vehicle",vehicle)
	site._ride(walker,site.LIFT)
	site._ride(vehicle,site.LIFT)
	check(vehicle.position == curb and walker.position == curb,"No vehicle assist")
	walker.remove_meta("active_vehicle")
	vehicle.free()
	for venue in ["Bar","Shop"]:
		var door := site.get_node(venue) as Node3D
		walker.position = door.to_global(Vector3(0,0.2,1.6))
		await frames(28)
		Input.action_press("move_forward")
		await frames(70)
		Input.action_release("move_forward")
		check(door.to_local(walker.position).z < -1,"Walk through "+venue)
		check(door.has_node("Room/Counter") and door.has_node("Room/"+("Sal" if venue == "Bar" else "Inez")),"Staffed "+venue)
	await test_repair_counter(site)
	walker.position = site.to_global(site.ASCENT)
	walker.velocity = Vector3.ZERO
	await frames(10)
	await interact()
	await frames(15)
	check(site.to_local(walker.position).y < 1,"No streetwear climb")
	check(bag.acquire("climbing-suit","gear",false) and bag.use_item("climbing-suit",walker),"Buy and equip suit")
	await interact()
	await frames(220)
	var roof := site.to_local(walker.position)
	check(roof.y > 7.98 and roof.z < -1 and walker.is_on_floor(),"Climb through gap onto roof: "+str(roof))
	var pad := site.get_node("HoverLanding") as Node3D
	var ray := PhysicsRayQueryParameters3D.create(pad.global_position+Vector3.UP*20,pad.global_position-Vector3.UP,1)
	var hit := walker.get_world_3d().direct_space_state.intersect_ray(ray)
	check(not hit.is_empty() and hit.position.distance_to(pad.global_position)<0.1,"Unobstructed landing surface")
	walker.position = Vector3(SITES.Spool[0].x,4,SITES.Spool[0].y)
	await frames(20)
	check(not world.has_node("Districts/soma_mission/Aurora"),"Shopfronts unload on departure")
	var campus := world.get_node("Districts/soma_mission/Tidal")
	await test_spool(world.get_node("Districts/soma_mission/Spool"))
	walker.free()
	check(campus.is_physics_processing(),"Night flybys")
	var post: Vector3 = campus.ground(-16,1.8)+Vector3(0.65,1.4,0)
	query.from = campus.to_global(post+Vector3.BACK)
	query.to = campus.to_global(post+Vector3.FORWARD)
	check(not space.intersect_ray(query).is_empty(),"Lamp collides at its offset shaft")
	var shelter: Vector3 = campus.ground(-22,-16)+Vector3.RIGHT*0.9
	query.from = campus.to_global(shelter+Vector3(2,1.65,0))
	query.to = campus.to_global(shelter+Vector3(0,1.65,0))
	check(space.intersect_ray(query).is_empty(),"Clear standing space under transit canopy")
	query.from = campus.to_global(shelter+Vector3(0,6,0))
	check(not space.intersect_ray(query).is_empty(),"Transit canopy blocks overhead")
	await test_neighbors(campus)
	campus = world.get_node("Districts/soma_mission/Tidal")
	world.clock.set_time(4,720)
	check(not campus.is_physics_processing(),"Daytime crossing safe")
	world.free()
	print("SoMa and Mission: %d failures" % failures)
	quit(int(failures>0))
