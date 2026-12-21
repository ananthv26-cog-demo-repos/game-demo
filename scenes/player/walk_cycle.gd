extends RefCounted

const Pose := preload("res://scripts/animation/outfit_pose.gd")
const MOTION := preload("res://assets/models/characters/outfit_walk.glb")
const STRIDE := 1.56 # Meters of travel between successive plants of the same shoe.

var _rotations: Array[Array] = []
var _positions := PackedVector3Array()
var _hips: int
var _punch_arm := PackedInt32Array()


# Retarget once on dressing, not on every physics tick. The source rig never renders.
func _init(target: Skeleton3D) -> void:
	var motion := MOTION.instantiate() as Node3D
	motion.hide()
	target.add_child(motion)
	var source: Skeleton3D = motion.find_children("*", "Skeleton3D")[0]
	var player: AnimationPlayer = motion.find_child("AnimationPlayer")
	player.play(&"Walking")
	player.pause()
	_hips = target.find_bone(Pose.HIPS)
	for joint in ["RightArm", "RightForeArm", "RightHand"]:
		_punch_arm.append(target.find_bone("mixamorig_" + joint))
	var duration := player.current_animation_length
	var count := roundi(duration * 30)
	for frame in count:
		player.seek(duration * frame / count, true)
		Pose.apply(target, Pose.capture(source))
		var rotations: Array[Quaternion] = []
		for bone in target.get_bone_count():
			rotations.append(target.get_bone_pose_rotation(bone))
		_rotations.append(rotations)
		var position := target.get_bone_pose_position(_hips)
		position.y -= minf(_sole(target, "Left"), _sole(target, "Right"))
		_positions.append(position)
	motion.free()


func blend(target: Skeleton3D, phase: float, weight: float, punch: float) -> void:
	var sample := phase / TAU * _rotations.size()
	var frame := floori(sample)
	var next := (frame + 1) % _rotations.size()
	var t := sample - frame
	var hips := _positions[frame].lerp(_positions[next], t)
	target.set_bone_pose_position(_hips, target.get_bone_pose_position(_hips).lerp(hips, weight))
	for bone in target.get_bone_count():
		var rotation: Quaternion = _rotations[frame][bone]
		rotation = rotation.slerp(_rotations[next][bone], t)
		var amount := weight * (1.0 - punch) if bone in _punch_arm else weight
		target.set_bone_pose_rotation(bone, target.get_bone_pose_rotation(bone).slerp(rotation, amount))


# The two outfits have different ankle heights. Follow the heel and ball of each
# shoe in skeleton space (+Z forward), then lower the hips to the supporting sole.
func _sole(target: Skeleton3D, side: String) -> float:
	var foot := target.find_bone("mixamorig_" + side + "Foot")
	var toe := target.find_bone("mixamorig_" + side + "ToeBase")
	var heel_point := Vector3(target.get_bone_global_rest(foot).origin.x, 0, -0.09)
	var toe_point := Vector3(target.get_bone_global_rest(toe).origin.x, 0, 0.15)
	var heel_pose := target.get_bone_global_pose(foot) * target.get_bone_global_rest(foot).affine_inverse()
	var toe_pose := target.get_bone_global_pose(toe) * target.get_bone_global_rest(toe).affine_inverse()
	return minf((heel_pose * heel_point).y, (toe_pose * toe_point).y)
