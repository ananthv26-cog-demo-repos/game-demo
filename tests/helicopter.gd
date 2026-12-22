extends SceneTree

const SF := preload("res://scenes/world/sf_world.tscn")
const Flight := preload("res://scripts/core/traffic/helicopter.gd")
const HYDE := Vector2(-2194.49, -819.92)
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	var world := SF.instantiate()
	# Keep asynchronous district loading out of this single-frame route test.
	world.focus = Vector2(2500, -5200)
	var camera := Camera3D.new()
	camera.rotation.y = 0.164 - PI / 2.0
	root.add_child(camera)
	root.add_child(world)
	world.focus = HYDE
	var heli := world.get_node("Helicopter") as Flight
	if not heli:
		push_error("SF helicopter missing")
		quit(1)
		return
	heli.set_process(false)
	heli._rng.seed = 2084
	heli._process(2.0)
	_check(not heli.visible and not heli._sound.playing, "quiet at spawn")
	for i in 6:
		heli._process(1.0)
	_check(heli.visible and heli._sound.playing and heli._sound.stream.loop, "first flyover")
	_check(heli._sound.doppler_tracking != AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED, "Doppler")
	var first := heli._course
	heli._process(heli.HALF_RUN / heli._speed - heli._elapsed)
	var previous := heli.position
	var blade := heli._main.basis
	var tail := heli._tail.basis
	_check(heli._main.transparency == 0.0, "opaque at crossing")
	camera.position = Vector3(HYDE.x, world.ground_height(HYDE) + 2.0, HYDE.y)
	_check(camera.is_position_in_frustum(previous), "crosses the view from Hyde")
	camera.rotate_y(PI)
	world.focus = Vector2(-6548, -1294)
	heli._process(0.1)
	var step := heli.position - previous
	_check(step.length() > 3.8 and step.length() < 5.2, "no teleport when focus changes")
	_check(step.normalized().dot(-heli.basis.z) > 0.99, "nose follows flight path")
	_check(blade != heli._main.basis and tail != heli._tail.basis, "both rotors turn")
	heli._process(20.0)
	_check(not heli.visible and not heli._sound.playing, "aircraft and sound leave")
	heli._process(79.0)
	_check(not heli.visible, "no immediate relaunch")
	for i in 82:
		if not heli.visible:
			heli._process(1.0)
	_check(heli.visible and heli._course != first, "new heading after cooldown")
	_check(heli._center.distance_to(world.focus) < 220.0, "next flight uses new district")
	for focus in [HYDE, Flight.FERRY, Flight.COIT, Vector2(-7372, -2776), Vector2(-186, 522)]:
		world.focus = focus
		for i in 8:
			heli._start(Vector2.UP.rotated(i * PI / 4))
			for d in range(-640, 641, 8):
				heli._fly(d)
				var p := Vector2(heli.position.x, heli.position.z)
				var y := heli.position.y
				_check(y > world.ground_height(p) + 32, "hill clearance")
				if Flight.BRIDGE.has_point(p):
					_check(y > 240.0, "bridge clearance")
				if p.distance_to(Flight.COIT) < 30.0:
					_check(y > world.ground_height(Flight.COIT) + 68, "Coit clearance")
				if p.distance_to(Vector2(-186, 522)) < 90.0:
					_check(y > 350.0, "Salesforce clearance")
	world.free()
	print("Helicopter: scheduling, motion, spatial sound, 40 routes; %d failures" % failures)
	quit(int(failures > 0))
