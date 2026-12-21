extends Node3D

# Extra shoulder opening (radians) to clear each outfit's hip silhouette.
const HAND_CLEARANCE := {
	"resident_dez": 0.02, "resident_jo": 0.15, "resident_june": 0.14,
	"resident_kit": 0.05, "resident_lee": 0.04, "resident_mina": 0.0,
	"resident_ren": -0.03, "resident_sal": 0.18, "resident_vera": 0.05,
}
const BLEND_TIME := 0.16

var height: float
var _rig: Skeleton3D
var _player: AnimationPlayer
var _from: Array[Transform3D] = []
var _blend := 0.0
var _phase := 0.0
var _strike := 0.0
var _talk := 0.0
var _guard := 0.0
var holding_leash := false
var _outfit: String


func dress(scene: PackedScene) -> void:
	var model := scene.instantiate() as Node3D
	add_child(model)
	model.rotation.y = PI
	_rig = model.get_node("Armature/Skeleton3D")
	var mesh: MeshInstance3D = _rig.get_node("Mesh_0")
	height = mesh.get_aabb().size.y
	_outfit = scene.resource_path.get_file().get_basename()
	_phase = height * 19.0
	_player = model.get_node("AnimationPlayer")
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in [&"Walking", &"Running"]:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR


func _ready() -> void:
	animate(0, 0, false, false)


func left_grip() -> Transform3D:
	var hand := _rig.get_bone_global_pose(_rig.find_bone("mixamorig_LeftHand"))
	return _rig.global_transform * hand.translated_local(Vector3(0, 0.04, 0))


func punch() -> void:
	_strike = 0.36


func relax() -> void:
	_strike = 0.0
	var fall := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	_turn("Spine", Vector3.ZERO, fall)
	_turn("Head", Vector3(0.0, 0.45, 0.0), fall)
	for sign_x in [-1.0, 1.0]:
		var side := "Right" if sign_x < 0 else "Left"
		var drop := 0.87 if sign_x < 0 else 1.18
		_turn(side + "Arm", Vector3(0, 0, -drop * sign_x), fall)
		_turn(side + "ForeArm", Vector3(0, -sign_x * 0.06, 0), fall)
		_turn(side + "UpLeg", Vector3(0, 0, sign_x * 0.1), fall)
		_turn(side + "Leg", Vector3.ZERO, fall)


func animate(delta: float, speed: float, talking: bool, guarding: bool) -> void:
	_phase += delta * 1.8
	_strike = maxf(0, _strike - delta)
	_talk = move_toward(_talk, float(talking), delta / BLEND_TIME)
	_guard = move_toward(_guard, float(guarding), delta / BLEND_TIME)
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
			_player.play(gait)
	if _blend > 0:
		_rig.reset_bone_poses()
	if gait == &"":
		_stance()
	else:
		# In-place stride speed scales with the rig's height.
		var pace := height * (2.6 if gait == &"Running" else 0.8)
		_player.advance(delta * speed / pace)
	if _blend > 0:
		_blend = maxf(0.0, _blend - delta)
		for bone in _from.size():
			var target := _rig.get_bone_pose(bone)
			_rig.set_bone_pose(bone, target.interpolate_with(_from[bone], _blend / BLEND_TIME))
	if holding_leash and not guarding and _strike == 0:
		_turn("LeftArm", Vector3(-0.18 + 0.09 * sin(_phase * 3.0), 0, -0.90))
		_turn("LeftForeArm", Vector3(0, -0.84, 0))


func _stance() -> void:
	var reach := sin(_strike * PI / 0.36)
	_turn("Spine", Vector3(0.018 * sin(_phase), 0.32 * reach, 0.025 * cos(_phase * 0.5)))
	_turn("Head", Vector3(0.1 * sin(_phase * 2) * _talk, 0.16 * cos(_phase), 0))
	for sign_x in [-1.0, 1.0]:
		var side := "Right" if sign_x < 0 else "Left"
		var jab := reach if sign_x < 0 else 0.0
		var gesture: float = (0.55 + 0.5 * sin(_phase * 2.0) * sign_x) * _talk
		var bend := lerpf(0.32 + gesture, 1.48, _guard)
		var swing := lerpf(0.14 + 0.07 * sin(_phase) * sign_x, -0.55, _guard)
		var drop := 1.16
		if _outfit in HAND_CLEARANCE and not (holding_leash and side == "Left"):
			var loose := (1.0 - _guard) * (1.0 - jab)
			drop -= (HAND_CLEARANCE[_outfit] + 0.04 * _talk) * loose
			var roll := 0.32 - 0.55 * gesture
			_turn(side + "Hand", Vector3(roll, 0.12 * sign_x, -0.05 * sign_x) * loose)
		_turn(side + "Arm", Vector3(lerpf(swing, -1.45, jab), 0, -drop * sign_x))
		_turn(side + "ForeArm", Vector3(0, -sign_x * bend * (1.0 - jab), -0.19 * sign_x))


func _turn(joint: String, angles: Vector3, transition: Tween = null) -> void:
	var id := _rig.find_bone("mixamorig_" + joint)
	var rest := _rig.get_bone_rest(id).basis.get_rotation_quaternion()
	var bind := _rig.get_bone_global_rest(id).basis.get_rotation_quaternion()
	var turn := Quaternion.from_euler(angles)
	var pose := (rest * bind.inverse() * turn * bind).normalized()
	if transition:
		var apply := func(q: Quaternion): _rig.set_bone_pose_rotation(id, q)
		transition.tween_method(apply, _rig.get_bone_pose_rotation(id), pose, 0.52)
	else:
		_rig.set_bone_pose_rotation(id, pose)
