extends Node3D

# Extra shoulder opening (radians) to clear each outfit's hip silhouette.
const HAND_CLEARANCE := {
	"resident_dez": 0.02, "resident_jo": 0.15, "resident_june": 0.14,
	"resident_kit": 0.05, "resident_lee": 0.04, "resident_mina": 0.0,
	"resident_ren": -0.03, "resident_sal": 0.18, "resident_vera": 0.05,
}
const BLEND_TIME := 0.16
const Stride := preload("res://scripts/npc/resident_stride.gd")

var height: float
var floor_normal := Vector3.UP
var turn_angle := 0.0
var passing_glance := 0.0
var _pivot := 0.0
var _lift := 0.0
var _left_lead := false
var _stride: Stride
var _rig: Skeleton3D
var _player: AnimationPlayer
var _model: Node3D
var back_depth: float
var _from: Array[Transform3D] = []
var _blend := 0.0
var _phase := 0.0
var _strike := 0.0
var _melee := preload("res://scripts/animation/melee_pose.gd").new()
var _talk := 0.0
var holding_leash := false
var _outfit: String
var _footfalls := preload("res://scripts/audio/footfalls.gd").new()
var contacts := preload("res://scripts/animation/shoe_contacts.gd").new()
var _bind := {}


func dress(scene: PackedScene) -> void:
	_model = scene.instantiate() as Node3D
	add_child(_model)
	_model.rotation.y = PI
	_rig = _model.get_node("Armature/Skeleton3D")
	var mesh: MeshInstance3D = _rig.get_node("Mesh_0")
	var fabric := mesh.get_active_material(0) as StandardMaterial3D
	fabric.metallic_specular = 0.24
	height = mesh.get_aabb().size.y
	back_depth = -mesh.get_aabb().position.z
	_outfit = scene.resource_path.get_file().get_basename()
	_phase = height * 19.0
	_player = _model.get_node("AnimationPlayer")
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in [&"Walking", &"Running"]:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR


func _ready() -> void:
	add_child(contacts)
	contacts.add_to_group(&"resident_shoes")
	animate(0, 0, false, false)
	_stride = Stride.new(_rig, get_parent().name.hash())
	_left_lead = get_parent().name.hash() % 2 == 0


func left_grip() -> Transform3D:
	var hand := _rig.get_bone_global_pose(_rig.find_bone("mixamorig_LeftHand"))
	return _rig.global_transform * hand.translated_local(Vector3(0, 0.04, 0))


func punch() -> void:
	_strike = 0.36


func cancel_punch() -> void:
	_strike = 0.0


func limp(weight: float) -> void:
	_model.rotation.z = 0.095 * weight
	_model.position.y = -0.055 * absf(weight)


func relax() -> void:
	cancel_punch()
	limp(0)
	var fall := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	_melee.reset()
	_turn("Spine", Vector3.ZERO, fall)
	_turn("Head", Vector3(0.0, 0.45, 0.0), fall)
	fall.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	# Release the running clip's hip translation and twist before landing.
	var hips := _rig.find_bone("mixamorig_Hips")
	var settle := func(p: Vector3): _rig.set_bone_pose_position(hips, p)
	fall.tween_method(settle, _rig.get_bone_pose_position(hips), _rig.get_bone_rest(hips).origin, 0.36)
	for joint in ["Hips", "Spine1", "Spine2", "Neck"]:
		_turn(joint, Vector3.ZERO, fall)
	for sign_x in [-1.0, 1.0]:
		var side := "Right" if sign_x < 0 else "Left"
		var drop := 0.72 if sign_x < 0 else 1.12
		var bend := 0.58 if sign_x < 0 else 0.15
		_turn(side + "Shoulder", Vector3.ZERO, fall)
		_turn(side + "Foot", Vector3(-0.18, sign_x * 0.4, 0), fall)
		_turn(side + "Arm", Vector3(0, 0, -drop * sign_x), fall)
		_turn(side + "ForeArm", Vector3(0, -sign_x * 0.14, -sign_x * 0.64), fall)
		_turn(side + "Hand", Vector3.ZERO, fall)
		_turn(side + "UpLeg", Vector3(-bend * 0.52, sign_x * 0.22, sign_x * (0.06 + bend * 0.28)), fall)
		_turn(side + "Leg", Vector3(bend, 0, 0), fall)


