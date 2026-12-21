extends RefCounted

const HIPS := &"mixamorig_Hips"


static func capture(skeleton: Skeleton3D) -> Dictionary:
	var hips := skeleton.find_bone(HIPS)
	if hips == -1:
		return {}
	var turns := {}
	for bone in skeleton.get_bone_count():
		# Each Meshy outfit has a different local bind basis for the same named joint.
		var bind := skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		var delta := rest.inverse() * skeleton.get_bone_pose_rotation(bone)
		turns[skeleton.get_bone_name(bone)] = (bind * delta * bind.inverse()).normalized()
	var offset := skeleton.get_bone_pose_position(hips) - skeleton.get_bone_rest(hips).origin
	return {"turns": turns, "hips_offset": _parent_bind_basis(skeleton, hips) * offset}


static func apply(skeleton: Skeleton3D, pose: Dictionary) -> bool:
	var hips := skeleton.find_bone(HIPS)
	if hips == -1 or pose.is_empty():
		return false
	var turns: Dictionary = pose.turns
	for bone in skeleton.get_bone_count():
		if not turns.has(skeleton.get_bone_name(bone)):
			return false
	skeleton.reset_bone_poses()
	for bone in skeleton.get_bone_count():
		var bind := skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		var turn: Quaternion = turns[skeleton.get_bone_name(bone)]
		skeleton.set_bone_pose_rotation(bone, (rest * bind.inverse() * turn * bind).normalized())
	var hips_offset: Vector3 = pose.hips_offset
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_rest(hips).origin
		+ _parent_bind_basis(skeleton, hips).inverse() * hips_offset)
	return true


static func transfer(outgoing: Skeleton3D, incoming: Skeleton3D, visual_root: Node3D) -> bool:
	if visual_root != incoming and not visual_root.is_ancestor_of(incoming):
		return false
	if visual_root == outgoing or visual_root.is_ancestor_of(outgoing):
		return false
	var pose := capture(outgoing)
	if not apply(incoming, pose):
		return false
	# Keep the rig's hip offset across subsequent samples without moving the gameplay root.
	visual_root.global_position += _world_hips(outgoing) - _world_hips(incoming)
	return true


static func _world_hips(skeleton: Skeleton3D) -> Vector3:
	var hips := skeleton.find_bone(HIPS)
	return skeleton.to_global(skeleton.get_bone_global_pose(hips).origin)


static func _parent_bind_basis(skeleton: Skeleton3D, bone: int) -> Basis:
	var parent := skeleton.get_bone_parent(bone)
	return Basis.IDENTITY if parent == -1 else skeleton.get_bone_global_rest(parent).basis
