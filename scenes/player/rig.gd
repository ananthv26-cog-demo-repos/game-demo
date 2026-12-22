extends Node3D

const SteeringGrip := preload("res://scripts/animation/steering_grip.gd")
const DIRECTORY := "res://assets/models/characters/"
const WalkCycle := preload("res://scenes/player/walk_cycle.gd")

@export var holstered_sidearm: PackedScene

var punch_time := 0.0
var grip_suit := false
var outfit_id := "casual"
var steering_grip: SteeringGrip
var skeleton: Skeleton3D
var _model: Node3D
var _body: MeshInstance3D
var _relax: int
var cycle: float:
	get: return _phase / TAU
var _phase := 0.0
var _walk := 0.0
var _support := 1.0
var _stepping := false
var _cycle: WalkCycle
var _breath := 0.0
var _swim := 0.0
var _duck := 0.0
var _bind := {}
var _contact := AudioStreamPlayer3D.new()


func _ready() -> void:
	set_outfit(outfit_id)
	_contact.unit_size = 2
	_contact.max_distance = 12
	_contact.volume_db = -9
	add_child(_contact)


func set_outfit(id: String) -> bool:
	var outfits := [{"id": "casual", "file": "protagonist_casual.glb"}]
	var manifest := DIRECTORY + "outfits.json"
	if FileAccess.file_exists(manifest):
		outfits = JSON.parse_string(FileAccess.get_file_as_string(manifest)).outfits
	for outfit in outfits:
		if outfit.id != id:
			continue
		if not ResourceLoader.exists(DIRECTORY + outfit.file):
			return false
		var next := (load(DIRECTORY + outfit.file) as PackedScene).instantiate() as Node3D
		if _model:
			_model.free()
		_model = next
		outfit_id = id
		grip_suit = "climb" in outfit.get("tags", [])
		add_child(next)
		move_child(next, 0)
		skeleton = next.find_children("*", "Skeleton3D")[0]
		_body = skeleton.find_children("*", "MeshInstance3D")[0]
		if holstered_sidearm:
			_attach_holster()
		var fabric := _body.get_active_material(0) as StandardMaterial3D
		fabric.metallic_specular = 0.35 if grip_suit else 0.24
		_relax = _body.find_blend_shape_by_name("Relax")
		_cycle = WalkCycle.new(skeleton)
		_stepping = false
		_bind.clear()
		for i in skeleton.get_bone_count():
			var key := skeleton.get_bone_name(i).trim_prefix("mixamorig_")
			var basis := skeleton.get_bone_global_rest(i).basis.get_rotation_quaternion()
			var rest := skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
			_bind[key] = [i, rest * basis.inverse(), basis]
		animate(0, 0, false, false, true)
		return true
	return false


func _attach_holster() -> void:
	var belt := BoneAttachment3D.new()
	belt.name = "Belt"
	skeleton.add_child(belt)
	belt.bone_name = &"mixamorig_Hips"
	var holster := holstered_sidearm.instantiate() as Node3D
	# The imported skeleton faces +Z; cant the grip around the right hip.
	holster.position = Vector3(-0.065, 0.005, -0.157 if grip_suit else -0.174)
	holster.rotation.y = PI + 0.35
	belt.add_child(holster)


# Convert model-space joint turns into each outfit's own local bind frame.
func _turn(key: String, angles: Vector3) -> void:
	var bone: Array = _bind[key]
	var turn := Quaternion.from_euler(angles * PI / 180)
	skeleton.set_bone_pose_rotation(bone[0], (bone[1] * turn * bone[2]).normalized())


func sit_at_wheel(hips: Vector3, steering_angle := 0.0) -> void:
	_hands(0)
	skeleton.reset_bone_poses()
	for side: int in [1, -1]:
		var prefix := "Left" if side == 1 else "Right"
		_turn(prefix + "UpLeg", Vector3(-86, 0, -side * 4))
		_turn(prefix + "Leg", Vector3(29, 0, 0))
		_turn(prefix + "Foot", Vector3(-10, 0, 0))
	var pelvis := skeleton.get_bone_global_pose(_bind["Hips"][0]).origin
	position = hips - basis * to_local(skeleton.to_global(pelvis))
	steering_grip = SteeringGrip.new(skeleton, get_parent(), grip_suit)
	steering_grip.steer(steering_angle)


func _hands(amount: float) -> void:
	# The temporary fist mesh has no relaxed-hand shape.
	if _relax >= 0 and _relax < _body.get_blend_shape_count():
		_body.set_blend_shape_value(_relax, amount)


