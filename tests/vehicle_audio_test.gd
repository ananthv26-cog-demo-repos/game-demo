extends RefCounted

const VehicleAudio := preload("res://scripts/audio/vehicle_audio.gd")


class Telemetry extends RigidBody3D:
	var wheel_contacts := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]
	var loads := PackedFloat32Array([4000, 4000, 4000, 4000])
	var water := PackedFloat32Array([0, 0, 0, 0])
	var throttle := 0.0
	var lateral_slip := PackedFloat32Array([0, 0, 0, 0])
	var wetness := 0.0
	var handbrake := false
	var brake := false
	var boost := false


static func run(tree: SceneTree, check: Callable) -> void:
	print("Test: spatial EV motor, grip loss, recovery and loaded wheel spray")
	var car := Telemetry.new()
	car.gravity_scale = 0.0
	car.mass = 1600
	var mix := VehicleAudio.new()
	car.add_child(mix)
	car.add_child(Camera3D.new())
	tree.root.add_child(car)
	await tree.physics_frame
	for voice: AudioStreamPlayer3D in mix.get_children():
		check.call(not voice.playing, "stationary " + voice.name)
		var clip := voice.stream as AudioStreamWAV
		check.call(clip != null and not clip.stereo and clip.get_length() > 0, "mono " + voice.name)
		check.call((clip.loop_mode == AudioStreamWAV.LOOP_FORWARD) == (voice != mix.splash),
			"loop mode " + voice.name)
	car.linear_velocity = Vector3.FORWARD * 8
	await tree.create_timer(0.1).timeout
	var slow_pitch := mix.rotor.pitch_scale
	var coast := mix.rotor.volume_linear
	car.linear_velocity = Vector3.FORWARD * 18
	car.throttle = 1.0
	await tree.create_timer(0.1).timeout
	check.call(mix.rotor.playing and mix.rotor.pitch_scale > slow_pitch, "motor tracks speed")
	check.call(mix.rotor.volume_linear > coast * 2, "drive louder than coasting")
	check.call(mix.rolling.playing and not mix.scrub.playing, "rolling without slip")
	check.call(not mix.spray[0].playing and not mix.splash.playing, "dry road")
	car.wetness = 1
	car.water = PackedFloat32Array([1, 1, 0.2, 0])
	car.loads[0] = 0
	car.lateral_slip[1] = -0.95
	await tree.create_timer(0.1).timeout
	check.call(mix.spray[1].volume_linear > mix.spray[2].volume_linear * 3, "spray follows depth")
	check.call(not mix.spray[0].playing and not mix.spray[3].playing, "unloaded or dry tire")
	check.call(mix.splash.playing and mix.splash.position == car.wheel_contacts[1], "loaded wheel hits pool")
	check.call(mix.scrub.playing and not mix.slide.playing, "scrub warns before squeal")
	check.call(mix.scrub.position.x > 0.5 and mix.scrub.position.z < -0.5, "front right grip loss")
	car.lateral_slip[1] = 2.5
	await tree.create_timer(0.1).timeout
	check.call(mix.slide.playing and mix.slide.volume_linear > 0.15, "breakaway")
	car.lateral_slip[1] = 0
	await tree.create_timer(0.25).timeout
	check.call(mix.slide.volume_linear < 0.02 and mix.scrub.volume_linear < 0.02, "grip restored")
	car.handbrake = true
	await tree.create_timer(0.1).timeout
	check.call(mix.slide.volume_linear > 0.15 and mix.slide.position.z > 0.5, "locked rear axle")
	car.loads.fill(0)
	await tree.create_timer(0.5).timeout
	check.call(not mix.rolling.playing and not mix.slide.playing, "no airborne tire noise")
	check.call(not mix.spray[1].playing and not mix.splash.playing, "no airborne spray or repeat splash")
	car.free()
	await tree.create_timer(0.12).timeout
