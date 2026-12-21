extends SceneTree

# Standalone test fixture. Only the inputs are scripted, never the trajectory.
const SCENE := "res://scenes/vehicles/hill_drive.tscn"
const CREST_Z := 53.0
const TURN := 166
const CORRECT := 194
const RELEASE := 228
const BRAKE := 270
const END := 510

var frames: FileAccess
var last_us := 0
var tick := -1


func _initialize() -> void:
	_run.call_deferred()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


# The native street is one inclined plane. Raise a 14 m cosine crest under
# the running lanes, tapering to zero before the gutters. Build both surfaces
# from the same vertices, keeping the water sampler in road-local metres.
func _add_crest(road: Node3D) -> bool:
	var asphalt: MeshInstance3D = road.get_node("Asphalt")
	var plane: PlaneMesh = asphalt.mesh.duplicate()
	plane.subdivide_width = 29
	plane.subdivide_depth = 315
	var arrays := plane.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var p := points[i]
		var t := minf(absf(p.z - CREST_Z) / 7.0, 1.0)
		points[i].y = 0.075 * (1 + cos(PI * t)) * (1 - smoothstep(5.0, 6.5, absf(p.x)))
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var surface := SurfaceTool.new()
	surface.create_from(mesh, 0)
	surface.generate_normals()
	surface.generate_tangents()
	asphalt.mesh = surface.commit()
	for shape: CollisionShape3D in road.find_children("*", "CollisionShape3D", true, false):
		if shape.get_parent().has_method("water_depth") and shape.shape is BoxShape3D \
				and shape.shape.size.is_equal_approx(Vector3(plane.size.x, 0.4, plane.size.y)):
			shape.transform = Transform3D.IDENTITY
			shape.shape = asphalt.mesh.create_trimesh_shape()
			return true
	return false


func _frame() -> void:
	var now := Time.get_ticks_usec()
	if tick >= 0 and last_us:
		frames.store_csv_line(PackedStringArray([tick, (now - last_us) / 1000.0]))
	last_us = now


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["wet", "dry"]:
		return _fail("Pass wet|dry and an output prefix after --")
	if not ResourceLoader.exists(SCENE):
		return _fail("Install the Jolt hill driving scene before running this replay.")
	if Engine.physics_ticks_per_second != 60 or ProjectSettings.get_setting("physics/3d/physics_engine") != "Jolt Physics":
		return _fail("Replay requires 60 Hz Jolt.")
	var trace := FileAccess.open(args[1] + ".csv", FileAccess.WRITE)
	frames = FileAccess.open(args[1] + "_frames.csv", FileAccess.WRITE)
	if not trace or not frames:
		return _fail("Cannot open telemetry output.")
	seed(2084)
	var hill = load(SCENE).instantiate()
	root.add_child(hill)
	current_scene = hill
	var car = hill.get_node("EV")
	var road: Node3D = hill.get_node("Street/RussianHillGrade")
	var rain: GPUParticles3D = hill.get_node("Street/CoastalRain")
	var chase: Camera3D = car.get_node("Chase")
	if not car.has_node("VehicleAudio") or not _add_crest(road):
		return _fail("Missing vehicle audio or wet grade collider.")
	var player := get_first_node_in_group("player")
	if player:
		# Let Phantom Camera attach its spring arm and finish first-frame setup.
		process_frame.connect(player.queue_free, CONNECT_ONE_SHOT)
	var audio = car.get_node("VehicleAudio")
	var rig = car.get_node("Rig")
	car.set_physics_process(false)
	car.transform = road.transform.translated_local(Vector3(1.8, 0, 69))
	car.freeze = false
	car.brake = true
	# Hold dusk exposure, fog and sun fixed rather than changing time of day.
	rain.visible = args[0] == "wet"
	rain.emitting = rain.visible
	car.wetness = float(rain.visible)
	var asphalt: ShaderMaterial = road.get_node("Asphalt").material_override
	if asphalt.get_shader_parameter("wetness") != car.wetness:
		return _fail("Surface and tires disagree about wetness.")
	print("Downhill: ", args[0], " ", RenderingServer.get_video_adapter_name(), " ",
		root.size, " exposure=", hill.get_node("Street/WorldEnvironment").environment.tonemap_exposure)
	trace.store_line("tick,frame,phase,throttle,steer,brake,x_m,y_m,z_m,speed_mps,slip_mps,yaw_rad,cam_yaw_rad,cam_pitch_rad,fl_N,fr_N,rl_N,rr_N,max_gap_m,water,spray_gain,emitters")
	frames.store_line("tick,wall_ms")
	process_frame.connect(_frame)
	await physics_frame
	chase.follow()
	for i in 60:
		await physics_frame
	for command in END:
		car.throttle = 0.8 if command < 150 else 0.0
		car.steer = 0.0
		car.brake = command >= BRAKE
		var phase := "launch"
		if command >= BRAKE:
			phase = "brake"
		elif command >= RELEASE:
			phase = "recover"
		elif command >= CORRECT:
			phase = "correct"
			car.steer = 0.7
		elif command >= TURN:
			phase = "turn"
			car.steer = -0.7
		elif command >= 80:
			phase = "crest"
		# Jolt reads these inputs in _integrate_forces before the next physics_frame.
		await physics_frame
		tick = command
		var p: Vector3 = car.position
		var emitters := 0
		for mist in rig.spray:
			emitters += int(mist.emitting)
		var gain := 0.0
		for voice in audio.spray:
			gain = maxf(gain, voice.volume_linear)
		trace.store_csv_line(PackedStringArray([tick, Engine.get_process_frames(), phase,
			car.throttle, car.steer, int(car.brake), p.x, p.y, p.z, car.linear_velocity.length(),
			car.slip, car.rotation.y, chase.rotation.y, chase.rotation.x,
			car.loads[0], car.loads[1], car.loads[2], car.loads[3],
			Array(car.clearance).max(), Array(car.water).max(), gain, emitters]))
	await physics_frame
	process_frame.disconnect(_frame)
	frames.close()
	trace.close()
	if DisplayServer.get_name() == "headless":
		# The fixed simulation can finish ahead of the audio thread.
		hill.free()
		OS.delay_msec(120)
		await process_frame
	quit()