func animate(delta: float, speed: float, swimming: bool, crouch: bool, grounded: bool) -> void:
	if not skeleton:
		return
	_swim = move_toward(_swim, float(swimming), 4 * delta)
	_duck = move_toward(_duck, float(crouch), 7 * delta)
	punch_time = maxf(0, punch_time - delta)
	_breath = wrapf(_breath + delta * 1.7, 0, TAU)
	var on_foot := grounded and not (swimming or crouch)
	var weight := smoothstep(0.0, 0.9, speed) * (1.0 - smoothstep(1.9, 4.5, speed))
	var stopping := on_foot and speed < 0.9
	if stopping and _stepping:
		_support = _cycle.finish_step(skeleton)
	_stepping = on_foot and not stopping
	_walk = move_toward(_walk, weight if on_foot else 0.0, delta * (4 if stopping else 8))
	var walk := smoothstep(0, 1, _walk)
	if on_foot:
		var stride := lerpf(WalkCycle.STRIDE, 3.65, smoothstep(1.9, 7.5, speed))
		_phase += delta * speed * TAU / stride
	else:
		_phase += delta * ((3.0 + speed) if swimming else (4.0 + speed * 1.7))
	_phase = wrapf(_phase, 0, TAU)
	skeleton.reset_bone_poses()
	var gait := clampf(speed / 5.5, 0, 1)
	var run := smoothstep(2.0, 5.5, speed) * float(on_foot)
	var stroke := _swim * clampf(speed / 1.8, 0, 1)
	var bob := sin(_phase * 2) * gait * 0.043
	var run_height := -0.014 if grip_suit else 0.008
	bob = lerpf(bob, run_height - 0.043 * cos(_phase * 2 + 0.45), run)
	_model.position.y = bob - 0.51 * _duck + stroke * 0.18
	var punch := sin(PI * punch_time / 0.35)
	var upright := float(on_foot) * (1.0 - maxf(_duck, _swim))
	var idle := upright * (1.0 - smoothstep(0.9, 3.8, speed))
	var lean := _support * idle * (1.0 - punch)
	var breath := sin(_breath)
	_hands(upright * (1.0 - punch) * (1.0 - 0.72 * run) * (1.0 - 0.22 * walk))
	_turn("Hips", Vector3(60 * stroke, sin(_phase) * 6 * gait + 6 * lean, 3 * lean))
	_turn("Spine", Vector3(10 * gait + 24 * _duck + breath * 0.8 + 2 * idle,
		-sin(_phase) * 12 * gait - 10 * lean, -(5.5 + breath * 0.5) * lean))
	_turn("Head", Vector3(-48 * stroke - 12 * _duck - 2 * idle, 4 * lean, 2 * lean))
	for side: int in [1, -1]:
		var prefix := "Left" if side == 1 else "Right"
		var swing := side * sin(_phase) * gait
		var bend := maxf(0, side * cos(_phase)) * gait
		var reach := punch if side == -1 else 0.0
		var airborne := float(not grounded and not swimming)
		var thigh := -40 * swing - 60 * _duck - (25 + side * 23) * airborne
		var knee := 50 * bend + 114 * _duck + 36 * airborne
		var ankle := -50 * _duck - 8 * swing
		# Recover the heel under a bent knee rather than scissoring straight legs.
		var recovery := maxf(0, side * cos(_phase - 0.15))
		thigh = lerpf(thigh - 18 * bend, -14 - 40 * swing - 28 * recovery, run)
		knee = lerpf(knee, 20 + 75 * recovery + 12 * absf(swing), run)
		ankle = lerpf(ankle, -12 - 20 * recovery, run)
		var adduction := lerpf(4, 10 if grip_suit else 9, run)
		_turn(prefix + "UpLeg", Vector3(lerpf(thigh, swing * 15, stroke), 0, -side * adduction))
		_turn(prefix + "Leg", Vector3(knee, 0, 0))
		_turn(prefix + "Foot", Vector3(ankle, 0, 0))
		var relax := idle * (1.0 - walk) * (1.0 - reach)
		var loaded := side * _support
		var arm := lerpf(6 + side * 3 + 24 * gait + 42 * swing - 7 * walk, -90, reach)
		var drive := run * (1 - reach)
		arm += drive * (-10 + 9 * swing)
		arm = lerpf(arm, 8 - 3 * loaded + 1.5 * breath, relax)
		arm = lerpf(arm, -90 + side * sin(_phase) * 80, stroke)
		var spread := (69 if grip_suit else 62) - 27 * airborne - 32 * _swim - 20 * stroke * side * cos(_phase)
		spread += (1.5 - loaded) * relax
		var drop := Quaternion(Vector3.BACK, deg_to_rad(-side * spread))
		var turn := Quaternion(Vector3.RIGHT, deg_to_rad(arm)) * drop
		_turn(prefix + "Arm", turn.get_euler() * 180 / PI)
		var bend_arm := -(15 + 62 * gait - 9 * swing) * (1 - reach)
		bend_arm = lerpf(bend_arm, -26 - 6 * loaded, relax)
		bend_arm -= 18 * drive
		# Bend about the elbow after lowering the arm from its bind pose.
		var elbow := Quaternion(drop.inverse() * Vector3.RIGHT, deg_to_rad(bend_arm))
		var tuck := 20 + drive * (9 - 7 * swing)
		if grip_suit:
			tuck -= 7 * relax
		elbow *= Quaternion(Vector3.BACK, deg_to_rad(-side * tuck))
		_turn(prefix + "ForeArm", elbow.get_euler() * 180 / PI)
		var roll := (24 + 3 * loaded) * relax + 11 * walk * (1 - reach) + 12 * drive
		_turn(prefix + "Hand", Vector3(roll, side * (9 * relax + 8 * drive), -side * (10 - 13 * relax)))
	_cycle.blend(skeleton, _phase, walk, punch, lean * (1.0 - walk), breath)
	_model.position.y *= 1.0 - walk


