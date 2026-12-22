extends RefCounted
## The clip drives the timing; the shoe projection supplies the world-space emitter.

const Cue := preload("res://scripts/audio/spatial_cue.gd")
const Contacts := preload("res://scripts/animation/shoe_contacts.gd")
const Presets := preload("res://scripts/core/environment_presets.gd")
const STEPS := {
	&"paving": [preload("res://assets/audio/foley/paving0.wav"), preload("res://assets/audio/foley/paving1.wav"),
		preload("res://assets/audio/foley/paving2.wav"), preload("res://assets/audio/foley/paving3.wav")],
	&"sole": [preload("res://assets/audio/foley/sole0.wav"), preload("res://assets/audio/foley/sole1.wav"),
		preload("res://assets/audio/foley/sole2.wav"), preload("res://assets/audio/foley/sole3.wav")],
	&"grass": [preload("res://assets/audio/foley/grass0.wav"), preload("res://assets/audio/foley/grass1.wav"),
		preload("res://assets/audio/foley/grass2.wav")],
	&"wood": [preload("res://assets/audio/foley/wood0.wav"), preload("res://assets/audio/foley/wood1.wav"),
		preload("res://assets/audio/foley/wood2.wav")],
	&"metal": [preload("res://assets/audio/foley/metal0.wav"), preload("res://assets/audio/foley/metal1.wav"),
		preload("res://assets/audio/foley/metal2.wav")],
	&"wade": [preload("res://assets/audio/foley/wade0.wav"), preload("res://assets/audio/foley/wade1.wav"),
		preload("res://assets/audio/foley/wade2.wav")],
	&"stroke": [preload("res://assets/audio/foley/stroke0.wav"), preload("res://assets/audio/foley/stroke1.wav")],
	&"plunge": [preload("res://assets/audio/foley/plunge.wav")],
}

var _voices: Array[AudioStreamPlayer3D] = []
var _rng := RandomNumberGenerator.new()
var _shoe_pitch := _rng.randf_range(0.91, 1.13)
var _last := -1
var _cooldown := 0.0


func _sound(body: CharacterBody3D, point: Vector3, kind: StringName, db: float, pitch: float) -> void:
	var camera := body.get_viewport().get_camera_3d()
	var local := body.is_in_group(&"player")
	var reach := 25.0 if local else 8.0
	if not camera or camera.global_position.distance_squared_to(point) >= reach * reach:
		return
	if _voices.size() < 2:
		var voice := AudioStreamPlayer3D.new()
		voice.top_level = true
		voice.max_distance = reach
		voice.unit_size = 6.0 if local else 1.75
		voice.panning_strength = 1.25
		body.add_child(voice)
		_voices.push_front(voice)
	# Let the previous toe-off decay in place even as the actor runs past.
	var source: AudioStreamPlayer3D = _voices.pop_front()
	_voices.append(source)
	var bank: Array = STEPS[&"sole" if not local and kind == &"paving" else kind]
	_last = (_last + _rng.randi_range(1, bank.size() - 1)) % bank.size() if bank.size() > 1 else 0
	source.stream = bank[_last]
	source.global_position = point
	var level := db + _rng.randf_range(-1.1, 1.1) - (0.0 if local else 14.5)
	if not local:
		pitch *= _shoe_pitch
	Cue.play(source, level, pitch * _rng.randf_range(0.94, 1.06))


func _floor(body: CharacterBody3D, point: Vector3) -> Node:
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i)
		if hit.get_normal().y >= 0.6:
			return hit.get_collider()
	# Downhill floor snaps can ground an actor without a slide collision.
	if body.is_on_floor():
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.25,
			point + Vector3.DOWN * 0.45, 1)
		return body.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")
	return null


func _surface(body: CharacterBody3D, point: Vector3, depth := -INF) -> StringName:
	if depth > 0.05:
		return &"wade"
	var ground := _floor(body, point)
	if not ground:
		return &"paving"
	if ground.is_in_group(&"boat_dock"):
		return &"metal"
	if ground.is_in_group(&"oak_floor"):
		return &"wood"
	if ground.has_method("is_turf") and ground.is_turf(point):
		return &"grass"
	if ground.has_method("water_depth") and ground.water_depth(point) * Presets.road_wetness(body.get_world_3d().environment) > 0.6:
		return &"wade"
	return &"paving"


func jump(body: CharacterBody3D, depth: float) -> void:
	_sound(body, body.global_position, _surface(body, body.global_position, depth), -11, 1.22)


func plunge(body: CharacterBody3D, height: float) -> void:
	var at := body.global_position
	at.y = height
	_sound(body, at, &"plunge", -1, 1.0)
	_cooldown = 0.38


func advance(body: CharacterBody3D, contacts: Contacts, delta: float, speed: float,
		previous: float, phase: float, strike: float, quiet := false, depth := -INF,
		swimming := false, fall := 0.0) -> void:
	_cooldown -= delta
	if not body.is_visible_in_tree() or not (swimming or body.is_on_floor()):
		return
	if fall > 4.0 and not swimming:
		var surface := _surface(body, body.global_position, depth)
		_sound(body, body.global_position, surface, lerpf(-5, 0, smoothstep(4, 12, fall)), 0.76)
		_cooldown = 0.14
		return
	if speed < 0.25 or _cooldown > 0:
		return
	# Both phases in turns. Compare against the same threshold across gait changes.
	var left := wrapf(phase - strike, 0.0, 1.0) < 0.5
	if left == (wrapf(previous - strike, 0.0, 1.0) < 0.5):
		return
	_cooldown = 0.12
	if swimming:
		var arm := body.to_global(Vector3(-0.36 if left else 0.36, depth, -0.25))
		_sound(body, arm, &"stroke", -6.5, 0.9 + speed * 0.05)
		return
	var point: Vector3 = contacts.plant(left, body.global_position)
	var kind := _surface(body, point, depth)
	var run := smoothstep(1.8, 6.0, speed)
	_sound(body, point, kind, -16.0 if quiet else -8.0 + run * 3.0, 1.0 + run * 0.08)
