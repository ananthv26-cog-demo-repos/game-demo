extends SceneTree

# Run in real time with --headless --script res://tools/capture_vehicle_audio.gd -- wet out.wav
const CAR := "res://scenes/vehicles/hover_car.tscn"
const ROAD := "res://scenes/vehicles/wet_grade.gd"
const VehicleAudio := preload("res://scripts/audio/vehicle_audio.gd")


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["wet", "dry"]:
		push_error("Pass wet|dry and the output WAV path after --")
		quit(1)
		return
	if not ResourceLoader.exists(CAR) or not ResourceLoader.exists(ROAD):
		push_error("Capture requires the Jolt driving scene and road surface.")
		quit(1)
		return
	var road: StaticBody3D = load(ROAD).new()
	var collider := CollisionShape3D.new()
	var track := BoxShape3D.new()
	track.size = Vector3(140, 0.4, 220)
	collider.shape = track
	road.add_child(collider)
	road.position.y = -0.2
	root.add_child(road)
	var car = load(CAR).instantiate()
	root.add_child(car)
	car.get_node("Chase").follow()
	car.freeze = false
	car.wetness = float(args[0] == "wet")
	var mix := car.get_node_or_null("VehicleAudio") as VehicleAudio
	if not mix:
		push_error("VehicleAudio is not installed on this car.")
		quit(1)
		return
	var recorder := AudioEffectRecord.new()
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, recorder)
	recorder.set_recording_active(true)
	print("seconds,speed_mps,slip_mps,scrub,squeal,front_left_depth,front_left_spray")
	for frame in 540:
		car.throttle = 1.0 if frame >= 24 and frame < 205 else 0.0
		# Hold the bend for 0.7 seconds, then countersteer and brake.
		if frame == 216:
			car.steer = 1.0
		elif frame == 258:
			car.steer = -1.0
		elif frame == 278:
			car.steer = 0.0
		car.brake = frame >= 324
		await physics_frame
		if frame % 6 == 0:
			print("%.1f,%.2f,%.2f,%.3f,%.3f,%.2f,%.3f" % [frame / 60.0, car.linear_velocity.length(),
				car.slip, mix.scrub.volume_linear, mix.slide.volume_linear, car.water[0], mix.spray[0].volume_linear])
	recorder.set_recording_active(false)
	var recording := recorder.get_recording()
	AudioServer.remove_bus_effect(0, slot)
	car.free()
	await create_timer(0.12).timeout
	quit(recording.save_to_wav(args[1]))