func climb(travel: Vector3, mantle: float) -> void:
	_stepping = false
	_walk = 0
	_hands(0)
	skeleton.reset_bone_poses()
	var stride := travel.length() * (-1 if travel.y < 0 else 1)
	var previous := cos(_phase)
	_phase += stride * PI / 0.72 * (1 - mantle)
	if signf(previous) != signf(cos(_phase)) and AudioServer.get_driver_name() != "Dummy":
		if not _contact.stream:
			_contact.stream = _grip_sound()
		var side := signf(sin(_phase))
		_contact.position = Vector3(-side * 0.25, 1.55, -0.38)
		_contact.pitch_scale = 1 + side * 0.055
		_contact.play()
	# Press down on the lip and bring one knee through, then stand from a crouch.
	_duck = mantle
	_model.position.y = lerpf(-0.08 + 0.025 * cos(_phase * 2), -0.51, mantle)
	var twist := sin(_phase) * (1 - mantle)
	_turn("Hips", Vector3(0, 4 * twist, 0))
	_turn("Spine", Vector3(13 + 34 * mantle, -6 * twist, 0))
	_turn("Head", Vector3(-32 - 15 * mantle, 0, 0))
	for side: int in [1, -1]:
		var prefix := "Left" if side == 1 else "Right"
		var reach := side * sin(_phase)
		_turn(prefix + "UpLeg", Vector3(lerpf(-40 + 20 * reach, -69 - 21 * side, mantle), 0, -side * 8))
		_turn(prefix + "Leg", Vector3(lerpf(37 - 33 * reach, 117, mantle), 0, 0))
		_turn(prefix + "Foot", Vector3(lerpf(12 + 10 * reach, -46, mantle), 0, 0))
		var pitch := lerpf(-78 - 33 * reach, -49, mantle)
		var bend := lerpf(-73 + 23 * reach + 13 * reach * reach, -22, mantle)
		var spread := Quaternion(Vector3.BACK, deg_to_rad(-side * 76))
		var arm := Quaternion(Vector3.RIGHT, deg_to_rad(pitch)) * spread
		_turn(prefix + "Arm", arm.get_euler() * 180 / PI)
		var hinge := spread.inverse() * Vector3.RIGHT
		_turn(prefix + "ForeArm", Quaternion(hinge, deg_to_rad(bend)).get_euler() * 180 / PI)
		var wrist := lerpf(-193, -137, mantle) - pitch - bend
		_turn(prefix + "Hand", Quaternion(hinge, deg_to_rad(wrist)).get_euler() * 180 / PI)


func latch() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		_contact.position = Vector3.UP * 2
		_contact.stream = _grip_sound()
		_contact.pitch_scale = 0.75
		_contact.play()


func hang(delta: float, speed: float) -> void:
	_stepping = false
	_hands(0)
	skeleton.reset_bone_poses()
	_phase += delta * 4.2
	_model.position.y = 0
	_turn("Hips", Vector3(0, 0, sin(_phase) * 3))
	_turn("Spine", Vector3(4, 0, -sin(_phase) * 3))
	_turn("Head", Vector3(12, 0, 0))
	for side in [1, -1]:
		var prefix := "Left" if side == 1 else "Right"
		_turn(prefix + "Arm", Vector3(-8, 0, side * 80))
		_turn(prefix + "ForeArm", Vector3(0, 0, side * 15))
		_turn(prefix + "Hand", Vector3(-50, 0, 0))
		_turn(prefix + "UpLeg", Vector3(-20 + speed * 2 + side * sin(_phase) * 12, 0, -side * 6))
		_turn(prefix + "Leg", Vector3(45 + side * 16, 0, 0))
		_turn(prefix + "Foot", Vector3(15, 0, 0))


# A rubber pad seating, then a short mechanical latch.
func _grip_sound() -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(2 * 3308)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2084
	for i in 3308:
		var t := float(i) / sound.mix_rate
		var sample := 0.6 * sin(TAU * (154 - 480 * t) * t) * exp(-36 * t)
		if t > 0.024:
			var click := t - 0.024
			sample += (0.22 * sin(TAU * 970 * click) + rng.randf_range(-0.3, 0.3)) * exp(-105 * click)
		samples.encode_s16(i * 2, roundi(sample * 32767))
	sound.data = samples
	return sound