func animate(delta: float, speed: float, talking: bool, guarding: bool) -> void:
	_phase += delta * 1.8
	_strike = maxf(0, _strike - delta)
	_talk = move_toward(_talk, float(talking), delta / BLEND_TIME)
	var gait := &""
	if speed > 0.15 and not (talking or guarding) and _strike == 0:
		gait = &"Running" if speed > 2.4 else &"Walking"
	if gait != _player.current_animation:
		_from.clear()
		for bone in _rig.get_bone_count():
			_from.append(_rig.get_bone_pose(bone))
		_blend = BLEND_TIME
		if gait == &"":
			_player.stop()
		else:
			_lift = 0.0
			_player.play(gait)
			if gait == &"Walking":
				if _left_lead:
					_player.seek(_player.current_animation_length * 0.5)
				_left_lead = not _left_lead
	var previous := _player.current_animation_position if gait != &"" else 0.0
	if _blend > 0:
		_rig.reset_bone_poses()
	if gait == &"":
		_stance()
		if turn_angle > 0.001 or _lift > 0:
			_pivot_step(delta)
	elif gait == &"Walking":
		_stride.advance(_player, delta, speed, floor_normal, passing_glance)
	else:
		_player.advance(delta * speed / (height * 2.6))
	turn_angle = 0.0
	if _blend > 0:
		_blend = maxf(0.0, _blend - delta)
		var weight := smoothstep(0, BLEND_TIME, _blend)
		for bone in _from.size():
			var target := _rig.get_bone_pose(bone)
			_rig.set_bone_pose(bone, target.interpolate_with(_from[bone], weight))
	if holding_leash and not guarding and _strike == 0:
		_turn("LeftArm", Vector3(-0.18 + 0.09 * sin(_phase * 3.0), 0, -0.90))
		_turn("LeftForeArm", Vector3(0, -0.84, 0))
	_melee.apply(_rig, delta, _strike, guarding)
	update_contacts(gait == &"" and _blend == 0.0 and _lift == 0.0)
	if gait != &"" and contacts.visible:
		var length := _player.current_animation_length
		_footfalls.advance(get_parent(), contacts, delta, speed, previous / length,
			_player.current_animation_position / length, 0.25 if gait == &"Walking" else 0.31)


func update_contacts(standing := false) -> void:
	contacts.follow(get_parent(), _rig, standing)


func _stance() -> void:
	_turn("Spine", Vector3(0.018 * sin(_phase), 0, 0.025 * cos(_phase * 0.5)))
	_turn("Head", Vector3(0.1 * sin(_phase * 2) * _talk, 0.16 * cos(_phase), 0))
	for sign_x in [-1.0, 1.0]:
		var side := "Right" if sign_x < 0 else "Left"
		var gesture: float = (0.55 + 0.5 * sin(_phase * 2.0) * sign_x) * _talk
		var bend := 0.32 + gesture
		var swing: float = 0.14 + 0.07 * sin(_phase) * sign_x
		var drop := 1.16
		var wrist := Vector3.ZERO
		if _outfit in HAND_CLEARANCE and not (holding_leash and side == "Left"):
			drop -= HAND_CLEARANCE[_outfit] + 0.04 * _talk
			wrist = Vector3(0.32 - 0.55 * gesture, 0.12 * sign_x, -0.05 * sign_x)
		_turn(side + "Arm", Vector3(swing, 0, -drop * sign_x))
		_turn(side + "ForeArm", Vector3(0, -sign_x * bend, -0.19 * sign_x))
		_turn(side + "Hand", wrist)


func _pivot_step(delta: float) -> void:
	_pivot += turn_angle * 2.4
	_lift = move_toward(_lift, float(turn_angle > 0.001), delta * 10.0)
	for sign_x in [-1.0, 1.0]:
		var side := "Right" if sign_x < 0 else "Left"
		var step := maxf(0, sign_x * sin(_pivot)) * _lift
		_turn(side + "UpLeg", Vector3.RIGHT * -0.22 * step)
		_turn(side + "Leg", Vector3.RIGHT * 0.44 * step)
		_turn(side + "Foot", Vector3.RIGHT * -0.22 * step)


func _turn(joint: String, angles: Vector3, transition: Tween = null) -> void:
	if not _bind.has(joint):
		var bone := _rig.find_bone("mixamorig_" + joint)
		var rest := _rig.get_bone_rest(bone).basis.get_rotation_quaternion()
		var bind := _rig.get_bone_global_rest(bone).basis.get_rotation_quaternion()
		_bind[joint] = [bone, rest * bind.inverse(), bind]
	var frame: Array = _bind[joint]
	var id: int = frame[0]
	var pose: Quaternion = (frame[1] * Quaternion.from_euler(angles) * frame[2]).normalized()
	if transition:
		var apply := func(q: Quaternion): _rig.set_bone_pose_rotation(id, q)
		transition.tween_method(apply, _rig.get_bone_pose_rotation(id), pose, 0.39)
	else:
		_rig.set_bone_pose_rotation(id, pose)
